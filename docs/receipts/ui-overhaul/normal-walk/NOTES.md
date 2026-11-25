# Normal text walk, web and Android (25 Nov 2026)

Phone: 390 dp wide, normal text, light and dark. Drawn on the PC (headless browser, Robolectric), not on a real phone.

## What the large text fixes changed at normal size

Every screen and sheet was drawn before those fixes (commit 58531ef) and after, and compared pixel by pixel.

| App | Pictures | Changed | Verdict |
| --- | --- | --- | --- |
| Web | 68 | 26 | all meant: 12 px above sheet titles, the setup reason line, one clock time |
| Android | 76 | 4 | the setup reason line (meant); the date box 8 dp taller (fault, fixed) |

## Older differences from the board, fixed here

| Where | Before | Now (as the board) | Test |
| --- | --- | --- | --- |
| Week, shift rows | times small and grey | number face, body size, text colour | `board-type.spec.ts`, `BoardTypeTest` |
| Verdict, week lines | big names, grey numbers | small names, numbers in the number face | same |
| Verdict, pay table | bold labels (Android: grey values) | plain labels, numbers in the number face, money heavier | same |
| Android note | Write as wide as the page | as wide as its words need | `BoardTypeTest` |
| Android date box | 576 dp high | 568 dp, the system's height | `BoardTypeTest` |

## Not changed

- The board shows other demo data and states (for example "Read by rules", "In the cloud").
- The app has "Your name" and "Employer name" fields on the note. The board does not show them.
- Web at 390 px: "Check a pay stub" wraps to two lines. The board fits it on one.
