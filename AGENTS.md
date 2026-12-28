# Working in this repository

Read [status](PROGRESS.md) first, then only relevant sections of [roadmap](ROADMAP.md), [requirements](REQUIREMENTS.md), [architecture](ARCHITECTURE.md) and [audit](AUDIT.md). Preserve [vision](VISION.md). Phase 0 approved. Develop Ledger.xcodeproj incrementally without changing the installed Iron app. Apple signing is deferred.

- Keep focused commits tied to requirement IDs. Preserve upstream attribution, LICENSE, old models and fixtures. Check artwork and dependency rights before inclusion.
- Prefer existing tested behavior. Keep calculations portable and deterministic. No unapproved external services, analytics telemetry, distribution, paid actions or signing changes.
- Never commit personal exports, photos, health records, keys or provisioning material. This checkout is under OneDrive. Keep private samples outside synced folders, Git and CI. Use synthetic examples for new tests.
- No destructive restore, silent data repair, implicit side duplication or missing-to-zero conversion. Version storage and backup independently. Demonstrate rollback before changing user data.
- Run relevant tests from the roadmap. Record command, environment, failures and untested platforms. Windows checks cannot establish iOS behavior. Update PROGRESS and affected documents as decisions and results change.
