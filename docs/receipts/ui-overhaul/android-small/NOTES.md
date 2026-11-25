# Small phone checks, Android (25 Nov 2026)

Phone: 320 x 568 dp. All pictures are drawn on the PC by the tests (Robolectric, real font measuring), not on a real
phone. The keyboard in `keyboard-up.png` is a stand in: the grey lower 42% of the window.

| Check | Test | Result before the change | Result after |
| --- | --- | --- | --- |
| Page room at 200% text, 17 screens | `FoldTest` | all pass (lowest 212 of 568 dp) | same, no change made |
| Keyboard up, Add shift, Setup, Rules | `KeyboardRoomTest` | all pass; fails 3 of 3 with the keyboard padding removed | same, no change made |
| Pop-ups and sheets at 200% text | `SheetWalkTest` | 6 split words; date picker 334 dp wide on a 320 dp phone with its words cut; time picker numbers clipped | 0 findings |
| Paired buttons | `ButtonPairTest` | (new) | share a line, or stack when a word would not fit |
| Always ask before sending | `AsksEveryTimeTest`, `web/tests/unit/asks-every-time.test.ts` | Android: 2 features allowed Do not ask again. Web: an old saved yes sent a queued rule page read | none may |

Choices made:
- Inside the system date picker text draws at most 1.2 times, and the box is drawn smaller on a phone under 360 dp wide.
- Inside the system time picker text draws at 1 time. Its digits are already very large, and at 1.2 times they clip.
- Not changed: on the send sheet a long model name scrolls sideways. That is the table row's existing rule.
