# Count My Hours iPhone redesign

Each picture: the board frame, then the simulator in light, then dark (iPhone, iOS simulator).

| Screen | Picture |
| --- | --- |
| Week | ios-01-week.png |
| Add shift (offline, read by rules) | ios-02-add-shift.png |
| Verdict (short) | ios-03-verdict.png |
| Note to payroll (blanks left) | ios-04-note.png |

Launch flags (debug builds only, already in the app): `-fresh -fakeModel -screen S2 -AppleLocale en_US -hoursToday
2026-11-09 -hoursScreen <state>`, with the states S03-short, S04-proposal (plus `-offline`), S09-short and S10-unfilled.

## What changed

- Kit shell parts carried from kit main f9ccce9 (no kit iPhone change since 965d1c6): header with Back and the chips,
  icon font, tab grid, the light and dark colour fix off the main thread, list cards and the pinned bar.
- Fonts: Schibsted Grotesk and Spline Sans Mono (OFL 1.1), Material Symbols Rounded 600 icons (Apache 2.0), in NOTICE.
- Theme roles from theme.json: hair, ok, punch, punch_ink and punch_gap (optional, each with a fallback). Buttons and
  fields 12, cards 14, chips are pills.
- Task screens: Back and the chips in row 1, the title under it; the main action pinned at the bottom.
- The punch card: the card colour, a clipped top right corner and an ink edge. It stays card coloured on deep green.
- Week: the card holds the week line, the seven holes (a short day is a dashed coral ring), the week's hours in mono
  56, a tear line, then the pay period and payday. Add a shift has its icon; Read a schedule and Check a pay stub sit
  side by side. The shifts are one list card with hairlines.
- Add shift: Read shift and Pick times by hand side by side. The times sit on a punch card with the Read by rules chip
  and an icon on each row.
- Verdict: the gap line shows as its three sentences, paid and logged each over a bar of its length, the money in a
  dashed coral box with the error icon. Week by week and the totals are list cards. Write to payroll is pinned.
- Note to payroll: Write outlined at the top. Subject and Note in boxes. Edit and Mark as sent side by side. Copy and
  Share pinned at the bottom, Share the filled one.

## Where it differs from the board, and why

- No "h" after the week's hours and the pay period hours: the build has no such word on this screen, and the words do
  not change.
- The week line reads "Week of Nov 9" (the build's own s09.week words) where this build said "Nov 9", as on the board
  and the other platforms.
- The top bar keeps the app name and the chips on one row (the kit's top bar). The board puts the chips on a second
  row.
- No "In the cloud" chip beside Write: the iPhone build does not show where the note was written.
- The Note picture is the state with blanks left, so Copy, Share and Mark as sent are off (dashed).
- Dates and times keep the system pickers.
- At the largest text sizes the tabs show their words only, two to a row. Icon over word made the bar so tall on a
  320 point phone that a form had no space above the keyboard, and beside the word the icon was cut to a sliver.
- The Rules button on More now scrolls with the page, above the More title, so the fixed bars leave space at large text.

## Second pass (lead's notes)

- Verdict: the demo short stub now has its gross pay ($480.00), so the Stub gross pay row shows as on the board. The
  rounding line shows at every rounding, 0 included ("With 0 min rounding: 35.5 h, $532.50."), as on web and the board.
- The header mark and the home screen icon are the Count My Hours board icon (kit AppTile and tools/app_mark.py; the
  SVG's metadata block was dropped, 0 credential words in the written files).
