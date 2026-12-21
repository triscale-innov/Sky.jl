"""
    Vec2(x, y)

An immutable planar vector with a shared floating-point component type.
Use `Vec2(1f0, 0f0)` for single precision. Two machine integers give
`Vec2{Float64}`. Supports arithmetic, `dot`, `norm` and `≈`.
"""
struct Vec2{T<:AbstractFloat}
    x::T
    y::T
end

"""Convert real coordinates to floating point and promote them to a common type."""
Vec2(x::Real, y::Real) = Vec2(promote(float(x), float(y))...)
"""Return the additive identity (0, 0) in the requested precision."""
Base.zero(::Type{Vec2{T}}) where {T} = Vec2(zero(T), zero(T))
"""Add two vectors component by component."""
Base.:+(a::Vec2, b::Vec2) = Vec2(a.x + b.x, a.y + b.y)
"""Subtract b from a, giving the displacement from b to a."""
Base.:-(a::Vec2, b::Vec2) = Vec2(a.x - b.x, a.y - b.y)
"""Reverse direction while preserving length."""
Base.:-(a::Vec2) = Vec2(-a.x, -a.y)
"""Scale both coordinates by the real factor k."""
Base.:*(k::Real, v::Vec2) = Vec2(k * v.x, k * v.y)
"""Right multiplication by a scalar gives the same vector as `k * v`."""
Base.:*(v::Vec2, k::Real) = k * v
"""Divide each coordinate by k. Use `v / norm(v)` to normalize a nonzero vector."""
Base.:/(v::Vec2, k::Real) = Vec2(v.x / k, v.y / k)
"""Return true if both coordinates are finite."""
Base.isfinite(v::Vec2) = isfinite(v.x) && isfinite(v.y)

"""Compare coordinates numerically, so signed zeros denote the same point."""
Base.:(==)(a::Vec2, b::Vec2) = a.x == b.x && a.y == b.y

"""Use scalar key equality, preserving signed zeros and matching NaN keys."""
Base.isequal(a::Vec2, b::Vec2) = isequal(a.x, b.x) && isequal(a.y, b.y)

"""Combine both component hashes in coordinate order for use in sets and dictionaries."""
Base.hash(v::Vec2, h::UInt) = hash(v.y, hash(v.x, h))

"""
    isapprox(a::Vec2, b::Vec2; atol=0, rtol)

Test ‖a − b‖ ≤ max(atol, rtol max(‖a‖, ‖b‖)). Use a positive absolute
tolerance near zero. This sets the default relative tolerance to zero.
"""
function Base.isapprox(a::Vec2{T}, b::Vec2{S}; atol=0,
                       rtol=atol > 0 ? 0 : sqrt(eps(promote_type(T, S)))) where {T,S}
    a == b || norm(a - b) <= max(atol, rtol * max(norm(a), norm(b)))
end
"""Return the Euclidean scalar product aₓ bₓ + aᵧ bᵧ."""
LinearAlgebra.dot(a::Vec2, b::Vec2) = a.x * b.x + a.y * b.y
"""Return the Euclidean length √(v ⋅ v)."""
LinearAlgebra.norm(v::Vec2) = sqrt(dot(v, v))
"""
    cross2(a, b)

Return aₓ bᵧ − aᵧ bₓ, the signed area of the parallelogram spanned by a
and b. A positive value means b lies to the left of the directed line a.
"""
cross2(a::Vec2, b::Vec2) = a.x * b.y - a.y * b.x
"""Rotate v counterclockwise by π/2, mapping (x, y) to (−y, x)."""
perp(v::Vec2) = Vec2(-v.y, v.x)

"""Return x if finite and strictly positive, otherwise throw `ArgumentError`."""
function positive(x)
    isfinite(x) && x > 0 || throw(ArgumentError("expected a finite positive value"))
    x
end

"""
    Circle(r)

A uniform disk of finite radius r > 0 centered at the body origin.
The radius determines its floating-point precision. Invalid radii raise
`ArgumentError`.
"""
struct Circle{T<:AbstractFloat}
    radius::T
    Circle(r::T) where {T<:AbstractFloat} = new{T}(positive(r))
end
"""Convert a real radius to floating point before checking its range."""
Circle(r::Real) = Circle(float(r))

"""
    Polygon(points)

Build a strictly convex, uniform polygon from at least three consecutive
`Vec2` vertices in either winding order. Omit the repeated closing vertex.
Nonfinite, repeated, collinear or nonconvex input raises `ArgumentError`.

The constructor copies the points, normalizes winding to counterclockwise
and moves the centroid to (0, 0). Treat the resulting vertices as read-only
because area, inertia and bounding radius are cached.

```jldoctest
julia> p = Polygon([Vec2(1, 1), Vec2(1, 4), Vec2(5, 1)]);

julia> area(p)
6.0
```
"""
struct Polygon{T<:AbstractFloat}
    points::Vector{Vec2{T}}
    radius::T
    area::T
    inertia::T

    function Polygon(points::AbstractVector{Vec2{T}}) where {T}
        length(points) >= 3 || throw(ArgumentError("a polygon needs at least three vertices"))
        all(isfinite, points) || throw(ArgumentError("nonfinite vertex"))
        # Work near the origin to avoid cancellation for translated input.
        p = [v - first(points) for v in points]
        cross2(p[2], p[3]) < 0 && reverse!(p)
        twice_area = zero(T)
        moment = zero(Vec2{T})
        for (a, b) in edges(p)
            # Every other vertex must lie strictly to the left of this edge.
            a != b || throw(ArgumentError("zero-length edge"))
            for v in p
                if v != a && v != b && cross2(b - a, v - a) <= 0
                    throw(ArgumentError("vertices must form a strictly convex polygon"))
                end
            end
            weight = cross2(a, b)
            twice_area += weight
            moment += weight * (a + b)
        end
        length(unique(p)) == length(p) || throw(ArgumentError("repeated vertex"))
        centroid = moment / (3 * positive(twice_area))
        for i in eachindex(p)
            p[i] -= centroid
        end
        polar = zero(T)
        for (a, b) in edges(p)
            polar += cross2(a, b) * (dot(a, a) + dot(a, b) + dot(b, b))
        end
        new{T}(p, maximum(norm, p), twice_area / 2, positive(polar / 12))
    end
end

"""Iterate over consecutive vertex pairs, including the closing edge, without copying p."""
edges(p) = ((p[i], p[i == lastindex(p) ? firstindex(p) : i + 1]) for i in eachindex(p))

"""
    rectangle(width, height) → Polygon

Return an axis-aligned rectangle centered at (0, 0). Both dimensions are
full lengths and must be finite and positive. Rotate it via the body angle.

```jldoctest
julia> r = rectangle(4, 6);

julia> (area(r), moment_of_inertia(r))
(24.0, 104.0)
```
"""
function rectangle(width::Real, height::Real)
    x, y = promote(float(positive(width)) / 2, float(positive(height)) / 2)
    Polygon([Vec2(-x, -y), Vec2(x, -y), Vec2(x, y), Vec2(-x, y)])
end

"""
    regular_polygon(n, r) → Polygon

Place n ≥ 3 vertices on a circle of radius r > 0, starting at (r, 0)
and advancing counterclockwise in increments of 2π/n. The radius is
measured to a vertex.

```jldoctest
julia> hexagon = regular_polygon(6, 2.0);

julia> area(hexagon) ≈ 6sqrt(3)
true
```
"""
function regular_polygon(n::Integer, r::Real)
    n >= 3 || throw(ArgumentError("expected at least three sides"))
    radius = float(positive(r))
    T = typeof(radius)
    Polygon([radius * Vec2(cospi(T(2i) / n), sinpi(T(2i) / n)) for i in 0:n-1])
end

"""
    area(shape)

Return the surface area in squared length units. A disk has area πr².
See also [`moment_of_inertia`](@ref).
"""
area(c::Circle{T}) where {T} = T(π) * c.radius^2
"""Read the polygon area computed once from the signed edge sum."""
area(p::Polygon) = p.area

"""
    moment_of_inertia(shape)

Return the polar moment about the centroid for unit surface density.
For a disk it is πr⁴/2. Multiply by density to obtain the body's inertia.
"""
moment_of_inertia(c::Circle) = area(c) * c.radius^2 / 2
"""Read the cached integral of ‖x‖² over the centered polygon."""
moment_of_inertia(p::Polygon) = p.inertia

# A lightweight view computes transformed vertices on demand.
"""
    Vertices(localpoints, center, axis)

Read-only view of local points under a rigid transform. The vector axis
is the rotated unit x axis. Computing each vertex on demand avoids a
temporary array during contact detection.
"""
struct Vertices{T} <: AbstractVector{Vec2{T}}
    localpoints::Vector{Vec2{T}}
    center::Vec2{T}
    axis::Vec2{T}
end
"""Return the one-dimensional size of the underlying vertex list."""
Base.size(v::Vertices) = size(v.localpoints)
"""Map local point (x, y) to center + x axis + y perp(axis) in world coordinates."""
function Base.getindex(v::Vertices, i::Int)
    p = v.localpoints[i]
    v.center + p.x * v.axis + p.y * perp(v.axis)
end
