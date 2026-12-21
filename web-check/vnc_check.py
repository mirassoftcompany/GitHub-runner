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

s = socket.create_connection(("127.0.0.1", 5900), timeout=90)  # an Intel Mac can take a while to answer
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
        pf = recv(s, 16)
        name = recv(s, struct.unpack(">I", recv(s, 4))[0]).decode(errors="replace")
        print(f"VNC password (first 8 characters): OK, screen {w}x{h} '{name}'")
        ok = True
        # What a viewer would see: ask for the whole screen in Raw pixels (32 bits, little endian).
        s.sendall(struct.pack(">B3xBBBBHHHBBB3x", 0, 32, 24, 0, 1, 255, 255, 255, 16, 8, 0))
        s.sendall(struct.pack(">BxHi", 2, 1, 0))
        s.sendall(struct.pack(">BBHHHH", 3, 0, 0, 0, w, h))
        buf = bytearray(w * h * 4)
        while True:
            t = recv(s, 1)[0]
            if t == 0:
                recv(s, 1)
                for _ in range(struct.unpack(">H", recv(s, 2))[0]):
                    x, y, rw, rh, enc = struct.unpack(">HHHHi", recv(s, 12))
                    if enc != 0:
                        raise ValueError(f"unexpected encoding {enc}")
                    data = recv(s, rw * rh * 4)
                    for row in range(rh):
                        o = ((y + row) * w + x) * 4
                        buf[o:o + rw * 4] = data[row * rw * 4:(row + 1) * rw * 4]
                break
            elif t == 1:  # colour map: not expected with true colour
                raise ValueError("colour map")
            elif t == 2:
                continue
            elif t == 3:
                recv(s, struct.unpack(">3xI", recv(s, 7))[0])  # clipboard text
        from PIL import Image
        img = Image.frombuffer("RGBX", (w, h), bytes(buf), "raw", "BGRX").convert("RGB")
        img.save(os.path.join(out, "vnc-screen.png"))
        lit = sum(1 for p in img.resize((64, 48)).getdata() if sum(p) > 60)
        print(f"what a viewer sees: {lit} of 3072 sample points are not black")
        if lit < 100:
            print("the screen looks black")
            ok = False
    else:
        print("VNC password (first 8 characters): refused")
else:
    print("the server does not offer the VNC password")
s.close()
open(os.path.join(out, "vnc-check.txt"), "w").write("ok" if ok else "failed")
sys.exit(0 if ok else 1)
