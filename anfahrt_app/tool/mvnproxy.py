import http.server, socketserver, urllib.request, urllib.error, os, time, ssl, sys
UP='https://repo1.maven.org/maven2'
CACHE=os.environ.get('MVN_CACHE','/opt/dev/mvncache')
ctx=ssl.create_default_context(cafile='/root/.ccr/ca-bundle.crt')
def fetch(path):
    for i in range(14):
        try:
            req=urllib.request.Request(UP+path,headers={'User-Agent':'Gradle/9 mirror'})
            with urllib.request.urlopen(req,context=ctx,timeout=120) as r:
                return 200,r.read()
        except urllib.error.HTTPError as e:
            if e.code in (429,500,502,503,504): time.sleep(min(30,1.5*(i+1))); continue
            return e.code,b''
        except Exception as e:
            time.sleep(2); continue
    return 503,b''
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def handle_req(self,body):
        p=self.path.split('?')[0]
        f=CACHE+p
        if os.path.isfile(f):
            data=open(f,'rb').read(); code=200
        else:
            code,data=fetch(p)
            if code==200:
                os.makedirs(os.path.dirname(f),exist_ok=True)
                open(f+'.part','wb').write(data); os.replace(f+'.part',f)
        self.send_response(code)
        self.send_header('Content-Length',str(len(data) if code==200 else 0))
        self.end_headers()
        if body and code==200: self.wfile.write(data)
    def do_GET(self): self.handle_req(True)
    def do_HEAD(self): self.handle_req(False)
class S(socketserver.ThreadingMixIn,http.server.HTTPServer): daemon_threads=True
S(('127.0.0.1',8765),H).serve_forever()
