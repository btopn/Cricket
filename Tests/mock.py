import http.server, json, threading, subprocess

class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        assert self.path == "/v1/chat/completions"
        assert self.headers["Authorization"] == "Bearer dummy"
        data = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        assert data["model"] == "test"
        assert data["messages"] == [{"role":"system","content":"Clean"},{"role":"user","content":"um hello"}]
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b'{"choices":[{"message":{"content":"Hello."}}]}')

with http.server.HTTPServer(("127.0.0.1",0),Handler) as server:
    threading.Thread(target=server.handle_request,daemon=True).start()
    subprocess.run([".build/rewrite",f"http://127.0.0.1:{server.server_port}/v1/chat/completions"],check=True,timeout=10)
