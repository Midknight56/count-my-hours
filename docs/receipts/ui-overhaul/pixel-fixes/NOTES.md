# Count My Hours: the three faults seen on a real phone

| Fault | Fix |
| --- | --- |
| A shift typed in words ("eight in the morning until quarter to five in the afternoon, forty five minute lunch") was refused by the app's own checks. | The check reads number words, o'clock, half past, quarter past and to, "six thirty", and "in the morning, afternoon, evening", and number words in a break. It still refuses a time or a break that the words do not say. Same change in the Android check and the shared web check. |
| The unpaid break box started "0" with the caret before it, so typing 30 gave 300. | Android: the box selects its value when it gets focus, so typing replaces it. |
| Start on the setup screen was off with no reason. | The app's own words show above Start (Android) or under it (web): "Enter a workspace name.", or "Use 60 characters or fewer." on Android. The web name box already stops at 60. |

Pictures (the setup screen; the break box after typing 30; the line in words after Read shift, Send):

- `android-393.png`: 393 dp, light and dark.
- `android-320-text200.png`: 320 dp with a true 200% text size, light.

The third picture uses a stand in model with the answer written by hand. It proves the app now accepts such an answer. It
does not prove what the real model answers. One try on a real phone is needed.

The iPhone check (`ShiftCheck.swift`) reads digits only and needs the same change. The shared fixture file was not
changed, because the iPhone tests read it.

Not changed: "Do not ask again" on What goes up. Android keeps its own list there, and it already leaves out every Count
My Hours feature that can send.
