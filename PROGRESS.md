# Ledger development · 2026-12-17

Phase 0 approved. Development branch development/ledger off Iron de02504. Open Ledger.xcodeproj (shared Ledger scheme, Xcode 16+ project format, iOS 17+, no paid dependencies). Original Iron.xcodeproj is retained. No iPhone installation. Approved private build mirror [dhyanshirashyad/Ledger](https://github.com/dhyanshirashyad/Ledger) at 41591c0 mirrors reviewed source, licensing and tests from 122fa38. No user data uploaded.

## Implemented in source, pending Apple validation

- E1–E5 · Five SwiftUI tabs, original icon, offline v5 Core Data model based on Iron v4, custom exercises and historical snapshots. Draft autosave, prior results, repeat, side completion and targets, tags, optional effort and timed sets, rest alerts, history editing, notes, unit conversion and plates. Supersets are named groups.
- E2 · Settings → import Iron v1–3 or JSON. Keep local ID/date matches, preview counts, preserve custom definitions. Unsupported versions and missing dates fail closed. Ledger backup v1 is a JSON envelope with SHA-256 over base64-encoded journal bytes (digest computed on original bytes). Unencrypted. Checkpoint before replacement, compare reread and attempt rollback if mismatched. Keep independent copies of originals.
- E6/A1–A4 · Per-side rep PRs, metric and date filters, Brzycki, body-mass ratios, asymmetry, double-progression preview. Direct and weighted muscle credits, source drill-down, optional recalculation, weekly targets. Templates and calendar-anchored cycles with rest days, weekly comparisons and duration estimates.
- A5–A6 · Body mass, circumference and rolling mean charts. Local preview/export of aggregate JSON. No AI calls. Optional HealthKit (off by default) offers body mass preview/import and manual workout export.

- Equipment snapshots, variants, accessory multipliers, template editing and prior-set prefill. Activation periods retain routine versions. Adherence matches a template once on the due date with skip/move controls. Overview panels can be reordered. Filter performance by phase, effort, set type and reps. Photos are private local copies excluded from backups and reports.

## Readiness review against REQUIREMENTS.md

- E1–E2 · The default build excludes HealthKit code. Store access is isolated to the main actor. Opening SQLite throws on failure, exercise snapshots are checked against their IDs, and invalid replacements leave the last checkpoint intact. There is no automatic store upgrade path beyond v5 or per-conflict merge. Local matches win and missing nested IDs are generated.
- E3–E6 · Supersets are labels. Validate tap count, keyboard entry, accessibility, timers while locked, draft recovery, history correction and in-place updates on the phone. Set and effort filters no longer hide historical loads when evaluating PRs.
- A1–A4 · Gaps include working averages, drop-off and period summaries, muscle heatmaps and mapping history, rotation target editing during comparison and browsing related variants together. Adherence relies on template and due date.
- A5–A6 and optional · No automatic phase retention summary, selectable report fields, plate inventory, accent selector or plateau flags. Photos need separate retention. Confirm Health permission denial and export on a supported signed device. Watch remains deferred.

## Verified and blocked

- Windows Swift 6.4.4 · All 25 portable XCTest cases passed in Debug and Release. Release ran from a fresh extraction of Ledger-iPhone.zip at be28c75, newer than the private mirror. Includes five public Iron fixtures, 246 overlapping workouts, edited dates, corrupt backups, partial pairs, PR filters, muscle attribution, rest days and DST. Nonfatal Windows SDK wchar_t and build shortcut symlink warnings.
- Checks/verify.py, Swift frontend parsing for iOS 17 with Health off and on, shell syntax and three synthetic simulator selection cases passed. No Apple SDK type checking here. Xcode must verify SwiftUI bindings and types, Core Data code generation and model inclusion, and optional HealthKit linking.
- [Hosted attempt](https://github.com/dhyanshirashyad/Ledger/actions/runs/50201426677) stopped before runner startup at a billing restriction. No retry or upload. Follow [local Mac and iPhone checks](IPHONE.md). Seven iOS tests are pending, including SQLite reopen, checkpoint recovery and five-screen loading. Native compilation, signing and device behavior remain unverified.
