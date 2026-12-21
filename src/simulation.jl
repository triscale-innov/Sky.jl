"""Return the left endpoint of the bounding disk at pose p, used for contact order."""
left(b, p=b) = p.position.x - b.shape.radius

"""
    sweep_order!(world, h)

Sort a permutation by the left edges of swept bounding disks. During free
flight the center travels at most h ‖v‖, and rotation leaves the radius
unchanged. A small allowance covers roundoff from subdivided drifts.
Insertion sort exploits the near-sorted permutation left by the last sweep.
"""
function sweep_order!(w::World{T}, h) where {T}
    ids, reach = w.scratch.order, w.scratch.reach
    for (i, b) in pairs(w.bodies)
        r = b.shape.radius
        slack = 128eps(T) * max(abs(b.position.x), abs(b.position.y), r)
        reach[i] = r + h * norm(b.velocity) + slack
    end
    for k in 2:length(ids)
        i = ids[k]
        x = w.bodies[i].position.x - reach[i]
        j = k
        while j > 1
            prev = ids[j-1]
            x < w.bodies[prev].position.x - reach[prev] || break
            ids[j] = prev
            j -= 1
        end
        ids[j] = i
    end
    ids
end

"""
    wall(T, face)

Return the outward unit normal for wall codes −1, −2, −3, −4
(right, left, top, bottom). Codes keep the pair list homogeneous.
"""
function wall(::Type{T}, face) where {T}
    x, y = Vec2(one(T), zero(T)), Vec2(zero(T), one(T))
    (x, -x, y, -y)[-face]
end

"""
    candidates!(world, h)

Collect each possible body pair and wall once over the next h units of
free flight. Stop scanning when the next left endpoint passes the current
right endpoint. A squared distance test then prunes the remaining pairs.
Rebuild this list after an impulse before reusing it for further motion.
"""
function candidates!(w::World{T}, h) where {T}
    ids = sweep_order!(w, h)
    reach = w.scratch.reach
    queue = empty!(w.scratch.candidates)
    for k in eachindex(ids)
        i = ids[k]
        x, r = w.bodies[i].position, reach[i]
        if max(abs(x.x), abs(x.y)) + r >= w.halfwidth
            for face in -1:-1:-4
                if dot(x, wall(T, face)) + r >= w.halfwidth
                    push!(queue, Candidate(i, face))
                end
            end
        end
        for l in k+1:length(ids)
            j = ids[l]
            y = w.bodies[j].position
            y.x - reach[j] > x.x + r && break
            d = y - x
            dot(d, d) <= (r + reach[j])^2 && push!(queue, Candidate(i, j))
        end
    end
    nothing
end

"""
    resolve!(a, b, contact, oncontact)
    resolve!(a, contact, oncontact)

Apply a frictionless elastic impulse if the relative speed u along the
normal is positive. For two bodies, j = 2u / (kₐ + kᵦ), where k is the
inverse effective mass. A fixed wall contributes zero. Notify the observer
only after changing velocities. Return whether an impulse was applied.
"""
function resolve!(a, b, c::Contact, oncontact)
    p, n = c.point, c.normal
    approach = speed(a, p, n) - speed(b, p, n)
    approach <= 0 && return false
    j = 2 * approach / (inverse_mass(a, p, n) + inverse_mass(b, p, n))
    impulse!(a, p, n, -j)
    impulse!(b, p, n, j)
    oncontact(p, n)
    true
end

"""
    resolve!(a, contact, oncontact)

Reflect the normal velocity at a stationary wall with j = −2u/k when
u > 0. Return false for a separating or stationary contact.
"""
function resolve!(a, c::Contact, oncontact)
    p, n = c.point, c.normal
    approach = speed(a, p, n)
    approach <= 0 && return false
    impulse!(a, p, n, -2 * approach / inverse_mass(a, p, n))
    oncontact(p, n)
    true
end

"""Scale the penetration tolerance by the smaller radius and the precision of T."""
tolerance(a::Body{T}, b) where {T} = max(T(1e-6), 256eps(T)) * min(a.shape.radius, b.shape.radius)

"""Report new penetration exceeding tol, ignoring any depth inherited from the initial pose."""
deeper(c, old, tol) = isnothing(old) || c.depth > old.depth + tol

"""
    trial!(world, h, refine)

Predict only candidate poses at the endpoint of h. Return false on the
first excessive new penetration when refinement is enabled. Otherwise
queue the contacts for resolution. The test is geometric because a grazing
pair can already be separating at the endpoint. No callback runs here.
"""
function trial!(w::World{T}, h, refine) where {T}
    pending = empty!(w.scratch.pending)
    for pair in w.scratch.candidates
        i, j = pair.i, pair.j
        a = w.bodies[i]
        pa = predict(a, h)
        if j < 0
            n = wall(T, j)
            c = body_wall_contact(a.shape, pa, n, w.halfwidth)
            isnothing(c) && continue
            tol = tolerance(a, a)
            if refine && c.depth > tol
                old = body_wall_contact(a.shape, a, n, w.halfwidth)
                deeper(c, old, tol) && return false
            end
        else
            b = w.bodies[j]
            pb = predict(b, h)
            d = pb.position - pa.position
            dot(d, d) > (a.shape.radius + b.shape.radius)^2 && continue
            if (left(b, pb), j) < (left(a, pa), i)
                i, j = j, i
                a, b = b, a
                pa, pb = pb, pa
            end
            c = pair_contact(a.shape, b.shape, pa, pb)
            isnothing(c) && continue
            tol = tolerance(a, b)
            if refine && c.depth > tol
                old = pair_contact(a.shape, b.shape, a, b)
                deeper(c, old, tol) && return false
            end
        end
        push!(pending, Pending(Candidate(i, j), c))
    end
    true
end

"""
    contact_key(world, pair)

Order simultaneous contacts by the first disk's left edge, then its walls
in face order, then its partners from left to right. Body indices break ties.
"""
function contact_key(w::World{T}, pair) where {T}
    i, j = pair.i, pair.j
    a = w.bodies[i]
    other = j < 0 ? T(-Inf) : left(w.bodies[j])
    (left(a), i, other, abs(j))
end

"""
    commit!(world, h, oncontact)

Drift all bodies once, then apply stored contacts in a deterministic order.
Return true if a velocity changed and the swept bounds need refreshing.
"""
function commit!(w, h, oncontact::F) where {F}
    for b in w.bodies
        pose = predict(b, h)
        b.position, b.angle = pose.position, pose.angle
    end
    pending = w.scratch.pending
    if length(pending) > 1
        sort!(pending; by=hit -> contact_key(w, hit.pair), alg=Base.Sort.InsertionSort)
    end
    changed = false
    for hit in pending
        i, j = hit.pair.i, hit.pair.j
        a = w.bodies[i]
        if j < 0
            changed |= resolve!(a, hit.contact, oncontact)
        else
            changed |= resolve!(a, w.bodies[j], hit.contact, oncontact)
        end
    end
    changed
end

"""
    advance!(world, h, tail, depth, oncontact)

Integrate h by bisection. The candidate list covers h and the time left in
the parent interval (tail). Refresh it after any impulse with time remaining.
A failed trial changed no body, so both children can start without rollback.
"""
function advance!(w, h, tail, depth, oncontact::F) where {F}
    if trial!(w, h, depth < 24)
        changed = commit!(w, h, oncontact)
        changed && tail > 0 && candidates!(w, tail)
    else
        advance!(w, h / 2, tail + h / 2, depth + 1, oncontact)
        advance!(w, h / 2, tail, depth + 1, oncontact)
    end
    nothing
end

"""
    step!(world, dt; oncontact=Returns(nothing)) → world

Advance a world of rigid bodies through a finite positive interval dt.
Limit free flight to 15% of each bounding radius, then bisect trials with
excess penetration, up to 24 levels. Use smaller dt for thin or fast bodies.

The optional callback `oncontact(point, normal)` observes each applied impulse
once, including wall bounces. It must leave the world unchanged. Both arguments
are world-space vectors. A wall normal points out of the box.

# Examples
```jldoctest
julia> b = Body(Circle(1), Vec2(0, 0); velocity=Vec2(2, 0));

julia> step!(World([b]), 0.05).bodies[1].position.x
0.1
```
"""
function step!(w::World{T}, dt::Real; oncontact::F=Returns(nothing)) where {T,F}
    remaining = positive(T(dt))
    length(w.bodies) == length(w.scratch.order) || throw(ArgumentError("rebuild World after resizing"))
    while remaining > 0
        h = remaining
        for b in w.bodies
            rate = norm(b.velocity) / b.shape.radius + abs(b.spin)
            h = min(h, T(0.15) / rate)
        end
        remaining - h < remaining || throw(ArgumentError("time step cannot advance"))
        candidates!(w, h)
        advance!(w, h, zero(T), 0, oncontact)
        remaining -= h
    end
    w
end
