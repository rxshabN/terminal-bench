#!/usr/bin/env python3
import os
import redis
import sys
import http.server
import socketserver

try:
    r = redis.Redis(host='localhost', port=6379, db=0, socket_timeout=2)
    r.ping()
except Exception:
    sys.exit(1)

port = int(os.environ.get('PORT', 8080))

class Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-type", "text/plain")
        self.end_headers()
        self.wfile.write(b"API_ACTIVE")
    def log_message(self, format, *args): pass

try:
    with socketserver.TCPServer(("", port), Handler) as httpd:
        httpd.serve_forever()
except Exception:
    sys.exit(1)