# Keyboard open at large text, Android (25 Nov 2026)

320 x 568 dp, text at 200%, 24 dp status bar, 48 dp navigation bar, keyboard 260 dp from the bottom, and the model
download bar where the screen works while it shows. Drawn on the PC with a stand in keyboard, not on a real phone.
Test: `KeyboardBigTest` (add shift, shift edit, setup, rules, schedule, stub paste, stub type, note, note edit,
workspace name, delete with a typed word).

| Screen | Page over the keyboard before | After |
| --- | --- | --- |
| Note and note editing | 111 dp (the Subject box did not fit) | a quarter of the screen (142 dp) or more |
| Workspace name, delete with a typed word | 87 dp (the tabs sat on the keyboard) | a quarter or more |
| The other 7 screens | pass | pass, Save stays pinned on Add shift |

Changes: when a pinned bar would leave the page less than a quarter of the screen, it is the end of the page and
scrolls with it. Above 1.3 times text size the tabs give up their room while the keyboard is up. Normal text is
unchanged.
