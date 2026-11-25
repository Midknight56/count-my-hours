# Keyboard open, web (25 Nov 2026)

320 x 568, text at 200%, 260 px keyboard (308 px of screen left), headless browser, not a real phone.
Test: `web/tests/e2e/keyboard-320.spec.ts`.

| Screen | Each field with focus | Main button |
| --- | --- | --- |
| Add shift (5 fields) | whole, nothing on it | Save reached by scrolling |
| Setup | whole, nothing on it | Start reached by scrolling |
| Rules | whole, nothing on it | Read page reached by scrolling |

No change to the app. On a screen this short no bar is pinned, so Save scrolls with the page. Control: with the top bar
and Save forced to stay pinned, Save covers all 5 Add shift fields and the test fails.
