"""Takes the paint schemes out of a tank's paint shop page, without changing the page.

  python export_paint.py <paint shop web folder> <tank name> <output folder>

Starts a small local server and an invisible Edge window, and saves:
  designs.json  every design      marks_NN.png  its markings     drip.png  rust and dirt runs below the rivets
  noise.f32     the pattern noise ref_*.png     renders of the original model, to compare with
"""
import functools, http.server, shutil, subprocess, sys, tempfile, threading
from pathlib import Path
from urllib.parse import urlparse
EDGE = r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
web, tank, out = Path(sys.argv[1]).resolve(), sys.argv[2], Path(sys.argv[3]).resolve(); out.mkdir(parents=True, exist_ok=True)
here, done, state = Path(__file__).resolve().parent, threading.Event(), {}
class H(http.server.SimpleHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    def log_message(self, *a): pass
    def translate_path(self, p):
        p = urlparse(p).path
        if p == '/export.html': return str(here / 'export.html')
        if p.startswith('/web/'):
            q = (web / p[5:]).resolve()
            if q.is_relative_to(web): return str(q)
        return str(here / 'missing')
    def do_POST(self):
        name = Path(urlparse(self.path).path).name; body = self.rfile.read(int(self.headers['Content-Length'])); print('  ', name, len(body), flush=True)
        if name in ('done', 'error'): state[name] = body.decode(); done.set()
        else: (out / name).write_bytes(body)
        self.send_response(200); self.send_header('Content-Length', '0'); self.end_headers()
s = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H); s.daemon_threads = True; s.handle_error = lambda *a: None; threading.Thread(target=s.serve_forever, daemon=True).start()
prof = tempfile.mkdtemp()
p = subprocess.Popen([EDGE, '--headless=new', f'--user-data-dir={prof}', '--no-first-run', '--window-size=1640,940', f'http://127.0.0.1:{s.server_port}/export.html?tank={tank}'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
ok = done.wait(180); p.terminate(); p.wait(); shutil.rmtree(prof, ignore_errors=True)
if not ok or 'error' in state: sys.exit('FAILED: ' + state.get('error', 'no answer in 180 s'))
print('saved to', out)
