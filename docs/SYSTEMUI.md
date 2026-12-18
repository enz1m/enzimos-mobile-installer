# SystemUI replacement and recovery

Only SDK 37 is enabled. Keep Android's SystemUI on other releases until a device has
passed the checks below. A source comparison cannot establish that an OEM accepts
the overlay, starts the relay before unlock or permits the root helper's Binder calls.

The module's early boot hook removes its old SystemUI masks and framework overlay
before any decision. It checks the override, SDK, three APKs and SystemUI path, then
creates `/data/adb/enzimos-systemui-pending` **before** hiding SystemUI. The root helper
clears it after status bar registration returns a result and WindowManager's state
callback reaches the relay and completes the initial keyguard update. Sending the
attach broadcast alone proves nothing.

A missing callback, crash before registration or interrupted boot leaves the file
in place. Reboot to restore SystemUI. The hook logs the fallback in
`/data/local/tmp/enzimos-boot.log` and keeps SystemUI on subsequent boots. After fixing
the cause, remove only the pending file as root and reboot to retry. The separate
`/data/adb/enzimos-systemui-on` override always keeps SystemUI. Check
`/data/local/tmp/enzimos-statusbar.log` for helper errors. The boot check cannot detect
a later crash or validate individual dialogs. Restoring the masked system package
and framework resources needs a new package scan at boot.

When SystemUI returns, Android can give it a new UID without the runtime defaults
required to start KeyguardService. The early hook records the previous mask in
`.restore-systemui` inside the module. After boot completion, service.sh checks the
stock APK path when that marker or the pending file exists. It restores missing
BLUETOOTH_CONNECT and READ_CONTACTS for user 0, skipping user-set or fixed grants.
Both omissions caused repeated keyguard crashes in recovery testing.
The boot log records each repair.

## Framework comparison

The source trees are [AOSP 15](https://android.googlesource.com/platform/frameworks/base/+/android-15.0.0_r1/),
[AOSP 16](https://android.googlesource.com/platform/frameworks/base/+/android-16.0.0_r1/),
[LineageOS 22.2](https://github.com/LineageOS/android_frameworks_base/tree/lineage-22.2)
and [LineageOS 23.2](https://github.com/LineageOS/android_frameworks_base/tree/lineage-23.2).
These are the one-based Binder transaction numbers from the AIDL declarations in
`core/java/com/android/internal/statusbar`. Use the device's Stub fields and service
proxy at runtime. Even builds with the same SDK differ.

| Method | AOSP 15 | AOSP 16 | LOS 22.2 | LOS 23.2 |
| --- | --- | --- | --- | --- |
| IStatusBar.showGlobalActionsMenu | 32 | 34 | 32 | 34 |
| showShutdownUi | 43 | 45 | 43 | 45 |
| showAuthenticationDialog | 44 | 46 | 44 | 46 |
| onBiometricAuthenticated / Help / Error | 45–47 | 47–49 | 45–47 | 47–49 |
| hideAuthenticationDialog | 48 | 50 | 48 | 50 |
| showToast / hideToast | 58 / 59 | 60 / 61 | 57 / 58 | 60 / 61 |
| IStatusBarService.registerStatusBar | 14 | 14 | 14 | 14 |
| onGlobalActionsShown / Hidden | 35 / 36 | 36 / 37 | 36 / 37 | 36 / 37 |
| shutdown / reboot | 37 / 38 | 38 / 39 | 38 / 39 | 38 / 39 |

- All four register one IStatusBar and return RegisterStatusBarResult. Toast has eight
  arguments including the callback and display. The nine prompt arguments end in
  the request ID. Lineage adds a trailing boolean to showShutdownUi, which the
  decoder reads and ignores. AOSP reboot takes only safeMode. Lineage also takes
  a reason. Probe the signature before falling back.
- IKeyguardService uses addStateMonitorCallback (2), without restoreKeyguardState.
  onScreenTurningOn (11) gains a leading reason on 23.2. The helper finds the drawn
  callback by type. IKeyguardStateCallback, setLockScreenShown, isKeyguardLocked
  and reportKeyguardShowingChanged match. KeyguardServiceDelegate and biometric
  Utils both read config_keyguardComponent.
- ILockSettings setLockCredential, verifyCredential, verifyGatekeeperPasswordHandle,
  removeGatekeeperPasswordHandle, getCredentialType and userPresent match. The
  handle flag is 1. IFingerprintService authentication, cancellation, enrollment,
  management, challenge and pointer calls match. Receiver codes 1–8 retain their
  order. IBiometricSysuiReceiver uses onDialogAnimatedIn(boolean), a no-argument
  credential switch and dismissal with reason and byte array. Reasons 1–5 and 7 match.
- UsbUserPermissionManager and UsbHandlerManager pass the package, UID, pending
  intent, device/accessory, rinfo or rlist and nested intent as expected.
  IUsbManager uses the older two-argument grants. AdbDebuggingManager sends key
  and fingerprints or ssid and bssid. IAdbManager uses the two-argument wireless
  approval. Both helpers already handle those variants.
- IMediaProjectionManager.createProjection (2) lacks displayId only on the initial
  AOSP 15 tag. Accept that form for the default display only. All four use the same
  projection result key. ISub.getSubId and ITelephony slot state and subscriber
  PIN/PUK report calls match. Use the proxy for the changed slot state transaction.
- All seven Android string resources exist in core/res/res/values/config.xml.
  The static overlay covers the owner ADB key and Wi-Fi network components, USB
  permission, confirmation and resolver activities, and keyguard. The shell switches
  config_mediaProjectionPermissionDialogComponent with a fabricated overlay.

## Device checks before enabling a release

Check normal cold boot, secure unlock, sleep and wake, fingerprint matching,
app biometric and credential prompts, toasts, power actions, USB attachment,
ADB key and network approval, screen sharing and SIM PIN/PUK on a test phone.
Exercise denial and cancellation too. Withhold the relay for one boot, verify
the pending file survives and reboot with the normal hook. Confirm the SystemUI
process and stock keyguard and consent resources, then clear the pending file,
reboot and verify the replacement acknowledges registration again.

## Wireless emergency alerts

On LineageOS 24 the [CellBroadcast module](https://source.android.com/docs/core/ota/modular-system/cellbroadcast)
handles reception. After decoding and filtering, CellBroadcastService delivers an
emergency broadcast to CellBroadcastReceiver. Its
[alert service](https://github.com/LineageOS/android_packages_apps_CellBroadcastReceiver/blob/lineage-24.0/src/com/android/cellbroadcastreceiver/CellBroadcastAlertService.java)
starts CellBroadcastAlertAudio and launches
[CellBroadcastAlertDialog](https://github.com/LineageOS/android_packages_apps_CellBroadcastReceiver/blob/lineage-24.0/src/com/android/cellbroadcastreceiver/CellBroadcastAlertDialog.java)
directly. The dialog requests SHOW_WHEN_LOCKED and TURN_SCREEN_ON. The shell
should leave both presentation and acknowledgement to the receiver.

Stock heads-up banners and notification full-screen intent launches normally
depend on SystemUI. The tested emergency path needs neither. The receiver uses
broadcastMessages for notifications accompanying the dialog and
broadcastMessagesHighPriority for high-priority emergency notifications.
In-call and non-emergency notifications have separate channels. Carrier settings
can change which alerts get a dialog.

For a local receiver check on an isolated test phone, deliver a clearly labelled
synthetic SmsCbMessage as the parcelable extra `message` of
`android.provider.action.SMS_EMERGENCY_CB_RECEIVED` to the module's explicit
CellBroadcastReceiver as root. Use distinct serials and matching CMAS classes.
This starts downstream of the modem and CellBroadcastService. Expect loud alarms.

| 3GPP category | Unlocked | Swipe lock | Asleep |
| --- | --- | --- | --- |
| 4370 Presidential | Pass | Pass | Woke and passed |
| 4371 Extreme | Pass | Pass | Woke and passed |
| 4375 Severe | Pass | Pass | Woke and passed |
| 4379 AMBER | Pass | Pass | Woke and passed |

Each pass required the visible dialog, an unmuted receiver alarm player in
`dumpsys audio`, an active receiver alarm effect in `dumpsys vibrator_manager`
and successful dismissal. Check the screen is awake before tapping OK. A
first-use prompt may ask whether to continue receiving alerts. Keep alerts
enabled. Check Settings → Notifications → Emergency alert history independently
of the shell's notification history switch. For the lock-screen emergency
shortcut, stop at the empty keypad.
