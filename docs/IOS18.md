# iOS 18 compatibility preview

The published 0.1.3 release still requires iOS 27. This development branch targets iOS 18.0 and later. Device testing is pending. Do not use the public build 12 download to test this change.

| OS | Screen sharing | Shortcut |
| --- | --- | --- |
| iOS 18 | ReplayKit broadcast with manual confirmation | Opens MuseDive |
| iOS 26 | ReplayKit broadcast with manual confirmation | Dynamic foreground mode |
| iOS 27 and newer | ScreenCaptureKit | Dynamic foreground mode |

## Build and sign

1. Use Xcode with the iOS 27 SDK or later. Run `bash Scripts/fetch-muse-pixel.sh` and open `AdvPilot.xcodeproj`.
2. Choose your signing team for the app, keyboard, widget and MuseDiveBroadcast. Use a unique bundle ID for the app and the same prefix on its extensions. Keep the upload extension suffix `.broadcast`.
3. Register an App Group for your team. Set the project’s `REPLAY_GROUP` build setting to this identifier for the configuration you are testing. Enable this same group on the app and broadcast extension profiles. Debug and Release have separate defaults. For a development team without the screen-recording entitlement, use `Config/Replay.entitlements` for the app on the ReplayKit test configuration. Clearing all entitlements disables the shared channel.
4. Build the AdvPilot scheme on a separate test iPhone. Verify that the installed app contains all three extensions. An unsigned IPA alone cannot provision this group.

## Verify on an iPhone

Use a test account, non-sensitive screens, a paired MuseDive HID board and AssistiveTouch. Keep the phone unlocked and in portrait. Every broadcast requires an explicit tap on the system control.

1. Tap **Prepare and wait**. Cancel before sharing. Check that the pointer stays still and the app can try again.
2. Repeat, tap the broadcast control, select MuseDive and choose **Start Broadcast**. Return to the app after the countdown. The app must wait for an actual video frame.
3. Check the in-app pointer test, then open Settings. Ask Muse to show Battery without changing settings. Check that the app receives new frames after leaving the foreground. Test both a voice call and a silent waiting session. iOS may suspend the host app separately from the broadcast extension.
4. Stop from the iOS recording indicator. Confirm MuseDive leaves its waiting state. Restart and stop from the app. Confirm the indicator disappears, no new commands execute, and a new session requires confirmation.
5. Repeat on iOS 27 and confirm the original system picker opens. Confirm the shortcut can still work in place.

The broadcast extension ignores audio. Video frames travel over a Unix socket inside the App Group, with no video file or network listener. Once shared with MuseDive, the same [privacy rules](../PRIVACY.md) apply to screenshots and recognized text as on iOS 27.

## Automated checks

Run `bash Scripts/test.sh` and `bash Scripts/build-unsigned-ipa.sh`. The focused test `bash Scripts/test-replay.sh` type-checks the upload extension and passes a synthetic image through the socket on macOS. The IPA check verifies the minimum OS, the extension identifiers, matching versions, App Group configuration and weak linking. Simulator builds use a stub for the screen feed and cannot verify broadcast capture or Bluetooth control.
