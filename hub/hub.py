"""GroupMe Hub — one page with a Start / Stop button for every app in this workspace.

    python hub/hub.py            # opens http://127.0.0.1:8700
    python hub/hub.py --no-browser --port 8700

Standard library only. Apps started here are child processes of the hub: closing the hub
(Ctrl+C) stops them too. An app that was started some other way is shown as "running
outside the hub" when its port answers, so the hub can still open it.
"""
import argparse
import collections
import json
import os
import shutil
import socket
import subprocess
import sys
import threading
import time
import urllib.request
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HERE = Path(__file__).resolve().parent
WIN = os.name == "nt"
FLUTTER_TARGETS = ["windows", "chrome", "edge"]

OLLAMA_EXE = Path(os.environ.get("LOCALAPPDATA", "")) / "Programs" / "Ollama" / "ollama.exe"


def _python_of(folder):
    venv = ROOT / folder / (".venv/Scripts/python.exe" if WIN else ".venv/bin/python")
    return str(venv) if venv.exists() else sys.executable


def _flutter_app(key, name, desc, icon):
    return {"id": key, "name": name, "desc": desc, "icon": icon, "kind": "flutter",
            "cwd": key, "targets": FLUTTER_TARGETS}


APPS = [
    _flutter_app("me-truyen-chu", "Mê Truyện Chữ", "Đọc truyện chữ đa nguồn, tải EPUB", "📖"),
    _flutter_app("me-truyen-tranh", "Mê Truyện Tranh", "Đọc & tải truyện tranh đa nguồn", "🖼️"),
    _flutter_app("me-phim", "Mê Phim", "Xem phim streaming", "🎬"),
    _flutter_app("me-podcast", "Mê Podcast", "Nghe podcast RSS, nghe offline", "🎧"),
    {"id": "me-translate", "name": "Mê Translate", "desc": "Phiên dịch cuộc gọi hai chiều, chạy trên máy",
     "icon": "🗣️", "kind": "web", "cwd": "me-translate", "port": 8790, "needs_ollama": True,
     "open_api": "/api/open_window",       # app opens its own window (own browser process)
     "cmd": lambda: [_python_of("me-translate"), "app.py", "--no-browser"]},
    {"id": "me-youtube", "name": "Mê YouTube", "desc": "Trang theo dõi agent kênh YouTube Shorts",
     "icon": "▶️", "kind": "web", "cwd": "me-youtube", "port": 8765,
     "cmd": lambda: [_python_of("me-youtube"), "tools/agent.py", "web"]},
    {"id": "me-chi-duong", "name": "Mê Chỉ Đường", "desc": "Chỉ đường iPhone → Huawei Watch",
     "icon": "🧭", "kind": "none", "cwd": "me-chi-duong",
     "note": "Chỉ build được bằng Xcode trên Mac — xem me-chi-duong/README.md"},
]
BY_ID = {a["id"]: a for a in APPS}


def port_open(port, host="127.0.0.1"):
    with socket.socket() as s:
        s.settimeout(0.3)
        return s.connect_ex((host, port)) == 0


def kill_tree(pid):
    if WIN:
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(pid)],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        try:
            os.killpg(pid, 9)
        except OSError:
            pass


class Runner:
    """One child process per app, with its last lines of output."""

    def __init__(self, app):
        self.app = app
        self.proc = None
        self.lines = collections.deque(maxlen=600)
        self.seq = 0          # number of lines ever written, so the page asks only for new ones
        self.started = None
        self.target = None
        self.exit_code = None
        self.lock = threading.Lock()

    def log(self, line):
        with self.lock:
            self.seq += 1
            self.lines.append((self.seq, line.rstrip("\r\n")))

    def running(self):
        return self.proc is not None and self.proc.poll() is None

    def start(self, target=None):
        if self.running():
            return "Đang chạy rồi"
        app = self.app
        if app["kind"] == "flutter":
            target = target if target in FLUTTER_TARGETS else FLUTTER_TARGETS[0]
            flutter = shutil.which("flutter")
            if not flutter:
                return "Không tìm thấy flutter trong PATH"
            cmd = [flutter, "run", "-d", target]
            self.target = target
        elif app["kind"] == "web":
            if port_open(app["port"]):
                return f"Cổng {app['port']} đang có chương trình khác chạy — bấm Mở để vào"
            if app.get("needs_ollama"):
                ensure_ollama(self.log)
            cmd = app["cmd"]()
        else:
            return app.get("note") or "App này không chạy từ đây được"
        env = dict(os.environ, PYTHONIOENCODING="utf-8", PYTHONUNBUFFERED="1")
        flags = subprocess.CREATE_NEW_PROCESS_GROUP if WIN else 0
        self.log(f"$ {' '.join(cmd)}")
        try:
            self.proc = subprocess.Popen(
                cmd, cwd=ROOT / app["cwd"], env=env, stdin=subprocess.PIPE,
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, creationflags=flags,
                start_new_session=not WIN)
        except OSError as e:
            self.log(f"Không chạy được: {e}")
            return str(e)
        self.started = time.time()
        self.exit_code = None
        threading.Thread(target=self._pump, args=(self.proc,), daemon=True).start()
        return None

    def _pump(self, proc):
        for raw in iter(proc.stdout.readline, b""):
            self.log(raw.decode("utf-8", "replace"))
        proc.wait()
        self.exit_code = proc.returncode
        self.log(f"— đã dừng (mã thoát {proc.returncode})")

    def send(self, keys):
        """Flutter's own keys: r = hot reload, R = hot restart, q = quit."""
        if not self.running() or self.app["kind"] != "flutter":
            return "App không chạy"
        try:
            self.proc.stdin.write(keys.encode())
            self.proc.stdin.flush()
        except OSError as e:
            return str(e)
        return None

    def stop(self):
        if not self.running():
            return None
        if self.app["kind"] == "flutter":
            self.send("q")                     # let flutter close its window cleanly
            try:
                self.proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                pass
        if self.running():
            kill_tree(self.proc.pid)
        return None

    def status(self):
        app = self.app
        st = {"id": app["id"], "name": app["name"], "desc": app["desc"], "icon": app["icon"],
              "kind": app["kind"], "note": app.get("note"), "seq": self.seq,
              "present": (ROOT / app["cwd"]).is_dir()}
        if app["kind"] == "flutter":
            st["targets"] = app["targets"]
            st["target"] = self.target
        if app.get("port"):
            st["url"] = f"http://127.0.0.1:{app['port']}"
            st["listening"] = port_open(app["port"])
            st["open_api"] = app.get("open_api")
        if self.running():
            st["state"] = "running"
            st["since"] = self.started
        elif st.get("listening"):
            st["state"] = "external"           # started outside the hub
        else:
            st["state"] = "stopped"
            st["exit_code"] = self.exit_code
        return st


def ollama_up():
    try:
        urllib.request.urlopen("http://127.0.0.1:11434/api/version", timeout=0.5)
        return True
    except OSError:
        return False


def ensure_ollama(log):
    """me-translate needs Ollama. Start it hidden, with Vulkan, the way this machine needs."""
    if ollama_up():
        return
    if not OLLAMA_EXE.exists():
        log("Chưa cài Ollama — bản dịch sẽ báo lỗi")
        return
    log("Bật Ollama…")
    env = dict(os.environ, OLLAMA_VULKAN="1")
    flags = (subprocess.CREATE_NO_WINDOW | subprocess.DETACHED_PROCESS) if WIN else 0
    subprocess.Popen([str(OLLAMA_EXE), "serve"], env=env, creationflags=flags,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for _ in range(40):
        if ollama_up():
            log("Ollama đã chạy")
            return
        time.sleep(0.25)
    log("Ollama chưa trả lời — thử lại sau")


RUNNERS = {a["id"]: Runner(a) for a in APPS}


class Handler(BaseHTTPRequestHandler):
    server_version = "GroupMeHub"

    def log_message(self, *a):
        pass

    def _host_ok(self):
        # only answer pages served from this machine (blocks DNS-rebinding from other sites)
        host = (self.headers.get("Host") or "").split(":")[0]
        return host in ("127.0.0.1", "localhost")

    def _json(self, obj, code=200):
        body = json.dumps(obj, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if not self._host_ok():
            return self._json({"error": "host"}, 403)
        path, _, query = self.path.partition("?")
        if path in ("/", "/index.html"):
            body = (HERE / "index.html").read_bytes()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        elif path == "/api/status":
            self._json({"apps": [r.status() for r in RUNNERS.values()], "ollama": ollama_up()})
        elif path.startswith("/api/logs/"):
            r = RUNNERS.get(path.rsplit("/", 1)[1])
            if not r:
                return self._json({"error": "not found"}, 404)
            since = int(dict(p.split("=", 1) for p in query.split("&") if "=" in p).get("since", 0) or 0)
            with r.lock:
                lines = [l for s, l in r.lines if s > since]
            self._json({"seq": r.seq, "lines": lines})
        else:
            self._json({"error": "not found"}, 404)

    def do_POST(self):
        if not self._host_ok():
            return self._json({"error": "host"}, 403)
        origin = self.headers.get("Origin")
        if origin and origin.split("://", 1)[-1].split(":")[0] not in ("127.0.0.1", "localhost"):
            return self._json({"error": "origin"}, 403)
        n = int(self.headers.get("Content-Length") or 0)
        try:
            data = json.loads(self.rfile.read(n) or b"{}")
        except ValueError:
            data = {}
        parts = self.path.strip("/").split("/")     # api/<action>/<id>
        if len(parts) != 3 or parts[0] != "api" or parts[2] not in RUNNERS:
            return self._json({"error": "not found"}, 404)
        r, action = RUNNERS[parts[2]], parts[1]
        if action == "start":
            err = r.start(data.get("target"))
        elif action == "stop":
            err = r.stop()
        elif action == "reload":
            err = r.send("r")
        elif action == "restart":
            err = r.send("R")
        else:
            return self._json({"error": "not found"}, 404)
        self._json({"ok": err is None, "error": err, "app": r.status()})


def stop_all():
    for r in RUNNERS.values():
        if r.running():
            kill_tree(r.proc.pid)


def main():
    ap = argparse.ArgumentParser(description="GroupMe Hub")
    ap.add_argument("--port", type=int, default=8700)
    ap.add_argument("--no-browser", action="store_true")
    a = ap.parse_args()
    url = f"http://127.0.0.1:{a.port}"
    if port_open(a.port):
        print(f"Hub đang chạy rồi: {url}")
        if not a.no_browser:
            webbrowser.open(url)
        return
    srv = ThreadingHTTPServer(("127.0.0.1", a.port), Handler)
    print(f"GroupMe Hub: {url}   (Ctrl+C để tắt hub và các app nó đã bật)")
    if not a.no_browser:
        threading.Timer(0.5, webbrowser.open, args=(url,)).start()
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        stop_all()


if __name__ == "__main__":
    main()
