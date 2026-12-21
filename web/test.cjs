// Run in a real browser so the V8 shipped with Node is irrelevant.
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const { pathToFileURL } = require('node:url')
const { chromium } = require('playwright-core')
const build = path.resolve(__dirname, '../build')

/** Compare the selected Wasm module to native checkpoints and time five runs. */
async function compare(page, bits) {
  const csv = fs.readFileSync(path.join(build, 'ref' + bits + '.csv'), 'utf8')
  const rows = csv.trim().split('\n').map(line => line.split(',').map(Number))
  const host = fs.readFileSync(path.join(build, 'web/julia.mjs'), 'base64')
  const data = fs.readFileSync(path.join(build, 'web/sky'+bits+'.wasm'), 'base64')
  const result = await page.evaluate(async ({bits, rows, host, data}) => {
    const {instantiate} = await import('data:text/javascript;base64,' + host)
    const {instance} = await instantiate(Uint8Array.from(atob(data), c => c.charCodeAt(0)))
    const w = instance.exports
    if (w.reset_scene(100, 42) !== 100) throw Error('Initialization failed')
    let step = 0, impacts = 0, maxError = 0, maxDrift = 0, earlyError = 0
    for (const [at, hits, e, ...pose] of rows) {
      while (step < at) {
        const n = w.advance(0.05)
        for (let j = 1; j <= n; j++) {
          const length = Math.hypot(w.normal_x(j), w.normal_y(j))
          if (!(Math.abs(length - 1) < 1e-5)) throw Error('Invalid normal')
        }
        impacts += n
        step++
      }
      if (at <= 50 && impacts !== hits) throw Error('Impact count at ' + at + ': ' + impacts + ' vs ' + hits)
      maxDrift = Math.max(maxDrift, Math.abs(w.energy() / e - 1))
      for (let i=1; i<=100; i++) {
        const offset = (i-1)*3
        maxError = Math.max(maxError, Math.abs(w.position_x(i) - pose[offset]),
          Math.abs(w.position_y(i) - pose[offset+1]), Math.abs(w.orientation(i) - pose[offset+2]))
      }
      if (at <= 50) earlyError = maxError
    }
    // Long chaotic trajectories can separate even with the same impact count.
    // Time only the calls to the solver, with one warm-up and five samples.
    const timings = []
    for (let trial = 0; trial <= 5; trial++) {
      w.reset_scene(100, 42)
      const start = performance.now()
      for (let k=0; k<200; k++) w.advance(0.05)
      if (trial) timings.push((performance.now()-start)/200)
    }
    const medianMs = timings.sort((a,b) => a-b)[2]
    // Check both ends of the supported range and verify the farthest body.
    if (w.reset_scene(2000, 42) !== 2000) throw Error('Large scene failed')
    if (Math.abs(w.halfwidth() - Math.sqrt(2000)) > 1e-5) throw Error('Wrong box size')
    if (w.reset_scene(2001, 42) !== 0 || w.reset_scene(0, 42) !== 0) throw Error('Invalid count accepted')
    const e0 = w.energy()
    for (let k=0; k<10; k++) w.advance(1/60)
    if (!(Math.abs(w.energy()/e0 - 1) < (bits === 64 ? 1e-10 : 1e-4))) throw Error('Large scene drift')
    for (let i=1; i<=2000; i++) {
      const distance = Math.max(Math.abs(w.position_x(i)), Math.abs(w.position_y(i)))
      if (!(distance < w.halfwidth())) throw Error('Body outside the box')
    }
    return {bits, step, impacts, nativeImpacts:rows.at(-1)[1], earlyError, maxError, maxDrift, medianMs}
  }, {bits, rows, host, data})
  console.log(result)
  assert.ok(result.maxDrift < (bits === 64 ? 1e-10 : 1e-5))
  assert.ok(Number.isFinite(result.maxError))
  assert.ok(result.earlyError < (bits === 64 ? 1e-8 : 1e-3))
}

/** Open the offline page, exercise controls and validate both precisions. */
async function test() {
  const browser = await chromium.launch()
  try {
    const page = await browser.newPage({reducedMotion:'no-preference', viewport: {width: 1280, height: 850}})
    const errors = []
    page.on('pageerror', err => errors.push(err.message))
    await page.context().setOffline(true)
    await page.goto(pathToFileURL(path.join(build, 'web/index.html')).href)
    await page.waitForSelector('#play:enabled', {timeout: 10000})
    assert.equal(await page.inputValue('#count'), '80')
    assert.equal(await page.textContent('#countLabel'), '80')
    assert.equal(await page.locator('[data-speed][aria-pressed="true"]').getAttribute('data-speed'), '2')
    await page.click('#play')
    for (const bits of [64, 32]) await compare(page, bits)
    await page.click('#reset')
    await page.click('#step')
    assert.equal(await page.textContent('#time'), '0.02 s')
    await page.selectOption('#precision', '32')
    await page.locator('#count').press('Home')
    assert.equal(await page.textContent('#countLabel'), '1')
    await page.locator('#count').press('End')
    assert.equal(await page.textContent('#countLabel'), '2000')
    for (const n of [100, 500, 1000, 2000]) {
      const preset = page.locator('[data-count="' + n + '"]')
      await preset.click()
      assert.equal(await preset.getAttribute('aria-pressed'), 'true')
      assert.equal(await page.inputValue('#count'), String(n))
      await page.click('#step')
      assert.equal(await page.textContent('#time'), '0.02 s')
    }
    await page.click('#shuffle')
    await page.click('#bounds')
    await page.click('#normals')
    await page.click('[data-speed="2"]')
    await page.click('#play')
    await page.waitForFunction(() => Number(document.querySelector('#impacts').textContent) > 0)
    await page.click('#play')
    for (const width of [320, 390, 768, 1280]) {
      await page.setViewportSize({width, height: 800})
      assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth))
    }
    assert.equal(await page.locator('#error').isVisible(), false)
    assert.deepEqual(errors, [])
    console.log('Offline controls OK')
  } finally { await browser.close() }
}
test().catch(error => { console.error(error); process.exitCode = 1 })
