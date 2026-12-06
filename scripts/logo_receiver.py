#!/usr/bin/env python3
"""Tiny upload endpoint for the Boss wordmark.

Run it from the repository root:

    python3 scripts/logo_receiver.py

Then upload from Termux:

    curl -f -X POST -F "file=@$HOME/storage/downloads/logo.png" \
      https://work-1-iajasivhtkgrpuzy.prod-runtime.all-hands.dev/upload

The uploaded file replaces assets/logos/logo.png. Only PNG files are accepted.
"""

from __future__ import annotations

import html
import os
import re
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TARGET = ROOT / "assets" / "logos" / "logo.png"
MAX_BYTES = 8 * 1024 * 1024
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"

PAGE = """<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Boss logo receiver</title>
  <style>
    body { font-family: system-ui, sans-serif; max-width: 640px; margin: 48px auto; padding: 0 20px; }
    form { border: 1px dashed #999; border-radius: 16px; padding: 24px; display: grid; gap: 16px; }
    button { padding: 12px 18px; border-radius: 999px; border: 0; background: #111; color: #fff; font-size: 16px; }
    img { max-width: 100%; max-height: 220px; object-fit: contain; }
    code { background: #f2f2f2; padding: 2px 6px; border-radius: 6px; }
  </style>
</head>
<body>
  <h1>Boss logo receiver</h1>
  <p>Upload the new <code>logo.png</code>. It is written to <code>assets/logos/logo.png</code>.</p>
  <form method="post" action="/upload" enctype="multipart/form-data">
    <input type="file" name="file" accept="image/png" required>
    <button type="submit">Upload logo.png</button>
  </form>
  <h2>Current wordmark</h2>
  <img src="/logo.png?cache={cache}" alt="Current Boss logo">
  <h2>Termux command</h2>
  <pre>curl -f -X POST -F "file=@$HOME/storage/downloads/logo.png" {url}/upload</pre>
</body>
</html>
"""


def _extract_multipart_file(body: bytes, content_type: str) -> bytes | None:
    match = re.search(r'boundary="?([^";]+)"?', content_type)
    if not match:
        return None
    boundary = b"--" + match.group(1).encode()
    for part in body.split(boundary):
        part = part.strip(b"\r\n")
        if not part or part == b"--":
            continue
        headers, separator, payload = part.partition(b"\r\n\r\n")
        if not separator:
            continue
        header_text = headers.decode("utf-8", "replace").lower()
        if 'name="file"' in header_text or "filename=" in header_text:
            return payload.rstrip(b"\r\n")
    return None


class LogoReceiver(BaseHTTPRequestHandler):
    server_version = "BossLogoReceiver/1.0"

    def _json(self, status: int, payload: dict) -> None:
        import json

        body = json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:  # noqa: N802
        if self.path in ("/", "/index.html"):
            host = self.headers.get("Host", "")
            scheme = self.headers.get("X-Forwarded-Proto", "https")
            url = f"{scheme}://{host}" if host else "https://work-1-iajasivhtkgrpuzy.prod-runtime.all-hands.dev"
            body = PAGE.replace("{cache}", os.urandom(4).hex()).replace("{url}", html.escape(url)).encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return

        if self.path.startswith("/logo.png"):
            if not TARGET.exists():
                self.send_error(404, "No logo uploaded yet")
                return
            body = TARGET.read_bytes()
            self.send_response(200)
            self.send_header("Content-Type", "image/png")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return

        if self.path == "/health":
            self._json(200, {"ok": True, "target": str(TARGET)})
            return

        self.send_error(404)

    def do_POST(self) -> None:  # noqa: N802
        if self.path not in ("/", "/upload", "/logo"):
            self.send_error(404)
            return

        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            self._json(400, {"ok": False, "error": "Invalid Content-Length"})
            return

        if length <= 0:
            self._json(400, {"ok": False, "error": "Empty request body"})
            return
        if length > MAX_BYTES:
            self._json(413, {"ok": False, "error": f"File is larger than {MAX_BYTES} bytes"})
            return

        body = self.rfile.read(length)
        content_type = self.headers.get("Content-Type", "")

        if content_type.startswith("image/png") or content_type == "application/octet-stream":
            data = body
        elif content_type.startswith("multipart/form-data"):
            data = _extract_multipart_file(body, content_type)
        else:
            data = None

        if data is None:
            self._json(400, {"ok": False, "error": "No file found. Send a multipart field named 'file'."})
            return
        if not data.startswith(PNG_SIGNATURE):
            self._json(415, {"ok": False, "error": "The uploaded file is not a PNG image."})
            return

        TARGET.parent.mkdir(parents=True, exist_ok=True)
        temp = TARGET.with_suffix(".png.tmp")
        temp.write_bytes(data)
        os.replace(temp, TARGET)

        self._json(
            200,
            {
                "ok": True,
                "bytes": len(data),
                "path": str(TARGET.relative_to(ROOT)),
            },
        )

    def log_message(self, format: str, *args) -> None:  # noqa: A002
        print(f"[logo-receiver] {self.address_string()} {format % args}")


def main() -> None:
    port = int(os.environ.get("PORT", "12000"))
    server = ThreadingHTTPServer(("0.0.0.0", port), LogoReceiver)
    print(f"Logo receiver listening on 0.0.0.0:{port}")
    print(f"Target file: {TARGET}")
    server.serve_forever()


if __name__ == "__main__":
    main()
