# Requirements for review

Essential gates daily use. Advanced defines the intended analytical product after safe logging. Optional features require an explicit priority decision. Deferred work has no release commitment. IDs map to [acceptance tests](ROADMAP.md).

## Essential

| ID | Observable requirement |
|---|---|
| E1 | Native offline iPhone app with distinct identity, no account or paid runtime. No transmissions without authorization. Support light/dark, Dynamic Type, VoiceOver, reduced motion and one-handed use. |
| E2 | Import Iron history and routines with preview, conflict resolution, reconciliation and repeat safety. Version migrations and portable local backups, validate restoration, roll back failures. Retain notes, order, identities, units and original uncertainty. |
| E3 | Start empty, repeat or use a routine. Search, create, substitute, group supersets and reorder exercises. Edit history. Preserve session, exercise and set notes. Save each confirmed change, resume one draft after interruption. |
| E4 | Show previous comparable performance. Copy set or previous result, confirm unchanged set in one tap. kg/lb, reps, duration, optional RIR/RPE, rep bounds, rest targets and configurable automatic timer. Working, warm-up, drop, failure, top and back-off classifications. |
| E5 | Independently record left/right load, reps, effort, completion and targets. Support both-equal entry, alternating or successive sides, rest after side or pair or off. Incomplete sides remain visible. Distinguish per dumbbell, pair total, bar total, limb, added, assisted and machine loads. |
| E6 | Automatic comparable PRs including by side, transparent previous values and manual correction. Exercise variant and equipment identity separate from display name. Suppress unsafe comparisons. |

## Advanced

| ID | Observable requirement |
|---|---|
| A1 | Interactive trends for load, reps, best set, working averages, volume load, rep PR timeline, estimated 1RM with formula and limits, bodyweight-relative and added-load strength, drop-off, asymmetry, frequency and consistency. Compare periods and weekly/monthly/yearly summaries. Filter by variant, equipment, effort and side. Indicate sparse data. |
| A2 | Versioned direct, indirect and fractional mappings, adjustable strap effects, weekly targets, frequency, planned vs completed, heatmaps, distribution by workout, low coverage and trends. Calendar weeks, rolling 7/14/28/90 days and custom dates. Drill to set, side, coefficient and policy. |
| A3 | Arbitrary ordered training/rest cycles with anchor, manual skip/move, regular/travel/alternate plans, versions and adherence. Edit order, targets and counts with immediate side-by-side weekly volume, frequency and estimated duration changes. |
| A4 | Optional equipment profiles with gym, machine, attachment, grip, angle, range, tempo, straps, belt and assistance. Group related variants for browsing while retaining independent series. |
| A5 | Local body mass history and rolling averages, custom measurements, milestones and phases (cut, bulk, maintenance). Compare strength retention and relative trends by phase when comparable dates exist. |
| A6 | Local Export for AI with selectable dates, metrics, definitions and omissions. Preview before sharing. No service credentials or inferred consent. |

**A2 taxonomy minimum** — upper/middle/lower chest, lats, upper back, spinal erectors, front/side/rear deltoids, biceps, brachialis, brachioradialis, triceps, forearm flexors/extensors, quadriceps, hamstrings, glutes, hip abductors/adductors, calves and abdominals. Preserve unmapped categories. Provide parent rollups without summing overlapping children.

## Optional

- O1 — Plate calculator with configurable bar, units and available pairs. Show remainder for impossible loads. Dashboard card order, visibility and accessible accent choices.
- O2 — Explainable plateau flags and double progression with user-set thresholds, minimum observations and explicit acceptance. No automatic edits.
- O3 — Opt-in HealthKit body mass and completed workouts, later steps and sleep if useful. Private local photos and side-by-side comparison after backup and deletion policy review.

## Deferred

D1 — Watch companion, Siri, widgets, optional cloud features and any model integration. Reassess independently after the phone app proves reliable. No paid API assumption. Exclusions in [Vision](VISION.md) remain out of scope.
