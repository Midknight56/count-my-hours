# Job CARD-SOURCE-AND: a saved rule card keeps its source chip after an Android restart

Worktree: `C:\Users\adria\projects\count-my-hours-j12` (branch `journeys12`). Android only.

## Why

CHIPS-12B keeps each rule card's read source in memory only:
`android/app/src/main/java/com/midknightltd/countmyhours/data/Workspace.kt:60` (`ruleCardSources`), filled in
`data/Cards.kt:73`, shown in `ui/ScreensRules.kt:120`. After the app restarts, the map is empty and the card shows no
chip. Web keeps it on the device in its private store (`web/src/data/hours.ts`, `putCards` writes
`private/<path>`, read back in `read`). A judge who reopens the app must still see where each card was read.

## What to build

Store each card's source ("device" or "cloud") on the device, in the private data that never syncs, the same way the
app already keeps other device only data (read `data/MoreActs.kt:39` to `:57`, `private.json`, and how it is loaded
at start). Load it when the workspace loads. Delete my data, owner switch and workspace delete must remove it with
the rest of the private data. It must never appear in a synced record or a cloud body.

## Red test first

A test that saves a rule card read from the device, builds a new Core over the same store (a restart), opens the
rule cards and finds the "On this device" chip on that card. Show it failing on the current code. Add a second test
that after Delete my data the stored source is gone.

## Done check

`HYBRID_KIT=C:/Users/adria/projects/hybrid-kit-vendor node tools/fill-kit.mjs` first. GAME_GUARD_ALLOW=1.
Hold `C:\Users\adria\projects\gradle.lock` for Gradle (write `aw-shell-hours CARD-SOURCE-AND`). Never delete a
gradle.lock you did not write: if it exists, wait.

```bash
(cd android && ./gradlew :app:testDebugUnitTest)
```

## Must not

Touch web, S04 files, `shared/`, `ios/`, `firebase/`, `configs/`, any secret, or other repos. Commit (the lane commits).
