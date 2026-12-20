# Delivery and acceptance plan

Development is underway. Exit tests remain required before daily use. [Requirement IDs](REQUIREMENTS.md) · [design](ARCHITECTURE.md) · [evidence](AUDIT.md). No daily switch before the data and device gates pass.

| Phase | Depends on | Deliverable and exit test |
|---|---|---|
| 0 · Discovery | Upstream | Source audit, fixture inventory, workflow, product and architecture review. User accepts direction or revises it before implementation. |
| 1a · Feasibility (E1) | Review, phone OS and signing options | Capture baseline build errors, enable repeatable phone scheme and offline launch under a unique ID. Run inherited tests and record failures. Install a disposable build on the actual phone and demonstrate an update/re-sign preserving a sample record. Agree a sustainable renewal path or pause daily-use rollout. |
| 1b · Storage (E2–E3) | 1a | Freeze model fixtures, prototype migration and portable restore, then test draft persistence and a minimal original logger layout. Reopen after force quit, low space and interrupted upgrade. Prior generation remains readable after every injected failure. |
| 2a · Import (E2) | 1b | Read-only preview then staged import. Pass reconciliation suite below and a private local dry run on a copy of the user's export. Produce a discrepancy report before approval. Restore a new backup into an empty store and compare all supported fields. |
| 2b · Logger (E3–E6, O1) | 1b, 2a before using real data | Implement session, templates, history edits and side results. Complete one unchanged set in one tap. Test previous fill, copy, reorder, substitution, supersets, timers, undo, timed exercise and interruption between sides. Reopen after each edit. Verify original prescription and later PR updates. Plate calculator can follow. |
| 3 · Performance (E6, A1, A4, O2) | Stable results | Add comparable series, body mass input for relative metrics, PR timeline, filters and optional rule preview. Pass reference cases, sparse history and ties. Verify each chart point against its source and that dismissing suggestions changes nothing. |
| 4 · Muscles (A2) | Stable results, approved counting rules | Version mappings, targets and traceable reports. Pass side, modifier, parent, calendar and remapping examples below. Unmapped work visible. |
| 5 · Routines (A3) | 4 and templates | Use one attribution engine for preview and actuals. Change a set and verify immediate comparison. Test ULR, ULULR, A/rest/B/rest, all-rest, missed/moved days, travel, DST and revision changes. Reject empty cycles. Count each scheduled occurrence once. |
| 6 · Progress (A5, O3) | 3, privacy review | Measurements, phase comparison and optional adapters. Validate irregular sampling, unavailable data, denied access, duplicate Health events, edits and deletes. Photos only after local isolation, selective restore and deletion tests. |
| 7 · Readiness (E1–E6) | Core phases and device access | Compare representative workouts against Iron on the same phone. Test large text, screen reader, both themes, airplane mode, background timer, crash recovery, long history, upgrade and expired-signing recovery. No unexplained data discrepancies or lost confirmed sets. Keep Iron until independent restore is proven. |
| 8 · Report (A6) | 3–5, export privacy tests | Generate a schema-tested local report reproducibly from fixed input. Inspect redactions and cancellation offline. No network calls. Can move earlier once these dependencies pass. D1 needs separate review. |

### Reference suite to automate

- **Import** — Copy upstream SQLite fixtures including sidecars before running v1/v2/v3→v4 and candidate migrations. Independently test the three backup envelopes against [counts](AUDIT.md), standalone JSON and missing dates. Check order, IDs, rep bounds, tags, timestamps, totals, custom definitions, plan links and notes. Replay twice, reformat JSON, import v2 then v3, edit locally then reimport. Expect 246 distinct workouts across v2/v3 and preservation of unique metadata. Exercise duplicate IDs, identical legitimate sets, missing references, unsupported versions and truncated files. Failed imports and cancelled previews leave live data unchanged.
- **Recovery** — Terminate during save, after staging and after pointer switch. Corrupt archive or hash, simulate insufficient disk and locked files. Recover either complete old or verified new data. Include draft, custom exercise and pending side. Test an independent device restore before trusting backups.
- **Strength** — 100 lb = 45.359237 kg. Switching units twice preserves stored precision. 90 kg × 7 gives 108 kg Brzycki, 90 × 1 gives 90. Suppress 0 and 37 reps. A same-series 92 × 7 beats 90 × 7. Another machine starts a distinct series. At 80 kg body mass, +20 gives 100 kg system load and 1.25× relative load. Equivalent 15 kg assistance gives 65 kg. Unknown body mass suppresses both system figures.
- **Sides** — Three matching pairs at 10 kg × 8 per arm give 3 exposures per arm and 480 kg·reps total. Missing final right gives L3/R2, 400 kg·reps and 2.5 combined under the proposed average. No imputed right PR. Two dumbbells at 10 kg × 8 and a combined 20 kg × 8 each give 160 kg·reps.
- **Attribution** — Four direct plus six indirect at 0.5 give seven credits. A 0.5 strap multiplier on just the indirect forearm component gives 5.5. Two chest subdivisions hit by the same set give one chest exposure. A second workout that day increases sessions, not days. New mappings must leave the recorded view unchanged.
- **Planning** — Ten direct sets across two days of a five-day rotation give 14 sets and 2.8 training days per seven days. Adding one set gives 15.4. A missed session affects adherence, never the template. Verify local midnight, week boundaries and leap days.

## Windows to iPhone

1. **Windows development.** Keep Git local initially. Swift 6.4.4 and native build prerequisites are installed. See [installation notes](IPHONE.md) for Apple validation. Use swift test in the proposed portable package. The existing Xcode project and Core Data XCTest suite require Apple tooling.
2. **Build checks.** The approved private Ledger remote takes reviewed build snapshots only. Keep upstream Iron separate. Do not assume a public fork can be private. Review upstream fixture contents before mirroring. No credentials or personal data in CI. If hosted builds are unavailable, run the same checks during Mac access.
3. **Cost control.** Start manual-only with a short timeout, cancel superseded runs and retain minimal logs. Check [GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions) and [hard stops](https://docs.github.com/en/billing/how-tos/set-up-budgets) before enabling. GitHub Free lists 2,000 monthly included minutes for private use, shared across account usage. Do not budget this as 2,000 macOS wall minutes. Confirm runner accounting, remaining quota and storage. Disable paid overage or leave CI off. Standard public runners are free but publication is unnecessary.
4. **Mac or hosted macOS.** Select a [runner](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) and installed Xcode matching the SDK. Record versions. Inspect targets and available devices first. Use the shared Ledger scheme with LedgerStorageTests. Run swift test separately for the portable suite. Illustrative commands after setup, not run here.

```sh
xcodebuild -version
xcodebuild -list -project Ledger.xcodeproj
xcrun simctl list devices available
# Set SCHEME and SIM_ID from the configured project and runner
SCHEME=Ledger
xcodebuild -project Ledger.xcodeproj -scheme "$SCHEME" -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Ledger.xcodeproj -scheme "$SCHEME" -destination "platform=iOS Simulator,id=$SIM_ID" test
```

5. **Installation.** Use a trusted Mac, compatible Xcode, a unique stable bundle ID and authorized team. Enable automatic signing, pair the phone, enable Developer Mode as required and run on device. Retain team and identifier on updates. Back up before renewal. Never uninstall to troubleshoot without a verified independent copy. [Apple device workflow](https://developer.apple.com/documentation/xcode/distributing-apps-to-your-development-devices). An unsigned simulator build cannot install on iPhone.
6. **Signing decision.** Prefer an already authorized paid team for direct device testing. Verify its role, permitted use, available capabilities, profile expiry and renewal access. Do not assume permanent installation. [Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account/) profiles expire in seven days, making sporadic Mac access impractical for daily use. [Program enrollment](https://developer.apple.com/help/account/membership/program-enrollment) costs US$99/year if purchased separately. [TestFlight](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/) requires upload and builds expire after up to 90 days. Defer pending licensing and distribution review.

**Cost boundary** — Core operation targets zero recurring expense. Build minutes, Mac access and Apple enrollment are separate. No dependable permanent free installation with only occasional Mac access has been established.
