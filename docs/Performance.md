# How fast does the valley run?

On December 17, 2026, two local command-line runs on the 24 GiB Apple M5 Pro produced **470,382 to 478,921 resident-years per second** on one simulation lane. Median time from a warm split to the first altered census was **1.04 to 1.12 ms**. Both measurements exclude rendering, input handling, audio and the player interface.

## Reproduction

Use a Mac with Swift and the Apple SDK. Run from the source root. The executable uses the same world, branch graph, checkpoint cache and difference calculation as the app.

```sh
mkdir -p .context/tmp
swiftc -O -swift-version 5 -whole-module-optimization \
  Sources/Model.swift Sources/Simulation.swift Sources/History.swift \
  Tools/Bench.swift -o .context/tmp/bench
.context/tmp/bench
.context/tmp/bench
```

The test host reported 15 logical CPUs, macOS 27.2.1 build 26B131, arm64 and Apple Swift 6.4.4. Timings use elapsed uptime. Runs were short and the computer also hosted development work. These are observations on this machine. Thermal throttling, background activity and allocation history can affect sustained results.

## Independent worlds

Each row covers the same 8 origins, seeds 0 through 7, with 120 annual steps each. The denominator is wall time, including initialization and counting the living population before each step. Summing those counts gives 532,795 person-years across 960 world-years. Every lane group checked its seed, cumulative person-years, final resident count, savings and record count against the single-lane run. The deeper replay tests live in `Tests/Integrity.swift`.

| Maximum lanes | Wall seconds A / B | World-years per minute A / B | Person-years per second A / B |
|---:|---:|---:|---:|
| 1 | 1.112 / 1.133 | 51,775 / 50,852 | 478,921 / 470,382 |
| 2 | 0.635 / 0.668 | 90,643 / 86,193 | 838,443 / 797,284 |
| 4 | 0.409 / 0.376 | 140,758 / 153,019 | 1,302,000 / 1,415,412 |
| 8 | 0.257 / 0.205 | 223,738 / 281,570 | 2,069,561 / 2,604,498 |

These rates use unrounded elapsed time. Short trials extrapolated to a minute can exaggerate sustained performance. A lane is a scheduled unit of work. The OS chooses physical CPU placement. Butterfly Hunter additionally retains the control censuses, compares identities each year, writes reports and checks budgets. Use the recorded search duration in the morning report for Hunter throughput.

## Historical interaction

Seed 731. Each column reports runs A and B. Percentiles are nearest rank. For the seven archive rebuilds, the 95th percentile equals the slowest result.

| Operation | Samples per run | Median ms A / B | 95th percentile ms A / B |
|---|---:|---:|---:|
| Fork and compute year 41 after a detour | 64 | 1.117 / 1.038 | 1.856 / 2.020 |
| Warm seek, one timeline | 200 | 5.016 / 4.977 | 11.213 / 10.758 |
| Advance both timelines and compare lives | 60 | 2.628 / 2.174 | 4.129 / 3.075 |
| Validate archive in memory and rebuild year 100 | 7 | 102.305 / 114.191 | 125.619 / 136.091 |

- The fork test starts from a retained year-40 census. It redirects each of the first 64 living IDs to the district after their expected destination. Editing branch metadata alone took at most 0.003 ms, near timer precision.
- The seek test first computes year 200. It requests each earlier year once in a fixed permutation, `79 × i mod 200`. The default cache fits all 26 checkpoints for this single timeline. Many active branches can evict early checkpoints and make seeks slower.
- The synchronized comparison builds a school in district 3 after year 40. For each year through 100, it requests both histories concurrently, fetches both tips and computes the difference. The measured rate was 21,199 and 26,162 pairs of annual transitions per minute. This is CPU throughput for a pair of censuses. The rendering loop has separate costs.
- Archive timing starts from serialized bytes already in RAM. Each sample constructs a fresh cache, validates the checksum, replays the selected branch, then checks equality against its original world outside the timed region.

## Space and endurance

A fresh process first created year 40 of seed 731 with 491 living residents and 5,435 records. Three sibling timelines each added a school in a different district, then advanced to year 100. Their heads contained 665, 671 and 675 residents. The default history cache retained the three histories and shared prefix.

| Resident set, MiB | A | B |
|---|---:|---:|
| Origin ready | 14.297 | 14.391 |
| First child ready | 36.609 | 37.344 |
| Second child ready | 58.844 | 58.828 |
| Third child ready | 80.156 | 80.344 |
| Mean increment per child | 21.953 | 21.984 |

The Mach task resident size includes runtime and allocator overhead. The increment is measured after computing 60 additional years per child with checkpoints, before cache eviction. Branching initially shares value storage. Advancing a branch copies mutated buffers, including the append-only record array. The cache bounds checkpoint and tip counts, so linear extrapolation to many branches would be misleading.

The origin archive was 257 / 256 bytes. The four-timeline archive was 624 / 625 bytes. It contains the replay recipe and integrity envelope. JSON encoding order and escaping can vary. Each run verified the decoded book and regenerated world.

A separate uninterrupted seed-731 simulation reached **year 500** in 0.711 / 0.708 seconds with 669 living residents and 129,076 records. The observed population range including the initial census was 300 to 698. Food and coin flow identities held every year. This exceeds the 200-year interactive horizon and exercises one sample of long-run behavior. See [model checks](Simulation.md) for the larger cross-seed sweep and the first failed calibration.
