# Job WALK-SYNC: the judge walk tests follow the new docs/JUDGES.md steps (web and Android)

Worktree: `C:\Users\adria\projects\count-my-hours-sr2` (branch `shift-read-2`, which now holds SHIFT-READ-2 and the
merged `journeys12`).

## Why

SHIFT-READ-2 rewrote `docs/JUDGES.md`: step 3 reads the first practice line with the device model ("On this device"),
step 4 reads the other three lines by rules ("Read by rules", nothing sent, only the first shift in the Ledger model
counts), plus a "Check a written break" section. The walk tests from JOURNEYS-12 still follow the old steps:
- web `tests/e2e/judge-walk.spec.ts` and `judge-steps.ts` expect "On this device" on every line;
- web `tests/e2e/judge-walk-bad.spec.ts` "a line without a time is refused" expects the old message;
- Android `JudgeWalkBadTest.kt:56` calls `ShiftRead.refused`, which no longer exists (the build fails);
- Android `JudgeWalkTest.kt` follows the old steps.

## What to do

Update the walk tests on web and Android to follow `docs/JUDGES.md` step by step, including the rules step, the Ledger
count and the written break check, at phone and desktop size. The bad path tests keep their guard-off proofs
(`JUDGE_GUARD_OFF`): show each still fails with its guard off. Refresh the judge pictures in `docs/screens/` at screen
size for any step that changed. Fix app code only for a real fault, and name it in your final message.

## Done check

`HYBRID_KIT=C:/Users/adria/projects/hybrid-kit-vendor node tools/fill-kit.mjs` first. GAME_GUARD_ALLOW=1.
Hold `C:\Users\adria\projects\gradle.lock` for Gradle (write `aw-shell-hours WALK-SYNC`). Never delete a gradle.lock
you did not write. Headless browsers only.

```bash
npm run test:shared && npm run typecheck && npm --prefix web test
npm --prefix web run build:e2e && npm --prefix web run e2e
(cd android && ./gradlew :app:testDebugUnitTest)
node tools/gates/layout_gate.mjs && node tools/gates/a11y_gate.mjs
```

## Must not

Touch `shared/` rules or fixtures, `ios/`, `firebase/`, `configs/`, any secret, or other repos. Commit (the lane commits).
