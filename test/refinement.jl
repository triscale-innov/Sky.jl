@testset "Swept bounds agree with all pairs" begin
    for T in (Float32, Float64)
        w = random_sky(Xoshiro(42), 70; halfwidth=T(10))
        for _ in 1:5
            h = T(0.1)
            Sky.candidates!(w, h)
            pairs = w.scratch.candidates
            actual = Set(p.j < 0 ? (p.i, p.j) : minmax(p.i, p.j) for p in pairs)
            @test length(actual) == length(pairs)
            expected = Set{Tuple{Int,Int}}()
            for (i, a) in enumerate(w.bodies)
                ri = w.scratch.reach[i]
                @test ri >= a.shape.radius + h * norm(a.velocity)
                for face in -1:-1:-4
                    if dot(a.position, Sky.wall(T, face)) + ri >= w.halfwidth
                        push!(expected, (i, face))
                    end
                end
                for j in i+1:length(w.bodies)
                    d = a.position - w.bodies[j].position
                    if dot(d, d) <= (ri + w.scratch.reach[j])^2
                        push!(expected, (i, j))
                    end
                end
            end
            @test actual == expected
            step!(w, h)
        end
    end
end

@testset "New neighbors after an impulse" begin
    for T in (Float32, Float64)
        shape = Circle(one(T))
        a = Body(shape, Vec2(-2.02, 0); velocity=Vec2(1, 0))
        b = Body(shape, Vec2(0, 0))
        c = Body(shape, Vec2(2.04, 0))
        w = World([a, b, c])
        Sky.candidates!(w, T(0.12))
        @test only(w.scratch.candidates) == Sky.Candidate(1, 2)
        @test !Sky.trial!(w, T(0.12), true)
        @test a.position.x == T(-2.02)
        hits = Ref(0)
        step!(w, 0.12; oncontact=(_, _) -> hits[] += 1)
        @test hits[] == 2
        @test c.velocity.x ≈ one(T)
        @test c.position.x ≈ T(2.1) atol=1e-4
        @test momentum(w) ≈ Vec2(a.mass, zero(T))
        pop!(w.bodies)
        @test_throws ArgumentError step!(w, 0.1)
    end
end

@testset "New wall after an impulse" begin
    a = Body(Circle(1), Vec2(-0.06, 0); velocity=Vec2(1, 0))
    b = Body(Circle(1), Vec2(1.96, 0))
    w = World([a, b]; halfwidth=3)
    hits = Ref(0)
    step!(w, 0.12; oncontact=(_, _) -> hits[] += 1)
    @test hits[] == 3
    @test a.velocity.x ≈ -1
    @test abs(b.velocity.x) < 1e-12
end

@testset "Rejected trials discard queued contacts" begin
    # The first disk is exactly tangent in the first trial. The second
    # penetrates its wall deeply enough to force a subdivision.
    a = Body(Circle(1), Vec2(-1.875, 0); velocity=Vec2(-1, 0))
    b = Body(Circle(1), Vec2(1.921875, 0); velocity=Vec2(1, 0))
    w = World([a, b]; halfwidth=3)
    Sky.candidates!(w, 0.125)
    @test !Sky.trial!(w, 0.125, true)
    @test length(w.scratch.pending) == 1
    normals = Vec2{Float64}[]
    step!(w, 0.125; oncontact=(_, n) -> push!(normals, n))
    @test normals == [Vec2(1, 0), Vec2(-1, 0)]
end
