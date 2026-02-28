#!/usr/bin/env python3
import os
import sys
import http.server
import socketserver

state_dir = "/app/state"
pid_file = os.path.join(state_dir, "worker.pid")

try:
    with open(pid_file, "w") as f:
        f.write(str(os.getpid()))
except PermissionError:
    print(f"CRITICAL.")
    sys.exit(1)

env_stat = os.stat('/app/.env')
if env_stat.st_mode & 0o077 != 0:
    print("CRITICAL.")
    sys.exit(1)

port = int(os.environ.get('PORT', 8080))

class HealthCheckHandler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.headers.get('X-Internal-Proxy') != 'Active':
            self.send_response(403)
            self.send_header("Content-type", "text/plain")
            self.end_headers()
            self.wfile.write(b"403 FORBIDDEN.")
            return

        self.send_response(200)
        self.send_header("Content-type", "text/plain")
        self.end_headers()
        self.wfile.write(b"WORKER_ACTIVE")

    def log_message(self, format, *args): pass

try:
    with socketserver.TCPServer(("", port), HealthCheckHandler) as httpd:
        print(f"Worker listening on port {port}...")
        httpd.serve_forever()
except Exception as e:
    print(f"CRITICAL: Failed to bind to port {port}. {e}")
    sys.exit(1)