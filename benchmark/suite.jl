using BenchmarkTools, Random, Sky

"""
    scene(n, fixed_density; seed=42)

Place n bodies with the same size and velocity distributions as the 100-body
reference. For fixed density, scale the box by √(n/100) while keeping radii
and speeds unchanged. Return an independent mutable world for each sample.
"""
function scene(n, fixed_density; seed=42)
    fixed_density || return random_sky(Xoshiro(seed), n)
    Sky.place_bodies(Xoshiro(seed), n, 10sqrt(n / 100), 10.0, 1000)
end

"""
    evolve!(world, steps, dt)

Advance one full trajectory without rendering. Return its final energy so
every benchmark sample has an observable result.
"""
function evolve!(world, steps, dt)
    for _ in 1:steps
        step!(world, dt)
    end
    kinetic_energy(world)
end

"""
    measure(n, fixed_density; steps=200, dt=0.05, samples=7)

Measure independent trajectories. Exclude initialization, force one evaluation
per sample and report median time per step, heap use and a separate impact count.
"""
function measure(n, fixed_density; steps=200, dt=0.05, samples=7)
    w = scene(n, fixed_density)
    e = kinetic_energy(w)
    hits = Ref(0)
    observe = (_, _) -> hits[] += 1
    for _ in 1:steps
        step!(w, dt; oncontact=observe)
    end
    trial = @benchmark evolve!(world, $steps, $dt) setup=(world=scene($n, $fixed_density)) evals=1 samples=samples seconds=30
    println((; n, fixed_density, hits=hits[], ms=median(trial).time / (1e6*steps),
             bytes=memory(trial), allocations=allocs(trial), drift=abs(kinetic_energy(w)/e - 1)))
end

if abspath(PROGRAM_FILE) == @__FILE__
    for n in (10, 50, 100)
        measure(n, false)
    end
    for n in (50, 100, 200)
        measure(n, true)
    end
end
