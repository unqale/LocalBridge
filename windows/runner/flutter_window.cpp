#include "flutter_window.h"

#include <dwmapi.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <powrprof.h>
#include <psapi.h>
#include <shellapi.h>
#include <wincrypt.h>

#include <cstdlib>
#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {
constexpr UINT kTrayCallbackMessage = WM_APP + 101;
constexpr UINT kTrayIconId = 1;
constexpr UINT_PTR kTrayCmdShowHide = 41001;
constexpr UINT_PTR kTrayCmdQuit = 41002;

uint64_t FileTimeToUInt64(const FILETIME& ft) {
  ULARGE_INTEGER ui{};
  ui.LowPart = ft.dwLowDateTime;
  ui.HighPart = ft.dwHighDateTime;
  return ui.QuadPart;
}

std::string TrimAscii(std::string s) {
  const auto first = s.find_first_not_of(" \t\r\n");
  if (first == std::string::npos) return {};
  const auto last = s.find_last_not_of(" \t\r\n");
  return s.substr(first, last - first + 1);
}

std::string WideToUtf8(const std::wstring& w) {
  if (w.empty()) return {};
  const int needed = WideCharToMultiByte(
      CP_UTF8, 0, w.data(), static_cast<int>(w.size()), nullptr, 0, nullptr,
      nullptr);
  if (needed <= 0) return {};
  std::string out(static_cast<size_t>(needed), '\0');
  WideCharToMultiByte(CP_UTF8, 0, w.data(), static_cast<int>(w.size()),
                      out.data(), needed, nullptr, nullptr);
  return TrimAscii(out);
}

std::string ReadRegString(HKEY root, const wchar_t* subkey,
                          const wchar_t* value_name) {
  DWORD bytes = 0;
  if (RegGetValueW(root, subkey, value_name, RRF_RT_REG_SZ, nullptr, nullptr,
                   &bytes) != ERROR_SUCCESS ||
      bytes < sizeof(wchar_t)) {
    return {};
  }
  std::wstring buf(bytes / sizeof(wchar_t), L'\0');
  if (RegGetValueW(root, subkey, value_name, RRF_RT_REG_SZ, nullptr, buf.data(),
                   &bytes) != ERROR_SUCCESS) {
    return {};
  }
  while (!buf.empty() && buf.back() == L'\0') {
    buf.pop_back();
  }
  return WideToUtf8(buf);
}

std::string DetectPrimaryGpuName() {
  std::string fallback;
  for (DWORD i = 0; i < 16; ++i) {
    DISPLAY_DEVICEW dd{};
    dd.cb = sizeof(dd);
    if (!EnumDisplayDevicesW(nullptr, i, &dd, 0)) break;
    if ((dd.StateFlags & DISPLAY_DEVICE_MIRRORING_DRIVER) != 0) continue;
    const std::string name = WideToUtf8(std::wstring(dd.DeviceString));
    if (name.empty()) continue;
    const bool is_basic =
        name.find("Microsoft Basic") != std::string::npos;
    if ((dd.StateFlags & DISPLAY_DEVICE_PRIMARY_DEVICE) != 0 && !is_basic) {
      return name;
    }
    if ((dd.StateFlags & DISPLAY_DEVICE_ACTIVE) != 0 && !is_basic &&
        fallback.empty()) {
      fallback = name;
    } else if (fallback.empty()) {
      fallback = name;
    }
  }
  return fallback;
}

bool DetectIsLaptop() {
  SYSTEM_POWER_CAPABILITIES spc{};
  if (GetPwrCapabilities(&spc) && spc.LidPresent) {
    return true;
  }
  SYSTEM_POWER_STATUS sps{};
  if (GetSystemPowerStatus(&sps) && (sps.BatteryFlag & 128) == 0 &&
      sps.BatteryFlag != 255) {
    return true;
  }
  return false;
}

std::string DetectOsDisplayName() {
  constexpr wchar_t kNtKey[] =
      L"SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion";
  std::string product = ReadRegString(HKEY_LOCAL_MACHINE, kNtKey, L"ProductName");
  const std::string display_ver =
      ReadRegString(HKEY_LOCAL_MACHINE, kNtKey, L"DisplayVersion");
  const std::string build_str =
      ReadRegString(HKEY_LOCAL_MACHINE, kNtKey, L"CurrentBuildNumber");
  const int build_num = build_str.empty() ? 0 : std::atoi(build_str.c_str());

  if (build_num >= 22000) {
    const auto pos = product.find("Windows 10");
    if (pos != std::string::npos) {
      product.replace(pos, 10, "Windows 11");
    }
  }
  if (product.empty()) {
    product = build_num >= 22000 ? "Windows 11" : "Windows";
  }
  if (!display_ver.empty()) {
    product += " " + display_ver;
  }
  if (!build_str.empty()) {
    product += " (Build " + build_str + ")";
  }
  return product;
}

std::string DetectArchitecture() {
  SYSTEM_INFO nsi{};
  GetNativeSystemInfo(&nsi);
  switch (nsi.wProcessorArchitecture) {
    case PROCESSOR_ARCHITECTURE_AMD64:
      return "x86_64 (64-bit)";
    case PROCESSOR_ARCHITECTURE_ARM64:
      return "ARM64 (64-bit)";
    case PROCESSOR_ARCHITECTURE_INTEL:
      return "x86 (32-bit)";
    default:
      return "64-bit";
  }
}
}  // namespace

#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

#ifndef DWMWA_BORDER_COLOR
#define DWMWA_BORDER_COLOR 34
#endif

#ifndef DWMWA_CAPTION_COLOR
#define DWMWA_CAPTION_COLOR 35
#endif

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetupWindowChannel();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  DragAcceptFiles(GetHandle(), TRUE);
  taskbar_created_msg_ = RegisterWindowMessageW(L"TaskbarCreated");
  SetupTrayIcon();

  // Seed baseline system CPU counters so the very first telemetry poll is accurate.
  FILETIME idle_ft{}, kernel_ft{}, user_ft{};
  if (GetSystemTimes(&idle_ft, &kernel_ft, &user_ft)) {
    last_sys_idle_100ns_ = FileTimeToUInt64(idle_ft);
    last_sys_kernel_100ns_ = FileTimeToUInt64(kernel_ft);
    last_sys_user_100ns_ = FileTimeToUInt64(user_ft);
  }

  this->Show();
  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    this->Show();
  });

  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::SetupWindowChannel() {
  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "localbridge/window",
          &flutter::StandardMethodCodec::GetInstance());

  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        HWND hwnd = GetHandle();
        if (!hwnd) {
          result->Success();
          return;
        }
        const std::string& method = call.method_name();
        if (method == "setGlassOpacity") {
          const auto* alpha = call.arguments()
              ? std::get_if<int32_t>(call.arguments()) : nullptr;
          if (!alpha || *alpha < 166 || *alpha > 255) {
            result->Error("opacity", "Invalid opacity");
            return;
          }
          const auto style = GetWindowLongPtr(hwnd, GWL_EXSTYLE);
          if (*alpha == 255) {
            SetWindowLongPtr(hwnd, GWL_EXSTYLE, style & ~WS_EX_LAYERED);
            RedrawWindow(hwnd, nullptr, nullptr, RDW_INVALIDATE | RDW_ALLCHILDREN);
          } else {
            if (!(style & WS_EX_LAYERED)) {
              SetWindowLongPtr(hwnd, GWL_EXSTYLE, style | WS_EX_LAYERED);
            }
            if (!SetLayeredWindowAttributes(hwnd, 0, static_cast<BYTE>(*alpha), LWA_ALPHA)) {
              SetWindowLongPtr(hwnd, GWL_EXSTYLE, style);
              result->Error("opacity", "Unable to apply opacity");
              return;
            }
          }
          result->Success();
        } else if (method == "startDrag") {
          ReleaseCapture();
          SendMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
          result->Success();
        } else if (method == "minimize") {
          if (window_channel_ && last_focused_) {
            last_focused_ = false;
            window_channel_->InvokeMethod(
                "onWindowFocusChanged",
                std::make_unique<flutter::EncodableValue>(false));
          }
          ShowWindow(hwnd, SW_MINIMIZE);
          result->Success();
        } else if (method == "toggleMaximize") {
          if (IsZoomed(hwnd)) {
            ShowWindow(hwnd, SW_RESTORE);
          } else {
            ShowWindow(hwnd, SW_MAXIMIZE);
          }
          result->Success(flutter::EncodableValue(IsZoomed(hwnd) != FALSE));
        } else if (method == "close") {
          PostMessage(hwnd, WM_CLOSE, 0, 0);
          result->Success();
        } else if (method == "isMaximized") {
          result->Success(flutter::EncodableValue(IsZoomed(hwnd) != FALSE));
        } else if (method == "isWindowFocused") {
          const bool visible =
              (IsWindowVisible(hwnd) != FALSE) && (IsIconic(hwnd) == FALSE);
          const bool focused = visible && (GetForegroundWindow() == hwnd);
          last_minimized_ = !visible;
          last_focused_ = focused;
          flutter::EncodableMap state_map;
          state_map[flutter::EncodableValue("visible")] =
              flutter::EncodableValue(visible);
          state_map[flutter::EncodableValue("focused")] =
              flutter::EncodableValue(focused);
          result->Success(flutter::EncodableValue(state_map));
        } else if (method == "setAlwaysOnTop") {
          bool topmost = false;
          if (const auto* b = std::get_if<bool>(call.arguments())) {
            topmost = *b;
          }
          SetWindowPos(hwnd, topmost ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0,
                       0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
          const bool actual =
              (GetWindowLongPtr(hwnd, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
          result->Success(flutter::EncodableValue(actual));
        } else if (method == "isAlwaysOnTop") {
          const bool actual =
              (GetWindowLongPtr(hwnd, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
          result->Success(flutter::EncodableValue(actual));
        } else if (method == "toggleMiniMode") {
          if (!mini_mode_) {
            WINDOWPLACEMENT wp{};
            wp.length = sizeof(wp);
            GetWindowPlacement(hwnd, &wp);
            mini_saved_rect_ = wp.rcNormalPosition;
            mini_was_maximized_ = (IsZoomed(hwnd) != FALSE);
            if (mini_was_maximized_) {
              ShowWindow(hwnd, SW_RESTORE);
            }
            HMONITOR mon =
                MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
            MONITORINFO mi{};
            mi.cbSize = sizeof(mi);
            RECT work{0, 0, 1280, 800};
            if (mon && GetMonitorInfoW(mon, &mi)) {
              work = mi.rcWork;
            }
            const int work_w = work.right - work.left;
            const int work_h = work.bottom - work.top;
            const int target_w = (work_w - 36 < 860) ? (work_w - 36) : 860;
            const int target_h = (work_h - 36 < 620) ? (work_h - 36) : 620;
            const int final_w = target_w < 680 ? 680 : target_w;
            const int final_h = target_h < 520 ? 520 : target_h;
            const int x = work.right - final_w - 18;
            const int y = work.bottom - final_h - 18;
            SetWindowPos(hwnd, HWND_TOPMOST, x, y, final_w, final_h,
                         SWP_SHOWWINDOW);
            mini_mode_ = true;
          } else {
            const int sw = mini_saved_rect_.right - mini_saved_rect_.left;
            const int sh = mini_saved_rect_.bottom - mini_saved_rect_.top;
            if (sw >= 640 && sh >= 480) {
              SetWindowPos(hwnd, HWND_NOTOPMOST, mini_saved_rect_.left,
                           mini_saved_rect_.top, sw, sh, SWP_SHOWWINDOW);
            } else {
              SetWindowPos(hwnd, HWND_NOTOPMOST, 0, 0, 0, 0,
                           SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
            }
            if (mini_was_maximized_) {
              ShowWindow(hwnd, SW_MAXIMIZE);
            }
            mini_mode_ = false;
          }
          flutter::EncodableMap state_map;
          state_map[flutter::EncodableValue("miniMode")] =
              flutter::EncodableValue(mini_mode_);
          state_map[flutter::EncodableValue("alwaysOnTop")] =
              flutter::EncodableValue(
                  (GetWindowLongPtr(hwnd, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0);
          state_map[flutter::EncodableValue("maximized")] =
              flutter::EncodableValue(IsZoomed(hwnd) != FALSE);
          result->Success(flutter::EncodableValue(state_map));
        } else if (method == "showSystemMenu") {
          HMENU menu = GetSystemMenu(hwnd, FALSE);
          if (menu) {
            POINT pt{};
            GetCursorPos(&pt);
            int cmd = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                                     pt.x, pt.y, 0, hwnd, nullptr);
            if (cmd) {
              PostMessage(hwnd, WM_SYSCOMMAND, cmd, 0);
            }
          }
          result->Success();
        } else if (method == "setDarkFrame") {
          bool dark = true;
          if (const auto* b = std::get_if<bool>(call.arguments())) {
            dark = *b;
          }
          SetDarkFrame(dark);
          result->Success();
        } else if (method == "protectSecret") {
          if (const auto* bytes =
                  std::get_if<std::vector<uint8_t>>(call.arguments())) {
            DATA_BLOB in_blob{};
            in_blob.pbData =
                bytes->empty() ? nullptr
                               : const_cast<BYTE*>(bytes->data());
            in_blob.cbData = static_cast<DWORD>(bytes->size());
            DATA_BLOB out_blob{};
            if (CryptProtectData(&in_blob, L"LocalBridgeSecret", nullptr,
                                 nullptr, nullptr, CRYPTPROTECT_UI_FORBIDDEN,
                                 &out_blob)) {
              std::vector<uint8_t> encrypted(
                  out_blob.pbData, out_blob.pbData + out_blob.cbData);
              LocalFree(out_blob.pbData);
              result->Success(flutter::EncodableValue(encrypted));
            } else {
              result->Success();
            }
          } else {
            result->Success();
          }
        } else if (method == "unprotectSecret") {
          if (const auto* bytes =
                  std::get_if<std::vector<uint8_t>>(call.arguments())) {
            DATA_BLOB in_blob{};
            in_blob.pbData =
                bytes->empty() ? nullptr
                               : const_cast<BYTE*>(bytes->data());
            in_blob.cbData = static_cast<DWORD>(bytes->size());
            DATA_BLOB out_blob{};
            if (CryptUnprotectData(&in_blob, nullptr, nullptr, nullptr,
                                   nullptr, CRYPTPROTECT_UI_FORBIDDEN,
                                   &out_blob)) {
              std::vector<uint8_t> decrypted(
                  out_blob.pbData, out_blob.pbData + out_blob.cbData);
              SecureZeroMemory(out_blob.pbData, out_blob.cbData);
              LocalFree(out_blob.pbData);
              result->Success(flutter::EncodableValue(decrypted));
            } else {
              result->Success();
            }
          } else {
            result->Success();
          }
        } else if (method == "getBounds") {
          WINDOWPLACEMENT wp{};
          wp.length = sizeof(wp);
          GetWindowPlacement(hwnd, &wp);
          RECT r = wp.rcNormalPosition;
          flutter::EncodableMap map;
          map[flutter::EncodableValue("x")] =
              flutter::EncodableValue(static_cast<int>(r.left));
          map[flutter::EncodableValue("y")] =
              flutter::EncodableValue(static_cast<int>(r.top));
          map[flutter::EncodableValue("width")] =
              flutter::EncodableValue(static_cast<int>(r.right - r.left));
          map[flutter::EncodableValue("height")] =
              flutter::EncodableValue(static_cast<int>(r.bottom - r.top));
          map[flutter::EncodableValue("maximized")] =
              flutter::EncodableValue(IsZoomed(hwnd) != FALSE);
          result->Success(flutter::EncodableValue(map));
        } else if (method == "setBounds") {
          if (const auto* map =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto get_int = [&](const char* k, int def) {
              auto it = map->find(flutter::EncodableValue(k));
              if (it != map->end()) {
                if (const auto* v = std::get_if<int>(&it->second)) return *v;
              }
              return def;
            };
            int x = get_int("x", 80);
            int y = get_int("y", 60);
            int w = get_int("width", 1180);
            int h = get_int("height", 760);
            if (w >= 800 && h >= 600) {
              POINT pt = {x + w / 2, y + h / 2};
              HMONITOR mon = MonitorFromPoint(pt, MONITOR_DEFAULTTONULL);
              if (mon != nullptr) {
                SetWindowPos(hwnd, nullptr, x, y, w, h,
                             SWP_NOZORDER | SWP_NOACTIVATE);
              }
            }
            auto it_max = map->find(flutter::EncodableValue("maximized"));
            if (it_max != map->end()) {
              if (const auto* m = std::get_if<bool>(&it_max->second)) {
                if (*m) ShowWindow(hwnd, SW_MAXIMIZE);
              }
            }
          }
          result->Success();
        } else if (method == "trimMemory") {
          HeapCompact(GetProcessHeap(), 0);
          K32EmptyWorkingSet(GetCurrentProcess());
          SetProcessWorkingSetSize(GetCurrentProcess(), static_cast<SIZE_T>(-1),
                                   static_cast<SIZE_T>(-1));
          result->Success(flutter::EncodableValue(true));
        } else if (method == "setLitePerfMode") {
          bool lite = false;
          if (const auto* b = std::get_if<bool>(call.arguments())) {
            lite = *b;
          }
          // Official Windows 10/11 EcoQoS (Efficiency Mode) power throttling.
          PROCESS_POWER_THROTTLING_STATE throttling{};
          throttling.Version = PROCESS_POWER_THROTTLING_CURRENT_VERSION;
          throttling.ControlMask = PROCESS_POWER_THROTTLING_EXECUTION_SPEED;
          throttling.StateMask =
              lite ? PROCESS_POWER_THROTTLING_EXECUTION_SPEED : 0;
          SetProcessInformation(GetCurrentProcess(), ProcessPowerThrottling,
                                &throttling, sizeof(throttling));
          if (lite) {
            HeapCompact(GetProcessHeap(), 0);
            K32EmptyWorkingSet(GetCurrentProcess());
            SetProcessWorkingSetSize(GetCurrentProcess(),
                                     static_cast<SIZE_T>(-1),
                                     static_cast<SIZE_T>(-1));
          }
          result->Success(flutter::EncodableValue(lite));
        } else if (method == "getMemoryInfo") {
          PROCESS_MEMORY_COUNTERS_EX pmc{};
          pmc.cb = sizeof(pmc);
          flutter::EncodableMap map;
          if (K32GetProcessMemoryInfo(
                  GetCurrentProcess(),
                  reinterpret_cast<PROCESS_MEMORY_COUNTERS*>(&pmc),
                  sizeof(pmc))) {
            map[flutter::EncodableValue("workingSetBytes")] =
                flutter::EncodableValue(static_cast<int64_t>(pmc.WorkingSetSize));
            map[flutter::EncodableValue("privateBytes")] =
                flutter::EncodableValue(static_cast<int64_t>(pmc.PrivateUsage));
          }
          result->Success(flutter::EncodableValue(map));
        } else if (method == "getPerfStats") {
          flutter::EncodableMap map;
          PROCESS_MEMORY_COUNTERS_EX pmc{};
          pmc.cb = sizeof(pmc);
          if (K32GetProcessMemoryInfo(
                  GetCurrentProcess(),
                  reinterpret_cast<PROCESS_MEMORY_COUNTERS*>(&pmc),
                  sizeof(pmc))) {
            map[flutter::EncodableValue("workingSetBytes")] =
                flutter::EncodableValue(static_cast<int64_t>(pmc.WorkingSetSize));
            map[flutter::EncodableValue("privateBytes")] =
                flutter::EncodableValue(static_cast<int64_t>(pmc.PrivateUsage));
          }
          FILETIME create_ft{}, exit_ft{}, kernel_ft{}, user_ft{};
          double cpu_pct = 0.0;
          if (GetProcessTimes(GetCurrentProcess(), &create_ft, &exit_ft,
                              &kernel_ft, &user_ft)) {
            ULARGE_INTEGER k{}, u{};
            k.LowPart = kernel_ft.dwLowDateTime;
            k.HighPart = kernel_ft.dwHighDateTime;
            u.LowPart = user_ft.dwLowDateTime;
            u.HighPart = user_ft.dwHighDateTime;
            const uint64_t total_100ns = k.QuadPart + u.QuadPart;
            const uint64_t now_ms = GetTickCount64();
            if (last_perf_tick_ms_ > 0 && now_ms > last_perf_tick_ms_ &&
                total_100ns >= last_cpu_100ns_) {
              SYSTEM_INFO si{};
              GetSystemInfo(&si);
              const double cores =
                  si.dwNumberOfProcessors > 0
                      ? static_cast<double>(si.dwNumberOfProcessors)
                      : 1.0;
              const double dt_100ns =
                  static_cast<double>(now_ms - last_perf_tick_ms_) * 10000.0;
              const double dcpu =
                  static_cast<double>(total_100ns - last_cpu_100ns_);
              cpu_pct = (dcpu / (dt_100ns * cores)) * 100.0;
              if (cpu_pct < 0.0) cpu_pct = 0.0;
              if (cpu_pct > 100.0) cpu_pct = 100.0;
            }
            last_cpu_100ns_ = total_100ns;
            last_perf_tick_ms_ = now_ms;
          }
          map[flutter::EncodableValue("cpuPercent")] =
              flutter::EncodableValue(cpu_pct);
          result->Success(flutter::EncodableValue(map));
        } else if (method == "getSystemTelemetry") {
          flutter::EncodableMap map;
          FILETIME idle_ft{}, kernel_ft{}, user_ft{};
          if (GetSystemTimes(&idle_ft, &kernel_ft, &user_ft)) {
            const uint64_t cur_idle = FileTimeToUInt64(idle_ft);
            const uint64_t cur_kernel = FileTimeToUInt64(kernel_ft);
            const uint64_t cur_user = FileTimeToUInt64(user_ft);
            if (last_sys_kernel_100ns_ > 0 && cur_idle >= last_sys_idle_100ns_ &&
                cur_kernel >= last_sys_kernel_100ns_ &&
                cur_user >= last_sys_user_100ns_) {
              const uint64_t d_idle = cur_idle - last_sys_idle_100ns_;
              const uint64_t d_kernel = cur_kernel - last_sys_kernel_100ns_;
              const uint64_t d_user = cur_user - last_sys_user_100ns_;
              const uint64_t d_total = d_kernel + d_user;
              if (d_total > 0 && d_total >= d_idle) {
                double pct =
                    (static_cast<double>(d_total - d_idle) /
                     static_cast<double>(d_total)) *
                    100.0;
                if (pct < 0.0) pct = 0.0;
                if (pct > 100.0) pct = 100.0;
                map[flutter::EncodableValue("cpuPercent")] =
                    flutter::EncodableValue(pct);
              }
            }
            last_sys_idle_100ns_ = cur_idle;
            last_sys_kernel_100ns_ = cur_kernel;
            last_sys_user_100ns_ = cur_user;
          }
          MEMORYSTATUSEX mem{};
          mem.dwLength = sizeof(mem);
          if (GlobalMemoryStatusEx(&mem) && mem.ullTotalPhys > 0) {
            const uint64_t total = mem.ullTotalPhys;
            const uint64_t used =
                mem.ullTotalPhys >= mem.ullAvailPhys
                    ? (mem.ullTotalPhys - mem.ullAvailPhys)
                    : 0;
            const double ram_pct =
                (static_cast<double>(used) / static_cast<double>(total)) * 100.0;
            map[flutter::EncodableValue("totalRamBytes")] =
                flutter::EncodableValue(static_cast<int64_t>(total));
            map[flutter::EncodableValue("usedRamBytes")] =
                flutter::EncodableValue(static_cast<int64_t>(used));
            map[flutter::EncodableValue("ramPercent")] =
                flutter::EncodableValue(ram_pct);
          }
          result->Success(flutter::EncodableValue(map));
        } else if (method == "getSystemSpecs") {
          flutter::EncodableMap map;
          const std::string cpu_name = ReadRegString(
              HKEY_LOCAL_MACHINE,
              L"HARDWARE\\DESCRIPTION\\System\\CentralProcessor\\0",
              L"ProcessorNameString");
          SYSTEM_INFO si{};
          GetSystemInfo(&si);
          MEMORYSTATUSEX mem{};
          mem.dwLength = sizeof(mem);
          uint64_t total_ram = 0;
          if (GlobalMemoryStatusEx(&mem)) {
            total_ram = mem.ullTotalPhys;
          }
          map[flutter::EncodableValue("cpuName")] =
              flutter::EncodableValue(cpu_name);
          map[flutter::EncodableValue("logicalCores")] =
              flutter::EncodableValue(static_cast<int32_t>(si.dwNumberOfProcessors));
          map[flutter::EncodableValue("gpuName")] =
              flutter::EncodableValue(DetectPrimaryGpuName());
          map[flutter::EncodableValue("totalRamBytes")] =
              flutter::EncodableValue(static_cast<int64_t>(total_ram));
          map[flutter::EncodableValue("osName")] =
              flutter::EncodableValue(DetectOsDisplayName());
          map[flutter::EncodableValue("architecture")] =
              flutter::EncodableValue(DetectArchitecture());
          map[flutter::EncodableValue("isLaptop")] =
              flutter::EncodableValue(DetectIsLaptop());
          result->Success(flutter::EncodableValue(map));
        } else {
          result->NotImplemented();
        }
      });
}

void FlutterWindow::SetupTrayIcon() {
  HWND hwnd = GetHandle();
  if (!hwnd || tray_added_) return;
  ZeroMemory(&tray_data_, sizeof(tray_data_));
  tray_data_.cbSize = sizeof(NOTIFYICONDATAW);
  tray_data_.hWnd = hwnd;
  tray_data_.uID = kTrayIconId;
  tray_data_.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  tray_data_.uCallbackMessage = kTrayCallbackMessage;
  tray_data_.hIcon = static_cast<HICON>(LoadImageW(
      GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON),
      LR_DEFAULTCOLOR));
  wcsncpy_s(tray_data_.szTip, L"LocalBridge v3.1.0", _TRUNCATE);
  if (Shell_NotifyIconW(NIM_ADD, &tray_data_)) {
    tray_added_ = true;
  }
}

void FlutterWindow::RemoveTrayIcon() {
  if (tray_added_) {
    Shell_NotifyIconW(NIM_DELETE, &tray_data_);
    tray_added_ = false;
  }
  if (tray_data_.hIcon) {
    DestroyIcon(tray_data_.hIcon);
    tray_data_.hIcon = nullptr;
  }
}

void FlutterWindow::ShowTrayContextMenu() {
  HWND hwnd = GetHandle();
  if (!hwnd) return;
  HMENU menu = CreatePopupMenu();
  if (!menu) return;
  const bool visible = (IsWindowVisible(hwnd) != FALSE) && (IsIconic(hwnd) == FALSE);
  AppendMenuW(menu, MF_STRING, kTrayCmdShowHide,
              visible ? L"Hide LocalBridge" : L"Show LocalBridge");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kTrayCmdQuit, L"Quit");

  POINT pt{};
  GetCursorPos(&pt);
  SetForegroundWindow(hwnd);
  const UINT cmd = TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_BOTTOMALIGN,
      pt.x, pt.y, 0, hwnd, nullptr);
  DestroyMenu(menu);

  if (cmd == kTrayCmdShowHide) {
    if (visible) {
      ShowWindow(hwnd, SW_HIDE);
    } else {
      ShowWindow(hwnd, SW_SHOW);
      if (IsIconic(hwnd)) ShowWindow(hwnd, SW_RESTORE);
      SetForegroundWindow(hwnd);
    }
  } else if (cmd == kTrayCmdQuit) {
    PostMessage(hwnd, WM_CLOSE, 0, 0);
  }
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  window_channel_.reset();
  flutter_controller_.reset();

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Notify Dart of focus & minimize changes BEFORE Flutter's top-level handler
  // (which may consume WM_ACTIVATE / WM_SIZE and return early).
  if (message == WM_ACTIVATE) {
    const bool active = (LOWORD(wparam) != WA_INACTIVE) &&
                        (HIWORD(wparam) == 0) && (IsIconic(hwnd) == FALSE);
    if (window_channel_ && active != last_focused_) {
      last_focused_ = active;
      window_channel_->InvokeMethod(
          "onWindowFocusChanged",
          std::make_unique<flutter::EncodableValue>(active));
    }
  } else if (message == WM_ACTIVATEAPP) {
    const bool active = (wparam != FALSE) && (IsIconic(hwnd) == FALSE);
    if (window_channel_ && active != last_focused_) {
      last_focused_ = active;
      window_channel_->InvokeMethod(
          "onWindowFocusChanged",
          std::make_unique<flutter::EncodableValue>(active));
    }
  } else if (message == WM_SIZE) {
    const bool minimized =
        (wparam == SIZE_MINIMIZED) || (IsIconic(hwnd) != FALSE);
    if (minimized) {
      SetProcessWorkingSetSize(GetCurrentProcess(), static_cast<SIZE_T>(-1),
                               static_cast<SIZE_T>(-1));
      if (window_channel_ && last_focused_) {
        last_focused_ = false;
        window_channel_->InvokeMethod(
            "onWindowFocusChanged",
            std::make_unique<flutter::EncodableValue>(false));
      }
    }
    if (window_channel_ && minimized != last_minimized_) {
      last_minimized_ = minimized;
      window_channel_->InvokeMethod(
          "onWindowVisibilityChanged",
          std::make_unique<flutter::EncodableValue>(!minimized));
    }
  } else if (message == WM_SHOWWINDOW) {
    const bool shown = (wparam != FALSE) && (IsIconic(hwnd) == FALSE);
    const bool hidden = !shown;
    if (hidden && window_channel_ && last_focused_) {
      last_focused_ = false;
      window_channel_->InvokeMethod(
          "onWindowFocusChanged",
          std::make_unique<flutter::EncodableValue>(false));
    }
    if (window_channel_ && hidden != last_minimized_) {
      last_minimized_ = hidden;
      window_channel_->InvokeMethod(
          "onWindowVisibilityChanged",
          std::make_unique<flutter::EncodableValue>(shown));
    }
  }

  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  if (taskbar_created_msg_ != 0 && message == taskbar_created_msg_) {
    tray_added_ = false;
    SetupTrayIcon();
    return 0;
  }

  switch (message) {
    case kTrayCallbackMessage: {
      if (lparam == WM_LBUTTONDBLCLK || lparam == WM_LBUTTONUP) {
        ShowWindow(hwnd, SW_SHOW);
        if (IsIconic(hwnd)) ShowWindow(hwnd, SW_RESTORE);
        SetForegroundWindow(hwnd);
      } else if (lparam == WM_RBUTTONUP || lparam == WM_CONTEXTMENU) {
        ShowTrayContextMenu();
      }
      return 0;
    }
    case WM_FONTCHANGE:
      if (flutter_controller_) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;
    case WM_SIZE: {
      bool zoomed = (IsZoomed(hwnd) != FALSE);
      if (zoomed) {
        mini_mode_ = false;
      }
      if (window_channel_ && zoomed != last_maximized_) {
        last_maximized_ = zoomed;
        window_channel_->InvokeMethod(
            "onWindowStateChanged",
            std::make_unique<flutter::EncodableValue>(zoomed));
      }
      break;
    }
    case WM_DROPFILES: {
      HDROP hdrop = reinterpret_cast<HDROP>(wparam);
      UINT count = DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
      flutter::EncodableList paths;
      for (UINT i = 0; i < count; ++i) {
        UINT len = DragQueryFileW(hdrop, i, nullptr, 0);
        if (len > 0) {
          std::wstring wpath(len + 1, L'\0');
          DragQueryFileW(hdrop, i, wpath.data(), len + 1);
          wpath.resize(len);
          int utf8_len = WideCharToMultiByte(
              CP_UTF8, 0, wpath.c_str(), static_cast<int>(wpath.size()),
              nullptr, 0, nullptr, nullptr);
          if (utf8_len > 0) {
            std::string utf8_path(utf8_len, '\0');
            WideCharToMultiByte(CP_UTF8, 0, wpath.c_str(),
                                static_cast<int>(wpath.size()),
                                utf8_path.data(), utf8_len, nullptr, nullptr);
            paths.emplace_back(utf8_path);
          }
        }
      }
      DragFinish(hdrop);
      if (window_channel_ && !paths.empty()) {
        window_channel_->InvokeMethod(
            "onFilesDropped",
            std::make_unique<flutter::EncodableValue>(paths));
      }
      return 0;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
