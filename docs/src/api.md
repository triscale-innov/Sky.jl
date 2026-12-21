# API reference

```@meta
CurrentModule = Sky
```

```@docs
Sky
```

## Geometry

[Read geometry.jl](code/src/geometry.jl.md)

```@docs
Vec2
Circle
Polygon
rectangle
regular_polygon
area
moment_of_inertia
```

## Bodies and conserved quantities

[Read dynamics.jl](code/src/dynamics.jl.md)

```@docs
Body
World
vertices
kinetic_energy
momentum
angular_momentum
```

## Simulation

[Scene creation](code/src/scenes.jl.md) · [Time stepping](code/src/simulation.jl.md) · [Contact detection](code/src/contacts.jl.md)

```@docs
random_sky
step!
```

## Visualization

[Rendering interface](code/src/render.jl.md) · [Cairo](code/ext/SkyCairoExt.jl.md) · [Makie](code/ext/SkyMakieExt.jl.md)

```@docs
draw!
skyplot
animate
```
