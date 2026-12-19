import helper as h, tempfile, subprocess, threading
from pathlib import Path
from unittest.mock import patch
from setup_local import certificate, addresses
with tempfile.TemporaryDirectory() as td:
    d=Path(td)
    cred=d
    certificate(d)
    for bad in [('0.0.0.0','10.0.0.2'),('10.0.0.1','10.0.0.1'),('10.0.0.1','8.8.8.8')]:
        try:addresses(*bad)
        except ValueError:continue
        raise AssertionError('Invalid address accepted')
    calls=[]
    service=h.Service(d,lambda:calls.append(1))
    pin=lambda code,ttl:h.write_private(service.pin,(str(int(h.time.time())+ttl)+' '+h.hashlib.sha256(code.encode()).hexdigest()).encode())
    jdk=''
    java='../app/src/main/java/com/weenas/castbay/ui/screen/MacWire.java'
    subprocess.run([jdk+'javac','-d',td,java,'WireTest.java'],check=True)
    with h.Server(('127.0.0.1',0),'127.0.0.1',service,cred) as srv,patch.object(h,'unlocked',return_value=True),patch.object(h,'receiver',return_value=True),patch.object(h,'connected',return_value=None):
        assert not srv.verify_request(None,('192.0.2.1',1))
        for code,ttl in [('123456',-5),('999999',60)]:
            pin(code,ttl)
            assert service.process('n','PAIR 123456 '+'01'*32)=='CODE' and not service.pin.exists()
        pin('123456',60)
        t=threading.Thread(target=srv.serve_forever,daemon=True)
        t.start()
        try:subprocess.run([jdk+'java','-cp',td,'com.weenas.castbay.ui.screen.WireTest',str(srv.server_address[1]),str(d/'host.der')],check=True,timeout=25)
        finally:srv.shutdown()
        assert calls==[1]
        proof='CAST '+h.hmac.new(service.key.read_bytes(),b'cast-v1:old',h.hashlib.sha256).hexdigest()
        assert service.process('fresh',proof)=='AUTH'
        service.last=-100
        with patch.object(h,'unlocked',return_value=False):assert service.process('old',proof)=='LOCKED'
        with patch.object(h,'connected',return_value='OTHER'):assert service.process('old',proof)=='OTHER'
        with patch.object(h,'receiver',return_value=False):assert service.process('old',proof)=='TARGET'
        assert calls==[1]
        print("PASS TLS pairing, PIN expiry, one attempt, challenge replay, lock, target, busy, source filter")
