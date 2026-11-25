# Room to scroll, Android (25 Nov 2026)

Phone: 320 x 568 dp, text at 200%, with a 24 dp status bar and a 48 dp navigation bar. Drawn on the PC, not on a real
phone. Test: `ScrollRoomTest`, 17 screens, with and without the model download bar.

| Screen | Page before | Page after |
| --- | --- | --- |
| Tab screens (Week, Stubs, Record, More and the screens under them) | 139 dp; 53 dp while the model downloads | 299 dp |
| Verdict, model downloading | 106 dp | 353 dp |
| Note to payroll, model downloading | 76 dp | 323 dp |
| Rule: at least a quarter of the screen | 142 dp | 18 of 34 states failed, now 0 |

Change: above 1.3 times text size the header (app name or Back, the status chips, the download bar) is part of the page
and scrolls with it. The tabs and a task screen's buttons stay pinned. At normal text nothing changes.
