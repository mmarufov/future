# Reading the valley

Drag to pan. Scroll or pinch to zoom. Right-drag or Option-drag to orbit and tilt. Double-click a district to frame its market. A click opens a resident or district. Rest the pointer over a building, crossing, field, pennant or moving figure for more context. In a dense street, zoom in first. Picking compares projected positions, so an overlapping roof can hide a nearby walker who is still selectable.

The camera is orthographic. Wide views show the valley along its long axis. Narrow panes automatically turn it a quarter turn so the river runs up the display. Both timelines use the same camera parameters and the same transform for SwiftUI labels, Metal geometry and pointer interaction.

## What the miniature means

| Feature | Reading |
|---|---|
| Walkers | One figure for each living resident. Coats indicate occupation. Farmers wear ochre, makers rust, teachers teal, merchants plum, scholars blue and children light blue. |
| Trips | The renderer connects the year's recorded market origin and destination. It uses shortest hop count over the modeled roads and bridges. Local visitors use a market circuit. People can move home later in the annual update. |
| Bridge | The central crossing appears only when the model opens the route between Bellwater and Low Quay. |
| Homes | Housing capacity fills lots in a seeded order. Each lot stands for four places. Extra floors represent density beyond the first 33 lots. |
| Towers with green roofs and flags | Schools occupy up to three dedicated footprints per district. The market itself has a regional landmark. |
| Double chimneys | Workshops occupy up to twelve footprints. Additional workshops can add floors. |
| Watermill | At least one living resident knows the waterwheel and the district has a workshop. A stack, observatory or field channel similarly marks local knowledge of steam power, optics or irrigation on a corresponding structure. |
| Market pennant | The most common local tradition. Orchard uses green, Forge uses red, Lantern uses amber and Tide uses blue. Ties use the lowest index. |
| Fields | One plot per three farmers, rounded up, up to four plots. A reported food shortage browns the crops. |
| Trees | The district forest stock controls candidate trees around town. Unbuilt lots have garden trees. Seeded distant forests and hills frame the inhabited valley. |

These are visual encodings of district totals and resident knowledge. The inspector holds exact counts, including buildings above the visual caps. Individual house ownership, mill output and tower use are outside the model. Market slots drive meetings in the simulation. The walkers illustrate itineraries on a loop, so seeing two figures pass each other does not imply a meeting. At founding and birth, the local circuit is illustrative. Zoom, animation time, seasons, clouds, shade, light levels and water motion never change a simulation result. Pausing freezes annual history while wind, water and the route illustration continue.

## Engineering choices

The renderer uses Swift, MetalKit and inline Metal Shading Language. There are no downloaded models, texture packs or linked game engines. [Apple's SceneKit migration guidance](https://developer.apple.com/documentation/realitykit/bringing-your-scenekit-projects-to-realitykit) describes the framework's maintenance status. RealityKit would simplify an authored scene. Direct Metal better fits this map's shared camera math, repeated instanced geometry, explicit render targets and headless capture. The app [builds its shader library from source](https://developer.apple.com/documentation/metal/mtldevice/makelibrary%28source%3Aoptions%3A%29) on the Mac, avoiding an external shader compiler at packaging time. First-use compilation can add latency.

The [implementation](../Sources/Atlas.swift) partitions meshes by update frequency. Terrain and distant vegetation change with the seed, roads with the bridge, and building batches with their districts. A repeated SwiftUI publish with the same world exits before geometry work. Full value equality also distinguishes different histories sharing a seed and year. Each render view owns its GPU buffers. The views share camera state, and the simulation remains in its own CPU data structures.

A 3072² directional depth pass supplies filtered shadows. The color pass uses instanced walkers and trees, procedural water glints, changing cloud bands, local night lighting, distance haze and a [four-sample resolve](https://developer.apple.com/documentation/metalkit/mtkview/samplecount) where supported. [Depth testing](https://developer.apple.com/documentation/metal/calculating-primitive-visibility-using-depth-testing) handles hidden geometry. Selection rings deliberately stay visible through roofs. The lighting is stylized. There is no ray tracing or physical fluid solver.

## Reproducing the renderer checks

From the source root on a Mac with Metal support, run

```sh
mkdir -p .context/tmp
swiftc -swift-version 5 -O -D ATLAS_BENCHMARK \
  Sources/Model.swift Sources/Simulation.swift Sources/Atlas.swift \
  Tools/AtlasBench.swift -o .context/tmp/atlas-bench
.context/tmp/atlas-bench --capture
.context/tmp/atlas-bench
MTL_DEBUG_LAYER=1 .context/tmp/atlas-bench
```

The [harness](../Tools/AtlasBench.swift) checks projected label anchors in both aspect ratios, district focus after rotation and zoom direction. It starts seed 731, advances 20 years, adds the crossing in one branch, then compares the two year-33 views. The capture option writes four actual Metal frames to `.context/tmp/valley-{day,bridge,night,center}.png` and checks that the control and altered PNGs differ. The simulation tests separately assess cause and effect.

The following results come from two optimized runs on December 17, 2026, on an Apple M5 Pro with 24 GiB of unified memory and macOS 27.2.1. Both used 4× MSAA. A third run with Metal API validation enabled finished without diagnostics. Each trial discarded 10 warmup frames, timed 120 moving-camera frames and waited for command completion. The split trial used two renderers with different populations and equal total pixel count to the single trial.

| Measurement | Single 1600 × 1000 | Pair of 800 × 1000 views |
|---|---:|---:|
| Living residents drawn | 450 | 450 and 445 |
| Mean offscreen frame, ms | 2.06 / 2.12 | 2.38 / 2.33 |
| Frame p50, ms | 1.73 / 1.70 | 2.09 / 2.31 |
| Frame p95, ms | 4.57 / 3.83 | 4.43 / 2.66 |
| 1,000 unchanged renderer updates combined, ms | 0.09 / 0.08 | 0.18 / 0.16 |
| New census geometry p50, ms | 3.17 / 3.47 | 7.84 / 7.27 |
| New census geometry p95, ms | 4.10 / 4.67 | 10.13 / 10.56 |

The geometry test timed 40 further annual world updates after the rendering test. It excluded the simulation step itself. Both percentile columns use the sorted sample at zero-based index `floor(n × percentile)`. Timing varies with driver caches and machine load. The frame test includes command preparation, GPU execution and synchronization. It excludes simulation, SwiftUI view construction, window composition, display refresh and capture encoding. The interactive view requests **30 frames per second** to limit energy use. These short offscreen tests do not establish a sustained display rate.

During review, the first version left wide empty margins around short rows of identical houses and fields in tall panes. The revised camera turns for split comparisons. Seeded lot ordering, garden trees, skewed crop rows, market architecture and local technology signs make districts easier to tell apart. The map remains an abstraction of six fixed districts. Individual paths can overlap and props can intersect at steep viewing angles.
