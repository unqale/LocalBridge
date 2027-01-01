#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <shellapi.h>

#include <memory>

#include "win32_window.h"

class FlutterWindow : public Win32Window {
 public:
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void SetupWindowChannel();
  void SetupTrayIcon();
  void RemoveTrayIcon();
  void ShowTrayContextMenu();

  flutter::DartProject project_;
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_channel_;
  NOTIFYICONDATAW tray_data_{};
  bool tray_added_ = false;
  UINT taskbar_created_msg_ = 0;
  bool last_maximized_ = false;
  bool last_minimized_ = false;
  bool last_focused_ = true;
  bool mini_mode_ = false;
  bool mini_was_maximized_ = false;
  RECT mini_saved_rect_{};
  uint64_t last_cpu_100ns_ = 0;
  uint64_t last_perf_tick_ms_ = 0;
  uint64_t last_sys_idle_100ns_ = 0;
  uint64_t last_sys_kernel_100ns_ = 0;
  uint64_t last_sys_user_100ns_ = 0;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
