# Short native trajectories for differential testing, independent of the web bridge.
using Sky, Random

"""
    reference(io, h)

Write five seeded checkpoints to io at the precision of h. Rows contain
step index, accumulated impulse count, total energy and all (x, y, θ) triples.
"""
function reference(io, h)
    w = random_sky(Xoshiro(42), 100; halfwidth=h)
    count = Ref(0)
    for k in 0:200
        k > 0 && step!(w, 0.05; oncontact=(_, _) -> count[] += 1)
        k in (0, 1, 10, 50, 200) || continue
        row = Float64[k, count[], kinetic_energy(w)]
        for b in w.bodies
            push!(row, b.position.x, b.position.y, b.angle)
        end
        println(io, join(row, ','))
    end
end

for h in (10.0, 10f0)
    open(joinpath(@__DIR__, "..", "build", "ref$(8 * sizeof(h)).csv"), "w") do io
        reference(io, h)
    end
end
