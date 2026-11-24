# Count My Hours Android redesign

The Android build now follows the punch card board, as the web and the iPhone builds do: the kit frame (two row header
with the status chips, tab bar with icons, list rows, pinned bottom bar), Schibsted Grotesk and Spline Sans Mono bundled
in the app, Material Symbols Rounded 600, the new colours (light and the new dark) and the new app icon. Words and
behaviour do not change.

## Pictures

| What | Where |
| --- | --- |
| The four board screens, the board's frame above and the Android app below, light and dark, at 390 and at 320 with text at 200% | `android-vs-board-390-light.png`, `android-vs-board-390-dark.png`, `android-vs-board-320-text200-light.png`, `android-vs-board-320-text200-dark.png` |
| Fifteen screens of the Android app, light and dark, at 393 dp and at 320 dp with the font at 200% | `android/393/light`, `android/393/dark`, `android/320-text200/light`, `android/320-text200/dark` |

The pictures come from the unit test run (Robolectric) with a fixed date of 9 Nov 2026 and the board's own story: two weeks
of shifts and a stub that paid 32 h. `PunchSeed` in the tests builds that story.

## What changed

- Four tabs, Week, Stubs, Record and More. The Rules button moved from the Week screen to More, as on the iPhone and the web.
- Week is the punch card: the week line with its arrows, seven holes (a worked day is punched, a day in a short paid
  period is a dashed coral ring), the week's hours in the mono face, a tear line, then the pay period and payday.
- Add shift: the date and times are rows with an icon on a punch card, Read shift and Pick times by hand sit side by side,
  Save is pinned at the bottom.
- Verdict: the line shows as its three sentences, paid and logged each over a bar of slots as long as its minutes, the
  money in a dashed coral box. Week by week and the totals are list cards. Write to payroll is pinned.
- Note to payroll: Write is outlined, Subject and Note are in boxes, Edit and Mark as sent sit side by side, Copy and
  Share are pinned and Share is the one filled button.
- Stubs and More use list rows. Task screens (Add shift, Shift, Schedule photo, Stub check, Verdict, Note to payroll,
  Rules) have no tab bar.
- The app icon is the board icon, made by the kit icon tool: a punch card on the adaptive icon canvas, with the same icon for the web page and its install manifest. `icons-android-web-vs-board.png` shows the board icon, the web icon, the maskable web icon and the Android icon under a round mask.
- Section labels such as Week by week are bold sentence case, as on the board. They were small capitals on Android.
- The note text in Note to payroll has room inside its box (12 dp above and below).
- The screen title never breaks inside a word: if a line would end inside a word, it steps down in size until it does not.

## Three bugs fixed on the way

The Android Week screen disagreed with the iPhone and the board, as the web did. Each fix has a failing test first
(`WeekFixesTest`): the payday is the day after the pay period ends (it showed the last day), the hours on the card are the
hours of the week you browse (they counted the current week), and the week's shifts are listed oldest first.

## Tests changed

Only where the board or the kit frame changes what a test reads:

- `StringKeysTest` expects the four tab words. `FrameTest` (the kit's copy) names the Week icon.
- `HoursSetupTest` scrolls to Add a shift (it sits under the card) and presses Save without scrolling (it is pinned), and
  reads the Week title among two Week words.
- `JudgeWalkTest` reads the Week title as a heading, presses Week where it pressed Home, presses the pinned buttons
  without scrolling, opens Stubs from its tab and Rules from More, reads the verdict as three sentences and the note
  subject as written (it was set in capitals).
