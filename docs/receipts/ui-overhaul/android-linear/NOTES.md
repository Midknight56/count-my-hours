# Count My Hours Android at a true 200% on a 320 dp phone

One real fault: the app name in the header was cut ("Count My Ho...") on the Week, Stubs, Record and More tabs. It now
stays on one line and steps down in size until it fits.

| What | File |
| --- | --- |
| Week and More, main beside this branch, light | `android-320-text200-light-before-after.png` |
| The same, dark | `android-320-text200-dark-before-after.png` |
| More scrolled to Older workspaces, main beside this branch, light | `android-320-text200-light-older-workspaces.png` |
| The same, dark | `android-320-text200-dark-older-workspaces.png` |

`LinearWalkTest` walks every screen with the kit's `LinearFont` and real font measuring and lists every split word and cut
text. With main's frame file it fails with the four cut app names. With this branch it passes.

A first run, without real font measuring, also reported "workspaces" split in Older workspaces. That was false: the
pictures show the word whole on main too. The change made for it was removed.
