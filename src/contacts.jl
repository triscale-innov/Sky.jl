"""World-space disk used by contact queries at current or predicted poses."""
struct Disk{T}
    center::Vec2{T}
    radius::T
end

"""Place the disk at the pose's center. Rotation leaves its boundary unchanged."""
geometry(c::Circle, b) = Disk(b.position, c.radius)
"""Return a lazy view of polygon vertices at the requested pose."""
geometry(p::Polygon, b) = transformed(p, b)
"""Return the collision geometry at the body's current pose."""
geometry(b::Body) = geometry(b.shape, b)

"""
    contact(a::Disk, b::Disk)

Return `nothing` if ‖b − a‖ > rₐ + rᵦ. Otherwise place the contact on
the first disk along the center line. Tangency has depth zero. Coincident
centers use the positive x axis as an arbitrary fallback.
"""
function contact(a::Disk{T}, b::Disk{T}) where {T}
    d = b.center - a.center
    r = a.radius + b.radius
    dot(d, d) > r^2 && return nothing
    distance = norm(d)
    n = iszero(distance) ? Vec2(one(T), zero(T)) : d / distance
    Contact(n, a.center + a.radius * n, r - distance)
end

# The nearest point on a convex polygon is either on an edge or at a vertex.
"""
    contact(a::Disk, b::Vertices)

Find the closest point on any edge by clamping the scalar projection to
[0, 1]. Return `nothing` for separation. A center inside the polygon gives
a negative signed distance d, hence a depth r − d greater than r. A center
exactly on the boundary gives no unique direction and raises `ArgumentError`.
"""
function contact(a::Disk{T}, b::Vertices{T}) where {T}
    closest = first(b)
    best = T(Inf)
    inside = true
    for (p, q) in edges(b)
        edge = q - p
        d = a.center - p
        inside &= cross2(edge, d) >= 0
        t = clamp(dot(d, edge) / dot(edge, edge), zero(T), one(T))
        point = p + t * edge
        delta = point - a.center
        dist2 = dot(delta, delta)
        if dist2 < best
            closest, best = point, dist2
        end
    end
    !inside && best > a.radius^2 && return nothing
    distance = sqrt(best)
    iszero(distance) && throw(ArgumentError("disk center on polygon boundary"))
    signed = inside ? -distance : distance
    Contact((closest - a.center) / signed, closest, a.radius - signed)
end

"""
    contact(a::Vertices, b::Disk)

Reuse the disk–polygon test with the arguments reversed. Flip only the
normal to preserve the direction from the first body to the second.
"""
function contact(a::Vertices, b::Disk)
    c = contact(b, a)
    isnothing(c) ? nothing : Contact(-c.normal, c.point, c.depth)
end

# Separating axis test. Each CCW edge gives one outward normal.
"""
    face_axis(a, b)

Test all outward face normals of polygon a against b. A strictly positive
minimum signed distance separates the polygons and returns `nothing`.
Otherwise return the least depth and its unit normal. Also test b's faces
before concluding that the shapes intersect.
"""
function face_axis(a::Vertices{T}, b::Vertices{T}) where {T}
    depth = T(Inf)
    normal = zero(Vec2{T})
    for (p, q) in edges(a)
        edge = q - p
        n = -perp(edge) / norm(edge)
        low = minimum(v -> dot(v - p, n), b)
        low > 0 && return nothing
        if -low < depth
            depth, normal = -low, n
        end
    end
    depth, normal
end

# The support feature is an interval along the tangent, possibly a point.
"""
    feature(a, n, t)

Return the maximum projection along n and the span of the supporting
vertices along tangent t. Group nearly tied projections within
16 ε max(1, |high|) so that a flat face survives rotation roundoff.
"""
function feature(a::Vertices{T}, n, t) where {T}
    high = maximum(v -> dot(v, n), a)
    tol = 16 * eps(T) * max(one(T), abs(high))
    lo, hi = T(Inf), -T(Inf)
    for v in a
        if dot(v, n) >= high - tol
            u = dot(v, t)
            lo, hi = min(lo, u), max(hi, u)
        end
    end
    high, lo, hi
end

"""
    support(a::Vertices, n)

Return the extreme vertex or midpoint of the extreme edge along unit
normal n. Using the midpoint avoids a spurious torque on a centered face.
"""
function support(a::Vertices, n)
    t = perp(n)
    high, lo, hi = feature(a, n, t)
    high * n + ((lo + hi) / 2) * t
end

"""
    contact(a::Vertices, b::Vertices)

Test face axes in both directions. Return `nothing` on separation or one
contact on the shallowest axis. Along the tangent, take the midpoint of
the overlapping support spans. Disjoint spans give the midpoint of the gap.
"""
function contact(a::Vertices, b::Vertices)
    ab = face_axis(a, b)
    isnothing(ab) && return nothing
    ba = face_axis(b, a)
    isnothing(ba) && return nothing
    depth, n = ab[1] <= ba[1] ? ab : (ba[1], -ba[2])
    # Clip the incident support point to the reference face. For parallel
    # faces use the midpoint of the common interval along the tangent.
    t = perp(n)
    ha, la, ra = feature(a, n, t)
    hb, lb, rb = feature(b, -n, t)
    tangent = (max(la, lb) + min(ra, rb)) / 2
    point = ((ha - hb) / 2) * n + tangent * t
    Contact(n, point, depth)
end

"""Return the point center + r n on the disk for a unit direction n."""
support(a::Disk, n) = a.center + a.radius * n

"""
    wall_contact(a, n, h)

Test shape a against the half-plane x ⋅ n ≤ h. Return `nothing` for a
strictly interior shape, otherwise report its support point p and the
penetration p ⋅ n − h.
"""
function wall_contact(a, n, h)
    p = support(a, n)
    depth = dot(p, n) - h
    depth < 0 ? nothing : Contact(n, p, depth)
end

"""
    pair_contact(sa, sb, a, b)

Dispatch on both shapes before building world geometry at poses a and b.
The poses may be either bodies or predicted transforms.
"""
pair_contact(sa, sb, a, b) = contact(geometry(sa, a), geometry(sb, b))
"""Test shape sa at pose a against the fixed wall with outward normal n and offset h."""
body_wall_contact(sa, a, n, h) = wall_contact(geometry(sa, a), n, h)
