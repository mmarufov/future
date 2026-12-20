# Butterfly Hunter

Open **Butterfly Hunter** from the valley. The report menu includes the [bundled search](Morning.md) and local searches. Click a trial, move across its large chart to read annual counts, then select **Replay**. The game checks the recorded measurements against a fresh pair of simulations before opening those histories in a new archive.

## Run a search

1. Return to a year you want to preserve. Earlier interventions on the selected branch remain in force. Future interventions beyond this census are excluded from both worlds.
2. Open Hunter. **New experiment** shows the active seed and year. The report to its right can belong to a different seed or year.
3. Pick limits and choose **Start hunt**. The panel can stay open. You can also close the panel and play while workers continue. Leave the app running. The optional idle sleep setting uses [Apple's activity API](https://developer.apple.com/documentation/foundation/processinfo/activityoptions/idlesystemsleepdisabled) during the active search. Explicit sleep, lid closure or power loss can still interrupt a run.
4. Pause to replay a finished trial while retaining the unfinished work. Resume continues the same search. Cancel discards unfinished trials. Completed trials remain on disk. If the app exits mid-search, open the partial report and select **Resume interrupted search**.
5. **Lives**, **Births**, **Savings**, **Delayed**, **Fading** and **Frontier** browse personal changes. **Resilience** shows district and society changes. Use a name, location or trial number to search within the chosen ranking.

## What gets compared

A run has one seed, one history through the fork and a fixed number of years. Each candidate gets one intervention at the start of the next year. The control gets none. All pairs share the same deterministic draws for corresponding decisions. A shared control trajectory saves time. The underlying random addresses remain independent of the trial number, search order and worker scheduling.

The design borrows the synchronized individual comparison in [Keeping the Noise Down](https://pmc.ncbi.nlm.nih.gov/articles/PMC2761656/) and respects the [limits of common random numbers](https://business.columbia.edu/sites/default/files-efs/pubfiles/4261/glasserman_yao_guidelines.pdf). Reusing the control creates dependence across comparisons. The search is exploratory within one fictional history. It provides neither independent replications across seeds nor a population estimate. [Formalizing the Role of Agent-Based Modeling in Causal Inference](https://pmc.ncbi.nlm.nih.gov/articles/PMC4351348/) explains why interpreting model contrasts as real effects requires stronger assumptions.

Hunter generates a finite list from adults alive at the fork. For each, it includes visits to districts other than their next control destination, grants of one and five coins, a book if skill is below 100, and an introduction to an available stranger when possible. The stranger is the next eligible person in a seeded permutation, excluding present friends and partners. Duplicate pairs disappear. This samples potential introductions. It does not enumerate every pair.

The wider changes include schools, workshops and drought in each district, plus the bridge and education charter when absent. A separate permutation mixes each list. Starting at trial four, every sixth place is reserved for a wider change until these run out. Small candidate sets can append the final wider changes at the end. This deliberate sampling means the mix of trials does not reflect natural frequencies.

### Reading measurements

| Measure | Definition |
| --- | --- |
| Lives | At a census, count an identity once if alive in only one history, or alive in both with different occupation, home, partner, culture, friend IDs or known technologies. Excludes wealth, skill, visit destination, friendship intensity and dead people in both worlds. The count can exceed either population since the two living sets can differ. The valley comparator uses a broader set of attributes and includes past residents. |
| Births | Count the identities ever born by the final year in exactly one world, including those who subsequently died. The identity key uses both parents and birth year. A changed year yields a different person under this rule. |
| Savings | Sum personal wealth across living people. The list shows alternative minus control. Ranking uses the absolute gap. District treasuries are separate. |
| Delayed | Restrict to personal trials with a zero living trace through the first quarter, rounded down to whole years with a minimum of one. Rank positive final counts from high to low. A difference in savings may be visible earlier. |
| Fading | Rank by the peak living difference minus the final living difference. A zero endpoint says nothing about unmeasured traits. |
| Resilience | Order wider changes by fewest final living differences. The least disruptive result among tested changes can still have a large effect. |
| Frontier | A personal trial remains if no other personal trial matches or exceeds its final living count, exclusive births and absolute savings gap while strictly exceeding at least one. This is [Pareto dominance](https://esa.github.io/pagmo2/docs/cpp/utils/multi_objective.html) for maximized outcomes. Equal rows remain, sorted by final living differences. |
| Discoveries and forest | Counts of distinct technologies discovered historically and the sum of woodland units in all districts at the endpoint. |

The list shares a vertical scale across all traces in the report. The selected trace uses its own peak. The chart starts at zero at the fork. Each point thereafter is one annual observation. Ties in every ranking use ascending trial number. No weighting converts savings into people or implies an intervention's intrinsic value.

## Limits and persistence

The search loop runs on a utility queue. It keeps one source, one completed control, annual living censuses for that control, a bounded batch of private alternate worlds and compact result records. Swift copy-on-write shares initial values until mutation. Each worker checks the pause/cancel condition and limits before the next annual step. The coordinator saves completed batches at most twice per second plus a final checkpoint. An interrupted run can lose uncheckpointed work. Reopening fills missing candidate indices after checking the saved control summary and intervention identities.

| Control | Enforcement |
| --- | --- |
| CPU | 1 to 8 worker slots, capped by the active processor count. Grand Central Dispatch can schedule fewer. This limits simultaneous simulation workers, not CPU percentage. |
| App memory | A soft cap on sampled whole-process resident size in MiB, including the UI when present. Sampling uses Mach task info with a peak-resident fallback. Memory can rise between checks during a year, serialization or rendering. No OS-level reservation. |
| Report size | 1 to 64 MiB per JSON report. The writer reserves space for metadata, checks actual encoded bytes, then atomically replaces the checkpoint. A temporary copy can coexist with it. Prior reports remain available and consume separate space. |
| Time | 1 to 720 minutes of active uptime excluding user pauses. Finishing an in-flight annual step and writing the last checkpoint can exceed the limit. |
| Scope | Up to 8,192 trials, capped at distinct candidates. The UI offers up to 100 years, the CLI up to 200. Searches end by year 200. A prefix may contain up to 126 previous changes to leave room for the replay branch. |

App reports live under `~/Library/Application Support/Fracture/Hunts/` or `$FRACTURE_HOME/Hunts/` for an isolated run. The bundled collection is `Resources/Morning.json`. File versions and recipe validation catch basic format errors. Replay compares annual counts, all stored endpoint measurements, the example birth, title and intervention. Matching these measurements does not establish equality of unrecorded state or authenticate an edited file.

## Headless use

From the workspace root, choose an unused output path. The wrapper compiles a local optimized Swift binary, requiring Apple's developer tools. The signed app includes the same search engine and requires no compiler for normal use.

```sh
./hunt.sh --seed 731 --fork 20 --years 40 --trials 1024 --workers 4 \
  --memory 2048 --storage 8 --minutes 30 --out .context/tmp/replication.json
./hunt.sh --verify Resources/Morning.json --trial 710
./hunt.sh --verify Resources/Morning.json
```

During a CLI search press Control-C once to cancel and checkpoint. Use `./hunt.sh --resume .context/tmp/replication.json` for cancelled or interrupted reports. The command preserves completed files and refuses to overwrite an existing search. Run `./check.sh` for reproducibility, isolated reruns, checkpoint and lifecycle coverage.
