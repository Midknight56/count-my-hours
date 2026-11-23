# Count My Hours iOS, job 10 (23 Nov)

Branch ios-job10 on count-my-hours main. Not merged; the lead merges.

## Kit carry

- ios/Kit/Sources copied from kit main 0bc899e (KIT_COMMIT). Kit shell commits applied to the renamed shell files:
  9804f53, e4537a6, a8c15c9 (sync table), 5604e66 (theme file), 8744e26 (tour lines), 1c86f11 (bounded device read),
  9e50867 (shell id), f3420ca (comment words). The theme file is the kit loader plus the Count My Hours punch names.
- The shell id bug: the scaffold rename had turned the shell id into com.midknightltd.countmyhours, so the app
  thought it was the shell. AppInfo.shellId is now built from parts.
- ShellStringsTests skips a key literal followed by + (a key built at run time), as kit branch ios-built-keys.

## Rows on the table kinds

- shifts/<id>, stubs/<id>, cards/<id>, and a shift's history at shifts/<id>/revisions/<id>, from
  shared/tables/collections.domain.json. The shell journals, pulls and deletes them.
- Before this, revisions went to workspaces/<ws>/revisions/<id>. The Firestore rules accept revisions only under a
  shift or a stub, so every iOS revision would have been refused. Web and Android already nest them.
- Rows kept by an older build (shift/<id>, revision/<id>, ...) move once at start (moveHoursRowsToTableKinds).
- The old sync wrapper (HoursAccountRemote, own cloud shape) is gone. Stub quotes already stay in private storage.
  The old wrapper also blanked a shift note in the cloud copy when it held a name. Web and Android do not, and the
  kit has no hook for an app's own cloud shape, so that extra step went with it.
- Parked rows (one owner's rows while another signs in) keep nested kinds.

## Parity

- Feature ids are f1_shift to f5_note, as web, Android and shared/prompts.
- The rules page shows the send sheet (exact text, model, size) before the job is queued, and the job carries a
  consent record for that text, as web's askUp.
- Events: hours_setup, hours_rule_change, shift_save, shift_change (edit, delete, worked_as_planned), stub_read,
  stub_check, payroll_note_write, payroll_note_action, hours_rules_read, hours_record_export, shift_read.
  schedule_read and schedule_confirm have no iOS screen: iOS has no schedule photo read (F2) yet.
- Strings: common.not_saved became err.save. The Write button keeps its word while busy, as web.

## Not done here

- F2 schedule photo on iOS (S06 read, schedule_read, schedule_confirm; checkSchedule is unused).
- SHIFT-READ-2 on iOS (shift lines read by rules first, the "Read by rules" chip, shared/fixtures/logic/shift_rules.json).
- The kit wiring gate's release-fake rule counts every type named *Stub* (HoursStub, StubTotals, CheckedStub) as a
  test double. Pay stubs are this app's subject; the rule needs an allow list in kit tools.
