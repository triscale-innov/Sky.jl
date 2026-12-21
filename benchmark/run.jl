using Sky, Random

"""
    trial(n, steps, dt)

Measure one seeded trajectory with `@timed`. Return milliseconds per step,
heap bytes for the whole run and |E/E₀ − 1|. Warm up before interpreting it.
"""
function trial(n, steps, dt)
    w = random_sky(Xoshiro(42), n)
    energy = kinetic_energy(w)
    result = @timed for _ in 1:steps
        step!(w, dt)
    end
    (; bodies=n, steps, ms_per_step=1e3 * result.time / steps, bytes=result.bytes,
       relative_drift=abs(kinetic_energy(w) / energy - 1))
end

trial(100, 10, 0.05) # compile outside the measured runs
for n in (10, 50, 100)
    println(trial(n, 200, 0.05))
end
