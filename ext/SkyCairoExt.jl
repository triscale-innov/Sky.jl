module SkyCairoExt

using Sky
import Cairo as C

"""Append one full circular arc in world coordinates to the current Cairo path."""
function path(ctx, c::Circle, b)
    C.arc(ctx, b.position.x, b.position.y, c.radius, 0, 2π)
end

"""Trace the polygon in boundary order and close the path before filling it."""
function path(ctx, ::Polygon, b)
    points = vertices(b)
    C.move_to(ctx, first(points).x, first(points).y)
    for i in 2:length(points)
        p = points[i]
        C.line_to(ctx, p.x, p.y)
    end
    C.close_path(ctx)
end

"""
    draw!(ctx::CairoContext, world)

Paint a white background, the bodies and the box. Flip y to keep positive
rotation counterclockwise. Restore the graphics state and return ctx.
"""
function Sky.draw!(ctx::C.CairoContext, w::World)
    h = Sky.extent(w)
    width, height = C.width(ctx), C.height(ctx)
    side = min(width, height)
    scale = 0.94 * side / (2h)
    C.save(ctx)
    try
        C.set_source_rgb(ctx, 1, 1, 1)
        C.paint(ctx)
        C.translate(ctx, width / 2, height / 2)
        C.scale(ctx, scale, -scale)
        C.new_path(ctx)
        for b in w.bodies
            fill, stroke, weight = Sky.style(b, h, length(w.bodies))
            path(ctx, b.shape, b)
            C.set_source_rgba(ctx, fill...)
            C.fill_preserve(ctx)
            C.set_source_rgb(ctx, stroke...)
            C.set_line_width(ctx, weight * side / 600)
            C.stroke(ctx)
        end
        C.rectangle(ctx, -h, -h, 2h, 2h)
        C.set_source_rgb(ctx, 0.12, 0.10, 0.12)
        C.set_line_width(ctx, side / 300)
        C.stroke(ctx)
    finally
        C.restore(ctx)
    end
    ctx
end

end
