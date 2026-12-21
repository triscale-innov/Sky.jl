"""
    draw!(target, world)

Draw a bounded world with a loaded graphics extension. On a Cairo context
this paints one frame and returns the context. On a Makie axis this adds
plots and returns an observable. Set `tick[] += 1` after each step to update
those plots. The world must keep the same bodies.

```julia
using Sky, Cairo, Random
surface = CairoRGBSurface(600, 600)
draw!(CairoContext(surface), random_sky(Xoshiro(42), 20))
write_to_png(surface, "sky.png")
```
"""
function draw! end

"""
    skyplot(world; size=(600, 600))

Return a Makie figure with equal scales on both axes for a bounded world.
Load a Makie backend first. Rendering leaves the simulation unchanged.

```julia
using Sky, CairoMakie, Random
fig = skyplot(random_sky(Xoshiro(42), 30); size=(480, 480))
save("frame.png", fig)
```
"""
function skyplot end

"""
    animate(world; dt=0.05, fps=30, frames=180, file=nothing, size=(600, 600))

Display a Makie animation or record it to `file` and return the figure.
The initial state is frame one. The world advances by (frames − 1) dt.
Use positive frame counts and playback rates. Load a Makie backend first.

```julia
using Sky, CairoMakie, Random
w = random_sky(Xoshiro(42), 30)
animate(w; dt=1/30, fps=30, frames=60, file="sky.mp4")
```
"""
function animate end

# Both frontends map kinetic energy per unit mass to the same warm palette.
"""
    style(b, h, n)

Normalize specific energy E/m by the scene's squared velocity scale.
Thin the stroke as more bodies fit on screen, with a minimum visible width.
Return RGBA fill, RGB stroke and stroke width. Disks are translucent.
"""
function style(b, h, n)
    scale = scene_scale(h, n)
    t = clamp(Float64(kinetic_energy(b) / b.mass) * (10 / scale)^2, 0, 1)
    factor = scale / h
    fill = (1.0, 0.94 - 0.73t, 0.88 - 0.72t)
    if b.shape isa Circle
        return (fill..., 0.62), (0.12, 0.42, 0.52), max(0.55, 1.15factor)
    end
    (fill..., 1.0), (0.12, 0.10, 0.12), max(0.8, 2.4factor)
end

"""Return the box halfwidth or throw `ArgumentError` for an unbounded world."""
function extent(w)
    isfinite(w.halfwidth) || throw(ArgumentError("rendering requires a finite halfwidth"))
    w.halfwidth
end
