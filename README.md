# FRACTURE · The Butterfly Effect

**What if Nell Moss went to a different market?** Rewind a valley of six towns, change one trip and watch two versions of the same place grow up side by side.

![Nell Moss, a 25-year-old farmer, selected in the sunlit market at Low Quay in year 20](docs/images/Nell.png)

In one history, Nell visits Low Quay and later starts a family with Niko Willow. In another, she takes the road to Alder, meets Quin Bell and moves to Bellwater. Their daughter Mae is born the following year.

By year 60, the two valleys are just **11 residents apart**. Look through the birth records and **182 people appear in only one history**.

[Build and play](#build-and-play) · [Follow Nell](#follow-nell) · [Controls](#controls) · [How replay works](#how-replay-works) · [Six experiments](docs/Morning.md)

## Build and play

FRACTURE runs offline on **Apple silicon Macs with macOS 14 or later**. Install Xcode or Apple's Command Line Tools with the macOS SDK and a Swift compiler that supports Swift 5 language mode.

```sh
git clone https://github.com/mmarufov/fracture.git
cd fracture
./build.sh
open dist/Fracture.app
```

The script builds the icon, bundles the experiment data and signs the app locally. There are no package dependencies, accounts or API keys. The build is ad hoc signed and unnotarized.

## Follow Nell

The first launch opens seed 731 in year 12. Choose **Explore this split** in the opening chronicle. If you've played before, use **Butterfly Hunter → Morning report → Lives → #710 → Replay** to verify and open the same experiment in a new save.

1. In **Changes**, choose **Follow both lives**. Compare Nell's two diary entries for year 21, then close the diary.
2. Choose **From Y20** and step forward twice. Find Mae Bell under **First birth only in B**. Choose **Trace this birth**, then **Last change** to follow the records back to the detour.
3. Return to year 60 and toggle **Births**. Rings mark living residents born in just one history. Someone born in both who died in one gets no ring.
4. Find Nell in **People → Year by year**. Open her year 21 visit, choose **Change a choice** and try a third market. Press **Space** to run both histories.

| Year 22 · Trace Mae's birth | Year 60 · Compare the valley |
| --- | --- |
| [![The event map links Mae's birth to her parents' partnership, Nell's move and housing in Bellwater](docs/images/Map.png)](docs/images/Map.png) | [![Synchronized maps of the original and alternate towns with 580 and 591 residents respectively](docs/images/Futures.png)](docs/images/Futures.png) |

**Try a change that fades.** In **Butterfly Hunter → Morning report → Fading**, replay **#851**. Nell Bay's detour initially changes ten lives by the game's measure. From year 32 onward the count stays at zero, even though the earlier entries in the two ledgers still differ. Of 1,004 personal changes in this [one search](docs/Morning.md), 819 ended at zero.

## Controls

| To… | Use… |
| --- | --- |
| Run or rewind | **Space** to play or pause. Click the speed to cycle through four rates. Drag the ruler or step one year. Seeking ahead simulates the missing years. |
| Split time | **⌘F** or **Fracture time**. The current census stays intact. Your decision takes effect next year. Choose **No change** to create an identical twin. |
| Explore a town | Drag to pan, scroll or pinch to zoom, right-drag or Option-drag to orbit. Double-click a district to focus. |
| Follow a family | Click a walker or find a name in **People**. Bookmark the person or follow descendants under **Family**. Find them again in **History → Following**. |
| Compare any two branches | Open **Timelines**. Mint **A** is the reference and apricot **B** is active. The cameras and dates stay in sync. Swap the two in **Changes**. |
| Investigate | Choose **History → All** to search records. Open **Valley** to see food, public works and discoveries. |
| Save or start over | The game autosaves and reopens the latest world. **⌘O** opens saved worlds, **⌘N** starts a new one, **⌘S** exports and **⇧⌘O** imports into a new slot. |

![Warm windows light a snow-covered town by the river at night in year 60](docs/images/Night.png)

*Winter in the same valley. Lighting, seasons and the walkers' paths are visual. The simulation decides who meets at the market once per year, even if two walkers cross on screen.*

## How replay works

- **A save is a recipe.** [History.swift](Sources/History.swift) stores a seed, branch ancestry and dated choices. It reuses checkpoints shared by both histories and rebuilds missing years on demand. Each archive supports up to 128 timelines, two on screen at a time, over 200 playable years.
- **A detour doesn't reshuffle the dice.** [Simulation.swift](Sources/Simulation.swift) gives random decisions an address based on the seed, year, participant and decision type. Adding a draw for Nell leaves unrelated draws alone.
- **The count depends on who changed.** [Hunter.swift](Sources/Hunter.swift) counts a living identity once if it appears on only one side or differs in home, work, partner, culture, knowledge or friends. Savings alone don't count. Birth identity depends on parents and year, so even a shift of one year can change it.
- **You can challenge a link.** Open a record's **Controlled rerun** to omit an intervention and search for the same year, kind, title, participants and district. The [event map](Sources/Threads.swift) shows recorded inputs. A path alone can't establish that every step was necessary.

Each world starts with 300 founders on the same six-town road network. New seeds vary people, resources and opportunities. The rules are fictional, and saves depend on this version of those rules.

## Verify the game

After building, run these from the repository root. The UI and release checks need a logged-in Mac desktop.

```sh
./check.sh                              # Determinism, branching, society and experiment checks
./check-ui.sh                           # Diaries, event paths, playback and native input
./release-check.sh                      # Copy, verify and launch the signed bundle in isolation
./hunt.sh --verify Resources/Morning.json  # Recompute both histories for all 1,024 trials
```

The screenshots above come from [the game's own walkthrough](Tools/Shoot.swift). On macOS 14.4 or newer, run `./tour.sh` to capture the app window with a separate save directory. Add `--film` to encode a video with a locally installed ffmpeg.

<details>
<summary>Generate six importable saves from the bundled experiments</summary>

Each file opens a pair at year 60. For personal interventions the affected resident is bookmarked. Import one from `dist/Examples` with **⇧⌘O**.

```sh
mkdir -p .context/tmp
swiftc -O -swift-version 5 -whole-module-optimization \
  Sources/Model.swift Sources/Simulation.swift Sources/History.swift Sources/Hunter.swift \
  Tools/Examples.swift -o .context/tmp/examples
.context/tmp/examples dist/Examples
```

</details>

## Field notes

[Design decisions](docs/Design.md) · [History and storage](docs/History.md) · [Society and economics](docs/Simulation.md) · [Hunter rankings and CLI](docs/Hunter.md)<br>
[Simulation benchmarks](docs/Performance.md) · [Metal renderer and map legend](docs/Atlas.md) · [Verification record](docs/Verification.md) · [Asset credits](docs/Assets.md)
