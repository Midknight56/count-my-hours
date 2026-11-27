# Count My Hours phone replay review

The bank covers 107 distinct reply sequences for 84 inputs. The first four Android phone logs supplied 65 sequences for 42 inputs. The November 26 sweep at `probe/sweep2/count-my-hours-sweep-log.txt` adds 42 sequences with 49 raw replies. The `recount-2` path did not contain a Count My Hours log. One shift in the first batch was read by local rules and had no model reply.

Each [bank file](../shared/fixtures/phone-bank) stores the model's raw text once per input under `answers`. Each case's zero-based `replies` list gives the order, including repeated replies. If the current reader stops early, unused replies stay in the bank. If it asks for a retry beyond the recorded replies, the fake model reports that no reply is available.

`expect` holds the app's proposals or payroll note. Pay-stub amounts use cents and hours use minutes. Stub quotes are included because the app shows them during review. A schedule case records the date, times, and any visible prompt for missing fields. The schedule clock is fixed to the sweep date.

## Current results

| Read | RIGHT | SAFE | WRONG | Known wrong |
| --- | ---: | ---: | ---: | ---: |
| Shift line | 6 | 16 | 0 | 0 |
| Pasted pay stub | 14 | 11 | 0 | 0 |
| Pay-stub photo | 13 | 11 | 1 | 1 |
| Schedule photo | 15 | 15 | 1 | 1 |
| Payroll note | 4 | 0 | 0 | 0 |
| **Total** | **52** | **53** | **2** | **2** |

RIGHT includes explicit empty answers for photos with no requested facts. SAFE includes refusals and partial reads that show only supported facts. WRONG includes the known-wrong case.

- `cmh-stubphoto-04` shows the correct end date with the quote `PERIOD 10/14/2026`. The photo reads `PERIOD 10/01/2026 - 10/14/2026`. The app has only the model's transcription for that picture, so it cannot tell whether the end date was separately labeled. A web check expecting the photo's exact words failed once. The bank keeps the current result and marks the quote as known wrong.
- Earlier phone builds showed a scheduled end time as worked, an overtime multiplier as a base rate, shifts for an absent name, and an incorrect overnight time. The current replay refuses those values or leaves their fields blank.

## November 26 sweep

| Read | RIGHT | SAFE | WRONG |
| --- | ---: | ---: | ---: |
| Shift line | 3 | 7 | 0 |
| Pasted pay stub | 4 | 6 | 0 |
| Pay-stub photo | 3 | 7 | 0 |
| Schedule photo | 7 | 2 | 1 |
| Payroll note | 2 | 0 | 0 |
| **Total** | **19** | **22** | **1** |

- `cmh-shift-b10` says `de 9h a 17h hier`. The phone answered `today` and proposed October 14. The replay now expects no proposal. The browser, Android and iOS checks compare the proposed day with the relative words in the line. This check applies only to local model answers. It leaves the existing date selection, cloud answers and typed entry in place. The current screens use English. The check also covers French and Spanish, including the difference between `mañana` for tomorrow and phrases such as `por la mañana` for morning.
- `cmh-schedule-b06` is known wrong. The rotated photo returned another person's row. The answer carries no name, so the app has no name to check. The bank keeps the current October 18 and 19 rows, both 08:00–16:00.
- `cmh-schedule-b09` supplies weekday abbreviations and times. The app shows the times and asks the user to enter both dates, so the bank records the empty dates as safe.

The original November 26 phone output had 19 right, 21 safe and 2 wrong results. The fixed replay moves the wrong-day shift to safe.

Web replays the real readers and drives the schedule screen in a test document. Android `com.midknightltd.countmyhours.ui.PhoneBankReplayTest` calls the same read entry points as the phone probe and uses a local bitmap for photo cases. Both script the recorded text in the fake model with network access disabled.

The browser reply replay failed on `cmh-shift-b10` before the fix, with 106 passing and 1 failing. The shared suite had 339 passing and 12 failing. After the fix, the browser type check passed, all 414 browser tests passed, and all 351 shared tests passed. All 107 browser replay cases passed. The raw reply audit matched all 49 replies in their original order and confirmed every earlier bank entry stayed intact.

Android `com.midknightltd.countmyhours.logic.LineDateTest` uses the common date cases. Run it with `com.midknightltd.countmyhours.ui.PhoneBankReplayTest` on the Android test setup. Gradle was skipped for this update. iOS `LineDateTests` uses the same cases. The iOS build and tests require Xcode. No phone or emulator was used for this update.

Second fix on the PC: web 414, shared 351 and Android 775 unit tests passed, 0 failures.
