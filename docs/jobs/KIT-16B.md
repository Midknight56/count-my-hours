# Job KIT-16B: newest kit, kit folders in git, a fresh clone builds

Worktree: `C:\Users\adria\projects\count-my-hours-kit16b` (branch `kit-16b`, from main 22ad4c8).
Kit: `C:\Users\adria\projects\hybrid-kit-vendor` (a checkout of kit main 0d7404b). Use it as `HYBRID_KIT`.

## Why

The app is on kit commit 5a4ab0a (`kit-shell.json`). The kit has moved on: the app first tour, the device read time
limit, wrapped header chips and accent colours (theme check 3:1), web/kit and android/kit kept in git, the Android
config folder inside the app, and the shell id check. A judge who clones the repo must be able to build it with no kit
checkout beside it.

## What to do

1. Update the app to the kit: from the kit folder run
   `node tools/scaffold_app.mjs --to C:/Users/adria/projects/count-my-hours-kit16b --update` (read the tool's usage
   first; run `--check` before and after). Keep every app change: app strings, app screens, app logic, the app palette,
   the app tour lines, the rules reader, the judge walk tests. Where the kit and the app both changed a file, keep both
   meanings and say what you chose in your final message.
2. Track `web/kit/` and `android/kit/` in git (remove them from `.gitignore`, the kit tool does this for new apps).
3. Config folder inside the app: `configs/count-my-hours/` holds `google-services.example.json` (placeholders only,
   package `com.midknightltd.countmyhours`), and `.gitignore` keeps everything else in `configs/` out. The Android
   build reads `configs/count-my-hours/google-services.json` inside the repo first. A build, bundle or install without
   the real file stops with one plain line naming that folder (the kit shell's `android/app/build.gradle.kts` has the
   exact code; copy it). Unit tests still run without the file. The real file is NOT committed, ever. For the local
   build copy it from `C:\Users\adria\projects\hybrid-kit\configs\count-my-hours\google-services.json` into the
   ignored folder.
4. README: a "Build it" section: clone, `npm ci`, `npm --prefix web ci`, the `.env.local` step (copy `.env.example`),
   the Android config file step, the build commands for web and Android. Plain short sentences, no dashes.
5. The repo gates run over the tracked kit files too (secrets, mojibake, names, public text); fix what they find in
   app files, report what they find in kit files.

## Red first

A test (node, in `tools/test/` or beside the gates) that clones this repo at HEAD into a temp folder with no kit
folder beside it and `HYBRID_KIT` unset, runs `npm ci`, `npm --prefix web ci` and the web typecheck. It fails on main
22ad4c8 (no kit files) and passes after. Show it failing first. Delete temp folders by their full literal path.

## Done check (from the worktree root)

Hold `C:\Users\adria\projects\gradle.lock` for Gradle (write `aw-shell-hours KIT-16B`). Never delete a gradle.lock
you did not write: if it exists, wait. Copy `.env.local` from `C:\Users\adria\projects\count-my-hours\.env.local` (it
is ignored; never print it).

```bash
npm run test:shared && npm run typecheck && npm --prefix web test
npm --prefix web run build:e2e && npm --prefix web run e2e
node tools/gates/layout_gate.mjs && node tools/gates/a11y_gate.mjs
cd android && ./gradlew :app:testDebugUnitTest :app:assembleRelease && cd ..
npm run gates
```

Every gate passes except `wiring_gate [ios]` (a known iOS item for the Mac). Report the layout fault count.

## Must not

Touch `ios/`, `firebase/`, `tools/rules-test`, `docs/receipts`, any secret, or the kit repo. Commit or push.
Restore `docs/receipts/billing-gate.txt` if a gate rewrites it.
