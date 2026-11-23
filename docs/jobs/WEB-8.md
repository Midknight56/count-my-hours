# Job WEB-8: Count My Hours web domain (screens S02 to S12, logic use, repo)

Worktree: `C:\Users\adria\projects\count-my-hours-web8` (branch `web8`) of the repo
`C:\Users\adria\projects\count-my-hours` (scaffolded from the kit shell; `shared/` holds the draft from
`count-my-hours-shared-draft`). Write only the files listed under "Files". Other workers do Android (`android/`)
and the Firestore rules (`firebase/`, `tools/rules-test/`) at the same time: never touch them.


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
  (sections 3, 4, 5, 6, 9, 14). Shared rules: `WORK-PLAN-NEW-APPS.md` Part 1 in the same folder.
- `shared/` of this repo: all logic (`time`, `periods`, `overtime`, `gap`, `dayRef`, `record`, the checks and
  `slots`), schemas, prompts, strings (`tables/strings.domain.en.json`), events (`tables/events.domain.json`), the
  rule pack `rules/us-federal.json`. Import from `@shared/logic/*`. Never copy a sum, a date rule or a check into
  web code.
- The shell's web app in this repo (`web/src`): screens S01, S02 (shell setup), S03 (placeholder home), S19 to S23,
  `ai/features.ts` (empty registry), `data/repo.ts` (workspace only), `app/route.ts`, `ui/parts.tsx`.
- Models, read only: `C:\Users\adria\projects\highwater-list\web\src\screens\S05Photo.tsx`, `S06Line.tsx`,
  `S17Export.tsx`, `web/src/ai/features.ts`, `web/src/data/repo.ts`, `web/tests/unit/*.test.ts`,
  `web/tests/e2e/journeys.spec.ts`.

## Files

| Path | What |
| --- | --- |
| `web/src/screens/S02Setup.tsx` | Replace the shell setup: pay rate, pay period kind and first day, week start, overtime rule (the preset with its source line from `rules/us-federal.json`, or "My place differs"), runs once (keep the shell's setup once guard and its test green) |
| `web/src/screens/S03Week.tsx` | Replace the placeholder home: the week strip, hours this week and this pay period, next payday, Add a shift, Check a pay stub |
| `web/src/screens/S04AddShift.tsx` to `S12Rules.tsx` | One file per spec screen: S04 Add shift (F1 proposal chips; pickers when no model or nothing found), S05 Shift (edit makes a revision; delete strikes, never removes), S06 Schedule photo (F2, Chrome only), S07 Pay stubs, S08 Stub check (F3 photo on Chrome, paste, type; each field shows its source words), S09 Verdict, S10 Note to payroll (F5), S11 Record (export PDF and CSV, Save a copy), S12 Rules (F4 cards) |
| `web/src/ai/features.ts` | Register F1 to F5 with the spec's modes, schemas from `shared/schemas/ai/`, prompts from `shared/prompts/`, model list keys `cloud_models_light` (F1 fallback, F5) and `cloud_models_heavy` (F4). F2 and F3 are ONLY_ON_DEVICE. |
| `web/src/data/repo.ts` | Add shifts, stubs, cards, revisions (sub collections of the workspace) with the journal and sync as the shell does for the workspace. entered_at is set once. Edits and strikes append a revision. Fields in `shared/tables/device_only.json` live only in device storage. |
| `web/src/app/route.ts`, `layout.routes.json` | The new routes |
| `web/src/logic/*.ts` | Only thin glue that calls `@shared/logic`; the PDF export uses `pdf-lib` as Highwater does |
| `web/tests/unit/*.test.ts`, `web/tests/e2e/*.spec.ts` | The tests below |

## Red tests first (write these, run them, show they fail, then build)

Unit (`web/tests/unit/`):
1. `hours-verdict.test.ts`: rate $15.00, 35.5 h logged, a stub of 32 h: S09 shows "Paid 32 h. You logged 35.5 h.
   $52.50 short."; under 0.05 h reads Match; a missing stub field reads "cannot tell"; the overtime line and the
   rounding line show.
2. `hours-add-shift.test.ts`: S04 with a fake model: "9 to 5:30, half hour lunch" makes one shift with a 30 minute
   break; a line with no times gives the pickers; a time not in the line is refused; "Saturday" typed on a Monday
   is resolved by code to the right date; no model gives pickers only.
3. `hours-device-only.test.ts`: F2 and F3 make 0 cloud calls (a fake cloud backend counts them), even with cloud on
   and consent given; the typed stub fallback works.
4. `hours-private.test.ts`: own_name, employer_name, name_on_schedule, stub text and schedule text never appear in a
   sync payload or a cloud body (read the bodies from the fake backend); F1 goes to the cloud only after a yes, with
   the line shown and names removed.
5. `hours-record.test.ts`: entered_at never changes after an edit; edit and strike append revisions; the CSV and the
   PDF print entered_at and the struck rows.
6. `hours-slots.test.ts`: S10: a model note with a digit is refused and the built in note is shown; an unfilled
   slot blocks Copy and Share; Mark as sent is saved.
7. `hours-words.test.ts`: no screen text says "wage theft" or that a law was broken; every new screen reads text
   only from the strings tables (the shell's `strings-only.test.ts` covers the new files).

e2e (`web/tests/e2e/`, Playwright headless, never a window on screen):
8. `hours-journey.spec.ts`: happy path (setup, 2 weeks of typed shifts, a stub 3.5 h short, the note, the export) and
   bad path (no times in the line, no device model for a stub photo, offline, overtime at the 40 hour line).
9. The shell's `fixed-band.spec.ts`, `reach-320.mjs` and `phone-layout.mjs` must pass with the new screens.

10. `hours-dates.test.ts`: render every new screen with fixture data; no screen text matches an ISO date
    (`\d{4}-\d{2}-\d{2}`) or a dash between words; S09, S10, S07 and S12 show the `display.ts` forms.

## Done check (from the worktree root)

```bash
npm --prefix web test
npm --prefix web run build:e2e
npm --prefix web run e2e
node web/tests/e2e/reach-320.mjs
node tools/gates/layout_gate.mjs
node tools/gates/a11y_gate.mjs
node tools/gates/wiring_gate.mjs --platform web
node tools/gates/model_gate.mjs
node tools/gates/public_text_gate.mjs
```

Playwright on this PC: free memory 8 GB or more before e2e; headless only.

## Must not

- Touch `android/`, `ios/`, `firebase/`, `tools/rules-test/`, `shared/` (a needed shared change: stop and write it
  in your final message; the lane makes it), or the kit copy in `web/kit/`.
- Hard code colours (the look is job 13; use the theme tokens), screen text, or any number or date the model wrote.
- Name any AI tool in screen text; write dashes between words in screen text.
- Commit. Leave the changes in the worktree; the lane reviews and commits.

## Answers to the first run (22 Nov, from the lane)

1. Feature labels: `up.feature_f1_shift` to `up.feature_f5_note` are now in `shared/tables/strings.domain.en.json`.
2. Journal paths: the kit now lets `local/change.schema.json` take `workspaces/<id>/<collection>/<id>` and one more
   level (`.../shifts/<id>/revisions/<id>`). It came in through the kit update; do not edit `shared/schemas/`.
   Keep your `hours-record.test.ts` path test.
3. You may also edit: `web/src/app/*` and `web/src/main.tsx` (to wire the new screens and routes), `web/src/data/*`
   (sync and journal for the new sub collections, as the shell does for the workspace and jobs), and `web/package.json`
   with its lock file to add `pdf-lib` `1.17.1` (Highwater's pin) and, for the tests only, `pdfjs-dist` `6.5.438`.
   Keep every shell test green; never weaken one.
4. The PDF test must not call `pdftotext` or any outside program (it is not on PowerShell's path or the Mac). Read the
   PDF's text inside the test with `pdfjs-dist`.

## Since the kit update (Count My Hours main c86f9fe, 22 Nov): these replace answers 2 and 3 above

- Sync and journal for shifts, stubs, cards and revisions are now done by the shell from
  `shared/tables/collections.domain.json` (already filled: revisions sit under shifts and stubs). Do NOT edit
  `web/src/data/journal.ts`, `syncRemote.ts`, `schemas.ts`, `repo.ts` or `domainPull.ts`: they are shell files and a
  later kit update would refuse them. Save a record with `repo.putDomainRecord('workspaces/<ws>/shifts/<id>', record)`
  (null deletes); read the records from the store as the shell tests do (see `web/tests/unit/domain-sync.test.ts`).
  Put Count My Hours' own record code in new files (for example `web/src/data/hours.ts`).
- Fields in `shared/tables/device_only.json` (own name, employer name, names, pictures and their text) never leave the
  device: the shell strips them. Keep `hours-device-only.test.ts` as a check of that.
- Colours: use the theme roles (CSS custom properties from `shared/tables/theme.json`), never a colour literal.
- You may still edit `web/src/app/*`, `web/src/main.tsx`, and `web/package.json` with its lock file, as answer 3 says.
