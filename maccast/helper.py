"""Single-purpose LAN service. Does not have the AX permission of the separate app."""
import os, sys, ssl, socket, socketserver, subprocess, hashlib, hmac, secrets
import re, time, plistlib, json, tempfile, threading
from pathlib import Path
ROOT=Path.home()/'Library'/'Application Support'/'MacCast'
PORT=18136
TARGET='MacCast TV'
APP=Path(__file__).resolve().parent/'out'/'MacCast.app'
def write_private(path,data):
    with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as f:
        f.write(data)
    os.replace(f.name,path)
def output(*args):
    return subprocess.check_output(args,timeout=6,stderr=subprocess.DEVNULL)
def unlocked():
    info=plistlib.loads(output('/usr/sbin/ioreg','-a','-n','Root','-d1'))
    if isinstance(info,list):info=info[0]
    return any(u.get('kCGSSessionUserIDKey')==os.getuid() and u.get('kCGSSessionOnConsoleKey')
        and u.get('kCGSessionLoginDoneKey') and not u.get('CGSSessionScreenIsLocked')
        for u in info['IOConsoleUsers'])
def connected():
    info=json.loads(output('/usr/sbin/system_profiler','-timeout','4','-json','SPDisplaysDataType','SPAudioDataType'))
    if not info['SPDisplaysDataType']:return 'ERROR'
    air=[d for g in info['SPDisplaysDataType'] for d in g.get('spdisplays_ndrvs',[]) if d.get('spdisplays_connection_type')=='spdisplays_airplay']
    if not air:return None
    devices=[d.get('_name') for g in info['SPAudioDataType'] for d in g.get('_items',[]) if d.get('coreaudio_device_transport')=='coreaudio_device_type_airplay']
    return 'ALREADY' if devices==[TARGET] else 'OTHER'
def receiver():
    p=subprocess.Popen(['/usr/bin/dns-sd','-L',TARGET,'_airplay._tcp','local.'],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL)
    try:
        buf=p.communicate(timeout=1.8)[0]
    except subprocess.TimeoutExpired:
        p.terminate()
        buf=p.communicate()[0]
    hosts=set(re.findall(r'can be reached at ([^\s:]+):[0-9]+',buf.decode(errors='ignore')))
    if len(hosts)!=1:return False
    host=hosts.pop()
    if not host.lower().endswith('.local.'):return False
    return {x[4][0] for x in socket.getaddrinfo(host,None,socket.AF_INET)}=={PEER}
def launch():
    if not unlocked() or connected() is not None or not receiver():return
    subprocess.run(['/usr/bin/open','-W',str(APP)],timeout=75,check=True)
class Service:
    def __init__(self,folder,run=launch):
        self.pin=folder/'pending'
        self.key=folder/'paired'
        self.worker=None
        self.last=-100
        self.run=run
    def process(self,challenge,line):
        if line.startswith('PAIR '):
            if not unlocked():return 'LOCKED'
            if not self.pin.exists():return 'CODE'
            # Only hash and expiry are kept by the pairing dialog.
            pin=self.pin.read_text().strip().split()
            if len(pin)!=2 or int(pin[0])<time.time():
                self.pin.unlink(missing_ok=True)
                return 'CODE'
            match=re.fullmatch(r'PAIR ([0-9]{6}) ([a-f0-9]{64})',line)
            if not match or not hmac.compare_digest(hashlib.sha256(match[1].encode()).hexdigest(),pin[1]):
                self.pin.unlink(missing_ok=True)
                return 'CODE'
            self.pin.unlink()
            write_private(self.key,bytes.fromhex(match[2]))
            return 'PAIRED'
        if not self.key.exists():return 'AUTH'
        proof=hmac.new(self.key.read_bytes(),('cast-v1:'+challenge).encode(),hashlib.sha256).hexdigest()
        if not hmac.compare_digest('CAST '+proof,line):return 'AUTH'
        if not unlocked():return 'LOCKED'
        if (self.worker and self.worker.is_alive()) or time.monotonic()-self.last<12:return 'BUSY'
        status=connected()
        if status:return status
        if not receiver():return 'TARGET'
        self.last=time.monotonic()
        self.worker=threading.Thread(target=self.run,daemon=True)
        self.worker.start()
        return 'ACCEPTED'
class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        try:
            self.request.settimeout(5)
            with self.server.ctx.wrap_socket(self.request,server_side=True) as s:
                token=secrets.token_hex(32)
                s.sendall((token+'\n').encode())
                with s.makefile('rb') as f:
                    line=f.readline(100)
                if not line.endswith(b'\n'):return
                reply=self.server.service.process(token,line[:-1].decode('ascii'))
                s.sendall((reply+'\n').encode())
                print(time.strftime('%F %T'),reply,flush=True)
        except (OSError,ValueError,subprocess.SubprocessError,KeyError):
            return
class Server(socketserver.TCPServer):
    allow_reuse_address=True
    def __init__(self,addr,peer,service,certdir):
        self.peer=peer
        self.service=service
        self.ctx=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        self.ctx.minimum_version=ssl.TLSVersion.TLSv1_2
        self.ctx.load_cert_chain(str(certdir/'server.crt'),str(certdir/'server.key'))
        super().__init__(addr,Handler)
    def verify_request(self,s,addr):
        return addr[0]==self.peer
if __name__=='__main__':
    os.umask(0o077)
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from setup_local import addresses
    HOST, PEER=addresses(*json.loads((ROOT/'hosts.json').read_text()))
    if not APP.is_dir():sys.exit('Build MacCast.app first')
    with Server((HOST,PORT),PEER,Service(ROOT),ROOT) as server:server.serve_forever()
