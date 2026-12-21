import WasmCodegen
using Base64

# Keep the loader and both binaries inline so file:// works without fetch or a server.
"""
    pack()

Assemble the host, licenses, styling, controller and both compiled modules
into one offline HTML file. Return the number of bytes written.
"""
function pack()
    out = joinpath(@__DIR__, "..", "build", "web")
    readtext = name -> read(joinpath(@__DIR__, name), String)
    binary = bits -> base64encode(read(joinpath(out, "sky$bits.wasm")))
    host = read(joinpath(out, "julia.mjs"), String)
    license = read(joinpath(dirname(dirname(WasmCodegen.JS_HOST)), "LICENSE"), String)
    sky_license = readtext("../LICENSE.md")
    html = replace(readtext("index.html"),
                   "/* STYLES */" => readtext("style.css"),
                   "/* HOST */" => "/*\n$sky_license\n$license\n*/\n$host",
                   "BINARY32" => binary(32), "BINARY64" => binary(64),
                   "/* CONTROLLER */" => readtext("controller.js"))
    write(joinpath(out, "index.html"), html)
end
pack()
