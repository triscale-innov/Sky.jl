using Test, Sky, Random, LinearAlgebra

@testset "Sky" begin
    @testset "Geometry and mass properties" begin
        @test Vec2(1f0, -0f0) == Vec2(1.0, 0.0)
        @test !isequal(Vec2(1, -0.0), Vec2(1, 0))
        @test Vec2(1f0, 0f0) in Set([Vec2(1, 0)])
        c = Circle(2)
        @test area(c) ≈ 4π
        @test moment_of_inertia(c) ≈ 8π
        r = rectangle(4, 6)
        @test area(r) ≈ 24
        @test moment_of_inertia(r) ≈ 104
        square = regular_polygon(4, sqrt(2))
        @test area(square) ≈ 4
        @test moment_of_inertia(square) ≈ 8/3
        points = [Vec2(10, 10), Vec2(13, 10), Vec2(10, 14)]
        for p in (points, reverse(points))
            triangle = Polygon(p)
            @test area(triangle) ≈ 6
            @test moment_of_inertia(triangle) ≈ 25/3
            b = Body(triangle, Vec2(11, 10 + 4/3); density=2)
            @test b.mass ≈ 12
            @test b.moment ≈ 50/3
            @test all(v -> any(q -> q ≈ v, points), vertices(b))
        end
        b = Body(r, Vec2(1, 2); angle=π/2)
        @test first(vertices(b)) ≈ Vec2(4, 0)
        @test_throws ArgumentError Circle(0)
        @test_throws ArgumentError rectangle(1, -2)
        @test_throws ArgumentError regular_polygon(2, 1)
        @test_throws ArgumentError Polygon(points[1:2])
        @test_throws ArgumentError Polygon([points; first(points)])
        @test_throws ArgumentError Polygon([Vec2(0,0), Vec2(1,0), Vec2(2,0)])
        @test_throws ArgumentError Polygon([Vec2(0,0), Vec2(2,0), Vec2(0.1,0.1), Vec2(0,2)])
        @test_throws ArgumentError Body(c, Vec2(0, 0); density=NaN)
    end

    @testset "Free motion and a fixed wall" begin
        b = Body(Circle(0.5), Vec2(0, 0); velocity=Vec2(2, 0), spin=1)
        w = World([b]; halfwidth=2)
        @test (@inferred step!(w, 0.125)) === w
        @test b.position ≈ Vec2(0.25, 0)
        @test b.angle ≈ 0.125
        step!(w, 0.875)
        @test b.velocity ≈ Vec2(-2, 0)
        @test b.position ≈ Vec2(1, 0) atol=2e-6
        @test b.spin == 1
        @test_throws ArgumentError step!(w, 0)
        @test_throws ArgumentError step!(w, Inf)
        @test_throws ArgumentError World([b]; halfwidth=0.25)
        @test_throws ArgumentError vertices(b)
    end

    @testset "Centered elastic impact" begin
        for shape in (Circle(1), rectangle(2, 2))
            a = Body(shape, Vec2(-2, 0); velocity=Vec2(5, 0))
            b = Body(shape, Vec2(2, 0); velocity=Vec2(-5, 0))
            w = World([b, a])
            step!(w, 0.4)
            @test a.velocity ≈ Vec2(-5, 0)
            @test b.velocity ≈ Vec2(5, 0)
            @test a.position ≈ Vec2(-2, 0) atol=3e-6
            @test iszero(a.spin) && iszero(b.spin)
            @test w.bodies[1] === b
        end
    end

    @testset "Grazing contact already separating at the trial endpoint" begin
        a = Body(Circle(1), Vec2(-0.06, 1.9995); velocity=Vec2(1, 0))
        b = Body(Circle(1), Vec2(0, 0))
        w = World([a, b])
        step!(w, 0.1)
        @test a.velocity.y > 0
        @test b.velocity.y < 0
        @test norm(a.position - b.position) >= 2
    end

    @testset "Rotating polygon and wall" begin
        a = Body(rectangle(2, 1), Vec2(1.7, 0); angle=0.2, velocity=Vec2(1, 0))
        w = World([a]; halfwidth=3)
        e = kinetic_energy(w)
        step!(w, 0.5)
        @test a.velocity.x < 0
        @test !iszero(a.spin)
        @test maximum(p -> p.x, vertices(a)) < 3
        @test kinetic_energy(w) ≈ e
    end

    @testset "Observe accepted impulses only" begin
        events = Tuple{Vec2{Float64},Vec2{Float64}}[]
        observe = (p, n) -> push!(events, (p, n))
        a = Body(Circle(1), Vec2(-1.3, 0); velocity=Vec2(1, 0))
        b = Body(Circle(1), Vec2(1.3, 0); velocity=Vec2(-1, 0))
        w = World([a, b]; halfwidth=3)
        step!(w, 0.5; oncontact=observe)
        @test length(events) == 1
        @test events[1][1] ≈ Vec2(0, 0) atol=1e-6
        @test events[1][2] ≈ Vec2(1, 0)
        step!(w, 1.0; oncontact=observe)
        @test length(events) == 3
        @test events[2][2] ≈ Vec2(-1, 0)
        @test events[3][2] ≈ Vec2(1, 0)
    end

    @testset "Off-center impact and conservation" begin
        for sign in (-1, 1)
            a = Body(Circle(0.5), Vec2(2sign, 0.6); velocity=Vec2(-sign, 0))
            b = Body(rectangle(2, 2), Vec2(0, 0))
            w = World([a, b])
            e, p, l = kinetic_energy(w), momentum(w), angular_momentum(w)
            step!(w, 0.75)
            @test sign * b.spin > 0
            @test kinetic_energy(w) ≈ e
            @test momentum(w) ≈ p
            @test angular_momentum(w) ≈ l
        end
    end

    @testset "Mixed scenes, precision and reproducibility" begin
        for T in (Float32, Float64)
            w = random_sky(Xoshiro(42), 60; halfwidth=T(10))
            replica = random_sky(Xoshiro(42), 60; halfwidth=T(10))
            @test w isa World{T}
            @test kinetic_energy(w) isa T
            @test all(a.position == b.position for (a, b) in zip(w.bodies, replica.bodies))
            e = kinetic_energy(w)
            for _ in 1:150
                step!(w, 0.05)
            end
            @test kinetic_energy(w) ≈ e rtol=500eps(T)
            @test all(b -> max(abs(b.position.x), abs(b.position.y)) < 10, w.bodies)
        end
        @test kinetic_energy(step!(random_sky(0), 0.1)) == 0
        @test_throws ArgumentError random_sky(-1)
        @test_throws ArgumentError random_sky(1; max_attempts=0)
    end
    @testset "Growing the box and fitting a fixed box" begin
        for T in (Float32, Float64)
            large = random_sky(Xoshiro(42), 400; halfwidth=T(20))
            small = random_sky(Xoshiro(42), 400; halfwidth=T(10))
            @test all(a.position ≈ 2b.position && a.velocity ≈ 2b.velocity &&
                      a.shape.radius ≈ 2b.shape.radius && a.spin == b.spin
                      for (a, b) in zip(large.bodies, small.bodies))
            @test Sky.style(first(large.bodies), T(20), 400) ==
                  Sky.style(first(small.bodies), T(10), 400)
            w = random_sky(Xoshiro(42), 2000; halfwidth=T(sqrt(2000)))
            @test length(w.bodies) == 2000
            @test all(b -> max(abs(b.position.x), abs(b.position.y)) +
                      b.shape.radius <= w.halfwidth, w.bodies)
            @test all(norm(a.position - w.bodies[j].position) >
                      a.shape.radius + w.bodies[j].shape.radius
                      for (i, a) in pairs(w.bodies) for j in 1:i-1)
            e = kinetic_energy(w)
            for _ in 1:15
                step!(w, 1/60)
            end
            @test kinetic_energy(w) ≈ e rtol=500eps(T)
        end
        @test random_sky(Xoshiro(42), 100).halfwidth == 10.0
        @test random_sky(Xoshiro(42), 101).halfwidth == sqrt(101)
        @test random_sky(Xoshiro(42), 2000).halfwidth == sqrt(2000)
    end
    include("refinement.jl")
    @test isempty(detect_ambiguities(Sky))
end
