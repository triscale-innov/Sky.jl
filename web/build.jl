import WasmCodegen

module Double
const T = Float64
include("bridge.jl")
end

module Single
const T = Float32
include("bridge.jl")
end

const out = mkpath(joinpath(@__DIR__, "..", "build", "web"))
cp(WasmCodegen.JS_HOST, joinpath(out, "julia.mjs"); force=true)
for bridge in (Double, Single)
    @info "Compiling Sky" precision=bridge.T
    compiled = WasmCodegen.compile(bridge.exports)
    write(joinpath(out, "sky$(8 * sizeof(bridge.T)).wasm"), compiled.bytes)
end

include("pack.jl")
include("reference.jl")
