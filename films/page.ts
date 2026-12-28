/* Draws one exercise frame by frame, so a slow machine makes the same film as a fast one. */
import { Vector3 } from 'three'
import { ExercisePlayer } from '@lib/web/src/player/index'
import all from '@lib/data/catalog.json'
import back from './back.json'
const MOVE = Object.fromEntries((all as { id: string; muscles: { share: number }[] }[]).map((x) => [x.id, { share: x.muscles.map((m) => m.share), behind: back.includes(x.id) }]))
const SIZE = 720, box = document.querySelector('canvas')!, out = document.createElement('canvas'); out.width = out.height = SIZE
const pen = out.getContext('2d', { willReadFrequently: true })!, look = document.createElement('canvas'); look.width = look.height = 240
const eye = look.getContext('2d', { willReadFrequently: true })!, p = new ExercisePlayer(box, { data: '/data', accent: 0xff5a4e }), P = p as any
const send = (to: string, body: BodyInit) => fetch(to, { method: 'POST', body }).then((r) => { if (!r.ok) throw new Error(`${to}: ${r.status}`) })
/* one light ground for every film, so all of them match */
const ground = pen.createRadialGradient(SIZE * .5, SIZE * .4, 0, SIZE * .5, SIZE * .4, SIZE * .82); ground.addColorStop(0, '#f6f7f9'); ground.addColorStop(1, '#dfe3e9')
const hold = (i: number) => { p.seek(i); P.renderer.render(P.scene, P.camera) }
/* what is really drawn, over the whole movement: the body, the bar in the hand and the machine */
function seen(n: number) {
  let x0 = 240, x1 = -1, y0 = 240, y1 = -1
  for (let k = 0; k < 12; k++) {
    hold(Math.round((k / 11) * (n - 1))); eye.clearRect(0, 0, 240, 240); eye.drawImage(box, 0, 0, 240, 240); const a = eye.getImageData(0, 0, 240, 240).data
    for (let y = 0; y < 240; y++) for (let x = 0; x < 240; x++) if (a[(y * 240 + x) * 4 + 3]! > 210) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y }
  }
  return { x0, x1, y0, y1, cut: x0 <= 0 || y0 <= 0 || x1 >= 239 || y1 >= 239 }
}
const view = () => ({ target: P.controls.target.clone(), from: P.camera.position.clone().sub(P.controls.target).normalize(), distance: P.camera.position.distanceTo(P.controls.target) })
async function record(name: string) {
  /* supermans@0.8 : the same move, turned by hand */
  const [id, turn] = name.split('@') as [string, string?], m = MOVE[id]!; if (!(await p.load(id, 'male', m.share))) throw new Error('not loaded')
  p.pause(); P.controls.autoRotate = false; const n = p.frames, first = view(); if (turn || m.behind) first.from.applyAxisAngle(new Vector3(0, 1, 0), turn ? Number(turn) : 2.3); let v = { ...first, distance: first.distance * 1.5 }, s: ReturnType<typeof seen>, tries = 0
  do { P.look(v); s = seen(n); if (s.cut) v = { ...v, distance: v.distance * 1.5 } } while (s.cut && ++tries < 5)
  if (s.cut || s.x1 < 0) throw new Error('no frame holds it')
  const unit = (2 * v.distance * Math.tan((6 * Math.PI) / 360)) / 240, e = P.camera.matrixWorld.elements, dx = ((s.x0 + s.x1 + 1) / 2 - 120) * unit, dy = (120 - (s.y0 + s.y1 + 1) / 2) * unit
  const target = v.target.clone(); target.x += e[0] * dx + e[4] * dy; target.y += e[1] * dx + e[5] * dy; target.z += e[2] * dx + e[6] * dy
  const now = { target, from: v.from, distance: (v.distance * Math.max(s.x1 - s.x0 + 1, s.y1 - s.y0 + 1) * 1.12) / 240 }
  P.look(now); const cut = seen(n).cut, mid = Math.round((n - 1) / 2)
  for (let i = 0; i < n; i++) {
    hold(i); pen.fillStyle = ground; pen.fillRect(0, 0, SIZE, SIZE); pen.drawImage(box, 0, 0, SIZE, SIZE)
    const raw = pen.getImageData(0, 0, SIZE, SIZE).data; await send('/frame', raw); if (i === mid) await send('/still', raw)
  }
  return { id, frames: n, wide: +(now.distance / first.distance).toFixed(2), cut }
}
Object.assign(window, { record, list: Object.keys(MOVE), ready: new Promise((r) => setTimeout(r, 400)) })
