#!/usr/bin/env python3
"""Replays the exact commands Wallwidgy.qml emits, with real curl, against a local
mock of the Wallwidgy API and a stub `dms` binary.

The QML smoke test stubs Process, so this is what proves the argument lists are
valid for real curl and that error output matches what WW.friendlyError expects.
"""
import http.server
import json
import os
import socketserver
import stat
import struct
import subprocess
import sys
import tempfile
import threading
import urllib.parse
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent

def make_png(width=64, height=36):
    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    row = b"\x00" + b"\x33\x66\x99" * width
    return (b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(row * height))
            + chunk(b"IEND", b""))


PNG = make_png()
failures = []


def check(name, cond, detail=""):
    if not cond:
        failures.append(f"{name} :: {detail}")


class Api(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_GET(self):
        url = urllib.parse.urlparse(self.path)
        query = urllib.parse.parse_qs(url.query)
        base = f"http://127.0.0.1:{self.server.server_address[1]}"
        if url.path == "/api/wallpapers":
            if query.get("category") == ["nothing"]:
                return self.reply(404, "application/json", b'{"error":"No wallpapers found"}')
            body = json.dumps({"wallpapers": [f"{base}/wallpapers/nature_001.png",
                                              f"{base}/wallpapers/space_002.png"], "count": 2})
            return self.reply(200, "application/json", body.encode())
        if url.path.startswith("/wallpapers/"):
            return self.reply(200, "image/png", PNG)
        self.reply(404, "text/plain", b"nope")

    def reply(self, code, ctype, body):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def run(cmd, env=None):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=60, env=env)


def main():
    server = socketserver.TCPServer(("127.0.0.1", 0), Api)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    base = f"http://127.0.0.1:{server.server_address[1]}"

    with tempfile.TemporaryDirectory() as tmp:
        dump = Path(tmp) / "sample.json"
        smoke = run([sys.executable, str(HERE / "qml_smoke.py"), "--img-base", base, "--dump", str(dump)])
        check("qml smoke (with external server)", smoke.returncode == 0, smoke.stdout[-400:] + smoke.stderr[-400:])
        sample = json.loads(dump.read_text())

        # fetch: same argv, but aimed at the mock API
        fetch = [a.replace("https://wallwidgy.app", base) for a in sample["fetch"]]
        r = run(fetch)
        check("fetch exits 0", r.returncode == 0, r.stderr)
        data = json.loads(r.stdout or "{}")
        check("fetch returns wallpapers", len(data.get("wallpapers", [])) == 2, r.stdout)

        # 404 from the API: curl -f must fail and say 404 so friendlyError can map it
        missing = fetch[:-1] + [fetch[-1] + "&category=nothing"]
        r = run(missing)
        check("404 exits 22", r.returncode == 22, str(r.returncode))
        check("404 text reaches stderr", "404" in r.stderr, r.stderr)

        # apply chain: mkdir, download, dms set. Redirect the download dir into tmp.
        mkdir_cmd, curl_cmd, dms_cmd = sample["apply"]
        old_dir = mkdir_cmd[-1]
        new_dir = str(Path(tmp) / "walls")
        rewrite = lambda cmd: [a.replace(old_dir, new_dir) for a in cmd]

        r = run(rewrite(mkdir_cmd))
        check("mkdir ok", r.returncode == 0 and Path(new_dir).is_dir(), r.stderr)

        r = run(rewrite(curl_cmd))
        out = Path(new_dir) / "wallwidgy-nature_001.png"
        check("download exits 0", r.returncode == 0, r.stderr)
        check("download wrote png", out.exists() and out.read_bytes() == PNG)

        bindir = Path(tmp) / "bin"
        bindir.mkdir()
        record = Path(tmp) / "dms-args.txt"
        stub = bindir / "dms"
        stub.write_text(f'#!/bin/sh\nprintf "%s\\n" "$@" > "{record}"\n')
        stub.chmod(stub.stat().st_mode | stat.S_IEXEC)
        env = dict(os.environ, PATH=f"{bindir}:{os.environ['PATH']}")
        r = run(rewrite(dms_cmd), env=env)
        check("dms stub ok", r.returncode == 0, r.stderr)
        check("dms args", record.read_text().split() == ["ipc", "call", "wallpaper", "set", str(out)], record.read_text())

        # download of a dead URL must fail and leave no partial file (--remove-on-error)
        dead = rewrite(curl_cmd)
        dead[dead.index("--url") + 1] = base + "/wallpapers/../missing.png"
        out.unlink()
        r = run(dead)
        check("dead url fails", r.returncode != 0)
        check("no partial file left", not out.exists())

    server.shutdown()
    for f in failures:
        print("FAIL:", f)
    if failures:
        return 1
    print("e2e: all checks passed (curl " + run(["curl", "--version"]).stdout.split()[1] + ")")
    return 0


if __name__ == "__main__":
    sys.exit(main())
