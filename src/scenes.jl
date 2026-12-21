"""
    random_shape(rng, r)

Sample a disk with probability ½ or a rectangle, regular polygon or irregular
polygon with probability ⅙ each. The last two have 3 to 7 sides. Jittering
angles by less than one sector keeps the points in cyclic order. After
recentering, the bounding radius of an irregular polygon may exceed r.
"""
function random_shape(rng, r::T) where {T}
    kind = rand(rng, 1:6)
    kind <= 3 && return Circle(r)
    kind == 4 && return rectangle(T(1.25) * r, T(1.5) * r)
    n = rand(rng, 3:7)
    kind == 5 && return regular_polygon(n, r)
    points = Vec2{T}[]
    for i in 1:n
        angle = T(2π) * (i + T(0.35) * rand(rng, T)) / n
        push!(points, r * Vec2(cos(angle), sin(angle)))
    end
    Polygon(points)
end

"""
    box_radius(T, n)

Return the default halfwidth in precision T. Keep the original box through
100 bodies, then grow its area in proportion to the population. For n ≥ 100
the number density is n/(4h²) = ¼.
"""
box_radius(::Type{T}, n) where {T} = sqrt(T(max(100, n)))

"""
    scene_scale(h, n)

Return the length scale for body sizes, speeds and color normalization.
For a default box this is 10. An explicit halfwidth rescales all lengths
by the same factor, preserving the expected area fraction.
"""
scene_scale(h::T, n) where {T} = n <= 100 ? h : T(10) * (h / box_radius(T, n))

"""
    random_sky([rng], n; halfwidth=√max(100, n), max_attempts=1000) → World

Place n bodies with disjoint bounding disks inside [−h, h]², where h is
`halfwidth`. The default box grows above 100 bodies, keeping the distributions
of radii and velocities fixed. Supply a halfwidth to fit any population
into a specified box. Its floating-point type sets the precision.
Pass an explicit generator to repeat a scene within a Julia version.

Throw `ArgumentError` for negative counts, invalid h or a body that cannot
be placed in `max_attempts` draws. Reduce n if the box is crowded.

```jldoctest
julia> w = random_sky(Xoshiro(42), 8; halfwidth=10f0);

julia> (length(w.bodies), typeof(w.halfwidth))
(8, Float32)

julia> random_sky(Xoshiro(42), 400).halfwidth
20.0
```
"""
function random_sky(rng::AbstractRNG, n::Integer;
                    halfwidth=box_radius(Float64, n), max_attempts=1000)
    n >= 0 || throw(ArgumentError("negative body count"))
    h = positive(float(halfwidth))
    place_bodies(rng, n, h, scene_scale(h, n), max_attempts)
end

"""Use the task's default random generator for `random_sky(n; kwargs...)`."""
random_sky(n::Integer; kwargs...) = random_sky(default_rng(), n; kwargs...)

"""
    place_bodies(rng, n, h, scale, max_attempts)

Use rejection sampling in a box of halfwidth h. Keep each shape fixed
while retrying positions. Separating scale from h lets benchmarks vary
box area at constant body size and speed.
"""
function place_bodies(rng, n, h::T, scale::T, max_attempts) where {T}
    bodies = Body{T}[]
    signed = () -> 2 * rand(rng, T) - one(T)
    for i in 1:n
        r = scale * (T(0.04) + T(0.035) * rand(rng, T))
        shape = random_shape(rng, r)
        for _ in 1:max_attempts
            x = (h - shape.radius) * Vec2(signed(), signed())
            if all(b -> norm(b.position - x) > b.shape.radius + shape.radius, bodies)
                v = (scale / 10) * Vec2(signed(), signed())
                push!(bodies, Body(shape, x; velocity=v, angle=T(π)*signed(), spin=signed()))
                break
            end
        end
        length(bodies) == i || throw(ArgumentError("could not place bodies, reduce the count"))
    end
    World(bodies; halfwidth=h)
end
