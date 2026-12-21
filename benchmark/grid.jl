# A benchmark-only alternative to the sweep. Run with --project=benchmark.
include("suite.jl")

"""Reusable linked lists of body indices, with one head per grid cell and zero as sentinel."""
struct Grid
    heads::Vector{Int}
    next::Vector{Int}
end

"""
    grid_candidates!(grid, w, h)

Collect swept candidates for a bounded, nonempty benchmark world. Choose
a cell width of twice the largest swept radius. Any intersecting pair
must occupy the same cell or neighboring cells. Visit only bodies already
inserted, producing each pair once. Overwrite the world's candidate buffer.
"""
function grid_candidates!(grid, w::World{T}, h) where {T}
    reach = w.scratch.reach
    for (i, b) in pairs(w.bodies)
        r = b.shape.radius
        slack = 128eps(T) * max(abs(b.position.x), abs(b.position.y), r)
        reach[i] = r + h * Sky.norm(b.velocity) + slack
    end
    width = 2maximum(reach)
    side = ceil(Int, 2w.halfwidth / width)
    heads = fill!(resize!(grid.heads, side^2), 0)
    queue = empty!(w.scratch.candidates)
    for (i, b) in pairs(w.bodies)
        x, r = b.position, reach[i]
        if max(abs(x.x), abs(x.y)) + r >= w.halfwidth
            for face in -1:-1:-4
                if Sky.dot(x, Sky.wall(T, face)) + r >= w.halfwidth
                    push!(queue, Sky.Candidate(i, face))
                end
            end
        end
        col = clamp(1 + floor(Int, (x.x + w.halfwidth) / width), 1, side)
        row = clamp(1 + floor(Int, (x.y + w.halfwidth) / width), 1, side)
        for y in max(1, row-1):min(side, row+1), z in max(1, col-1):min(side, col+1)
            j = heads[(y-1)*side + z]
            while j != 0
                d = x - w.bodies[j].position
                Sky.dot(d, d) <= (r + reach[j])^2 && push!(queue, Sky.Candidate(i, j))
                j = grid.next[j]
            end
        end
        cell = (row-1)*side + col
        grid.next[i] = heads[cell]
        heads[cell] = i
    end
    nothing
end

"""Canonicalize a pair for comparison while keeping negative wall codes in second place."""
canonical(pair) = pair.j < 0 ? (pair.i, pair.j) : minmax(pair.i, pair.j)

"""
    compare_search(n; h=0.05)

Check equality of the sorted candidate lists at five poses. Then time both
searches at the last pose with warm buffers and an already sorted sweep.
Report median microseconds per search, excluding motion and exact contacts.
"""
function compare_search(n; h=0.05)
    w = scene(n, true)
    grid = Grid(Int[], zeros(Int, n))
    for k in 1:5
        k > 1 && step!(w, h)
        Sky.candidates!(w, h)
        reference = sort!(canonical.(w.scratch.candidates))
        grid_candidates!(grid, w, h)
        @assert reference == sort!(canonical.(w.scratch.candidates))
    end
    sweep = @benchmark Sky.candidates!($w, $h) samples=200 seconds=1
    cells = @benchmark grid_candidates!($grid, $w, $h) samples=200 seconds=1
    println((; n, pairs=length(w.scratch.candidates),
             sweep_μs=median(sweep).time / 1000, grid_μs=median(cells).time / 1000))
end

if abspath(PROGRAM_FILE) == @__FILE__
    foreach(compare_search, (50, 100, 200, 500, 1000))
end
