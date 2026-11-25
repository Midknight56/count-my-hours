# Count My Hours: kit b7bbf7b, and the walk over every screen and sheet at large text

| Found at 320 px with text at 200% | Fix |
| --- | --- |
| The short amount on Verdict split: "CA$52. / 50". | The amount steps down in size until it fits the box. |
| Sheet titles split: "Workspa / ce details", "workspa / ces". | A sheet's title steps down until each word fits, as a screen's title. |
| A sheet's title sat 2 px under the header row. | 12 px. |
| Save on the workspace name was off with no word why. | "Enter a workspace name." shows under it. |

The new kit (b7bbf7b) also brings: no "Do not ask again" unless the app allows it, the text to be sent wraps, room
above and below the text in a field, and at large text on Android a title that steps down before it is cut.

On Android the kit's send sheet now asks the app's rule. The app sets it: no Count My Hours feature that can send may be
remembered, as before. Web has no queued sender (its job handler list is empty), so a saved yes cannot send anything.

Pictures, before beside after: `320-text200-before-after.png`, `390-light-before-after.png`,
`390-dark-before-after.png` (web: Verdict, Workspace details, Older workspaces) and
`android-add-shift-before-after.png`.

`cmh-large-text.spec.ts` walks every screen of the layout list and every sheet, and finds a planted fault.

Not changed: at large text the header row of a sheet has no gap between Close and the first label (kit).
