# Ledger on a personal iPhone

## Build on a trusted Mac

Extract Ledger-iPhone.zip and open Terminal in the extracted Ledger folder, next to Ledger.xcodeproj. Use Xcode 16 or later compatible with the phone, with iOS platform support and an iOS 17+ iPhone simulator installed. Launch Xcode once to finish setup. This source package includes the Iron license and public test fixtures. No hosted run or paid account is needed for these checks.

```bash
bash Checks/apple.sh baseline
swift test
open Ledger.xcodeproj
```

The baseline builds unsigned iPhone Release, checks the executable and compiled model, then builds Debug for Simulator and runs seven hosted tests. Expect 25 more tests from Swift Package Manager. Without a simulator, use `bash Checks/apple.sh device` for just the unsigned build. An unsigned build cannot be installed directly. If a check fails, keep the first compiler error, Xcode version and any printed .xcresult path. Keep logs private.

## Sign and install

1. Choose the Ledger scheme. In Xcode Settings → Accounts add your Apple Account. Select the Ledger app target → Signing & Capabilities → Automatically manage signing. Choose a free Personal Team or an already authorized team. Set a unique bundle ID distinct from Iron. Leave LEDGER_HEALTH at NO.
2. Connect and trust the unlocked iPhone running iOS 17 or later. Pair with Xcode and enable Developer Mode under Privacy & Security when prompted. Select the phone as the destination and use Product → Run. [Apple device instructions](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices).
3. Stop the debugger, then launch Ledger from the Home Screen. Start with disposable data and keep Iron installed.

## First workout check

1. With a fresh journal, enable background rest alerts in Today → Settings and data. Go offline. Start an empty workout, add **Dumbbell row** and enter 10 kg × 8. Complete both sides twice using **Both equal** and **+ Set**. Lock the phone during a rest and check the alert.
2. Add a third set and complete only the left side at 10 kg × 8. Add a set note, leave the field, then quit and reopen. Resume the same draft and check that the right side is still pending. Finish with that side incomplete.
3. In Insights → Strength → Volume load expect **240 kg·reps left and 160 right**. Under Muscles expect **2.5 weighted sets for Lats and 1.25 for Biceps**. Check the pending side and note in history. Switch to pounds and back to confirm the underlying loads survive.
4. Export a journal backup outside Ledger. Change a note and save, then preview and restore the backup. Relaunch and check the original note, counts and sides. Run again from Xcode over the existing installation and verify the journal survives.
5. Only after these checks, preview a copy of an Iron backup. Cancel once and check that nothing changed. Compare dates, counts, notes and exercise order before relying on imported history. Reopening the same file should add nothing. Keep the original backup and Iron intact.

## Renew and update

Export before each update. Backups are unencrypted and exclude photos. Keep original photos separately. Use the same team and bundle ID every time, including after replacing the project folder. Run over the existing installation. Do not delete the app to fix signing failures. [Apple's free provisioning profiles expire after seven days](https://developer.apple.com/help/account/basics/about-your-developer-account), so arrange regular access to Xcode for renewal. No permanent free Windows-only installation has been verified.

## Optional Apple Health

After the baseline passes, `bash Checks/apple.sh all` adds an unsigned HealthKit build and usage description checks. Only enable LEDGER_HEALTH = YES for signing with a team that supports [HealthKit on the chosen identifier](https://developer.apple.com/documentation/Xcode/configuring-healthkit-access). On a supported phone, verify denied access leaves local data intact. Preview weight before importing and repeat the preview to check duplicates. Export only a real workout that is absent from Health, then verify it in Health. No automatic sync.
