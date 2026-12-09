import socket, base64, os, json, sys, time

def send_ws(msg):
    s = socket.create_connection(('127.0.0.1', 8080), timeout=10)
    key = base64.b64encode(os.urandom(16)).decode()
    req = ('GET /ws HTTP/1.1\r\nHost: 127.0.0.1:8080\r\nUpgrade: websocket\r\n'
           'Connection: Upgrade\r\nSec-WebSocket-Key: ' + key + '\r\nSec-WebSocket-Version: 13\r\n\r\n')
    s.sendall(req.encode())
    resp = b''
    while b'\r\n\r\n' not in resp:
        chunk = s.recv(4096)
        if not chunk:
            raise RuntimeError('closed during handshake')
        resp += chunk
    if b'101' not in resp.split(b'\r\n')[0]:
        raise RuntimeError('handshake failed')
    payload = msg.encode()
    mask = os.urandom(4)
    header = bytearray([0x81])
    n = len(payload)
    if n < 126:
        header.append(0x80 | n)
    elif n < 65536:
        header.append(0x80 | 126)
        header += n.to_bytes(2, 'big')
    else:
        header.append(0x80 | 127)
        header += n.to_bytes(8, 'big')
    masked = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))
    s.sendall(bytes(header) + mask + masked)
    time.sleep(0.3)
    s.close()

if __name__ == '__main__':
    kind = sys.argv[1]
    if kind == 'hold':
        m = {'t': 'hold', 'b': sys.argv[2], 'sec': float(sys.argv[3])}
    elif kind == 'down':
        m = {'t': 'down', 'b': sys.argv[2]}
    elif kind == 'up':
        m = {'t': 'up', 'b': sys.argv[2]}
    elif kind == 'press':
        m = {'t': 'press', 'b': sys.argv[2]}
    elif kind == 'stick':
        m = {'t': 'stick', 's': sys.argv[2], 'x': int(sys.argv[3]), 'y': int(sys.argv[4])}
    elif kind == 'center':
        m = {'t': 'center', 's': sys.argv[2]}
    elif kind == 'session':
        sub = sys.argv[2] if len(sys.argv) > 2 else 'start'
        if sub == 'start':
            label = sys.argv[3] if len(sys.argv) > 3 else ''
            m = {'t': 'session_start', 'label': label}
        else:
            m = {'t': 'session_end'}
    else:
        m = json.loads(sys.argv[1])
    send_ws(json.dumps(m))
    print('SENT', m)
