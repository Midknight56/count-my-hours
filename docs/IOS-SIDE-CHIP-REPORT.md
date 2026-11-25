# iPhone source chips

The existing iPhone chip uses the reported side and the same words as web. Its accessibility identifier is `source.chip`.

| Screen | Web rule | iPhone change |
| --- | --- | --- |
| S04 Add shift | The first proposal card starts with the source. A model proposal shows the reported side or “Source not reported”. A rules proposal shows “Read by rules”. The hand entry reset, a new read, and an unsuccessful read clear the model chip. Editing the proposed times keeps it. | The first punch card shows the model chip for a checked device or cloud proposal. Rules keep their existing separate chip. “Pick times by hand” clears the read and opens blank pickers. Editing the original line discards the proposal as before. |
| S06 Schedule photo | A successful model response shows the chip after the status and before the proposals, including when no usable rows are found. Starting a new read clears it. Confirming a row keeps it. The typed route starts without a chip. | The schedule response carries its source to the same location. The scripted test supplies a photo fixture and runs the device answer through the router and row checks. |
| S08 Check pay stub | A successful photo or paste read shows its source after the status and above the fields. Direct entry starts without a chip. Switching modes, editing fields, or failing a later read keeps the previous read source. | The existing iPhone paste flow shows its source above the fields. The screen keeps it while the read fields are edited. |
| S10 Payroll note | The chip sits with “Write” after an accepted model draft. The built in note has no chip. Editing the model draft keeps its source. | The write row shows the source of the saved draft for the current visit, including while editing. Saving a built in draft clears it. |
| S12 Rules | Each card shows its recorded side between the topic and the quote. Presets and cards without a reported side have no chip. | The completed job saves its reported source with the checked cards. Older jobs and cards still load. |
| S20 On device model | A successful probe shows its side or “Source not reported” beside the response time. With no result there is no chip. | The existing response chip gains the shared test identifier. |

## Verification

The six scripted UI cases save their screens before the chip assertion when the runner receives `PICS`. For an Xcode command, pass the folder using `TEST_RUNNER_PICS`.

The first test attempt ran before the chip UI changes. CoreSimulator refused its connection and Xcode could not write its Swift package manifest cache, so the red run stopped before the assertions. The generic simulator build into `/Users/adrian/projects/build-cmh-side-chip` also stopped at package manifest resolution. Simulator test results and pictures remain pending in the lane.

The Swift compiler produced the app object for the iOS simulator SDK in the designated build directory. The app unit test and UI test sources passed type checking. The 62 logic tests passed on the Mac.

The changes are uncommitted because Git could not create the worktree index lock.
