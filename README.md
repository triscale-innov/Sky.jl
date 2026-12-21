# Sky.jl

[**Run Sky in your browser**](https://triscale-innov.github.io/Sky.jl/) · [Manual](https://triscale-innov.github.io/Sky.jl/docs/) · [Source browser](https://triscale-innov.github.io/Sky.jl/docs/sources.html)

A two-dimensional playground for elastic collisions, written in Julia. Watch
a glancing impact turn translation into spin, then check where the energy went.

![One hundred disks and rotating convex polygons bouncing in a square](docs/sky.gif)

Sky grew out of the second lab of a Julia course by François Févotte and
Laurent Plagne. The simulation uses only the Julia standard library. The
renderers, benchmarks and native application live in this repository.

## Try it in a browser

The [WebAssembly demo](https://triscale-innov.github.io/Sky.jl/) runs the Julia physics engine locally.
Open it in a modern browser with WasmGC support. No Julia installation is needed.
Choose 1 to 2000 bodies, change precision, pause on a collision, inspect contact normals and follow
energy drift. Use **Download HTML** to keep an [offline copy](web/README.md) or build it
from the repository root with Julia 1.13.2.

```sh
julia --project=web -e 'using Pkg; Pkg.instantiate()'
julia --project=web web/build.jl
```

## First simulation

From the repository root, start `julia --project=.` with Julia 1.10 or later.

```julia
using Sky, Random

world = random_sky(Xoshiro(42), 100)
initial = kinetic_energy(world)
for _ in 1:200
    step!(world, 0.05)
end
@assert kinetic_energy(world) ≈ initial
```

Use `halfwidth=10f0` for a Float32 scene. An explicit RNG keeps the example
independent of the default random stream. For identical trajectories, use
the same Julia version, platform and seed.

### Try a larger scene

`random_sky(Xoshiro(42), 2000)` automatically grows the box to keep
the same number of bodies per unit area as the 100-body scene. A supplied
`halfwidth` rescales positions, sizes and velocities to fit. The Julia API
has no fixed count limit. Initialization and dense collision checks become
more expensive as the population grows.

For interactive playback on a machine with OpenGL, try the [GLMakie
example](examples/gl/run.jl). Close the window to stop. The optional
argument selects the population and defaults to 1000.

```sh
julia --project=examples/gl -e 'using Pkg; Pkg.instantiate()'
julia --project=examples/gl examples/gl/run.jl 2000
```

### Build a collision by hand

```julia
using Sky

disk = Body(Circle(0.5), Vec2(-2, 0.6); velocity=Vec2(1, 0))
block = Body(rectangle(2, 2), Vec2(0, 0))
world = World([disk, block])  # unbounded
before = angular_momentum(world)
step!(world, 0.75)
@show block.spin
@assert angular_momentum(world) ≈ before
```

A body owns its position, velocity, angle and spin. The shape specifies its
size and mass distribution. Try `regular_polygon(5, 1.0)` or
`Polygon([Vec2(0, 0), Vec2(3, 0), Vec2(0, 4)])`. The constructor recenters
the points at the centroid. Use `World(bodies; halfwidth=10)` to add walls.
Angles are in radians, time and length units are yours to choose.

## Draw or record

[Package extensions](https://pkgdocs.julialang.org/v1/creating-packages/#Conditional-loading-of-code-in-packages-(Extensions))
activate when the corresponding library loads. The two examples below start with
the same 100 bodies. The fill gets darker as kinetic energy per unit mass rises.

```sh
julia --project=examples -e 'using Pkg; Pkg.develop(path="."); Pkg.instantiate()'
julia --project=examples examples/cairo.jl
julia --project=examples examples/makie.jl
```

The first script writes `examples/sky.png` with Cairo. The second uses
CairoMakie to write `examples/sky-makie.png` and a six-second `examples/sky.mp4`.
In the examples environment you can also run

```julia
using Sky, Random
import CairoMakie

w = random_sky(Xoshiro(42), 100)
fig = skyplot(w)
animate(w; dt=0.05, fps=30, frames=180, file="movie.mp4")
```

For a live window, load GLMakie in an environment containing Sky and GLMakie
and call `animate(w; frames=300)`. Use qualified imports to avoid conflicts
with geometry names exported by plotting libraries. Each animation starts
with the current state and advances the same world by `frames - 1` steps.

## Read the manual and browse the source

From the repository root with Julia 1.13, build the local Documenter manual.

```sh
julia --project=docs -e 'using Pkg; Pkg.instantiate()'
julia --project=docs docs/make.jl
```

Open `docs/build/index.html` in a browser. The **Source code** section and
the API reference link to listings generated from the working tree. Rebuild
after editing the files to refresh the listings. If the WebAssembly demo
has already been built, the manual also includes a copy of it.

## Explore the implementation

- [Geometry, Julia interfaces and the collision algorithm](docs/design.md)
- [Build the native CSV application with safe trimming](app/README.md)
- [Performance, allocation measurements and spatial search comparison](docs/src/performance.md)
- [Analytical checks and regression cases](test/runtests.jl)

```sh
julia --project=. -e 'using Pkg; Pkg.test()'
julia --project=examples test/rendering.jl
julia --project=. benchmark/run.jl
julia --project=benchmark -e 'using Pkg; Pkg.instantiate()'
julia --project=benchmark -t1 benchmark/suite.jl
julia --project=benchmark -t1 benchmark/grid.jl
```

The solver targets isolated frictionless impacts between strictly convex,
initially separated bodies. Simultaneous impacts are processed sequentially.
The integrator samples contacts at finite intervals and can miss very short
contacts, particularly with thin shapes. See the [limitations](docs/design.md#limits).

[MIT license](LICENSE.md) · François Févotte and Laurent Plagne
