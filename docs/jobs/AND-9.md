# Job AND-9: Count My Hours Android domain (screens, logic, data)

Worktree: `C:\Users\adria\projects\count-my-hours-and9` (branch `and9`) of the repo
`C:\Users\adria\projects\count-my-hours` (scaffolded from the kit shell; package `com.midknightltd.countmyhours`;
`shared/` holds the draft). Write only `android/app/src/main/java/com/midknightltd/countmyhours/` and
`android/app/src/test/java/com/midknightltd/countmyhours/`, plus a camera or PDF dependency line in
`android/app/build.gradle.kts` if one is needed. Other workers do the web and the Firestore rules at the same
time: never touch `web/`, `firebase/`, `tools/`.


## Changes since the draft (22 Nov, read before you start)

- The shell already joins `tables/strings.domain.en.json`, `tables/events.domain.json` and
  `schemas/workspace_fields.schema.json` with its own tables (a name in both is an error). Do not add a second
  strings table. The setup name field already shows `workspace_name_hint` ("My job").
- The workspace record now needs the app fields (rate, currency, period_kind, period_anchor, week_start, ot_rule,
  rounding_min). The shell's own tests read them from `shared/fixtures/workspace_fields.sample.json` (kit job
  SHELL-0g). Keep every shell test green; never weaken one to pass.
- Every date and time on screen comes from `shared/logic/display.ts`: `formatDay` ("Nov 9"), `formatDateRange`
  ("Nov 2 to Nov 15"), `formatTimeRange` ("9:00 AM to 5:30 PM"), `formatWeekOf` ("Week of Nov 9"). Use them for the
  PERIOD slot (S10), the S09 week, the S12 read_date and the S07 period rows. The domain string `range` is
  "{start} to {end}". No raw ISO date and no dash between words on any screen.
- chip.offline reads "Offline". The workspace name limit is 60 characters.
- Gates run beside the owner's game: set `GAME_GUARD_ALLOW=1` (the 8 GB free memory floor still holds).

## Read first (read only)

- Spec: `C:\Users\adria\projects\shipatonv2-fb-lead\docs\contest-plans-2026-11-16\firebase-buildhybridai-2026\SPEC-G-PAY-CHECK.md`
  (sections 3 to 6, 9, 14).
- `shared/` of this repo: the TypeScript logic and the golden fixtures are the truth. Android ports the logic to
  Kotlin in `logic/` and must give the same answers on the same fixtures (times with offsets, both clock change
  nights, minutes and cents as integers, the break split across midnight in proportion, as the TypeScript does).
- The shell's Android app in this repo: `ui/` (Nav, Frame, Components, Strings, ScreensSetup, ScreensHome),
  `data/` (Workspace, Core, CoreActs, Features with an empty registry, FileJobStore), `logic/Shared.kt`.
- Models, read only: `C:\Users\adria\projects\highwater-list\android\app\src\main\java\com\midknightltd\highwaterlist\`
  (`logic/QuoteCheck.kt`, `logic/Money.kt`, `logic/Csv.kt`, `logic/ExportPdf.kt`, `data/Features.kt`,
  `ui/PhotoInput.kt`) and its tests `logic/JourneyFixtureTest.kt`, `logic/CsvTest.kt`.

## Files

| Path (under the package) | What |
| --- | --- |
| `logic/Time.kt`, `Periods.kt`, `Overtime.kt`, `Gap.kt`, `DayRef.kt`, `Record.kt`, `ShiftCheck.kt`, `ScheduleCheck.kt`, `StubCheck.kt`, `RuleCheck.kt`, `Slots.kt`, `Export.kt` | Kotlin ports of `shared/logic/*.ts`, same names and answers; `Export.kt` makes the CSV and the PDF |
| `data/Features.kt` | Register F1 to F5 with the spec's modes and the shared schemas and prompts. F2 and F3 ONLY_ON_DEVICE. |
| `data/Shifts.kt`, `Stubs.kt`, `Cards.kt`, `Revisions.kt` | Records with the journal and sync like the shell's workspace; entered_at set once; edits and strikes append revisions; device only fields (`shared/tables/device_only.json`) stay in device storage |
| `ui/ScreensSetup.kt`, `ui/ScreensHome.kt` | Replace the shell versions (S02 Setup, S03 Week; keep the setup once guard and StartOnceTest green) |
| `ui/ScreensShift.kt`, `ScreensSchedule.kt`, `ScreensStubs.kt`, `ScreensVerdict.kt`, `ScreensNote.kt`, `ScreensRecord.kt`, `ScreensRules.kt`, `Camera.kt` | Spec screens S04 to S12; camera capture for the schedule (F2) and the stub (F3) |
| `ui/Nav.kt` | Routes (the shell already joins `tables/strings.domain.en.json` into `S(...)`) |

## Red tests first (write these, run them, show they fail, then build)

1. `logic/PayFixtureTest.kt`: replays every case in `shared/fixtures/logic/pay.json` and the golden cases of
   `shared/logic/golden.test.ts` (40.00 and 40.25 h at 40; 8.00 and 8.50 h at 8; multipliers 1.5 and 2; both 2026
   clock change nights in America/New_York; rounding 7 minutes each way at 15; "Paid 32 h. You logged 35.5 h.
   $52.50 short.").
2. `logic/ShiftLineFixtureTest.kt`: all 40 cases of `shared/fixtures/ai/f1_lines.json` (no times gives none; a time
   not in the line is refused; day_ref resolved by code). `logic/StubFixtureTest.kt`: all 20 cases of
   `shared/fixtures/ai/f3_stubs.json` (a value not in the stub stays blank).
3. `logic/RecordTest.kt`: replays `shared/fixtures/logic/record.json`; entered_at never changes; revisions append;
   the CSV matches the TypeScript CSV byte for byte on the fixture.
4. `logic/SlotsTest.kt`: a model note with a digit is refused; slots filled by code; unfilled slot blocks export.
5. `data/PrivateFieldsTest.kt`: own_name, employer_name, name_on_schedule, stub and schedule content never appear in
   a sync payload or a cloud body; F2 and F3 make 0 cloud calls with cloud on; F1 goes up only after a yes with
   names removed.
6. `ui/HoursStringKeysTest.kt`: every key the new screens use is in the strings tables; no string says "wage theft";
   `typed_words.py` passes.
7. `data/JourneyTest.kt`: happy path (2 weeks of shifts, a stub 3.5 h short, the note, the export) and bad path (no
   times, no model, offline, overtime at the line) through the core with fakes.

8. `logic/DisplayFixtureTest.kt`: port `shared/logic/display.ts` to `logic/Display.kt` with month names and AM and
   PM written by hand (not the phone locale) and replay the 10 goldens of `shared/logic/display.test.ts` byte for byte.

## Done check (from the worktree root)

Hold the Gradle lock first: write `aw-shell-hours AND-9` into `C:\Users\adria\projects\gradle.lock`, wait while
another lane holds it, delete it after.

```bash
(cd android && ./gradlew :app:testDebugUnitTest)
python C:/Users/adria/projects/hybrid-kit/android/tools/typed_words.py .
(cd android && ./gradlew :app:assembleRelease)
node tools/gates/wiring_gate.mjs --platform android
node tools/gates/model_gate.mjs
```

`assembleRelease` runs `releaseCheck`. The lane runs the start check on the emulator after review.

## Must not

- Touch `web/`, `ios/`, `firebase/`, `tools/`, `shared/` (a needed shared change: stop and say it in your final
  message), or `android/kit/`.
- Type screen text in `ui/*.kt` (all text from the strings tables), hard code colours (job 13), or put any number
  or date the model wrote on screen without the code check.
- Run `connectedDebugAndroidTest`, start an emulator, or open any window.
- Commit. Leave the changes in the worktree; the lane reviews and commits.

## Answers before the first run (22 Nov, from the lane): these replace older text above

- Kit 688cdea is in this repo (main 04ba6bd). Sync and journal for shifts, stubs, cards and revisions are done by the
  shell from `shared/tables/collections.domain.json` (revisions sit under shifts and stubs). Do NOT edit the shell
  data files (`data/Core.kt`, `Account.kt`, `Workspace.kt`, `DomainSync.kt`, `CoreActs.kt`, `MoreActs.kt`): a later kit
  update would refuse them. Save a record with `core.recordDomainChange("workspaces/<ws>/shifts/<id>", json)` (null
  deletes); read records from `workspace.domainRecords` (key = full path). See
  `android/app/src/test/.../data/DomainSyncTest.kt`. Put Count My Hours' own code in new files (for example
  `data/Shifts.kt` as thin wrappers over those two calls).
- Fields in `shared/tables/device_only.json` never leave the device: the shell strips them. Keep a test of that.
- Colours: use the palette from `shared/tables/theme.json` (generated into `ui/Tokens.kt` at build time), never a colour
  literal.
- Feature labels `up.feature_f1_shift` to `up.feature_f5_note` are in `shared/tables/strings.domain.en.json`.
- The web side is done on branch `web8` (40194cf, not on main yet): read `web/src/logic/*.ts`, `web/src/data/hours.ts`
  and the screens for the same behaviour, and match its tests.
- You may edit `ui/*`, `MainActivity.kt` and the shell's `Nav`/route wiring to add the screens. Keep every shell test
  green; never weaken one. If a shell UI test assumes the shell's own setup or home screen, leave it failing and name
  it in your final message (a kit fix is coming), do not edit it.

## Answers after the first stop (22 Nov, from the lane)

- `shared/tables/theme.json` now holds "Punch card" as the default (main 52cc0a6); the generated palette reads it.
  Do not edit it. The bright coral #FF6F59 is for the drawn gap hole later (job 13); `accent` is #D85E4B.
- Fill the kit before any build or test: `HYBRID_KIT=C:/Users/adria/projects/hybrid-kit-vendor node tools/fill-kit.mjs`
  from the worktree root. No temp validation copy is needed.
- `shared/rules/us-federal.json` now has a third source, "When is overtime pay due? (state laws)". Setup shows it
  under the preset's source line, as the web does after its next change.
