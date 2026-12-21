// The canvas only projects the poses returned by Sky. Keep polygon offsets
// on this side of the boundary for the lifetime of a scene.
/** Look up a control by its unique HTML id. */
const $ = id => document.getElementById(id)
const dt = 1 / 60
const engines = new Map()
let engine, bodies, initial, samples, flashes, impacts, steps
let seed = 42, running = !matchMedia('(prefers-reduced-motion: reduce)').matches
let speed = Number(document.querySelector('[data-speed][aria-pressed="true"]').dataset.speed)
let previous = 0, pending = 0, lastMeter = 0, frames = 0, calls = 0, cpu = 0

/** Decode the embedded binary and return its Julia exports. */
async function loadEngine(bits) {
  const bytes = Uint8Array.from(atob(binaries[bits]), c => c.charCodeAt(0))
  const {instance} = await instantiate(bytes)
  return instance.exports
}

/** Cache local geometry once, converting the array index to a Julia body index. */
function shape(_, index) {
  const i = index + 1
  const n = engine.sides(i)
  const radius = engine.radius(i)
  const points = Array.from({length:n}, (_, j) => [engine.local_x(i,j+1), engine.local_y(i,j+1)])
  return {i, radius, points}
}

/** Rebuild the seeded world and reset the energy baseline and timing counters. */
function scene() {
  engine = engines.get($('precision').value)
  const count = Number($('count').value)
  $('countLabel').value = count
  if (engine.reset_scene(count, seed) !== count) throw Error('Invalid body count')
  for (const button of document.querySelectorAll('[data-count]'))
    button.setAttribute('aria-pressed', Number(button.dataset.count) === count)
  bodies = Array.from({length:count}, shape)
  initial = engine.energy()
  samples = [0]
  flashes = []
  steps = impacts = previous = pending = calls = cpu = frames = 0
  lastMeter = performance.now()
  $('cost').value = '—'
  $('fps').value = '—'
  paint()
}

/** Time one fixed step, retain recent normals and append a signed energy sample. */
function advanceOne() {
  const start = performance.now()
  const n = engine.advance(dt)
  cpu += performance.now() - start
  calls++
  impacts += n
  steps++
  for (let j = 1; j <= n; j++) {
    flashes.push({step:steps, x:engine.hit_x(j), y:engine.hit_y(j),
                  nx:engine.normal_x(j), ny:engine.normal_y(j)})
  }
  flashes = flashes.filter(hit => steps - hit.step < 22)
  samples.push((engine.energy() - initial) / initial)
  if (samples.length > 601) samples.shift()
}

/** Match the backing store to the device pixel ratio and clear in CSS units. */
function surface(canvas) {
  const ratio = window.devicePixelRatio || 1
  const w = canvas.clientWidth, h = canvas.clientHeight
  const ctx = canvas.getContext('2d')
  if (canvas.width !== Math.round(w * ratio)) canvas.width = Math.round(w * ratio)
  if (canvas.height !== Math.round(h * ratio)) canvas.height = Math.round(h * ratio)
  ctx.setTransform(canvas.width/w, 0, 0, canvas.height/h, 0, 0)
  ctx.clearRect(0,0,w,h)
  return {ctx,w,h}
}

/** Transform cached vertices into world coordinates and draw optional diagnostics. */
function drawWorld() {
  const {ctx,w,h} = surface($('sky'))
  const halfwidth = engine.halfwidth()
  const unit = w/(2*halfwidth)
  const strokeScale = 10/halfwidth
  const bounds = $('bounds').checked
  ctx.translate(w/2,h/2)
  ctx.scale(unit,-unit)
  ctx.lineJoin = 'round'
  for (const {i,radius,points} of bodies) {
    const x = engine.position_x(i), y = engine.position_y(i)
    const t = Math.min(1, engine.heat(i))
    const circle = !points.length
    const a = engine.orientation(i), c = Math.cos(a), s = Math.sin(a)
    let xmin = x-radius, xmax = x+radius, ymin = y-radius, ymax = y+radius
    ctx.beginPath()
    if (circle) {
      ctx.arc(x,y,radius,0,Math.PI*2)
    } else {
      xmin = ymin = Infinity
      xmax = ymax = -Infinity
      for (const [u,v] of points) {
        const px = x+c*u-s*v, py = y+s*u+c*v
        ctx.lineTo(px,py)
        xmin = Math.min(px,xmin)
        xmax = Math.max(px,xmax)
        ymin = Math.min(py,ymin)
        ymax = Math.max(py,ymax)
      }
      ctx.closePath()
    }
    ctx.fillStyle = `rgba(255,${240-186*t},${224-184*t},${circle ? .68 : 1})`
    ctx.fill()
    ctx.strokeStyle = circle ? '#216980' : '#192631'
    ctx.lineWidth = Math.max(circle ? .55 : .8, (circle ? 1.35 : 2.4)*w/600*strokeScale)/unit
    ctx.stroke()
    if (bounds) {
      ctx.strokeStyle = '#007a7899'
      ctx.lineWidth = 1/unit
      ctx.setLineDash([3/unit,2/unit])
      ctx.strokeRect(xmin,ymin,xmax-xmin,ymax-ymin)
      ctx.setLineDash([])
    }
  }
  if ($('normals').checked) for (const {step,x,y,nx,ny} of flashes) {
    ctx.save()
    ctx.translate(x,y)
    ctx.rotate(Math.atan2(ny,nx))
    ctx.globalAlpha = 1 - (steps-step)/24
    ctx.lineWidth = Math.max(1,2.5*strokeScale)/unit
    ctx.fillStyle = ctx.strokeStyle = '#6f33cc'
    ctx.beginPath()
    ctx.arc(0,0,0.12,0,Math.PI*2)
    ctx.fill()
    ctx.beginPath()
    ctx.moveTo(-1,0)
    ctx.lineTo(1,0)
    ctx.lineTo(.72,.18)
    ctx.moveTo(1,0)
    ctx.lineTo(.72,-.18)
    ctx.stroke()
    ctx.restore()
  }
}

/** Plot the last ten seconds of relative drift on a symmetric adaptive scale. */
function drawEnergy() {
  const {ctx,w,h} = surface($('plot'))
  let limit = $('precision').value === '64' ? 1e-15 : 1e-6
  for (const y of samples) limit = Math.max(limit, Math.abs(y))
  ctx.strokeStyle = '#d9e3e7'
  ctx.beginPath()
  for (let y=0; y<=4; y++) {
    ctx.moveTo(0,h*y/4)
    ctx.lineTo(w,h*y/4)
  }
  ctx.stroke()
  ctx.font = '11px monospace'
  ctx.fillStyle = '#546b78'
  ctx.fillText('±' + limit.toExponential(1), 3, 12)
  ctx.strokeStyle = '#00796f'
  ctx.lineWidth = 1.6
  ctx.beginPath()
  samples.forEach((v,i) => ctx.lineTo(w*i/(samples.length-1 || 1), h*(.5-.44*v/limit)))
  ctx.stroke()
  $('drift').value = samples.at(-1).toExponential(2)
  $('energy').value = engine.energy().toFixed(5)
  $('start').textContent = Math.max(0,steps*dt-10).toFixed(2)+' s'
  $('time').textContent = (steps*dt).toFixed(2)+' s'
  $('impacts').value = impacts
}

/** Refresh both canvases from the same simulation state. */
function paint() {
  drawWorld()
  drawEnergy()
}

/** Switch playback state and discard elapsed time from the previous mode. */
function playback(value) {
  running = value
  $('play').querySelector('span').textContent = running ? 'Pause' : 'Play'
  $('playIcon').setAttribute('d', running ? 'M4 3h4v14H4zm8 0h4v14h-4z' : 'M5 3l11 7-11 7z')
  previous = pending = frames = calls = cpu = 0
  lastMeter = performance.now()
  if (!running) $('fps').value = '0'
}

/** Accumulate scaled wall time, consume whole steps and paint the final state. */
function frame(now) {
  if (running) {
    // Drop excess elapsed time on tab switches. Never change the physical dt.
    if (previous) pending += Math.min(.1,(now-previous)/1000) * speed
    previous = now
    if (pending >= dt) {
      // Keep input responsive when a large world falls behind.
      const deadline = performance.now() + 12
      while (pending >= dt) {
        advanceOne()
        pending -= dt
        if (performance.now() >= deadline) {
          pending %= dt
          break
        }
      }
      paint()
      frames++
    }
    const elapsed = now-lastMeter
    if (elapsed >= 650) {
      $('fps').value = Math.round(1000*frames/elapsed)
      if (calls) $('cost').value = (cpu/calls).toFixed(3)
      lastMeter = now
      cpu = frames = calls = 0
    }
  }
  requestAnimationFrame(frame)
}

/** Stop playback and show a readable error if the engine cannot run. */
function fail(error) {
  console.error(error)
  running = false
  $('status').className = ''
  $('status').textContent = 'Simulation unavailable'
  $('error').hidden = false
  $('error').textContent = 'Sky could not run. Use a recent browser with WasmGC and WebAssembly exception handling. ' + error.message
  document.querySelectorAll('button, input, select').forEach(el => el.disabled = true)
}

// Only the hosted page has a stable download URL.
$('download').hidden = !['http:', 'https:'].includes(location.protocol)

try {
  await Promise.all(['32','64'].map(async bits => engines.set(bits,await loadEngine(bits))))
  scene()
  playback(running)
  $('status').textContent = 'WebAssembly'
  $('status').className = 'ready'
  $('play').disabled = false
  $('play').onclick = () => playback(!running)
  $('reset').onclick = scene
  $('shuffle').onclick = () => { seed = (seed+1) % 2147483647; scene() }
  // Preview the count while dragging. Build a single world on release.
  $('count').oninput = () => { $('countLabel').value = $('count').value }
  $('count').onchange = $('precision').onchange = scene
  for (const button of document.querySelectorAll('[data-count]')) {
    button.onclick = () => {
      $('count').value = button.dataset.count
      scene()
    }
  }
  $('bounds').onchange = $('normals').onchange = drawWorld
  $('step').onclick = () => {
    playback(false)
    advanceOne()
    $('cost').value = cpu.toFixed(3)
    paint()
  }
  for (const button of document.querySelectorAll('[data-speed]')) {
    button.onclick = () => {
      speed = Number(button.dataset.speed)
      for (const other of document.querySelectorAll('[data-speed]'))
        other.setAttribute('aria-pressed', other === button)
    }
  }
  window.addEventListener('keydown', e => {
    if (e.altKey || e.ctrlKey || e.metaKey || e.target.matches('input,select,button')) return
    const action = {Space:'play',ArrowRight:'step',KeyR:'reset'}[e.code]
    if (action) { e.preventDefault(); $(action).click() }
  })
  window.addEventListener('error', event => fail(event.error || event))
  new ResizeObserver(paint).observe($('sky'))
  requestAnimationFrame(frame)
} catch (error) {
  fail(error)
}
