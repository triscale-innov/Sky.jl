# From vertices to impacts

A disk moving right hits a block above its center. The block starts rotating
clockwise. To predict that sign, we need three things from the geometry,
the center of mass, the point of contact and a normal. The time integrator
decides when to use them. The impulse law determines the new velocities.

## Coordinates and representation

Use consistent units of length, time and mass. Angles are in radians.
Positive rotation is counterclockwise. For vectors a and b, define

- a ⋅ b = aₓ bₓ + aᵧ bᵧ, the scalar product.
- a × b = aₓ bᵧ − aᵧ bₓ, positive for a left turn.
- perp(a) = (−aᵧ, aₓ), so perp(a) ⋅ b = a × b.

[Vec2 and the shapes](../src/geometry.jl) share a floating-point type T.
A [Body](../src/dynamics.jl) holds a small union of two possible shapes,
`Circle{T}` and `Polygon{T}`. This keeps `Vector{Body{T}}` concrete even
for a mixed scene. Multiple dispatch selects the geometric test for each
combination. A rectangle follows the same path as any other polygon.

## Mass properties

A uniform disk has area A = πr² and unit-density polar moment J = πr⁴/2.
Integrating a thin ring of radius s gives dA = 2πs ds and dJ = s² dA.

For a polygon, supply the vertices in boundary order, without repeating
the first one. Subtract the first point before computing cross products.
This keeps the operands small when the original coordinates are far from
the origin. Reverse clockwise input, then check every directed edge a → b.
Each other vertex v must satisfy (b − a) × (v − a) > 0. This stricter test
also excludes star-shaped traversals that pass a local turning test.
Reject duplicate vertices and zero-length edges. Validation costs O(m²)
once for m vertices.

### Integrate a fan of triangles

Join each edge to the origin and use its signed triangle area d/2,
where d = a × b. Include the last edge back to the first point.
The centroid of each triangle is (a + b)/3. The area-weighted average gives

```text
A = Σ d / 2
c = Σ d (a + b) / (6A)
```

Subtract c from every vertex. Recompute d with these centered vertices.
On the triangle with vertices 0, a and b, the average of ‖x‖² is
(a ⋅ a + a ⋅ b + b ⋅ b)/6. Multiplying by the triangle area gives

```text
J = Σ d (a ⋅ a + a ⋅ b + b ⋅ b) / 12
R = max ‖a‖
m = ρ A
I = ρ J
```

Here ρ is surface density. R encloses the polygon for every orientation.
For `rectangle(4, 6)` at density one, m = 24 and I = 24(4² + 6²)/12 = 104.
The [analytical tests](../test/runtests.jl) also check a translated triangle
in both winding orders. Cached properties require the shape to stay fixed.

### Rotate a vertex

Let e = (cos θ, sin θ) and x be the body center. The local point (u, v)
becomes x + u e + v perp(e). The `Vertices` view stores x and e once per
pose and implements `size` and `getindex`. Iteration and reductions then
work without materializing a fresh array. A saved view keeps its original
pose even after the body moves.

## Generate a scene

[Scene placement](../src/scenes.jl) uses a default halfwidth H₀ = √max(100, N).
The first 100 bodies fit in a square of side 20. Above 100, the box area
is 4N, keeping number density at ¼. For example, 400 bodies use a square
of side 40. The default sizes and speeds are unchanged. Drawing the whole
box in the same window makes the bodies look smaller.

To use a particular halfwidth H, set the length scale L = 10 H/H₀. A
400-body scene fitted into H = 10 then has half the radii and half the
speeds of the default scene. Angular speeds stay unchanged. This preserves
the expected occupied fraction and travel per radius. The Julia API has
no fixed upper limit. The browser and native CSV interfaces accept 1 to
2000 bodies.

Draw a nominal radius between 0.04L and 0.075L. Three of six outcomes produce
disks. The remaining outcomes produce a rectangle, a regular polygon or
an irregular polygon. For the latter two, choose 3 to 7 vertices. Irregular
vertices sit on a circle with an angular perturbation of at most 35% of a
sector. Their order is preserved and the polygon stays strictly convex.

For each shape, use its actual centered radius R. Draw a center uniformly
in [−H + R, H − R]². Reject it if any earlier center is within R + Rᵢ.
Retry the position with the same shape. This sufficient condition leaves
some usable space empty. Crowded scenes can exhaust `max_attempts`.
With bounded retries the work grows at most quadratically in body count.

After placement, draw velocity components in [−L/10, L/10), angle in
[−π, π) and spin in [−1, 1). A seeded `Xoshiro` repeats the sequence
for the same code, precision and Julia version. Drawing in Float32 and
Float64 can produce different scenes.

## One step, three time scales

In [simulation.jl](../src/simulation.jl), dt is the requested duration.
A coarse interval h limits travel. Smaller intervals locate a collision
by bisection. All bodies share the same physical time.

```text
while time remains in dt
    choose h from the current velocities
    collect possible contacts over h
    advance(h, tail = 0, depth = 0)
    subtract h from the remaining time

advance(h, tail, depth)
    predict contacts at the end of h
    if penetration grew too much and depth < 24
        advance(h/2, tail + h/2, depth + 1)
        advance(h/2, tail,       depth + 1)
    else
        move every body by h
        resolve the saved contacts in order
        if a velocity changed and tail > 0
            refresh possible contacts over tail
```

### Limit free flight

Between impacts, x′ = x + h v and θ′ = θ + h ω. A point within radius
R travels at most h(‖v‖ + R|ω|). Start with the remaining duration and
take the minimum of 0.15 / (‖v‖/R + |ω|) over the bodies. A stationary
body imposes no limit. This estimate uses velocities at the start of the
coarse interval. An impulse inside the interval may change them.

### Prune pairs with swept disks

During free flight every point of a body stays inside a disk centered
at the **initial** position with radius S = R + h ‖v‖ + δ. Rotation is
already covered by R. The allowance δ = 128 ε max(|x|, |y|, R), with
ε = eps(T), cushions accumulated rounding in subdivided drifts.

1. Sort body indices by x − S. Insertion sort reuses the previous order
   without rearranging bodies. Its cost is O(N + K) for K inversions.
2. Scan right from each disk. Stop as soon as the next left endpoint
   exceeds the current right endpoint. All later intervals start farther away.
3. Keep a pair only if ‖xᵢ − xⱼ‖² ≤ (Sᵢ + Sⱼ)². Squaring saves a square root.
4. For a wall with outward normal n, keep a body if x ⋅ n + S ≥ H.
   Negative partner indices encode right, left, top and bottom in that order.

The scan costs O(N + P) for P overlapping horizontal intervals. In a dense
cluster P can reach N(N − 1)/2. A world reuses buffers for indices, radii,
candidate pairs and pending contacts. They can grow in a dense scene.

### Refine only where geometry requires it

A trial computes endpoint poses for candidate pairs and walls. A second
disk test using R at the endpoint can skip the detailed shape test.
Store each contact, including its point and normal. For a pair of radii
R₁ and R₂ use τ = max(10⁻⁶, 256 ε) min(R₁, R₂). A wall uses the body's R.

If the depth exceeds τ, compare with the starting geometry. Split when
there was no initial contact or depth grew by more than τ. This allows
small inherited overlaps without repeated subdivision. A grazing pair
may already be separating at the endpoint, so velocity alone cannot
decide whether to split. At depth 24 the code accepts the trial.

A rejected trial changed no body and triggered no callback. The next
trial clears the pending list. An accepted trial advances every body once
and reuses the saved contacts. This avoids copying the scene, restoring
poses and running the same geometric tests twice.

### Why carry the remaining time?

Consider three unit disks at x = −2.02, 0 and 2.04. Only the first moves,
at speed 1 to the right. Over h = 0.12 the initial search excludes the
second and third disks as a pair. They are stationary with a gap of 0.04.

At t ≈ 0.02 the first disk transfers its speed to the second. Its new
path reaches the third at t ≈ 0.06. The solver must look beyond the
current tiny subinterval. Each call carries `tail`, the total time after
it until the coarse interval ends. A first child adds the duration of its
sibling to that tail. After an impulse the new search covers the whole
tail. Without an impulse the original bounds still apply. The
[regression tests](../test/refinement.jl) check this example and a rebound
where the newly reachable obstacle is a wall.

## Calculate the contact

[The contact routines](../src/contacts.jl) return `nothing` or a triple
(n, p, d). The unit normal n points from A towards B or out of the box.
The representative point p determines the torque. Depth d is zero at
tangency and positive for penetration. The following tests concern one
instant in time.

### Disk against disk

Set q = xᵦ − xₐ and r = rₐ + rᵦ. If q ⋅ q > r², the disks are separate.
Otherwise n = q/‖q‖, p = xₐ + rₐ n and d = r − ‖q‖. For coincident centers
the direction is undefined and the implementation picks (1, 0). The
impulse line runs through both centers, so neither spin changes. Cost O(1).

### Disk against polygon

For center x, project onto each segment a → b with e = b − a.

```text
t = clamp((x − a) ⋅ e / (e ⋅ e), 0, 1)
q = a + t e
```

Clamping selects an endpoint when the perpendicular foot lies outside
the edge. Keep q minimizing ‖q − x‖². The center is inside exactly when
e × (x − a) ≥ 0 for every counterclockwise edge.

Give s = ‖q − x‖ a negative sign inside. If s > r the objects are separate.
Otherwise p = q, n = (q − x)/s and d = r − s. The sign makes the impulse
on an interior disk point toward the nearest exit. At s = 0 the code raises
an error because the displacement cannot be normalized. Swapping the
arguments negates n and preserves p and d. Cost O(m) for m edges.

### Polygon against polygon

A separating line between two disjoint convex polygons can be chosen
parallel to a face of one polygon. For each directed edge a → b of A,
take the outward unit normal n = −perp(b − a)/‖b − a‖. Find the smallest
signed distance s = min((v − a) ⋅ n) over the vertices v of B.

- If s > 0, all of B lies beyond this face. Return immediately.
- Otherwise −s measures how far B would have to move along n to clear it.
- Repeat with B's faces. Reverse a winning normal from B so it points
  from A to B. The smallest depth wins, with A first for a tie.

Testing both sets of axes costs O(m k) for m and k vertices. The normal
alone leaves the torque undetermined. To choose p, take t = perp(n).
Find the extreme projection hₐ along n and hᵦ along −n. For each shape
keep vertices within 16 ε max(1, |h|) of its extreme. Project these vertices
onto the **same** tangent t to obtain intervals [lₐ, rₐ] and [lᵦ, rᵦ].

```text
u = (max(lₐ, lᵦ) + min(rₐ, rᵦ)) / 2
p = ((hₐ − hᵦ) / 2) n + u t
```

A vertex gives a point interval. For opposing parallel faces this picks
the middle of their shared span, preventing an artificial spin from
choosing an arbitrary corner. For disjoint spans it averages the nearest
ends. This is a one-point approximation to an extended contact.

### Body against wall

The allowed half-plane is x ⋅ n ≤ H. Take the support point p furthest
along n. For a disk use x + r n. For a polygon use the extreme vertex or
the center of the extreme face. Negative p ⋅ n − H means separation.
Otherwise that difference is the depth. The cost is O(1) for a disk or
O(m) for a polygon.

## Turn contact into an impulse

[The dynamics functions](../src/dynamics.jl) use the signed moment arm
ℓ = (p − x) × n. The velocity at p is v + ω perp(p − x). Its projection
along n is therefore s = v ⋅ n + ωℓ.

Let u = sₐ − sᵦ. If u ≤ 0 the bodies are stationary along the normal or
moving apart. Leave their velocities unchanged. Otherwise an impulse
of signed magnitude q along n changes one body by

```text
Δv = (q/m) n
Δω = q ℓ/I
Δs = q (1/m + ℓ²/I) = q k
```

Apply q = −j to A and q = +j to B at the same p. Then the new relative
normal speed is u′ = u − j(kₐ + kᵦ). Perfect elasticity requires u′ = −u,
so **j = 2u / (kₐ + kᵦ)**. A stationary wall has sᵦ = kᵦ = 0.
There is no tangential impulse.

For the opening example, the block receives +j along n = (1, 0) above
its center. At offset y = 0.6 its lever arm is −0.6. Thus Δω = −0.6j/I
and the block spins clockwise. Moving the impact below the center reverses
the sign. A centered hit on equal disks swaps their normal velocities.

### Several impacts at the same time

Order the first bodies by the left endpoint of their bounding disk at
the accepted pose, using indices to break ties. For each body process
walls in face order, then partners from left to right. Recompute the
approach speed using the velocities after earlier impulses. The callback
`oncontact(p, n)` runs once per applied impulse, after the velocity updates.
It may record observations and must leave the world unchanged.

### What should be conserved?

Expanding the kinetic energy after the impulse gives
ΔE = −j u + j²(kₐ + kᵦ)/2 = 0. In an isolated pair the two impulses
cancel and their torques about the origin cancel because they act at p.
Track these quantities across the full scene.

| Quantity | Expression | Preserved by a fixed wall? |
|:--|:--|:--|
| Kinetic energy | Σ (m ‖v‖² + I ω²)/2 | Yes |
| Linear momentum | Σ m v | In general, no |
| Angular momentum | Σ (x × m v + I ω) | In general, no |

Small rounding differences can grow after many impacts. Energy agreement
alone cannot verify a trajectory. Compare event counts, positions and
velocities against simple cases with known outcomes as well.

## Limits

Start with finite states, distinct bodies and no overlap. Keep the world
size fixed and construct a fresh world after changing the body count.
The solver handles frictionless elastic impacts. Simultaneous impacts are
sequential and can depend on ordering. Resting contact, stacking and
penetration correction are outside the model.

Swept disks bound where encounters could occur. Actual contact tests sample
endpoints, so an entire brief contact can fit between them. Thin shapes,
fast rotation and grazing trajectories merit a smaller dt. Check convergence
by halving dt. The tolerance and recursion cap trade accuracy for bounded
refinement depth. Float32 has a larger relative penetration tolerance than
Float64 and loses spatial resolution sooner far from the origin.
