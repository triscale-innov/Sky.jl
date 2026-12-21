# Rendering and deployment

Run shell commands from the Sky.jl project root.

## Cairo and Makie

The core exports [three plotting functions](code/src/render.jl.md). Loading
a supported graphics library adds methods through a package extension.

```sh
julia --project=examples -e 'using Pkg; Pkg.instantiate()'
julia --project=examples examples/cairo.jl
julia --project=examples examples/makie.jl
```

[The Cairo example](code/examples/cairo.jl.md) draws a PNG directly into an
image surface. [The Makie example](code/examples/makie.jl.md) saves a figure
and records a movie. Compare the [Cairo drawing loop](code/ext/SkyCairoExt.jl.md)
with the [Makie observables](code/ext/SkyMakieExt.jl.md). The latter update
the geometry and fill colors whenever the simulation advances.

## GLMakie for large scenes

Run [the interactive example](code/examples/gl/run.jl.md) with a count of
your choice. The default is 1000. The optional GLMakie environment keeps
windowing dependencies out of the core solver and the headless examples.

```sh
julia --project=examples/gl -e 'using Pkg; Pkg.instantiate()'
julia --project=examples/gl examples/gl/run.jl 2000
```

The example requests 60 frames per second. It observes regular render ticks
and calls `step!` once per tick with dt = 1/60. Other events leave the
simulation alone. This avoids adding a separate sleep to each frame.
When rendering takes longer than the frame budget, playback slows down.
Close the window to stop.

## Native application

The [command line program](code/app/src/SkyApp.jl.md) exports trajectories
as CSV. With Julia 1.13, run the self-test, then simulate 100 bodies for 200 steps.

```sh
julia --project=app -e 'using Pkg; Pkg.instantiate()'
julia --project=app -m SkyApp --check
julia --project=app -m SkyApp 200 100 > trajectory.csv
```

See `app/README.md` in the checkout for the JuliaC build with `--trim=safe`.

## WebAssembly

The [build script](code/web/build.jl.md) compiles [the Julia bridge](code/web/bridge.jl.md)
for Float32 and Float64. The [browser controller](code/web/controller.js.md)
reads poses and contact normals from those modules and draws the scene.

```sh
julia --project=web -e 'using Pkg; Pkg.instantiate()'
julia --project=web web/build.jl
```

Open `build/web/index.html` in a recent browser with WasmGC support.
[The browser test](code/web/test.cjs.md) compares both modules to
[reference trajectories](code/web/reference.jl.md) computed by Julia.

## From a pose to a frame

Both extensions use a normalized energy per unit mass. For the length scale
L from [scene placement](design.md), compute t = clamp((E/m)(10/L)², 0, 1). The scale compensates for the
velocity distribution used by the scene generator. Green and blue decrease
with t while red remains fixed. A spinning polygon can grow darker without
moving its center. Disks receive a translucent fill.

Cairo centers an equal-scale square on the target, flips the vertical axis
and draws exact arcs or closed polygon paths. It fills each path, strokes
its boundary and restores the graphics state even if drawing fails.

Makie renders disks in one scatter plot with diameters in world coordinates.
Each disk needs only a center and color update, avoiding repeated polygon
construction. Polygon vertices rotate with the body. Makie batches shapes by
stroke style and derives geometry and colors from one observable. For a live
axis, save the signal returned by `tick = draw!(axis, world)` and increment
`tick[]` after stepping. Recording and playback share a frame update.
Frame one shows the supplied state, so F frames advance time by (F − 1) dt.

## Native execution and validation

The app selects a four-body example by default. A second integer argument
requests a seeded scene of 1 to 2000 bodies. Frame zero contains the initial poses.
Each subsequent CSV frame follows one step of 0.01. The self-test checks
velocity reversal in the disk–square collision and |ΔE| < 10⁻¹⁰.
The benchmark uses a separate 0.05 step for cross-runtime comparisons.

JuliaC follows the calls reachable from the typed application entry point.
The native executable includes scene creation, stepping, checks and output.
The renderer extensions are loaded separately in Julia. The safe trim
build checks this application entry point. User-supplied callbacks in
other applications need their own compilation check.

## The browser clock and data transfer

The build specializes two copies of the bridge and compiles an explicit
list of scalar entry points per precision. [The packer](code/web/pack.jl.md)
embeds their bytes, the host, licenses and page assets in one HTML file.
Each WebAssembly instance owns its world. On reset the browser reads the
unchanging local polygon vertices once. Julia indices start at one.
Each step clears the previous hit buffer, calls `step!` and returns
the number of new impulses. The browser reads the hits before stepping again.

Choose 1 to 2000 bodies with the slider or jump to 100, 500, 1000 or 2000.
Dragging previews the count and releasing the slider creates a single scene.
Canvas reads the box halfwidth from Julia to fit every scene in the viewport.

The controller accumulates elapsed wall time, capped at 0.1 seconds per
frame, multiplied by playback speed. While at least 1/60 second remains,
it advances by that fixed duration. It keeps fractional time for the next
frame and draws only the last pose. If stepping has taken 12 ms or more,
it drops further whole steps of catch-up time so the controls stay responsive.
The duration of each simulated step remains unchanged. The browser rotates cached vertices,
translates them by the current center and optionally displays axis-aligned
boxes and the last 22 steps of normals. Those boxes describe the displayed
shape. The solver uses swept disks for its search.

The energy graph keeps 601 samples of (E − E₀)/E₀, spanning ten simulated
seconds. Its symmetric range follows the largest visible magnitude with
a minimum of 10⁻¹⁵ or 10⁻⁶ depending on precision. The time counter measures
calls into the solver. FPS measures painted simulation frames. See
[performance and validation](performance.md) for the separate benchmark.
