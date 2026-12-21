# Performance and validation

## Reproduce the measurements

From the repository root with Julia 1.13, run

```sh
julia --project=. benchmark/run.jl
julia --project=benchmark -e 'using Pkg; Pkg.instantiate()'
julia --project=benchmark -t1 benchmark/suite.jl
julia --project=benchmark -t1 benchmark/grid.jl
```

[The quick check](code/benchmark/run.jl.md) uses `@timed` after warm-up.
[The suite](code/benchmark/suite.jl.md) uses BenchmarkTools. Scene creation
happens in `setup`, with one evaluation per sample since `step!` changes
the input. The timed function advances 200 steps of 0.05 and returns final
energy. A separate run counts impulses and computes |E/E₀ − 1|. No renderer
is loaded. Each sample starts from `Xoshiro(42)`.

## Time per step

Local medians over seven samples on an Apple M1 Max, Julia 1.13.2, one
thread, Float64. The previous solver saved all poses, moved every body
during every trial and repeated the contact search on acceptance. The
current solver reuses candidate pairs, predicts their endpoint geometry
and commits the saved contacts once. Both versions ran on the same machine.

| Box | Bodies | Impulses in 200 steps | Previous μs/step | Current μs/step | Speedup |
|:--|--:|--:|--:|--:|--:|
| Fixed | 10 | 4 | 0.379 | 0.282 | 1.34× |
| Fixed | 50 | 123 | 24.70 | 14.38 | 1.72× |
| Fixed | 100 | 574 | 298.30 | 71.44 | 4.18× |
| Fixed density | 50 | 319 | 81.59 | 24.73 | 3.30× |
| Fixed density | 100 | 574 | 296.53 | 70.45 | 4.21× |
| Fixed density | 200 | 1157 | 1191.91 | 208.38 | 5.72× |

At fixed halfwidth H = 10, adding bodies also increases crowding. To keep
number density constant use H = 10 √(N/100) while keeping size and velocity
distributions fixed. Then N/(4H²) = 0.25. The two 100-body rows repeat the
same workload and show timing variability.

The measured trajectories allocated zero heap bytes in the timed region.
Building a world allocates storage, large contact lists can grow, and an
observer may allocate. In sparse scenes there are few rejected trials to
avoid. Dense scenes benefit more, but every accepted substep still moves
all N bodies. These are local measurements, not timing guarantees.

### Checking the result

Before and after the change, compare 50 and 100 bodies, Float32 and
Float64, seeds 1 through 5 and 42, and dt of 0.05 and 1/60. At steps
1, 10, 50, 100 and 200 all 240 recorded states agreed exactly on this
machine, including velocities, spin, energy and cumulative impulse count.
[The regression suite](code/test/refinement.jl.md) independently enumerates
all swept pairs, exercises impulse chains and checks that discarded trials
never produce spurious events.

## Larger scenes at 60 simulation steps per second

Use a shorter step for the interactive workload. With dt = 1/60 one second
of simulated time comprises 60 calls. To repeat the fixed-density tests,
start `julia --project=benchmark -t1` from the repository root and run

```julia
include("benchmark/suite.jl")
for n in (500, 1000, 2000)
    measure(n, true; steps=60, dt=1/60, samples=5)
end
```

Local Julia Float64 results for the same machine and seed, excluding
rendering, with no measured heap allocations in the timed trajectories.

| Bodies | Impulses in 60 steps | Median ms/step |
|--:|--:|--:|
| 500 | 204 | 0.28 |
| 1000 | 435 | 1.10 |
| 2000 | 880 | 4.99 |

At 60 frames per second the whole frame budget is about 16.7 ms.
Each additional impulse can trigger a new search and several accepted
substeps across the world. The cost therefore grows faster than the
population even when number density is held fixed.

For comparison, a short offline Chromium run with 2000 bodies, a
636 × 636 canvas, normal playback speed and overlays off produced about
60 painted frames/s in Float64 and 57 in Float32 over 3.6 seconds each.
These counts reflect the browser's paint loop. The samples are too short
to rank the precisions. They also use different random scenes. Use the
live FPS meter to check your own display and scene.

## Sweep or uniform grid?

[The grid experiment](code/benchmark/grid.jl.md) stores each center in
one square cell of width 2 max Sᵢ, using the swept radii from the
[algorithm guide](design.md). An intersecting pair has center separation
at most that width along either axis. Only the current cell and its eight
neighbors need inspection. An array holds the first index in each cell
and a second array links successive bodies. Query before inserting a body
to visit every pair once. Test walls and squared distances as in the sweep.

For G cells and Q neighbor comparisons the cost is O(N + G + Q).
A dense cell can still require quadratic work. One large disk makes
all cells wider and reduces selectivity. This experiment requires a
finite box. The sweep also supports unbounded motion.

The script checks the candidate lists at five poses per size, then repeats
one search at the last pose with warm buffers. A sorted permutation favors
the sweep. The table measures **search only**, in μs, at fixed density.

| Bodies | Sweep | Grid |
|--:|--:|--:|
| 50 | 0.61 | 1.10 |
| 100 | 1.39 | 2.31 |
| 200 | 3.42 | 4.64 |
| 500 | 12.33 | 12.75 |
| 1000 | 37.96 | 41.92 |

The sweep stays in the solver. At 100 bodies it saves nearly a microsecond
per search in this experiment. The smaller difference at 500 bodies is a
reason to repeat the comparison on moving scenes before changing strategies.

## Julia, native and WebAssembly

For the [applications](applications.md), time five warm trajectories
after one untimed run. Each uses 100 bodies and 200 steps at dt = 0.05.
Julia and the native executable count impulses. The browser also records
their points and normals and pays the JavaScript call cost. All exclude
drawing, initialization and compilation.

| Runtime | Precision | Median μs/step | Impulses |
|:--|:--|--:|--:|
| Julia 1.13.2 | Float64 | 69.8 | 574 |
| JuliaC 0.3.9, safe trimming | Float64 | 73.5 | 574 |
| Chromium 156, WasmGC | Float64 | 106.5 | 574 |
| Chromium 156, WasmGC | Float32 | 95.5 | 628 |

The browser and Julia agreed on Float64 poses to 1.84 × 10⁻¹³ through
step 50. The largest absolute difference at step 200 was 1.53 × 10⁻⁴.
The largest relative energy difference was 6.67 × 10⁻¹⁶. The sampled
Float32 states agreed exactly with Julia Float32. Each precision uses
its own random draws, so the two browser rows have different impacts.
