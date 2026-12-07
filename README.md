# advent-of-code
[Advent of code](https://adventofcode.com/) solutions in various languages.

## Zig commands

Run commands from the repository root with Zig 0.17.0. Targets use the name `<year>_<day>`; for example, `2025/10.zig` becomes `2025_10`. The build includes the `2022`, `2024`, and `2025` directories.

| Command | Action |
| --- | --- |
| `zig build run_2025_10` | Build and run day 10 of 2025. |
| `zig build test_2025_10` | Build and run that day's tests. |
| `zig build run_2025` | Build and run every Zig day in 2025. |
| `zig build test_zutils` | Run the shared utility tests. |
| `zig build test_all` | Run all Zig day tests and utility tests. |
| `zig build` | Build all Zig executables and install them in `zig-out/bin/`. |
| `zig build --help` | List available build steps and options. |

Replace the year and day in these examples as needed. Add `--release=fast` for an optimized build, for example `zig build run_2025_10 --release=fast`. Tests use their embedded examples; running a solution requires its puzzle input at the path specified in that day's source.

The Z3-dependent target `2025_10` requires CMake and a C++ compiler. The build caches Z3 by its clean submodule revision and CMake options, so normal builds skip CMake entirely. A dirty or unavailable Git checkout rebuilds conservatively. Z3's C header is translated using the pinned `translate-c` dependency.

## Year benchmarks

`run_year.sh` benchmarks a year's installed executables rather than running their tests:

```sh
./run_year.sh 2025
```

The script requires `hyperfine` and `jq`. It first builds all Zig executables with `--release=fast`, then benchmarks executables in `zig-out/bin/` whose names start with the supplied year. It uses one warmup and up to 50 runs per executable, reports mean, standard deviation, minimum, maximum, and run count, and sums the mean times. The puzzle input files must be available for each executable.
