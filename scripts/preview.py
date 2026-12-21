"""Serve Flutter Web and proxy /api to the local backend (development only)."""
import http.client
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class PreviewHandler(SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith('/api/'):
            self.proxy()
        else:
            super().do_GET()

    def do_POST(self):
        self.proxy()

    def do_PUT(self):
        self.proxy()

    def do_DELETE(self):
        self.proxy()

    def proxy(self):
        if not self.path.startswith('/api/'):
            self.send_error(404)
            return
        try:
            length = int(self.headers.get('Content-Length', '0'))
        except ValueError:
            self.send_error(400)
            return
        if not 0 <= length <= 10 * 1024 * 1024:
            self.send_error(413)
            return
        headers = {key: self.headers[key] for key in ('Content-Type', 'Authorization') if key in self.headers}
        connection = http.client.HTTPConnection('127.0.0.1', 8000, timeout=90)
        try:
            connection.request(self.command, self.path[4:], body=self.rfile.read(length), headers=headers)
            response = connection.getresponse()
            body = response.read()
            self.send_response(response.status)
            self.send_header('Content-Type', response.getheader('Content-Type', 'application/json'))
            self.send_header('Content-Length', str(len(body)))
            self.send_header('Cache-Control', 'no-store')
            self.end_headers()
            self.wfile.write(body)
        except (OSError, http.client.HTTPException):
            self.send_error(502, 'Backend unavailable on port 8000')
        finally:
            connection.close()


if __name__ == '__main__':
    directory = ROOT / 'mobile' / 'build' / 'web'
    if not (directory / 'index.html').exists():
        raise SystemExit('请先构建 Flutter Web，参见 README 中的电脑预览说明。')
    server = ThreadingHTTPServer(('127.0.0.1', 8080), partial(PreviewHandler, directory=str(directory)))
    print('食记电脑预览：http://127.0.0.1:8080', flush=True)
    server.serve_forever()
