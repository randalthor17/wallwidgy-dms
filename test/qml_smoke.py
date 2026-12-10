#!/usr/bin/env python3
"""Headless runtime test for Wallwidgy.qml.

Loads test/Harness.qml with stubbed DMS/Quickshell modules (test/stubs) under
the offscreen Qt platform, serves two PNGs from a local HTTP server so the
popout's Image delegates have something real to load, and fails on any QML
warning or failed assertion.

Requires: pip install PySide6-Essentials
"""
import argparse
import http.server
import json
import os
import socketserver
import sys
import tempfile
import threading
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

from PySide6.QtCore import QCoreApplication, QTimer, QUrl, QtMsgType, qInstallMessageHandler
from PySide6.QtGui import QColor, QGuiApplication, QImage
from PySide6.QtQml import QQmlComponent, QQmlEngine

HERE = Path(__file__).resolve().parent
IGNORED = ("locale", "UTF-8")


def make_images(directory: Path) -> None:
    (directory / "wallpapers").mkdir()
    for name in ("nature_001.png", "space_002.png", "extra_003.png"):
        image = QImage(64, 36, QImage.Format_RGB32)
        image.fill(QColor("#336699"))
        image.save(str(directory / "wallpapers" / name))


def serve(directory: Path):
    handler = lambda *a, **k: http.server.SimpleHTTPRequestHandler(*a, directory=str(directory), **k)
    server = socketserver.TCPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--img-base", help="use this server for images instead of starting one")
    parser.add_argument("--dump", help="write the commands the widget emitted to this JSON file")
    args = parser.parse_args()

    app = QGuiApplication(sys.argv[:1])
    messages = []

    def on_message(kind, context, message):
        if any(token in message for token in IGNORED):
            return
        if kind in (QtMsgType.QtWarningMsg, QtMsgType.QtCriticalMsg, QtMsgType.QtFatalMsg):
            messages.append(message)

    qInstallMessageHandler(on_message)

    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        server = None
        if args.img_base:
            img_base = args.img_base
        else:
            make_images(root)
            server = serve(root)
            img_base = f"http://127.0.0.1:{server.server_address[1]}"

        engine = QQmlEngine()
        engine.addImportPath(str(HERE / "stubs"))
        component = QQmlComponent(engine, QUrl.fromLocalFile(str(HERE / "Harness.qml")))
        if component.isError():
            for err in component.errors():
                print("QML error:", err.toString())
            return 1

        obj = component.createWithInitialProperties({"imgBase": img_base})
        if obj is None:
            for err in component.errors():
                print("QML error:", err.toString())
            return 1

        # Let the popout's Image delegates finish loading before judging warnings.
        QTimer.singleShot(1500, app.quit)
        app.exec()

        payload = json.loads(obj.property("result") or '{"failures": ["harness produced no result"], "sample": {}}')
        failures = payload["failures"]
        if args.dump:
            Path(args.dump).write_text(json.dumps(payload["sample"]))
        if server:
            server.shutdown()

    for line in failures:
        print("FAIL:", line)
    for line in messages:
        print("QML WARNING:", line)

    if failures or messages:
        return 1
    print("qml smoke: all checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
