# Count My Hours web redesign

The web build now follows the punch card board: the kit frame (two row header with the status chips, tab bar with
icons, list rows, pinned bottom bar), Schibsted Grotesk and Spline Sans Mono, Material Symbols Rounded 600, the new
colours (light and the new dark) and the new app icon. Words and behaviour do not change.

## Pictures

| What | Where |
| --- | --- |
| The four board screens, the board's frame above and the web app below, light and dark, at 390 and at 320 with text at 200% | `web-vs-board-390-light.png`, `web-vs-board-390-dark.png`, `web-vs-board-320-text200-light.png`, `web-vs-board-320-text200-dark.png` |
| Every screen of the web app, light and dark, at 390 and at 320 with text at 200% (20 screens each) | `web/390/light`, `web/390/dark`, `web/320-text200/light`, `web/320-text200/dark` |

The pictures use the test build with a fixed date of 9 Nov 2026 and the board's own story (two weeks of shifts and a
stub that paid 32 h). The test seed `?seed=punch` is in test builds only.

## What changed

- Four tabs, Week, Stubs, Record and More, as on the iPhone. The Rules button moved from the Week screen to More,
  where the iPhone has it.
- Week is the punch card: the week line with its arrows, seven holes (a worked day is punched, a day in a short paid
  period is a dashed coral ring), the week's hours in the mono face, a tear line, then the pay period and payday.
- Add shift: the date and times are rows with an icon on a punch card, Read shift and Pick times by hand sit side by
  side, Save is pinned at the bottom.
- Verdict: the line shows as its three sentences, paid and logged each over a bar of its length, the money in a dashed
  coral box with the error icon. Week by week and the totals are list cards. Write to payroll is pinned.
- Note to payroll: Write is outlined, Edit and Mark as sent sit side by side, Copy and Share are pinned and Share is
  the one filled button. The note grows with its words.
- Task screens (Add shift, Shift, Schedule photo, Stub check, Verdict, Note to payroll, Rules) have no tab bar.
- Fonts are bundled through the npm font packages (SIL OFL 1.1) and listed in NOTICE. The icons are drawn from the
  Material Symbols paths in `web/src/ui/icons.gen.ts`. The new app icon is a plain SVG written by hand.
- On a short screen (the keyboard is open) the pinned bar scrolls with the page, so it never covers a field.

## Where it differs from the board, and why

- Next payday shows the last day of the pay period (Nov 15). The board and the iPhone show the day after (Nov 16).
  The web build computed it this way before the redesign, so it is left as built.
- The week's hours count the current week, not the week you browse to, as before. The iPhone counts the browsed week.
- The shifts list keeps its order (newest first). The board lists the oldest first.
- Dates and times keep the browser's own pickers, so a date reads as the browser writes it.
- The board shows a note written in the cloud with an In the cloud chip. The built in note shows no source chip.
- The board's Read shift line wraps over several lines. The web field is one line that scrolls.

## Tests changed

Only where the board or the kit frame changes what a test reads:

- `frame.spec.ts` (the kit's copy) names this app's words and its four tabs.
- `hours-journey.spec.ts` reads the verdict as three sentences and the totals as list rows (it read one sentence and a
  table before). `judge-walk.spec.ts` reads the three sentences.
- `judge-walk.spec.ts` opens the stubs from the Stubs tab, presses Week where it pressed Home, and leaves the verdict
  with Back because it has no tab bar.
- `judge-steps.ts` presses Week where it pressed Home and opens Rules from More.
- `judge-walk-bad.spec.ts` looks for the Offline word inside the sheet, because the sheet's head now shows the two
  status chips too.
- New: `title-words.spec.ts` walks every screen at 320 with text at 200% and fails when a title word is broken over two
  lines.
