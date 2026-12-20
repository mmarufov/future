# Finding a particular past

A world is one completed census. A branch is a command added to a prefix. A history is the evaluation of that recipe. The distinction matters because the player can drag through years, follow a person between branches or reopen a finding without trusting a stored image of the answer.

## Recipe

[Chronicle](../Sources/History.swift) stores a seed, a root with ID zero, and ordered branch records. A non-root record contains a stable increasing ID, a display name, a parent, a last shared year, a possible intervention and a frontier. One command at most can apply per year. A blank intervention preserves the draw schedule and every transition. Splitting before an earlier action attaches the new branch to the ancestor that actually owned that census. A sibling's future command never becomes part of the new control.

Both displayed lanes advance to the selected year. Rewinding leaves their frontiers intact. A preview in the branch list computes a parent's census at its child's frontier without saving the preview as a new frontier. A leaf may be removed. IDs are never recycled in a history. Import and experiment replay start a fresh cache and a new archive.

[History](../Sources/History.swift) resolves each ancestor to a bounded year range and starts from the latest compatible cached value. The root census is pinned. A bounded set of up to 30 checkpoints retains every eighth year and selected fork boundaries until evicted, plus up to four recent lane tips. An evicted year is always recoverable. The event array, dictionaries, sets and arrays inside a Swift value use copy-on-write. First mutation can copy large buffers including the accumulated event ledger. This is prefix reuse and bounded caching, with real copying costs. There is no claim that years or branches are free. Aggregate census values are cached by owner and year.

[Studio](../Sources/Studio.swift) schedules simulation off the main thread, coalesces scrub requests, and publishes a matched frame after both lanes finish. The cache index is locked only during lookup and insertion. World transitions never run under that lock. Animation time, playback speed, names, selected records, save IDs and the order workers finish do not enter the model. The shuffle button uses ordinary randomness only to choose a profile to open.

## Evidence

A record's ID is its index within one ledger. Causal edges point strictly backward by index, including within a year. A record index is never a cross-world identity. The [graph](../Sources/Threads.swift) walks producer and consumer edges, including a route to an earlier intervention when reachable. The selected path is one path. More than one input can feed a record. Going back to the oldest reachable record is a different query from following the latest reachable intervention. Initial conditions and unlogged annual decisions can also matter. The deliberately sparse provenance graph is incomplete.

The [inspector](../Sources/Investigation.swift) distinguishes the following evidence.

- **Recorded events** have participants, timestamps, details emitted by the rule and any linked inputs.
- **Contributors** are conditions checked or retained as relevant context. An edge can refer to a previous investment or the school available when an occupation was chosen. A linked contributor need not be decisive.
- **Comparisons** show measured census differences. An aggregate association does not identify its mechanism. An interpretation such as a workshop causing an entire savings gap remains a hypothesis.
- **Controlled rerun** starts from the seed, repeats the recorded command schedule through the event and runs a second copy omitting the indicated action. The original record must reproduce exactly. The alternate search checks for a matching kind, title, participant IDs and place that year. A similar event in a different year or with a different title will not match. Later requests still run when feasible. The result concerns that precise match in this model.

The [diary](../Sources/LifeLines.swift) reconstructs annual visits, skill, family and related events with the same world transition. This exposes the mundane trips that never made headlines. It retains entries up to death. People are matched by stable ID. Newborn IDs depend on parents and birth year, so a one-year shift in birth date creates a different identity. The ID has a large finite hash space. A collision stops the simulation rather than silently merging two people.

## Storage

By default the app uses `~/Library/Application Support/Fracture/Worlds/` and the separate Hunter directory described in [Hunter](Hunter.md). The environment variable `FRACTURE_HOME` redirects both. World files contain schema version 1, a JSON payload and its SHA-256 digest in a JSON envelope. Saves use atomic file replacement. Loading checks size, structure, ancestry order, command limits and checksum before reconstruction. The checksum detects accidental damage. It does not authenticate an archive against deliberate modification. The latest readable save reopens at startup. An unreadable save remains on disk. The Hunter report format is separate and validates experiments by replay.

The release fixes the rule set for schema 1. A future release that changes simulation behavior must either ship the corresponding old transition function or change the schema and reject incompatible archives. Checkpoints never cross archive boundaries.
