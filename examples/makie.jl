using Sky, Random
import CairoMakie

world = random_sky(Xoshiro(42), 100)
CairoMakie.save(joinpath(@__DIR__, "sky-makie.png"), skyplot(world))
animate(world; file=joinpath(@__DIR__, "sky.mp4"), frames=180, fps=30)
