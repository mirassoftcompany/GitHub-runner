"""Reloads the open Chrome page over DevTools (adb forward) and records console messages, errors and a few facts
about the page (WebGL, the Flutter view), to tell why a page stays blank on the emulator. Usage: cdp.py seconds out"""
import json, sys, time, urllib.request
import websocket  # pip install websocket-client

secs, out = int(sys.argv[1]), sys.argv[2]
pages = json.load(urllib.request.urlopen('http://127.0.0.1:9222/json'))
page = next(p for p in pages if p.get('type') == 'page')
ws = websocket.create_connection(page['webSocketDebuggerUrl'], timeout=5, suppress_origin=True)
n = 0
def send(method, params=None):
    global n; n += 1
    ws.send(json.dumps({'id': n, 'method': method, 'params': params or {}})); return n
log = [f"url: {page.get('url')}"]
for m in ('Runtime.enable', 'Log.enable'): send(m)
send('Page.reload', {'ignoreCache': True})
end = time.time() + secs
while time.time() < end:
    try: msg = json.loads(ws.recv())
    except Exception: continue
    m = msg.get('method')
    if m == 'Runtime.consoleAPICalled':
        log.append('console.%s: %s' % (msg['params']['type'], ' '.join(str(a.get('value', a.get('description', ''))) for a in msg['params']['args'])[:400]))
    elif m == 'Runtime.exceptionThrown':
        d = msg['params']['exceptionDetails']; log.append('exception: %s %s' % (d.get('text'), (d.get('exception') or {}).get('description', '')[:400]))
    elif m == 'Log.entryAdded':
        e = msg['params']['entry']; log.append('log.%s: %s %s' % (e['level'], e.get('text', '')[:400], e.get('url', '')))
expr = """JSON.stringify((() => { const c = document.createElement('canvas');
  return { webgl2: !!c.getContext('webgl2'), webgl: !!document.createElement('canvas').getContext('webgl'),
    wasm: typeof WebAssembly, views: document.querySelectorAll('flutter-view').length,
    host: document.body ? document.body.children.length : -1, inner: [innerWidth, innerHeight], dpr: devicePixelRatio,
    vv: visualViewport ? [visualViewport.width, visualViewport.height] : null, ua: navigator.userAgent,
    standalone: matchMedia('(display-mode: standalone)').matches }; })())"""
i = send('Runtime.evaluate', {'expression': expr, 'returnByValue': True})
t = time.time() + 10
while time.time() < t:
    try: msg = json.loads(ws.recv())
    except Exception: continue
    if msg.get('id') == i: log.append('facts: ' + str(msg.get('result', {}).get('result', {}).get('value'))); break
open(out, 'w').write('\n'.join(log) + '\n')
print('\n'.join(log[-40:]))
