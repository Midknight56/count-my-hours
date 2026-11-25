# Count My Hours iPad proof

Every proof attachment uses the main screen capture and the first app window's frame. The crop converts the frame from points to pixels at the screen scale, keeping the whole centered iPhone window on iPad. A full-screen window uses the original capture. Attachment names and retention are unchanged.

Both proof tests skip on a simulator unless `PHONE_FAKE=1` is set in the test runner. Set `TEST_RUNNER_PHONE_FAKE=1` on `xcodebuild test` to exercise the scripted path. Physical devices run the real model by default.

The shift proof enters `2026-11-02: Started at 09:00 and finished at 17:30`, the dated model example from the judging guide. The previous line was handled by ShiftRules before the model could run. The new unit test verifies that rules decline the replacement and that the scripted answer passes validation as a single 09:00–17:30 shift with no unpaid break. The debug backend returns that answer with the on-device source so the proof can assert the chip.

The CountMyHoursLogic suite passed all 63 tests. Both iOS SDK variants type-checked the proof file. The test runner uses `UIScreen.main.scale` for the display scale because it has no view in the app's window scene. The SDK marks that API deprecated.

The simulator build-for-testing attempt wrote its [build log](../../build-ip-count-my-hours/build.log) to the requested derived-data directory. Xcode stopped during Swift package manifest evaluation because the session denied its child sandbox. CoreSimulator is also inaccessible in this session. The simulator lane and physical iPad run still need to verify the UI and attachments.
