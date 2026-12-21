"""Signs in to this Mac's Screen Sharing (localhost:5900) the way noVNC does, to check the credentials work.
Usage: python vnc_check.py <password-file> <out-dir> user1 [user2 ...]
Prints the security types the server offers and, per user, whether the sign-in works. Never prints secrets.
On success it saves the screen as vnc-screen.png and writes the user that worked to vnc-user.txt."""
import asyncio, os, socket, sys

pw = open(sys.argv[1]).read().strip()
out = sys.argv[2]
users = sys.argv[3:]

def offered_types():
    s = socket.create_connection(("127.0.0.1", 5900), timeout=10)
    ver = s.recv(12)
    s.sendall(b"RFB 003.008\n")
    n = s.recv(1)[0]
    types = list(s.recv(n)) if n else []
    s.close()
    return ver.decode(errors="replace").strip(), types

ver, types = offered_types()
print(f"server {ver}; security types offered: {types} (2 = VNC password, 30 = Apple sign-in with user)")

async def try_login(user, password):
    import asyncvnc
    async with asyncvnc.connect("127.0.0.1", 5900, username=user, password=password) as client:
        pixels = await client.screenshot()
        from PIL import Image
        Image.fromarray(pixels).save(os.path.join(out, "vnc-screen.png"))
    return True

ok = None
for u in users:
    try:
        asyncio.run(asyncio.wait_for(try_login(u, pw), 60))
        print(f"sign-in as {u}: OK")
        ok = u
        break
    except Exception as e:  # message only, no secrets
        print(f"sign-in as {u}: failed ({type(e).__name__}: {str(e)[:120]})")
if ok is None and 2 in types:
    try:
        asyncio.run(asyncio.wait_for(try_login(None, pw[:8]), 60))
        print("sign-in with the VNC password (first 8 characters): OK")
        ok = "(password only)"
    except Exception as e:
        print(f"sign-in with the VNC password: failed ({type(e).__name__}: {str(e)[:120]})")
open(os.path.join(out, "vnc-user.txt"), "w").write(ok or "")
sys.exit(0 if ok else 1)
