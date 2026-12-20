# Release verification

Local runs on December 17, 2026 used an Apple M5 Pro, 24 GiB, arm64 macOS 27.2.1 and Apple Swift 6.4.4 in Swift 5 language mode. Build deployment target macOS 14.0. Only this Mac and OS were exercised. The app has an ad hoc signature and no notarization. The tests cover selected seeds, histories, actions and interactions.

## Determinism, isolation and accounting

[check.sh](../check.sh) ran the integrity executable twice as separate processes and diffed the entire result. Both runs agreed. The year-100 nested experiment with seed 731 produced SHA-256 `64e3b710be62245829acdc6e6da7fac639ac3c4f8dce7bcb2c7c89dd58a341a2` for the sorted-key JSON event ledger. The tests also compare complete world values within the process. The digest is specific to the encoding and this ruleset.

| Test | Observed result |
| --- | --- |
| Fresh replay, matched twin, nested histories, selecting an earlier ancestor, eviction, removing a leaf and rejecting a non-leaf removal | Passed |
| Future after save/restore, damaged bytes and invalid ancestry | Passed |
| Twelve concurrent seeks compared with cold replay, 32 nested forks | Passed |
| Every intervention and a 50-year equivalent-route control | Passed |
| Annual resources, participant IDs, backward event links, knowledge sources, parentage, partnerships, friendships and numerical bounds | Passed for the sweeps below |
| Same 24 trials with one and four workers, checkpoint recovery, cancellation, pause/resume, time, memory, report size, write failure, altered measurement | Passed |
| Six featured and two nested trials restored through the game's archive and cache | Passed |

The nine 200-year cases used seeds 0, 1, 2, 42, 99, 731, 2026, 999999 and UInt64.max. Final populations were 676, 598, 631, 670, 660, 664, 668, 645 and 628 respectively. The separate 300-year sweep with seeds 0 through 7 ended at 665, 691, 668, 681, 612, 659, 670 and 607 residents. See the [model notes](Simulation.md) for the initial unsuccessful population calibration, the preserved replay patch, the checks and the limitations of extrapolating from those runs.

## Investigation and native input

[check-ui.sh](../check-ui.sh) needs a logged-in macOS desktop. It uses an isolated save root. Diary entries for Nell Moss matched from year 0 through 20, then differed in year 21. The causal graph found a path from the detour through the meeting, partnership and move to Mae's birth. The suite checked every edge on two path types sampled at a stride of 127 records and compared reachable counts and direct outputs with an independent forward walk. It also checked rapid seek coalescing, dual playback through year 60, family follow, reopening the autosave and creating a twin before the initial fork.

In a first integration run the check for clearing a future event failed. The test had waited on the original controller while the reopened controller was still seeking. The corrected test waits on each actual target and checks both displayed years before retaining the original assertion. It passed.

The native input fixture mounts the real playfield in a nonactivating 1380 × 806 panel and sends mouse events to the test process. An early run missed a fast drag back to year 20. The rail now commits the mouse-up coordinate directly, and the fixture also pumps the event loop between drag points. Three consecutive final runs passed all assertions, including play, pause, lighting, drag to year 63 and rewind to 20, resident selection, bookmark, parent navigation, detour, control equality, synchronized advance, save switching and paired restoration. The tests do not exhaust every window size or replace extended human play.

## Experiment collection

The [morning report](Morning.md) covers 1,024 distinct actions. A separate verifier reran the control and treated history from the seed for each case, including all annual trace values, endpoint measures and witness fields. Two full verification runs passed in 102.53 and 101.23 seconds. A separate calculation directly over the stored JSON confirmed 1,024 distinct actions, 1,004 personal interventions, 20 wider changes, 819 personal changes ending at zero living differences and 461 at zero for the entire trace. A zero on that measure permits differences in savings or other excluded attributes.

The bundled [experiment file](../Resources/Morning.json) has SHA-256 `55c627906ef9e73e5ac3fc18923ce5ea948f5578e4e89640a505d59234eef261`. The [benchmark report](Performance.md) covers simulation cost and memory. [Atlas](Atlas.md) covers Metal and the distinction between offscreen timings and the interactive target.

## Bundle and footage

[build.sh](../build.sh) creates and signs the bundle. [release-check.sh](../release-check.sh) copies it under a fresh directory, runs strict signature verification, checks dynamic-library dependencies, then starts it with a clean environment and separate save location. A second test unpacked the distribution ZIP, checked the signature, compared the embedded report byte for byte and launched the extracted copy both directly and with macOS Launch Services. The application reconstructed the two populations of 580 and 591, 670 living differences and the path to Mae's birth, rendered a 960 × 600 Metal frame and initialized its save directory. The second copy relied on no source files or working-directory resources.

The [tour](../Tools/Shoot.swift) is an automated walkthrough of actual gameplay. A separate build adds a driver that selects a person, opens the editor, applies the same action as trial #710, advances and rewinds the worlds, opens real evidence, and creates a nested branch. ScreenCaptureKit captures only the tour process's own window. The H.264 recording uses evenly spaced video frames, with cuts and accelerated simulation. It has no recorded sound and measures neither frame rate nor real-time input latency. The distribution build excludes that capture driver.

The final capture produced 16 PNG stills and 799 video frames at 1380 × 838. The 20 fps film runs for 39.95 seconds. A full ffmpeg decode with error reporting enabled completed successfully.

Machine-readable text logs are included for the [simulation and reruns](results/verification.txt), [controller and input checks](results/interaction.txt), and [copied application](results/release.txt). Local build paths were shortened in the application log.
