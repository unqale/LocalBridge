"""Verifies LocalBridge Web Receiver across 360, 390, 768, 1280, 1920 px widths
x Dark & Light x (PIN, Waiting, Files) using real Microsoft Edge headless CDP.

Asserts document.documentElement.scrollWidth <= window.innerWidth on all 30 cases
and captures crisp PNG screenshots into 3.1.0/screenshots_rev3/.
"""
import base64
import hashlib
import http.server
import json
import os
import socket
import struct
import subprocess
import tempfile
import threading
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HTML_PATH = ROOT / "tools" / "_web_spa.html"
OUT_DIR = ROOT / "screenshots_glass"
EDGE_EXE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"

CURRENT_MODE = {"mode": "pin"}

MOCK_FILES = [
    {
        "id": "f1",
        "name": "LocalBridge_SilverBridge_Presentation_Deck_v3.1.0_Final.pdf",
        "relativePath": "Design/LocalBridge_SilverBridge_Presentation_Deck_v3.1.0_Final.pdf",
        "folder": "Design",
        "size": 14820412,
        "ext": "pdf",
        "previewKind": "pdf",
    },
    {
        "id": "f2",
        "name": "Studio_Keynote_Master_4K_60fps_ProRes.mp4",
        "relativePath": "Media/Studio_Keynote_Master_4K_60fps_ProRes.mp4",
        "folder": "Media",
        "size": 1245184000,
        "ext": "mp4",
        "previewKind": "video",
    },
    {
        "id": "f3",
        "name": "brand_assets_vector_bundle_2026.zip",
        "relativePath": "brand_assets_vector_bundle_2026.zip",
        "folder": "",
        "size": 8412000,
        "ext": "zip",
        "previewKind": "none",
    },
    {
        "id": "f4",
        "name": "Hero_Bridge_Metallic_Render_2560x1440.png",
        "relativePath": "Media/Hero_Bridge_Metallic_Render_2560x1440.png",
        "folder": "Media",
        "size": 3190440,
        "ext": "png",
        "previewKind": "image",
    },
]


class MockShareHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _send_json(self, obj, code=200):
        body = json.dumps(obj).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path.startswith("/s/demo-token/api/state"):
            mode = CURRENT_MODE["mode"]
            if mode == "pin":
                self._send_json({
                    "status": "active",
                    "ownerAlias": "Studio-Workstation",
                    "needsPin": True,
                    "needsApproval": False,
                    "authorized": False,
                    "remainingAttempts": 5,
                })
            elif mode == "waiting":
                self._send_json({
                    "status": "active",
                    "ownerAlias": "Studio-Workstation",
                    "needsPin": False,
                    "needsApproval": True,
                    "approvalState": "pending",
                    "authorized": False,
                })
            else:
                self._send_json({
                    "status": "active",
                    "ownerAlias": "Studio-Workstation",
                    "needsPin": False,
                    "needsApproval": False,
                    "authorized": True,
                    "message": "Direct local transfer ready — verify filenames before saving.",
                })
        elif self.path.startswith("/s/demo-token/api/files"):
            self._send_json({"files": MOCK_FILES})
        elif self.path.startswith("/s/demo-token/api/events"):
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.end_headers()
        else:
            body = HTML_PATH.read_bytes()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)


class SimpleCdpClient:
    def __init__(self, ws_url: str):
        assert ws_url.startswith("ws://")
        rest = ws_url[5:]
        host_port, path = rest.split("/", 1)
        host, port = host_port.split(":")
        self.sock = socket.create_connection((host, int(port)), timeout=15)
        key = base64.b64encode(os.urandom(16)).decode()
        req = (
            f"GET /{path} HTTP/1.1\r\n"
            f"Host: {host_port}\r\n"
            "Upgrade: websocket\r\n"
            "Connection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {key}\r\n"
            "Sec-WebSocket-Version: 13\r\n\r\n"
        )
        self.sock.sendall(req.encode())
        buf = b""
        while b"\r\n\r\n" not in buf:
            buf += self.sock.recv(4096)
        self._extra = buf.split(b"\r\n\r\n", 1)[1]
        self._id = 0

    def _recv_exact(self, n: int) -> bytes:
        out = bytearray()
        if self._extra:
            take = min(n, len(self._extra))
            out.extend(self._extra[:take])
            self._extra = self._extra[take:]
        while len(out) < n:
            chunk = self.sock.recv(n - len(out))
            if not chunk:
                raise ConnectionError("EOF on CDP WebSocket")
            out.extend(chunk)
        return bytes(out)

    def _send_text(self, text: str):
        data = text.encode("utf-8")
        mask = os.urandom(4)
        header = bytearray([0x81])
        L = len(data)
        if L < 126:
            header.append(0x80 | L)
        elif L < 65536:
            header.append(0x80 | 126)
            header.extend(struct.pack("!H", L))
        else:
            header.append(0x80 | 127)
            header.extend(struct.pack("!Q", L))
        header.extend(mask)
        masked = bytes(b ^ mask[i & 3] for i, b in enumerate(data))
        self.sock.sendall(bytes(header) + masked)

    def _recv_msg(self) -> str:
        chunks = []
        while True:
            b1, b2 = self._recv_exact(2)
            fin = (b1 & 0x80) != 0
            opcode = b1 & 0x0F
            length = b2 & 0x7F
            if length == 126:
                length = struct.unpack("!H", self._recv_exact(2))[0]
            elif length == 127:
                length = struct.unpack("!Q", self._recv_exact(8))[0]
            payload = self._recv_exact(length)
            if opcode == 0x8:
                raise ConnectionError("WebSocket closed")
            if opcode == 0x9:
                continue
            chunks.append(payload)
            if fin:
                return b"".join(chunks).decode("utf-8", errors="replace")

    def call(self, method: str, params=None):
        self._id += 1
        cid = self._id
        self._send_text(json.dumps({"id": cid, "method": method, "params": params or {}}))
        while True:
            msg = json.loads(self._recv_msg())
            if msg.get("id") == cid:
                if "error" in msg:
                    raise RuntimeError(f"CDP {method} error: {msg['error']}")
                return msg.get("result", {})

    def close(self):
        try:
            self.sock.close()
        except Exception:
            pass


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), MockShareHandler)
    port = server.server_address[1]
    t = threading.Thread(target=server.serve_forever, daemon=True)
    t.start()

    # Pick free CDP port
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        cdp_port = s.getsockname()[1]

    user_data = tempfile.mkdtemp(prefix="lb_edge_cdp_")
    proc = subprocess.Popen(
        [
            EDGE_EXE,
            "--headless=new",
            "--disable-gpu",
            "--no-first-run",
            "--no-default-browser-check",
            f"--remote-debugging-port={cdp_port}",
            f"--user-data-dir={user_data}",
            "about:blank",
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )

    try:
        ws_url = None
        for _ in range(40):
            try:
                with urllib.request.urlopen(f"http://127.0.0.1:{cdp_port}/json/list", timeout=1) as resp:
                    tabs = json.loads(resp.read().decode())
                    for tab in tabs:
                        if tab.get("type") == "page" and "webSocketDebuggerUrl" in tab:
                            ws_url = tab["webSocketDebuggerUrl"]
                            break
                if ws_url:
                    break
            except Exception:
                time.sleep(0.2)
        assert ws_url, "Could not connect to Edge CDP"

        cdp = SimpleCdpClient(ws_url)
        cdp.call("Page.enable")
        cdp.call("Runtime.enable")

        widths = [360, 390, 768, 1280, 1920]
        themes = ["dark", "light"]
        modes = ["pin", "waiting", "files"]
        captures = {
            (390, "dark", "pin"): "web_390_dark_pin.png",
            (390, "dark", "files"): "web_390_dark_files.png",
            (390, "light", "files"): "web_390_light_files.png",
            (1280, "dark", "pin"): "web_1280_dark_pin.png",
            (1280, "dark", "waiting"): "web_1280_dark_waiting.png",
            (1280, "dark", "files"): "web_1280_dark_files.png",
            (1280, "light", "files"): "web_1280_light_files.png",
        }

        failures = []
        passed = 0
        for mode in modes:
            CURRENT_MODE["mode"] = mode
            for theme in themes:
                cdp.call("Emulation.setEmulatedMedia", {
                    "features": [{"name": "prefers-color-scheme", "value": theme}]
                })
                for w in widths:
                    h = 844 if w <= 420 else (1024 if w == 768 else 820)
                    cdp.call("Emulation.setDeviceMetricsOverride", {
                        "width": w,
                        "height": h,
                        "deviceScaleFactor": 2 if w <= 420 else 1,
                        "mobile": w < 768,
                    })
                    cdp.call("Page.navigate", {"url": f"http://127.0.0.1:{port}/s/demo-token?m={mode}&t={theme}&w={w}"})
                    time.sleep(0.45)
                    res = cdp.call("Runtime.evaluate", {
                        "expression": "JSON.stringify({sw: document.documentElement.scrollWidth, iw: window.innerWidth, bodySw: document.body.scrollWidth, view: document.querySelector('.hero-title')?.textContent || ''})",
                        "returnByValue": True,
                    })
                    metrics = json.loads(res["result"]["value"])
                    ok = metrics["sw"] <= metrics["iw"] and metrics["bodySw"] <= metrics["iw"]
                    if ok:
                        passed += 1
                    else:
                        failures.append((w, theme, mode, metrics))
                    print(f"[{'PASS' if ok else 'FAIL'}] {w:4d}px {theme:5s} {mode:7s} -> scrollWidth={metrics['sw']} innerWidth={metrics['iw']}")

                    cap_name = captures.get((w, theme, mode))
                    if cap_name:
                        shot = cdp.call("Page.captureScreenshot", {"format": "png", "captureBeyondViewport": False})
                        (OUT_DIR / cap_name).write_bytes(base64.b64decode(shot["data"]))

        cdp.close()
        print(f"\nWEB OVERFLOW MATRIX: {passed}/{passed + len(failures)} passed")
        if failures:
            for f in failures:
                print("FAILURE:", f)
            raise SystemExit(1)
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except Exception:
            proc.kill()
        server.shutdown()


if __name__ == "__main__":
    main()
