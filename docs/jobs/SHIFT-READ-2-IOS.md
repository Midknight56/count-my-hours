# Shift line work for iOS

The iOS app currently has a placeholder Home screen and no Add shift screen or shift reader. The shared event and word tables already load through the existing iOS code.

| iOS file | Change needed |
| --- | --- |
| `ios/CountMyHours/Data/Dates.swift` | Add or reuse date helpers for written dates, the latest named weekday and local timestamps. Reject missing or repeated clock times on clock change days. |
| `ios/CountMyHours/Data/ShiftRules.swift` (new) | Port the web and Android rules. Return the same date, start, end and unpaid break for every shared rules case. |
| `ios/CountMyHours/Data/ShiftCheck.swift` (new) | Verify the shift model's time quotes and use the shared break reader's result when the line states a break. Use the same time and duration checks as web and Android. |
| `ios/CountMyHours/Data/AIService.swift` | Add the `f1_shift` feature with the shared prompt and answer shape. Set the device time limit to 20 seconds. |
| `ios/CountMyHours/Data/AppModel+Shifts.swift` (new) | Read by rules first. Call the device model when the rules decline. Keep any cloud send behind the existing consent sheet. Write shift records and log `shift_read` with the source actually used. Skip the model ledger for rules reads. |
| `ios/CountMyHours/Screens/S04AddShift.swift` (new) | Add the line field, Read shift button and date, time and break fields. Show the source or failure text and move focus to Start after a failed read. |
| `ios/CountMyHours/Screens/S03Home.swift` | Add the Add a shift entry point when the shift flow is available. |
| `ios/CountMyHours/UI/Nav.swift` and `ios/CountMyHours/CountMyHoursApp.swift` | Register Add shift and present it from Home. |
| `ios/CountMyHours/UI/Components.swift` | Add a rules source chip that uses `s04.source_rules`. |
| `ios/CountMyHours/Screens/S22Ledger.swift` | Use `ledger.shift_rules` to explain why the rules read adds no model answers. |
| `ios/CountMyHoursTests/ShiftRulesTests.swift` and `ios/CountMyHoursTests/ShiftCheckTests.swift` (new) | Run every case from `shared/fixtures/logic/shift_rules.json` and `shared/fixtures/ai/f1_lines.json`. |
| `ios/CountMyHoursTests/EventsTests.swift` | Check that the shared table admits a rules event and the release event logger keeps it. |
| `ios/CountMyHours/ShellTestScenario.swift` and `ios/CountMyHoursUITests/ScreenTests.swift` | Add test cases for a stalled read, an empty answer and a rules read with no model call. Check the Start focus and both source chips. |

`ios/project.yml` already bundles the whole shared folder. `ios/CountMyHours/Data/Words.swift` loads the shared domain words, and `ios/CountMyHours/Data/AppModel.swift` loads the shared domain events.
