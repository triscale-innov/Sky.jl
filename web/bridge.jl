using Sky
using Random: Xoshiro

# The browser owns one simulation per WebAssembly instance.
const world = Ref(World(Body{T}[]; halfwidth=T(10)))

# Retain only the most recent step. JS controls how long a normal stays visible.
const hits = Tuple{Vec2{T},Vec2{T}}[]
"""Append one accepted world-space point and unit normal to the current step's buffer."""
record_hit(p, n) = push!(hits, (p, n))
"""Read the x coordinate of contact point i from the last step, indexed from one."""
hit_x(i) = Float64(hits[Int(i)][1].x)
"""Read the y coordinate of contact point i from the last step, indexed from one."""
hit_y(i) = Float64(hits[Int(i)][1].y)
"""Read the x coordinate of unit normal i from the last step, indexed from one."""
normal_x(i) = Float64(hits[Int(i)][2].x)
"""Read the y coordinate of unit normal i from the last step, indexed from one."""
normal_y(i) = Float64(hits[Int(i)][2].y)

"""
    reset_scene(n, seed)

Replace the simulation with n bodies using the module's precision.
Return the count on success, or zero without changing the scene for n ∉ 1:2000.
"""
function reset_scene(n::Int32, seed::Int32)
    1 <= n <= 2000 || return Int32(0)
    empty!(hits)
    world[] = random_sky(Xoshiro(Int(seed)), Int(n); halfwidth=Sky.box_radius(T, Int(n)))
    n
end

"""
    advance(dt)

Clear previous hits, advance by dt in the module's precision and return
the number of new impulses as an Int32. Read their data before advancing again.
"""
function advance(dt::Float64)
    empty!(hits)
    step!(world[], T(dt); oncontact=record_hit)
    Int32(length(hits))
end

"""Read the actual box halfwidth so Canvas fits the whole scene at every population."""
halfwidth() = Float64(world[].halfwidth)

"""Return the total kinetic energy converted to the browser's Float64 number type."""
energy() = Float64(kinetic_energy(world[]))
"""Look up body i using Julia's one-based indexing in the current instance."""
body(i) = world[].bodies[Int(i)]
"""Read the center x coordinate of body i as a Float64."""
position_x(i) = Float64(body(i).position.x)
"""Read the center y coordinate of body i as a Float64."""
position_y(i) = Float64(body(i).position.y)
"""Read the angle in radians of body i as a Float64."""
orientation(i) = Float64(body(i).angle)
"""Read the bounding disk radius of body i as a Float64."""
radius(i) = Float64(body(i).shape.radius)
"""Read kinetic energy per unit mass of body i as a Float64."""
heat(i) = Float64(kinetic_energy(body(i)) / body(i).mass)
"""Return the polygon vertex count or zero to signal an exact disk to Canvas."""
function sides(i)
    p = body(i).shape
    p isa Circle ? Int32(0) : Int32(length(p.points))
end
"""Read local x of vertex j on polygon i. Both indices start at one."""
local_x(i, j) = Float64((body(i).shape::Polygon{T}).points[Int(j)].x)
"""Read local y of vertex j on polygon i. Both indices start at one."""
local_y(i, j) = Float64((body(i).shape::Polygon{T}).points[Int(j)].y)

const exports = [
    (reset_scene, (Int32, Int32)), (advance, (Float64,)), (energy, ()), (halfwidth, ()),
    (hit_x, (Int32,)), (hit_y, (Int32,)), (normal_x, (Int32,)), (normal_y, (Int32,)),
    (position_x, (Int32,)), (position_y, (Int32,)), (orientation, (Int32,)),
    (radius, (Int32,)), (heat, (Int32,)), (sides, (Int32,)),
    (local_x, (Int32, Int32)), (local_y, (Int32, Int32)),
]
