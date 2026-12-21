# A headless Sky executable

Run these commands from the **Sky.jl root**. The app uses a relative source
dependency on Sky. The core library needs Julia 1.10+, while this build recipe
was exercised with Julia 1.13.2, JuliaC 0.3.9 and a system C compiler.

## Run with Julia

```sh
julia --project=app -e 'using Pkg; Pkg.instantiate()'
julia --project=app -m SkyApp --check
julia --project=app -m SkyApp 200 100 > trajectory.csv
```

The first argument gives the number of steps of length 0.01. The optional
second argument requests a random scene of 1–2000 bodies with seed 42.
Above 100 bodies the default halfwidth is √N. For example,
`build/native/bin/sky 20 2000` writes 42,000 data rows plus the header.
Without a count the app uses a four-body example. Without arguments it
runs that example for 50 steps. The CSV includes the initial state and one
row per body per step. Columns are step number, one-based body index,
center coordinates and angle in radians.

Use `--benchmark` for five timings after warm-up, without CSV output.
The [browser comparison](../web/README.md#differential-test-and-benchmark)
uses the same seed, number of bodies and time step.

## Build a relocatable bundle

[JuliaC](https://github.com/JuliaLang/JuliaC.jl) verifies reachable calls
from the application entry point with `--trim=safe`. The app uses concrete
standard streams for CSV output. Neither graphics extension is loaded.
The compilation check covers the app, including random scene construction,
and makes no claim about arbitrary user code or graphics libraries.

```sh
julia --project=build/compiler -e 'using Pkg; Pkg.add(PackageSpec(name="JuliaC", version="0.3.9"))'
julia --project=build/compiler -e 'using JuliaC; JuliaC.main(ARGS)' -- \
    --output-exe sky --bundle build/native --trim=safe --experimental app
build/native/bin/sky --check
build/native/bin/sky 200 100 > native.csv
cmp trajectory.csv native.csv
```

The silent self-test exits with status zero on rebound and conservation
of kinetic energy. A nonzero status indicates a failed check or invalid
arguments. Keep the entire `build/native` directory together. Build on each
target platform. Exact CSV comparisons are meant for the same Julia build,
machine and inputs. Chaotic trajectories can diverge across platforms.
