# Job SHARED-7: the shared/ folder of Count My Hours (draft)

Worktree: `C:\Users\adria\projects\count-my-hours-shared-draft-job7` (branch `job7`). Write only inside `shared/`
of this worktree. Later this `shared/` folder is copied UNCHANGED into the app repo, next to the shell's own
shared files, and `npm run test:shared` must pass there too.

## Read first (read only; never edit these)

- The spec: `C:\Users\adria\projects\shipatonv2-fb-lead\docs\contest-plans-2026-11-16\firebase-buildhybridai-2026\SPEC-G-PAY-CHECK.md`
  (sections 3 to 6 and 9 are the job). Every product decision is there. Do not invent product behaviour.
- `docs/sources/SOURCES.md` in this worktree: the only allowed source quotes.
- Style models from a finished app (read only): `C:\Users\adria\projects\highwater-list\shared\` (schemas in
  `schemas/` and `schemas/ai/`, prompts, `logic/quoteCheck.ts`, `logic/aiChecks.ts`, `logic/fill.ts`,
  `logic/money.ts`, `logic/csv.ts`, `logic/golden.test.ts`, `fixtures/ai/`, `fixtures/logic/`).

## File names: never use a name the shell already has

The shell owns these paths, so do NOT create them: `schemas/workspace.schema.json`, `schemas/job.schema.json`,
`schemas/enums.json`, anything in `schemas/local/`, `tables/app.json`, `tables/events.json`,
`tables/strings.en.json`, `tables/model-allowlist.json`, `rules/cloud-regions.json`, `logic/bytes.ts`,
`logic/freeTier.ts`, `logic/personalScan.ts`, `structure.test.ts`, `telemetry.test.ts`, `fixtures/sync-payloads/`,
`fixtures/local/`. Your files use these names instead:

| What | Path |
| --- | --- |
| Extra workspace fields (rate, currency, period_kind, period_anchor, week_start, ot_rule, rounding_min) | `schemas/workspace_fields.schema.json` |
| Records | `schemas/shift.schema.json`, `stub.schema.json`, `card.schema.json`, `revision.schema.json` |
| Domain enums | `schemas/domain_enums.json` |
| AI answer schemas | `schemas/ai/f1_shift.schema.json` ... `f5_note.schema.json` (one per F1 to F5 of the spec) |
| Prompts | `prompts/f1_shift.txt` and `prompts/f5_note.txt` hold the spec's prompts WORD FOR WORD (fill the F5 slot list from the spec); `f2_schedule.txt`, `f3_stub.txt`, `f4_rules.txt` in the same plain style |
| Rules | `rules/us-federal.json`: one row, the weekly preset (threshold 40, multiplier 1.5, kind weekly), with source_name, URL, read date 2026-11-22 and the quotes from SOURCES.md |
| Strings (screens S02 to S12, every visible word of the domain) | `tables/strings.domain.en.json` |
| Events (domain events only, same shape as the shell's events table: name to allowed params) | `tables/events.domain.json` |
| Device only field list (own_name, employer_name, name_on_schedule, stub and schedule pictures and text) | `tables/device_only.json` |
| Logic | `logic/time.ts` (shift length with offsets, across midnight, the 2 clock change nights, break longer than shift refused), `logic/periods.ts` (pay period from kind and anchor; twice a month 1 to 15 and 16 to end), `logic/overtime.ts` (week split at midnight on week_start, weekly and daily rules, expected gross), `logic/gap.ts` (gap hours, gap money, Match under 0.05 h, rounding line), `logic/dayRef.ts` (code turns day_ref into a date; the model never does), `logic/shiftCheck.ts` (F1: every time's digits are in the line; 0 < length <= 16 h), `logic/stubCheck.ts` (F3), `logic/slots.ts` (F5: no digit check, fill slots on device, unfilled slot blocks export), `logic/record.ts` (entered_at set once, revisions append, CSV export that prints entered_at) |
| Fixtures | `fixtures/logic/*.json` (goldens at every boundary in the spec's section 6 table), `fixtures/ai/f1_lines.json` (40 typed lines with expected shifts, including no times and a time not in the line), `fixtures/ai/f3_stubs.json` (20 invented stub texts), one good and one bad fixture for F2, F4, F5 |
| Tests | `logic/*.test.ts`, `domain_structure.test.ts` (every schema compiles with ajv 2020, every fixture validates against its schema, every prompt file exists, every strings key is used or listed) |

## Rules that bind

- The model never does arithmetic and never resolves a date. Code does both.
- Worked example for tests: rate $15.00, logged 35.5 h, stub 32 h: gap 3.5 h x $15.00 = $52.50, and the verdict line
  "Paid 32 h. You logged 35.5 h. $52.50 short."
- Boundaries: 40.00 and 40.25 h at weekly threshold 40; 8.00 and 8.50 h at daily threshold 8; multipliers 1.5 and 2;
  7 minutes each way at rounding 15; a "Saturday" typed on a Monday.
- Times use real dates with offsets. Test both 2026 US clock change nights (8 Mar and 1 Nov 2026, America/New_York).
- Private data: a test proves own_name, employer_name, name_on_schedule and stub text never appear in a cloud body
  built by the logic (make a small `cloudBody()` helper per cloud feature and test it). F5's cloud body holds only
  the kind of gap and the tone.
- The app never says the employer broke a law. No string says "wage theft". It says the record and the stub differ,
  and asks.
- Invented data only: no real employer, payroll company or person in any fixture.
- Strings: plain short words, no dashes between words, no AI tool names.
- Allowed imports: node built ins, `ajv`, `ajv-formats`, `vitest`. Nothing from the shell, the kit or the web.
- Money: integer cents inside the logic; round only to show. Hours: integer minutes inside the logic.

## Red test first

Write the golden tests first (the worked example and every boundary above, a digit in F5 text refused, entered_at
never changes). Run `npx vitest run` and show they fail because the logic files do not exist. Then write the logic
until they pass.

## Done check (from the worktree root)

```bash
npm install
npm run test:shared
npm run typecheck
```

Both pass. `git grep -n -I -E "[a-z] - [a-z]|—" -- shared/tables shared/prompts` prints nothing.

## Must not

- Write outside `shared/` (except `package-lock.json` from npm install).
- Commit. Leave the changes in the worktree; the lane reviews and commits.
