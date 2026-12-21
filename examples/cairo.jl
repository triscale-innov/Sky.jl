using Sky, Random
import Cairo

world = random_sky(Xoshiro(42), 100)
surface = Cairo.CairoRGBSurface(600, 600)
draw!(Cairo.CairoContext(surface), world)
Cairo.write_to_png(surface, joinpath(@__DIR__, "sky.png"))
