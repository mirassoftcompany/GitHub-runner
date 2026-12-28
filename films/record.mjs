// Films of the exercises, from the library's own files: node record.mjs <library folder> <out folder> <ids with commas | all> [part] [parts]
import { createServer } from 'node:http'
import { spawn, execFileSync } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, statSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, normalize, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { build } from 'vite'
import { chromium } from 'playwright'
const [lib0, out0, want, part = 0, parts = 1] = process.argv.slice(2), here = fileURLToPath(new URL('.', import.meta.url)), lib = resolve(lib0), out = resolve(out0), site = join(tmpdir(), 'site')
for (const d of ['films', 'stills', 'strips']) mkdirSync(join(out, d), { recursive: true })
await build({ root: here, configFile: false, resolve: { alias: { '@lib': join(lib, '..') }, dedupe: ['three'] }, base: './', logLevel: 'warn', build: { outDir: site, emptyOutDir: true } })
const S = 720, raw = ['-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', `${S}x${S}`], bt = 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p'
let film = null, still = ''
const body = async (q) => { const a = []; for await (const c of q) a.push(c); return Buffer.concat(a) }
const run = (args, input) => execFileSync('ffmpeg', ['-hide_banner', '-loglevel', 'error', '-y', ...args], { input, maxBuffer: 1 << 28 })
const server = createServer(async (q, r) => {
  try {
    const u = normalize(decodeURIComponent(q.url.split('?')[0]))
    if (u === '/frame') { const b = await body(q); if (!film.stdin.write(b)) await new Promise((k) => film.stdin.once('drain', k)); return r.end() }
    if (u === '/still') { run([...raw, '-i', '-', '-vf', 'scale=360:360:flags=lanczos', '-c:v', 'libwebp', '-quality', '82', '-frames:v', '1', still], await body(q)); return r.end() }
    const f = u.startsWith('/data/') ? join(lib, u.slice(6)) : join(site, u === '/' ? 'index.html' : u)
    if (!existsSync(f)) { r.statusCode = 404; return r.end() }
    r.setHeader('content-type', f.endsWith('.html') ? 'text/html' : f.endsWith('.js') ? 'text/javascript' : f.endsWith('.jpg') ? 'image/jpeg' : 'application/octet-stream'); r.end(readFileSync(f))
  } catch (e) { r.statusCode = 500; r.end(String(e)) }
}).listen(0, '127.0.0.1'); await new Promise((k) => server.once('listening', k))
const b = await chromium.launch({ channel: process.env.CHANNEL || undefined, args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] })
const open = async () => { const p = await b.newPage({ viewport: { width: S, height: S } }); p.on('pageerror', (e) => console.log('ERR', e.message)); await p.goto(`http://127.0.0.1:${server.address().port}/`); await p.waitForFunction('window.ready'); await p.evaluate('window.ready'); return p }
let page = await open(); const list = await page.evaluate('window.list'), ids = (want === 'all' ? list : want.split(',')).filter((_, i) => i % parts == part), done = [], bad = []
for (const [i, id] of ids.entries()) {
  const t = Date.now(), f = join(out, 'films', `${id}.mp4`); still = join(out, 'stills', `${id}.webp`)
  try {
    film = spawn('ffmpeg', ['-hide_banner', '-loglevel', 'error', '-y', ...raw, '-r', '30', '-i', '-', '-an', '-vf', bt, '-c:v', 'libx264', '-preset', 'slow', '-crf', process.env.CRF || '25', '-profile:v', 'high', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-color_range', 'tv', '-movflags', '+faststart', f], { stdio: ['pipe', 'inherit', 'inherit'] })
    const end = new Promise((k, no) => film.once('close', (c) => (c ? no(new Error(`film: ${c}`)) : k()))); end.catch(() => {})
    const x = await page.evaluate((v) => window.record(v), id); film.stdin.end(); await end
    run(['-i', f, '-vf', `select='not(mod(n\\,${Math.max(1, Math.floor(x.frames / 6))}))',scale=200:200,tile=6x1`, '-fps_mode', 'vfr', '-frames:v', '1', join(out, 'strips', `${id}.jpg`)])
    done.push({ ...x, bytes: statSync(f).size, still: statSync(still).size, seconds: (Date.now() - t) / 1000 }); console.log(JSON.stringify(done.at(-1)))
  } catch (e) { film?.stdin.destroy(); bad.push({ id, why: String(e.message).slice(0, 200) }); console.log('FAIL', id, bad.at(-1).why); await page.close().catch(() => {}); page = await open() }
  if (i % 60 === 59) { await page.close(); page = await open() }
}
const sum = (k) => done.reduce((n, x) => n + x[k], 0), report = { made: done.length, failed: bad, cut: done.filter((x) => x.cut).map((x) => x.id), wide: done.filter((x) => x.wide > 1.9).map((x) => x.id), megabytes: +(sum('bytes') / 1e6).toFixed(2), stills: +(sum('still') / 1e6).toFixed(2), minutes: +(sum('seconds') / 60).toFixed(1), frames: sum('frames') }
writeFileSync(join(out, `report-${part}.json`), JSON.stringify({ ...report, done }, null, 1)); console.log(JSON.stringify(report))
await b.close(); server.close(); process.exit(bad.length ? 1 : 0)
