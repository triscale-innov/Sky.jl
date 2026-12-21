module SkyMakieExt

using Sky
import Makie as M

"""Collect the current polygon vertices in the precision used by Makie."""
outline(b) = M.Polygon([M.Point2f(v.x, v.y) for v in vertices(b)])

"""
    draw!(ax::Axis, world)

Group bodies with the same stroke into a single plot. Return the observable
whose updates recompute vertex positions and fill colors for both groups.
"""
function Sky.draw!(ax::M.Axis, w::World)
    h = Sky.extent(w)
    n = length(w.bodies)
    tick = M.Observable(0)
    for shape in (Circle, Polygon)
        bodies = filter(b -> b.shape isa shape, w.bodies)
        isempty(bodies) && continue
        _, stroke, width = Sky.style(first(bodies), h, n)
        colors = M.lift(_ -> [M.RGBAf(first(Sky.style(b, h, n))...) for b in bodies], tick)
        style = (; color=colors, strokecolor=M.RGBf(stroke...), strokewidth=width)
        if shape === Circle
            # One marker per disk. Only its center and fill change over time.
            sizes = Float32[2 * b.shape.radius for b in bodies]
            centers = M.lift(_ -> [M.Point2f(b.position.x, b.position.y) for b in bodies], tick)
            M.scatter!(ax, centers; marker=:circle, markerspace=:data, markersize=sizes, style...)
        else
            outlines = M.lift(_ -> outline.(bodies), tick)
            M.poly!(ax, outlines; style...)
        end
    end
    tick
end

"""Build an equal-scale figure and return it together with its update signal."""
function canvas(w, size)
    h = Sky.extent(w)
    fig = M.Figure(; size)
    ax = M.Axis(fig[1, 1]; aspect=M.DataAspect(), limits=(-h, h, -h, h))
    M.hidedecorations!(ax)
    fig, Sky.draw!(ax, w)
end

"""Return the figure for the initial pose of the bounded world w."""
Sky.skyplot(w::World; size=(600, 600)) = first(canvas(w, size))

"""Render the initial frame, then advance once per frame using a shared update
callback for screen playback and file recording. Return the figure."""
function Sky.animate(w::World; dt=0.05, fps=30, frames=180, file=nothing, size=(600, 600))
    fps > 0 && frames > 0 || throw(ArgumentError("fps and frames must be positive"))
    fig, tick = canvas(w, size)
    # Frame one shows the supplied state. All later frames advance exactly once.
    update = function (i)
        if i > 1
            step!(w, dt)
            tick[] = i
        end
    end
    if isnothing(file)
        display(fig)
        for i in 1:frames
            update(i)
            sleep(1 / fps)
        end
    else
        M.record(update, fig, file, 1:frames; framerate=fps)
    end
    fig
end

end
