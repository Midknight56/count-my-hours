# Count My Hours phone replay review

The bank covers 65 distinct reply sequences for 42 inputs from the four available Android phone logs. The `recount-2` path did not contain a Count My Hours log. One shift was read by local rules and had no model reply.

Each [bank file](../shared/fixtures/phone-bank) stores the model's raw text once per input under `answers`. Each case's zero-based `replies` list gives the order, including repeated replies. If the current reader stops early, unused replies stay in the bank. If it asks for a retry beyond the recorded replies, the fake model reports that no reply is available.

`expect` holds the app's proposals or payroll note. Pay-stub amounts use cents and hours use minutes. Stub quotes are included because the app shows them during review. A schedule case records the date, times, and any visible prompt for missing fields. The schedule clock is fixed to the sweep date.

## Current results

| Read | RIGHT | SAFE | WRONG | Known wrong |
| --- | ---: | ---: | ---: | ---: |
| Shift line | 3 | 9 | 0 | 0 |
| Pasted pay stub | 10 | 5 | 0 | 0 |
| Pay-stub photo | 10 | 4 | 1 | 1 |
| Schedule photo | 8 | 13 | 0 | 0 |
| Payroll note | 2 | 0 | 0 | 0 |
| **Total** | **33** | **31** | **1** | **1** |

RIGHT includes explicit empty answers for photos with no requested facts. SAFE includes refusals and partial reads that show only supported facts. WRONG includes the known-wrong case.

- `cmh-stubphoto-04` shows the correct end date with the quote `PERIOD 10/14/2026`. The photo reads `PERIOD 10/01/2026 - 10/14/2026`. The app has only the model's transcription for that picture, so it cannot tell whether the end date was separately labeled. A web check expecting the photo's exact words failed once. The bank keeps the current result and marks the quote as known wrong.
- Earlier phone builds showed a scheduled end time as worked, an overtime multiplier as a base rate, shifts for an absent name, and an incorrect overnight time. The current replay refuses those values or leaves their fields blank. No current code-fixable wrong output or crash surfaced, so there were no fix-specific failing tests and no iOS files to port.

Web replays the real readers and drives the schedule screen in a test document. Android `com.midknightltd.countmyhours.ui.PhoneBankReplayTest` calls the same read entry points as the phone probe and uses a local bitmap for photo cases. Both script the recorded text in the fake model with network access disabled.

On the PC the full web, shared and Android unit tests passed: 372, 330 and 775 tests, 0 failures.
