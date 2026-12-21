# Sky in a browser

Open `build/web/index.html` in a recent browser with **WasmGC and WebAssembly
exception handling**. The file is self-contained and works offline, including
with a `file://` URL. The page makes no network requests. To host it on a static
site such as GitHub Pages, copy that single file into the site directory.

Choose 1 to 2000 bodies with the slider, or use a preset for 100, 500,
1000 or 2000. Dragging previews the new count. Release to place the bodies.
The box grows above 100 bodies and Canvas fits the whole box to the screen.
The initial density then stays at ¼ body per unit area.

## Rebuild from source

From the repository root with Julia 1.13.2, run

```sh
julia --project=web -e 'using Pkg; Pkg.instantiate()'
julia --project=web web/build.jl
```

The first build needs access to GitHub and Julia's package registry.
The [WasmCodegen.jl](https://github.com/JuliaWASM/WasmCodegen.jl) compiler
is experimental. The manifest in this directory pins its dependencies,
including the exact WasmBuilder source tree. No web package is needed to
use Sky from Julia.

The build emits `sky32.wasm`, `sky64.wasm`, the JavaScript host and
`index.html` under `build/web/`. After editing the HTML, CSS or controller
alone, run `julia --project=web web/pack.jl` to refresh the standalone page.

## How it works

1. [build.jl](build.jl) includes the same [bridge](bridge.jl) twice,
   with different scalar types. Each module owns a world and an impact
   buffer. The exported functions use Int32 indices and Float64 values
   at the JavaScript boundary for both precisions.
2. On reset, Julia creates the bodies with `random_sky` and an explicit
   Xoshiro seed. The browser caches the local vertices of each polygon.
   Changing the number of bodies or precision restarts at the current seed.
   Shuffle advances the seed. Reset replays it.
3. Each call to `advance` runs Sky's own `step!`. Its `oncontact` callback
   records the point and normal of every applied impulse, including wall
   impacts. A rejected integration step emits no events.
4. [controller.js](controller.js) draws the current poses using Canvas 2D.
   Boxes are world-axis-aligned. Purple arrows mark recent contact normals
   for 22 simulation steps. The color scale uses energy per unit mass.

The space bar toggles playback, right arrow advances one step and R resets
the scene when focus is outside the controls. The simulation step is 1/60 s.
Speed changes the number of steps per frame. When a tab stalls, the controller
limits elapsed time to 0.1 s per frame. After 12 ms spent stepping it drops
further whole catch-up steps. Heavy workloads can slow playback. The graph shows the signed relative
change in total kinetic energy over the last ten simulated seconds. Its
vertical scale adapts around zero. The timing display measures WebAssembly
calls only. FPS counts painted simulation frames.

## Differential test and benchmark

After building, install the optional test driver and run Chromium locally.

```sh
npm install --prefix web --no-save playwright-core@1.64.1
web/node_modules/.bin/playwright-core install chromium
node web/test.cjs
```

The test opens the offline page, exercises the controls and runs both
modules in Chromium. It compares all 100 positions and angles against
[Julia reference samples](reference.jl) at steps 0, 1, 10, 50 and 200.
The first 50 steps check trajectory agreement and impact counts. At 200
steps the test reports pose divergence and checks energy agreement.
Small rounding differences can amplify after repeated impacts. Compare
within each precision, since Float32 and Float64 generate different scenes.

For a three-way timing comparison use the test above and the
[native build](../app/README.md), then run

```sh
julia --project=app -m SkyApp --benchmark
build/native/bin/sky --benchmark
```

Each benchmark uses seed 42, 100 bodies, 200 steps of 0.05 s, one warm-up
and five timed repetitions without drawing or scene creation. Compare the
median milliseconds per step. The browser test includes the JS/Wasm boundary
and contact recording. Julia and the native application count contacts.
The numbers depend on the machine, browser and compiler versions.

### Local measurements

One run on an Apple Silicon Mac with Julia 1.13.2, JuliaC 0.3.9 and
headless Chromium 156.0.8078.4 gave the following medians.

| Backend | Precision | ms per step | Impacts over 200 steps |
|---|---|---:|---:|
| Julia JIT | Float64 | 0.0698 | 574 |
| JuliaC, safe trimming | Float64 | 0.0735 | 574 |
| Chromium, WasmGC | Float64 | 0.1065 | 574 |
| Chromium, WasmGC | Float32 | 0.0955 | 628 |

The largest absolute difference across positions and angles in Float64
was 1.83e-13 through step 50 and 1.53e-4 at step 200. The maximum relative
energy difference across sampled frames was 6.66e-16. The sampled Float32
positions, angles and energies matched Julia Float32 exactly on this machine.
The modules were 174,946 and 165,108 bytes respectively.
