using Documenter
using Sky

# checkdocs verifies inclusion, this guard also catches missing docstrings.
undocumented = Docs.undocumented_names(Sky; private=true)
isempty(undocumented) || error("Missing Sky docstrings for ", join(undocumented, ", "))
DocMeta.setdocmeta!(Sky, :DocTestSetup, :(using Sky, Random); recursive=true)

const ROOT = dirname(@__DIR__)
const GROUPS = [
    "Simulation" => ["src/Sky.jl", "src/geometry.jl", "src/dynamics.jl",
                     "src/scenes.jl", "src/contacts.jl", "src/simulation.jl"],
    "Rendering" => ["src/render.jl", "ext/SkyCairoExt.jl", "ext/SkyMakieExt.jl",
                    "examples/cairo.jl", "examples/makie.jl", "examples/gl/run.jl"],
    "Native and browser applications" => ["app/src/SkyApp.jl", "web/bridge.jl",
                    "web/build.jl", "web/pack.jl", "web/controller.js", "web/style.css",
                    "web/index.html"],
    "Tests and benchmarks" => ["test/runtests.jl", "test/refinement.jl", "test/rendering.jl",
                    "benchmark/run.jl", "benchmark/suite.jl", "benchmark/grid.jl",
                    "web/reference.jl", "web/test.cjs", "docs/make.jl"],
]

# Generate browsable listings from the working tree, including uncommitted edits.
"""
    listings(dir)

Write a source index and one fenced listing per file under dir.
Return the Documenter navigation group with only the index visible.
"""
function listings(dir)
    languages = Dict(".jl"=>"julia", ".js"=>"javascript", ".cjs"=>"javascript",
                     ".html"=>"html", ".css"=>"css")
    pages = Pair{String,String}[]
    open(joinpath(dir, "sources.md"), "w") do index
        println(index, "# Source code\n")
        println(index, "Start with [the module](code/src/Sky.jl.md), then follow ",
                "[one time step](code/src/simulation.jl.md). ",
                "Each listing is a snapshot of the file when the manual was built.\n")
        for (group, files) in GROUPS
            println(index, "## $group\n")
            for file in files
                page = "code/$file.md"
                push!(pages, file => page)
                println(index, "- [`$file`]($page)")
                path = joinpath(dir, page)
                mkpath(dirname(path))
                language = languages[splitext(file)[2]]
                contents = read(joinpath(ROOT, file), String)
                write(path, "# `$file`\n\n````$language\n$contents\n````\n")
            end
            println(index)
        end
    end
    Documenter.hide("Source code" => "sources.md", pages)
end

# Assemble Markdown and generated files in a temporary directory, keeping docs/src clean.
mktempdir(@__DIR__) do tmp
    dir = joinpath(tmp, "manual")
    cp(joinpath(@__DIR__, "src"), dir)
    cp(joinpath(@__DIR__, "sky.gif"), joinpath(dir, "assets", "sky.gif"))
    sources = listings(dir)
    design = read(joinpath(@__DIR__, "design.md"), String)
    write(joinpath(dir, "design.md"), replace(design, r"\]\(\.\./([\w./]+\.jl)\)" => s"](code/\1.md)"))
    demo = joinpath(ROOT, "build", "web", "index.html")
    if isfile(demo)
        cp(demo, joinpath(dir, "assets", "sky.html"))
        open(joinpath(dir, "index.md"), "a") do io
            println(io, "\n[Open the interactive WebAssembly demo](assets/sky.html)")
        end
    end
    makedocs(
        root = @__DIR__,
        source = relpath(dir, @__DIR__),
        modules = [Sky],
        sitename = "Sky.jl",
        authors = "François Févotte and Laurent Plagne",
        remotes = nothing,
        checkdocs = :all,
        format = Documenter.HTML(prettyurls=false, edit_link=nothing, repolink=nothing),
        pages = [
            "Getting started" => "index.md",
            "Algorithms" => "design.md",
            "Performance" => "performance.md",
            "API reference" => "api.md",
            "Rendering and deployment" => "applications.md",
            "Internals" => "internals.md",
            sources,
        ],
    )
end
