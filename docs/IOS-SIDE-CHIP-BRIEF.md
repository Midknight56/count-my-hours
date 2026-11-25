# CMH iPhone side chip: brief (25 Nov 2026)

Work only in `/Users/adrian/projects/cmh-side-chip`, branch `ios-cmh-side-chip`. Commit locally if git lets you, else
leave it uncommitted. Do not push. Name no AI tool in commits. No attribution lines. No dashes in user facing text.

Web shows the side chip ("On this device" or "In the cloud") after each model read: `web/src/screens/S04AddShift.tsx`
line 112 (first shift card's lead), `S06SchedulePhoto.tsx` 98, `S08StubCheck.tsx` 108, `S10PayrollNote.tsx` 106, and
any other `SourceChip` use under `web/src`. iPhone shows none there: after a model read of a shift line on Add shift
(`ios/CountMyHours/Domain/Screens/HoursShiftScreens.swift` near line 121) the card has no chip (it shows only the
"Read by rules" chip for a rules read). Same gap Where Watts Go had; see how WWG fixed it:
`/Users/adrian/projects/wwg-side-chip` commit 97482bc (`SourceChip(side:)`, test id `source.chip`, `SideChipTests`).

1. Read the web rule for each place (when the chip shows, which side, when it hides: typed values, rules reads).
2. Add the existing iPhone chip after each of those reads, same words and place as web. Give it the test id
   `source.chip` (the WWG way), so tests find the chip and not other words.
3. RED FIRST: `ios/CountMyHoursUITests/SideChipTests.swift`, one case per place, with `-fakeModel` scripted answers
   (see `ios/CountMyHours/Domain/Data/HoursDemo.swift`); for Add shift use the line
   "2026-11-02: Started at 09:00 and finished at 17:30" (a line the rules do not read). With `PICS` set in the
   environment, save each screen after its read (before the assert), as the WWG tests do.
4. Build into `/Users/adrian/projects/build-cmh-side-chip`. The lane runs the simulators.
5. Write `docs/IOS-SIDE-CHIP-REPORT.md`: each place, the web rule, the iPhone change.
