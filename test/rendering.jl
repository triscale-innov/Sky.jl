using Test, Sky, Random
import Cairo

@testset "Optional rendering" begin
    w = random_sky(Xoshiro(42), 16)
    @test Base.get_extension(Sky, :SkyCairoExt) !== nothing
    @test Base.get_extension(Sky, :SkyMakieExt) === nothing
    surface = Cairo.CairoRGBSurface(320, 320)
    ctx = Cairo.CairoContext(surface)
    @test draw!(ctx, w) === ctx
    @test draw!(ctx, random_sky(Xoshiro(42), 2000)) === ctx
    buffer = IOBuffer()
    Cairo.write_to_png(surface, buffer)
    @test position(buffer) > 1024
    @test_throws ArgumentError draw!(ctx, World(w.bodies))
end

import CairoMakie

@testset "Makie and Cairo together" begin
    @test Base.get_extension(Sky, :SkyMakieExt) !== nothing
    w = random_sky(Xoshiro(42), 30)
    @test skyplot(w) isa CairoMakie.Figure
    @test skyplot(random_sky(Xoshiro(42), 2000)) isa CairoMakie.Figure
    p = first(w.bodies).position
    mktempdir() do dir
        file = joinpath(dir, "test.mp4")
        animate(w; frames=3, fps=24, file, size=(240, 240))
        @test filesize(file) > 1024
    end
    @test first(w.bodies).position != p
end
