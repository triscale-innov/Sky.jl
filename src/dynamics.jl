"""
    Body(shape, position; velocity=zero(Vec2{T}), angle=0, spin=0, density=1)

Create a rigid body centered at `position` with uniform surface density ρ > 0.
The shape fixes precision T. Position and velocity use world axes. Measure
angle in radians and spin in radians per unit time, positive counterclockwise.

Mass m = ρA and inertia I = ρJ are fixed at construction. Treat the shape
as read-only. Nonfinite state or invalid mass properties raise `ArgumentError`.

```jldoctest
julia> b = Body(rectangle(2, 4), Vec2(0, 0); density=3);

julia> (b.mass, b.moment)
(24.0, 40.0)
```
"""
mutable struct Body{T<:AbstractFloat}
    const shape::Union{Circle{T},Polygon{T}}
    const mass::T
    const moment::T
    position::Vec2{T}
    velocity::Vec2{T}
    angle::T
    spin::T

    function Body(shape::Union{Circle{T},Polygon{T}}, position::Vec2;
                  velocity=zero(Vec2{T}), angle=0, spin=0, density=1) where {T}
        ρ = positive(T(density))
        x = Vec2(T(position.x), T(position.y))
        v = Vec2(T(velocity.x), T(velocity.y))
        all(isfinite, (x, v, T(angle), T(spin))) || throw(ArgumentError("nonfinite state"))
        new{T}(shape, positive(ρ * area(shape)), positive(ρ * moment_of_inertia(shape)),
               x, v, T(angle), T(spin))
    end
end

"""
    transformed(p, b)

Capture the polygon's pose from a body or trial pose b. Compute sin θ and
cos θ once, then let `Vertices` apply that rotation as each point is read.
"""
function transformed(p::Polygon, b)
    s, c = sincos(b.angle)
    Vertices(p.points, b.position, Vec2(c, s))
end

"""
    vertices(body)

Return a lazy vector of a polygon's world-space vertices in counterclockwise
order. It captures the current pose. Call again after stepping to see motion.
A disk has no vertices and raises `ArgumentError`.

```jldoctest
julia> b = Body(rectangle(2, 4), Vec2(3, 0); angle=π/2);

julia> first(vertices(b)) ≈ Vec2(5, -1)
true
```
"""
function vertices(b::Body)
    p = b.shape
    p isa Polygon || throw(ArgumentError("a disk has no vertices"))
    transformed(p, b)
end

"""
    Pose(position, angle)

Rigid transform at a trial endpoint. A trial never mutates the body's state.
"""
struct Pose{T}
    position::Vec2{T}
    angle::T
end
"""
    predict(b, h)

Return the free-flight pose (x + h v, θ + h ω) without moving body `b`.
"""
predict(b, h) = Pose(b.position + h * b.velocity, b.angle + h * b.spin)

"""A contact normal, in world coordinates, points from body A toward B or the wall."""
struct Contact{T}
    normal::Vec2{T}
    point::Vec2{T}
    depth::T
end

"""Body indices for a trial. A negative second index denotes one of four fixed walls."""
struct Candidate
    i::Int
    j::Int
end

"""An accepted geometry test waiting for all other tests to pass before applying impulses."""
struct Pending{T}
    pair::Candidate
    contact::Contact{T}
end

"""Reusable scratch arrays for the swept bounds, nearby pairs and simultaneous contacts."""
struct Workspace{T}
    order::Vector{Int}
    reach::Vector{T}
    candidates::Vector{Candidate}
    pending::Vector{Pending{T}}
end

"""
    Workspace(T, n)

Reserve linear storage for n bodies. Very dense configurations may grow
the pair and contact buffers on demand. Subsequent steps reuse that storage.
"""
function Workspace(::Type{T}, n) where {T}
    Workspace(collect(1:n), zeros(T, n), sizehint!(Candidate[], 4n),
              sizehint!(Pending{T}[], n))
end

"""
    World(bodies; halfwidth=Inf)

Group distinct bodies of one precision. A finite h = `halfwidth` adds
elastic walls at x = ±h and y = ±h. Every bounding radius must be below h.
The caller supplies initially separated bodies inside the enclosure.

The world retains the input vector and allocates reusable work buffers.
[`step!`](@ref) mutates the bodies in place. Construct a new world after
resizing the vector. Do not step the same world concurrently.

```jldoctest
julia> b = Body(Circle(1), Vec2(0, 0); velocity=Vec2(2, 0));

julia> w = World([b]; halfwidth=2);

julia> step!(w, 0.75);

julia> b.velocity ≈ Vec2(-2, 0)
true
```
"""
struct World{T<:AbstractFloat}
    bodies::Vector{Body{T}}
    halfwidth::T
    scratch::Workspace{T}
    function World(bodies::Vector{Body{T}}; halfwidth=Inf) where {T}
        h = T(halfwidth)
        h > 0 || throw(ArgumentError("halfwidth must be positive"))
        for b in bodies
            b.shape.radius < h || throw(ArgumentError("body too large for enclosure"))
        end
        new{T}(bodies, h, Workspace(T, length(bodies)))
    end
end

"""
    kinetic_energy(body)

Compute translational plus rotational energy E = (m ‖v‖² + I ω²)/2.
For an isolated elastic impact the individual energies may change.
"""
kinetic_energy(b::Body) = (b.mass * dot(b.velocity, b.velocity) + b.moment * b.spin^2) / 2
"""
    kinetic_energy(world)

Sum body energies in the world's precision. Elastic walls preserve the total
up to roundoff. An empty world has zero energy.

```jldoctest
julia> w = random_sky(Xoshiro(42), 16);

julia> initial = kinetic_energy(w);

julia> kinetic_energy(step!(w, 0.05)) ≈ initial
true
```
"""
kinetic_energy(w::World{T}) where {T} = sum(kinetic_energy, w.bodies; init=zero(T))

"""
    momentum(body)

Return linear momentum p = m v as a world-space [`Vec2`](@ref).
"""
momentum(b::Body) = b.mass * b.velocity
"""
    momentum(world)

Return Σ mᵢ vᵢ. Pair impulses cancel. An impulse from a wall changes the sum.
"""
momentum(w::World{T}) where {T} = sum(momentum, w.bodies; init=zero(Vec2{T}))

"""
    angular_momentum(body)

Compute the signed angular momentum x × (m v) + I ω about the world origin.
The first term describes orbital motion and the second describes spin.
"""
angular_momentum(b::Body) = cross2(b.position, momentum(b)) + b.moment * b.spin
"""
    angular_momentum(world)

Sum angular momenta about the origin. Internal impulses at a common point
preserve this scalar. A wall may exert a torque.
"""
angular_momentum(w::World{T}) where {T} = sum(angular_momentum, w.bodies; init=zero(T))

# At a contact, rotation contributes to the normal velocity and effective mass.
"""
    lever(b, p, n)

Return the signed moment arm ℓ = (p − x) × n for a force along the unit
normal n at point p. A central impulse has ℓ = 0.
"""
lever(b, p, n) = cross2(p - b.position, n)
"""
    speed(b, p, n)

Project the velocity of the material point p onto n. Rotation contributes
ωℓ, so a body with a stationary center can still approach a wall.
"""
speed(b, p, n) = dot(b.velocity, n) + b.spin * lever(b, p, n)
"""
    inverse_mass(b, p, n)

Return k = 1/m + ℓ²/I. Applying impulse j n changes the contact point's
normal speed by j k, including the contribution from rotation.
"""
inverse_mass(b, p, n) = inv(b.mass) + lever(b, p, n)^2 / b.moment

"""
    impulse!(b, p, n, j)

Apply the signed impulse j n at p, adding j n/m to linear velocity and
jℓ/I to spin. Leave position and angle unchanged. Return `nothing`.
"""
function impulse!(b, p, n, j)
    b.velocity += (j / b.mass) * n
    b.spin += j * lever(b, p, n) / b.moment
    nothing
end
