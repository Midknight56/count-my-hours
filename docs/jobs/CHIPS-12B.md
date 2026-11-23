# Job CHIPS-12B: every read shows where it ran (source chips on web and Android)

Worktree: `C:\Users\adria\projects\count-my-hours-j12` (branch `journeys12`, which holds the judge walk tests).

## Why

The judge walk (`web/tests/e2e/judge-walk.spec.ts`, `android/app/src/test/java/com/midknightltd/countmyhours/ui/JudgeWalkTest.kt`)
fails because the source chip ("On this device" / "In the cloud", keys `chip.device` / `chip.cloud`) is missing:
- web: the rule card screen (rule reader result) shows no chip;
- Android: `SourceChip` (`ui/Components.kt:268`) is used only on the model screen; S06 schedule photo, S08 stub
  check, S10 payroll note and the rule cards show none. Web shows a chip on S04, S06, S08, S10 (`ui/parts.tsx` SourceChip):
  match web, screen by screen, with the same rule for the source (the read's reported source; unknown shows no chip).

## What to build

Add the chip to each screen above, on web and Android, where the answer is shown, with the same placement as web.
S04 Add shift is NOT yours (another job is changing it now); leave its files alone. If a judge walk step about S04
still fails only because of S04, say so in your final message and leave it.

## Done check

`HYBRID_KIT=C:/Users/adria/projects/hybrid-kit-vendor node tools/fill-kit.mjs` first. GAME_GUARD_ALLOW=1.
Hold `C:\Users\adria\projects\gradle.lock` for Gradle (write `aw-shell-hours CHIPS-12B`). Never delete a gradle.lock
you did not write: if it exists, wait. Headless browsers only.

```bash
npm --prefix web test
npm --prefix web run build:e2e && npm --prefix web run e2e
(cd android && ./gradlew :app:testDebugUnitTest)
node tools/gates/layout_gate.mjs && node tools/gates/a11y_gate.mjs
```

## Must not

Touch S04 files, `shared/`, `ios/`, `firebase/`, `configs/`, the judge walk tests' expectations (fix the app, not
the check), any secret, or other repos. Commit (the lane commits).
