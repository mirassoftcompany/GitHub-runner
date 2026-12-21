"""Signs in to this Mac's Screen Sharing (localhost:5900) with the VNC password, the way the patched noVNC does.
Usage: python vnc_check.py <password-file> <out-dir>
Prints the security types the server offers and whether the sign-in works. Never prints secrets.
Writes "ok" to vnc-check.txt on success."""
import os, socket, struct, sys
from Crypto.Cipher import DES

pw = open(sys.argv[1]).read().strip()
out = sys.argv[2]

def recv(s, n):
    b = b""
    while len(b) < n:
        c = s.recv(n - len(b))
        if not c:
            raise EOFError("connection closed")
        b += c
    return b

s = socket.create_connection(("127.0.0.1", 5900), timeout=20)
ver = recv(s, 12)
s.sendall(b"RFB 003.008\n")
n = recv(s, 1)[0]
types = list(recv(s, n))
print(f"server {ver.decode(errors='replace').strip()}; security types offered: {types}")
ok = False
if 2 in types:
    s.sendall(bytes([2]))
    challenge = recv(s, 16)
    key = bytes(int(f"{b:08b}"[::-1], 2) for b in pw[:8].encode().ljust(8, b"\0"))
    s.sendall(DES.new(key, DES.MODE_ECB).encrypt(challenge))
    result = struct.unpack(">I", recv(s, 4))[0]
    if result == 0:
        s.sendall(b"\x01")  # ClientInit, shared
        w, h = struct.unpack(">HH", recv(s, 4))
        recv(s, 16)
        name = recv(s, struct.unpack(">I", recv(s, 4))[0]).decode(errors="replace")
        print(f"VNC password (first 8 characters): OK, screen {w}x{h} '{name}'")
        ok = True
    else:
        print("VNC password (first 8 characters): refused")
else:
    print("the server does not offer the VNC password")
s.close()
open(os.path.join(out, "vnc-check.txt"), "w").write("ok" if ok else "failed")
sys.exit(0 if ok else 1)
