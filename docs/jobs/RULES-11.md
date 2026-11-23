# Job RULES-11: Count My Hours Firestore rules and rules tests

Worktree: `C:\Users\adria\projects\count-my-hours-rules11` (branch `rules11`) of the repo
`C:\Users\adria\projects\count-my-hours`. Write only `firebase/firestore.rules`, `firebase/firestore.indexes.json`,
`tools/rules-test/*` and `tools/rules-parity.test.ts`. The web and Android workers run at the same time: never
touch `web/`, `android/`, `shared/`.

## Read first (read only)

- Spec: `C:\Users\adria\projects\shipatonv2-fb-lead\docs\contest-plans-2026-11-16\firebase-buildhybridai-2026\SPEC-G-PAY-CHECK.md`
  section 4 (data) and section 6 ("Honest record").
- `shared/schemas/workspace_fields.schema.json`, `shift.schema.json`, `stub.schema.json`, `card.schema.json`,
  `revision.schema.json`, `shared/schemas/domain_enums.json`, `shared/tables/device_only.json`.
- The shell's rules in this repo (`firebase/firestore.rules`): helpers `owner`, `writer`, `stepped`, `keysExact`,
  the `deletion` marker, the workspace and `jobs` paths, the catch all deny. Keep all of them.
- Model, read only: `C:\Users\adria\projects\highwater-list\firebase\firestore.rules` and
  `C:\Users\adria\projects\highwater-list\tools\rules-test\rules.test.ts` (sub collections with field checks).

## What the rules must do

- `users/{uid}/workspaces/{wsId}`: the shell's fields plus the 7 fields of `workspace_fields.schema.json` (rate,
  currency, period_kind, period_anchor, week_start 0 to 6, ot_rule, rounding_min in 0, 5, 6, 15).
- Sub collections `shifts`, `stubs`, `cards`, `revisions` (and the shell's `jobs`): owner only, writer checks (no
  deletion marker), exact keys per schema MINUS the fields in `shared/tables/device_only.json`, enums from
  `domain_enums.json`, ranges from the schemas (unpaid_break_min 0 and up, hours 0 to 400), id equals the
  document id. If a schema and the spec disagree, the schema wins and you say so in your final message.
- Honest record: on a shift update, `entered_at` must equal the stored value (it never changes). `revisions` can be
  created and read, never updated (append only). A delete of a shift or a revision is allowed only to the owner (it
  is the Delete my data path; the app's Delete button strikes instead).
- `stubs.verdict` is code only output: allowed in the shape of the schema, nothing else.
- A stub or shift can never hold own_name, employer_name, name_on_schedule or any picture or text field from the
  device only list: the exact keys rule refuses them, and a test proves it.
- Everything else is denied.

## Red tests first (write these, run them, show they fail on the shell rules, then write the rules)

In `tools/rules-test/rules.test.ts`:
1. Owner can create, read and update shifts, stubs and cards, and create and read revisions.
2. A stranger and a signed out user are refused on every path.
3. A shift update that changes entered_at is refused; a revision update is refused.
4. A stub with `employer_name` or `stub_text`, or a shift with `own_name`, is refused.
5. Out of range values are refused (week_start 7, rounding_min 10, a negative break, hours 401).
6. Writes are refused while the deletion marker exists.
7. An unknown sub collection is refused.
8. Every test above FAILS when run against `tools/rules-test/allow-all.rules` (the run script must prove this, as the
   shell's does).

`tools/rules-parity.test.ts`: every field and enum in the 5 schemas, minus the device only fields, appears in the
rules, and no device only field does.

## Done check (from the worktree root)

```bash
npm install
npm run test:rules
npm run test:shared
```

`test:rules` needs Java 21 for the Firestore emulator: set `JAVA_HOME=C:\Users\adria\Tools\jdk21\jdk-21.0.13.0.2+1`
for that command only. Emulator ports from `firebase.json` (auth 9101, firestore 8081). Stop the emulator by its
process id when done and show the ports are closed.

## Must not

- Touch `web/`, `android/`, `ios/`, `shared/` (a needed shared change: say it in your final message).
- Deploy anything. The lane deploys the rules and reads them back.
- Commit. Leave the changes in the worktree; the lane reviews and commits.

## Added 22 Nov (lane, checked against the page that day)

`shared/rules/us-federal.json` must carry a second source line for the state case, quoting the elaws page
https://webapps.dol.gov/elaws/faq/esa/flsa/011.htm (HTTP 200, re-read 22 Nov 2026) word for word, under 15 words:
"the employee is entitled to overtime according to the higher standard". The screen that shows the preset (S02 "My
place differs") shows it beside the preset's source line. `docs/sources/SOURCES.md` already records the page and the
full sentence. A test checks the line is present and matches the quote exactly.
