# Getting started

[**Open the interactive demo**](https://triscale-innov.github.io/Sky.jl/) · [GitHub repository](https://github.com/triscale-innov/Sky.jl)

Sky.jl simulates frictionless impacts between disks and convex polygons.
A glancing collision can make a block spin. You can measure that transfer of
energy in a few lines of Julia and [read the solver](code/src/simulation.jl.md)
that computes it.

![A hundred moving disks and polygons](assets/sky.gif)

## Load your local checkout

From the repository root, start `julia --project=.`. To use the same checkout
from your usual Julia environment, start Julia in that environment and run
`import Pkg; Pkg.develop(path="/path/to/Sky.jl")` once with your local path.

```julia
using Sky, InteractiveUtils
pathof(Sky)                       # module entry point
edit(step!, (World{Float64}, Float64))  # open the method in your configured editor
```

The [source browser](sources.md) includes the engine, optional renderers,
browser interface, tests and benchmarks. Follow [one complete step](design.md)
from vertex coordinates to a collision, then [measure the solver](performance.md).
The [internal API](internals.md) gives the contract for each helper.

## Observe a glancing collision

Set the disk slightly above the center of the block. The callback records
the point and normal of each impact accepted by the solver.

```@example impact
using Sky

disk = Body(Circle(0.5), Vec2(-2, 0.6); velocity=Vec2(1, 0))
block = Body(rectangle(2, 2), Vec2(0, 0))
world = World([disk, block])
initial = kinetic_energy(world)
contacts = Tuple{Vec2{Float64}, Vec2{Float64}}[]
observe(p, n) = push!(contacts, (p, n))
step!(world, 0.75; oncontact=observe)
@assert length(contacts) == 1
@assert kinetic_energy(world) ≈ initial
(; spin=block.spin, point=first(contacts)[1], energy=kinetic_energy(world))
```

Change the vertical offset from `0.6` to `0` and rerun the whole example.
For a centered impact the impulse passes through the center of mass,
so the block gains no spin. Follow the [contact calculation](code/src/contacts.jl.md)
and [impulse equations](code/src/dynamics.jl.md).

## Run a reproducible scene

```@example scene
using Sky, Random
world = random_sky(Xoshiro(42), 100)
initial = kinetic_energy(world)
for _ in 1:200
    step!(world, 0.05)
end
@assert kinetic_energy(world) ≈ initial
(; bodies=length(world.bodies), relative_drift=kinetic_energy(world)/initial - 1)
```

## Increase the population

```@example larger
using Sky, Random
world = random_sky(Xoshiro(42), 2000)
step!(world, 1/60)
(; bodies=length(world.bodies), side=2 * world.halfwidth,
   density=length(world.bodies) / (2 * world.halfwidth)^2)
```

The [scene generator](design.md) expands the box above 100 bodies. The
[interactive GLMakie example](applications.md) accepts a body count on the command line.

Use [the API reference](api.md) to build your own scene or
[choose a renderer](applications.md) to animate it.
