#!/usr/bin/env python3
"""Caching relay so test VMs can reach the distro archives through the host.
/ubuntu -> archive.ubuntu.com, /debian* -> deb.debian.org. apt still checks signatures."""
import hashlib, os, shutil, sys, tempfile, urllib.error, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
CACHE = sys.argv[1]; os.makedirs(CACHE, exist_ok=True)
class H(BaseHTTPRequestHandler):
    def do_HEAD(self): self.serve(False)
    def do_GET(self): self.serve(True)
    def log_message(self, *a): pass
    def serve(self, body):
        host = "archive.ubuntu.com" if self.path.startswith("/ubuntu/") else "deb.debian.org" if self.path.startswith("/debian") else None
        if not host or ".." in self.path: return self.send_error(404)
        f = os.path.join(CACHE, hashlib.sha256(self.path.encode()).hexdigest())
        if not os.path.exists(f):
            try:
                with urllib.request.urlopen(f"https://{host}{self.path}", timeout=120) as r, tempfile.NamedTemporaryFile(dir=CACHE, delete=False) as t:
                    shutil.copyfileobj(r, t)
                os.rename(t.name, f)
            except urllib.error.HTTPError as e: return self.send_error(e.code)
            except OSError: return self.send_error(502)
        self.send_response(200); self.send_header("Content-Length", str(os.path.getsize(f))); self.end_headers()
        if body:
            with open(f, "rb") as r: shutil.copyfileobj(r, self.wfile)
ThreadingHTTPServer(("127.0.0.1", 8099), H).serve_forever()
