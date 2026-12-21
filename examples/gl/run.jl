using Sky, Random
import GLMakie as GL

"""
    live_sky(n; fps=60, seed=42)

Build a bounded world of n bodies and a GLMakie figure. Advance by 1/fps
on each regular render tick. A slow renderer slows playback while keeping
the integration step fixed. Return the figure and its frame counter.
"""
function live_sky(n; fps=60, seed=42)
    n > 0 && fps > 0 || throw(ArgumentError("body count and fps must be positive"))
    w = random_sky(Xoshiro(seed), n)
    h = w.halfwidth
    GL.activate!(; render_on_demand=false, vsync=false, framerate=fps)
    fig = GL.Figure(size=(800, 800))
    ax = GL.Axis(fig[1, 1]; aspect=GL.DataAspect(), limits=(-h, h, -h, h))
    GL.hidedecorations!(ax)
    frame = draw!(ax, w)
    GL.on(GL.events(fig).tick) do tick
        if tick.state == GL.Makie.RegularRenderTick
            step!(w, 1 / fps)
            frame[] += 1
        end
        return
    end
    fig, frame
end

if abspath(PROGRAM_FILE) == @__FILE__
    n = isempty(ARGS) ? 1000 : parse(Int, only(ARGS))
    fig, _ = live_sky(n)
    wait(display(fig))
end
