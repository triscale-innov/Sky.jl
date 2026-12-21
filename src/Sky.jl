"""
    Sky

Simulate planar rigid bodies with frictionless, perfectly elastic impacts.
Build a [`World`](@ref) from distinct bodies or call [`random_sky`](@ref).
Advance it with [`step!`](@ref) and monitor [`kinetic_energy`](@ref).
Load Cairo or a Makie backend to enable the optional drawing methods.
"""
module Sky

import LinearAlgebra
using LinearAlgebra: dot, norm
using Random: AbstractRNG, default_rng

export Vec2, Circle, Polygon, rectangle, regular_polygon, area, moment_of_inertia, vertices
export Body, World, random_sky, step!, kinetic_energy, momentum, angular_momentum
export draw!, skyplot, animate

include("geometry.jl")
include("dynamics.jl")
include("contacts.jl")
include("simulation.jl")
include("scenes.jl")
include("render.jl")

end
