module SkyApp

using Sky
using Random: Xoshiro

"""Build the deterministic four-body demonstration with a centered disk–square impact."""
function scene()
    bodies = [
        Body(Circle(1.0), Vec2(-1.25, 0); velocity=Vec2(1, 0)),
        Body(rectangle(2, 2), Vec2(1.25, 0); velocity=Vec2(-1, 0)),
        Body(regular_polygon(5, 1.0), Vec2(0, 5); spin=0.1),
        Body(Polygon([Vec2(0, 0), Vec2(1, 0), Vec2(0, 1)]), Vec2(0, -5); spin=0.2),
    ]
    World(bodies; halfwidth=10)
end

"""Return exit code 0 if both bodies reverse direction and |ΔE| < 10⁻¹⁰ after 50 steps."""
function check()
    w = scene()
    e = kinetic_energy(w)
    for _ in 1:50
        step!(w, 0.01)
    end
    ok = w.bodies[1].velocity.x < 0 && w.bodies[2].velocity.x > 0 &&
         abs(kinetic_energy(w) - e) < 1e-10
    return ok ? 0 : 1
end

# Same 100-body workload as the browser comparison. Exclude initialization,
# compilation and output. A contact counter makes the impulses observable.
"""
    benchmark()

Run a warm-up and five independent 200-step trajectories. Count impulses
in the timed loop and print milliseconds per step after each run.
"""
function benchmark()
    for trial in 0:5
        w = random_sky(Xoshiro(42), 100)
        count = Ref(0)
        observe = (_, _) -> count[] += 1
        start = time_ns()
        for _ in 1:200
            step!(w, 0.05; oncontact=observe)
        end
        elapsed = (time_ns() - start) / 2e8
        trial > 0 && println(Core.stdout, elapsed, " ms/step, impacts=", count[])
    end
    return 0
end

"""
    main(args)

Select the self-test, benchmark or CSV export. CSV includes frame zero,
then one frame per 0.01 time unit. Return code 2 for invalid arguments.
"""
function @main(args::Vector{String})
    args == ["--benchmark"] && return benchmark()
    args == ["--check"] && return check()
    steps = isempty(args) ? 50 : tryparse(Int, first(args))
    if length(args) > 2 || isnothing(steps) || steps < 0
        println(Core.stderr, "usage: sky [steps [body_count=1..2000] | --check | --benchmark]")
        return 2
    end
    w = scene()
    if length(args) == 2
        count = tryparse(Int, args[2])
        (isnothing(count) || !(1 <= count <= 2000)) && return 2
        w = random_sky(Xoshiro(42), count)
    end
    println(Core.stdout, "step,body,x,y,angle")
    for frame in 0:steps
        frame > 0 && step!(w, 0.01)
        for (i, b) in pairs(w.bodies)
            print(Core.stdout, frame, ",", i, ",")
            println(Core.stdout, b.position.x, ",", b.position.y, ",", b.angle)
        end
    end
    return 0
end

end
