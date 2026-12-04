# Gaps: against enzimOS's desktop, iOS 27 and Android 17

What enzimOS Mobile is missing that the desktop (enzimOS), iOS 27 (September 2026) or Android 17
(June 2026, with the Pixel features around it) have. Bugs and partial features are in
[KNOWN_ISSUES.md](KNOWN_ISSUES.md); the AI side's own list is in [AI.md](AI.md) (Not yet).

Android apps run beside the Linux apps, so some gaps are covered by an Android app today; where so,
the entry says which. Phones run LineageOS without Google Play services and are rooted, so anything
that needs Google's services or Play Integrity (Google Wallet, Find Hub, RCS through
Google Messages on some carriers) may not work at all.

Priority: **P1** a daily-use phone needs it, or it sets enzimOS apart; **P2** expected on a modern
phone; **P3** later or depends on hardware.

## Calls

- **Call screening** (done; to be tried on a real call): iOS 26+ asks unknown callers for their name and reason before ringing;
  Pixel's Call Screen does it on a tap or by itself, with a live transcript. Ours: none. Planned
  below ([Call screening](#call-screening)).
- **An answering machine on the phone** (done; to be tried on a real call): iOS's Live Voicemail shows the message as it is being
  left; Android has visual voicemail where the carrier offers it. Ours: voicemail is only a call type
  in Recents. Comes with call screening: after the rings, the phone takes the message itself and keeps
  its transcript under the call.
- **Unknown and spam callers** (done: screen or silence unknown callers, Spam blocks): Silence Unknown Callers (iOS), caller ID & spam and scam
  detection (Android). Ours: Android's blocked numbers only. Next: silence or screen callers who
  aren't in Contacts, block or report from Recents, and flag a screened call's transcript as a likely
  scam (on the phone: keywords first, a model where the phone is fast enough).
- **Call recording with a transcript** (done; a summary needs a language model): iOS 18+, Pixel's Call Notes. Ours: none.
  The same audio path as screening; both sides are told it's being recorded.
- **Hold Assist / Hold for Me** (P3): the phone waits on hold and rings when a person comes back.
  Needs a "person or music" detector on the call's audio.
- **Live Translation in calls** (P3): iOS 26+, Samsung and Pixel. Needs word-by-word speech in more
  languages, translation and speech synthesis on the phone.
- **Call settings** (done: VoLTE and Wi-Fi calling in enzUI, the rest in Android's screen from a SIM's page): Wi-Fi calling, VoLTE, call forwarding and waiting, RTT; check that
  Android's own screens open from Settings → Mobile and work, then decide which need enzUI pages.
- **Per-contact ringtones** (done); **contact photos on the call screen** (P3).

## Messages

- **Unknown senders and spam** (done): iOS 26 filters unknown senders; Android flags spam and scams.
  Ours: none.
- **RCS** (P3): iOS 18+ and Google Messages. Ours: SMS and MMS. RCS needs Google's Jibe servers
  (or a carrier's): Google Messages as an Android app is the way where it works without Play services.
- **Smart replies and summaries** (P2): iOS and Android. A small model on the phone is too slow on an
  865 (AI.md); on newer phones, or through the desktop's AI gateway (below).
- **Scheduled send** (done); **reactions** (P3).

## AI (the desktop has, the phone doesn't)

- **The assistant** (partly: Ask in search; tools and the MCP center not yet): the desktop has the agent harness, the MCP center (apps' capabilities,
  with consent) and the AI gateway (local or an OpenAI-compatible provider the user picks). iOS 27's
  new Siri and Android's Gemini do the same. Ours: none. The phone can't run a useful model itself;
  the gateway (a provider, or the user's enzimOS PC) is the way, with the MCP center's consent model.
- **Writing tools** (done: the keyboard): the desktop rewrites and proofreads selected text; iOS and Android too.
  In the keyboard's tools row, through the same gateway.
- **Translate** (done with AI: the keyboard's writing tools, shared text in the share sheet): the desktop translates locally; iOS and Android have Translate apps and
  translate in Messages.
- **Text in pictures** (done: the share sheet): Live Text, Visual Intelligence (iOS), Circle to Search (Android).
  Ours: none. Text recognition on the phone (screenshots, Photos, the share sheet) is cheap enough.
- **Notification summaries and priority** (summaries done, with AI on; priority not yet): iOS and Android.
- **Search inside things** (done: texts, files, call transcripts): iOS 27 rebuilt search around one index. Ours finds apps, settings and
  people; not messages, mail, notes or files.

## Safety and security

- **Find my phone** (not planned for now): iOS Find My, Android's Find Hub (both work offline through other phones).
  Ours: none, and Find Hub needs Play services. Minimum: ring, locate and lock from the user's
  enzimOS PC (Phone Link) or a web page, then a lost-mode lock screen with a message.
- **Emergency alerts** (P1, check: Android shows its own alert over enzUI; a test alert still to be sent): Android's cell broadcast receiver is stock; check that a test
  alert shows over enzUI (and on the lock screen) and makes its sound.
- **Theft protection** (P3): Stolen Device Protection (iOS), theft detection lock and identity check
  (Android): the PIN alone can't turn off security in unfamiliar places.
- **Passwords** (done: the Passwords app and the keyboard's key button; filling a web page's form by itself not yet): iOS Passwords, Google Password Manager, both filling in apps and the browser.
  Ours: apps store their secrets (oo7), but there's no passwords app and no autofill in the browser.
- **Locked apps** (done); **hidden apps** (P3): iOS 18+, Android's Private Space.
- **Users and guest** (P3; parental controls not planned): the desktop has accounts and parental controls; Android has
  users and Family Link; iOS has Screen Time for children. Ours: one user.
- **Lockdown / Advanced Protection** (P3).
- **Crash detection, satellite SOS, Check In / Safety Check** (P3): hardware and service dependent.
- The shell still runs as root (KNOWN_ISSUES.md).

## Devices and connections

- **Phone Link with the enzimOS desktop** (done: notifications, clipboard, files, texts; streaming desktop apps not yet): the desktop already pairs with Android phones
  (clipboard, files, notifications, media, desktop apps on the phone). An enzimOS phone doesn't
  pair with it natively yet; App Link streams only Android apps. Doing it natively gives Handoff /
  Continue On, iPhone Mirroring's equivalent, texts and calls from the PC, and a home for Find my phone.
- **Sharing to nearby devices** (done: Quick Share, LocalSend, and the PC through Phone Link): AirDrop,
  Quick Share. To the user's PC through Phone Link, to anyone with LocalSend (an open protocol with
  apps for every platform), and to Android phones with Quick Share (on the same network; their
  Quick Share woken over Bluetooth LE). AirDrop is not planned on the phones: the open
  implementations (OpenDrop, owly) need Apple's Wi-Fi link (AWDL), which takes a Wi-Fi card in
  monitor mode with frame injection; the phones' Wi-Fi can't. An enzimOS computer with such a card
  could.
- **Sync** (P2; contacts and calendars done): photos to the PC or a server. Contacts and calendars
  sync both ways with CalDAV / CardDAV servers (Settings → Contacts & calendars) into Android's
  stores; the Calendar app doesn't show the synced calendars yet (see KNOWN_ISSUES).
- **Moving to a new phone** (P2): Quick Start (iOS), Android's transfer. Ours: the backup archive
  restored by hand.
- **Hotspot** (done: Wi-Fi hotspot card); **VPN, Cast pages of our own** (P2): KNOWN_ISSUES.md; WireGuard on the Linux side.
- **Tap to pay** (P3): Apple Pay and Google Wallet. Google Wallet fails Play Integrity on a rooted
  phone; banks' own NFC apps may work. Not something enzUI can fix.
- **Desktop mode over USB-C** (P3): Android 16/17 drive a monitor over DisplayPort; ours needs
  DisplayLink.
- **Printing** (P3; meanwhile Android's print service from the share sheet's Android apps): the desktop has CUPS; AirPrint (iOS) and Mopria (Android).

## System and interface

- **Accessibility** (not planned for now): screen reader, magnification, bold text, voice
  control, captions. The desktop works toward it (enzim-accesskit); Live Captions can reuse the
  streaming recogniser. Ours: KNOWN_ISSUES.md (Settings gaps).
- **Languages** (not planned for now): the shell is English only; the desktop has Spanish
  catalogs and its localization tools.
- **Progress from apps** (done: enzUI apps; Android apps' ongoing notifications as before): Live Activities (iOS), Live Updates (Android 16/17), the desktop's
  activity service. Ours: the call and recording pills only; apps can't publish progress.
- **Focus modes** (done; a different Home screen per mode not yet): ours is Do Not Disturb with a schedule; iOS Focus and Android's Modes allow
  people and apps per mode, change the Home screen and switch by time or place.
- **Automation** (P3): Shortcuts (iOS), Routines (Android).
- **Floating windows and split screen** (P3): Android 17's bubbles, split screen, picture-in-picture
  for video.
- **Lock screen widgets, always-on display, StandBy** (P3).
- **Full-screen Home widgets** (P3): iOS 27.
- **First start** (done): the desktop has a welcome app; ours starts at Home after the installer.
- **Crash reports and "send logs"** (done: Collect logs): the desktop collects crash reports; ours has a host-side
  script only (ALPHA_REVIEW.md).
- **Battery care** (done: health, adaptive charging, a limit): charge limit, battery health, adaptive charging; see what Android
  exposes on each phone and show it in Settings → Battery.
- **Game controllers and game mode** (P3): the desktop has both.

## Apps

What a phone ships with that has no enzim app (the Android app that covers it meanwhile, if any):

| App | Priority | Meanwhile |
|---|---|---|
| Camera | P2 | the phone's Android camera |
| Contacts (an app of its own, beyond the Phone app's list) | done (opens the Phone app's contacts) | |
| Reminders / tasks | done | |
| Voice recorder with transcripts | done | |
| Weather (beyond the Home widget) | P3 | — |
| Maps and navigation | P3 | Organic Maps, OsmAnd (Android) |
| Translate | P3 | — |
| Health, Journal, Podcasts, Wallet | P3 | Android apps |

## Call screening

**What the user gets.** An incoming call shows **Screen** beside Answer and Decline (and, if chosen
in Settings → Phone, callers not in Contacts are screened without ringing). The phone answers with
the microphone off and says: *"Hi, the person you're calling uses a screening service from enzimOS
and will get a copy of this conversation. Please say your name and why you're calling."* The
caller's words appear on the call screen as they speak (and on the lock screen). The user can:

- **Pick up**: the greeting stops, the microphone comes on, it's an ordinary call;
- **Hang up**, or send a quick answer the phone speaks for them (*"Can you text me?"*, *"I'll call you
  back"*), or **Report spam** (block the number);
- do nothing: when the caller hangs up (or after two minutes), the call is in Recents as *Screened*
  with its transcript under it. No audio is kept.

When nobody answers, the same thing works as an answering machine: after the rings, the phone takes
the message instead of the carrier's voicemail and shows it as text (Live Voicemail's equivalent).

**How it works.**

1. *Answer and capture (the Android app):* `EnzInCallService` already answers calls. Android 13+ gives
   a privileged app `AudioManager.getCallUplinkInjectionAudioTrack()` (play into the call) and
   `getCallDownlinkExtractionAudioRecord()` (the caller's audio), with the
   `CALL_AUDIO_INTERCEPTION` permission. The app is a privileged system app already; the permission
   goes into its manifest and `privapp-permissions-compositorapp.xml`. The reference phone's audio
   policy has both routes (`incall_music_uplink` → *Telephony Tx*, *Telephony Rx* → `voice_rx`), so
   its hardware supports it; `isPstnCallAudioInterceptable()` tells at run time.
2. *Words:* the caller's audio goes to the shell as a pipe, as the microphone does for voice typing,
   and from there to the resident streaming recogniser (word by word, English); other languages take
   Whisper after the call. Phone audio is narrowband (8–16 kHz); the recogniser takes 16 kHz.
3. *Speaking:* first a recorded greeting (bundled, or the user's own). Then speech synthesis on the
   phone for quick answers: sherpa-onnx (already on the phone for voice typing) runs Kokoro or Piper
   voices.
4. *Keeping it:* the transcript is stored with the call in the shell's call history (Linux side),
   never sent anywhere.

**Steps.** Android side (answer muted, inject, extract, pipe to the shell) → call screen's screening
view with the live transcript and Pick up → Recents' Screened calls → automatic screening of unknown
callers and the answering machine → quick answers with speech synthesis → scam flag from the
transcript. About a week for the first three; a real call (and a second phone) to test each.

**Risks.** Some modems or carriers ignore in-call audio injection (then the caller hears silence: a
check on the first screened call, with a fallback to ringing); laws on recording calls (only text is
kept, and the greeting says so).
