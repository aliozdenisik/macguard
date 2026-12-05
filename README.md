# Simplicity First

A minimal, zero-dependency native Swift macOS menu bar anti-theft guard for Apple Silicon MacBooks.

When stepping away from your laptop in a library or cafe, click **Arm** in the menu bar. After a 5-second **Arming Delay**, macOS locks the screen and monitors for physical tampering or unauthorized input. Physical triggers immediately send a high-priority **Alert** with a front-camera JPEG snapshot to your phone via [`ntfy.sh`](https://ntfy.sh); keyboard or trackpad input starts a 5-second **Grace Period** so you can unlock with Touch ID without false alarms. Unlocking macOS automatically returns the app to **Disarmed**.

## Features

- **Native macOS Menu Bar App**: Zero external dependencies—built purely with Apple system frameworks (`AppKit`, `IOKit`, `AVFoundation`, `CoreGraphics`, `CoreAudio`, `Security`, `Foundation`).
- **OS Lock-Screen Integration**: Locks macOS when arming completes and automatically disarms on Touch ID or system password unlock (`com.apple.screenIsUnlocked`). No separate PIN or app password.
- **Instant Triggers** (immediate priority-5 alert):
  - **Physical motion**: Rootless Apple Silicon `IOKit` (`AppleSPUHIDDevice`) accelerometer and gyroscope monitoring with a calibrated threshold that filters out minor desk bumps.
  - **Lid angle change**: Rootless `las` HID sensor detection that alerts as soon as the lid tilts beyond 4°.
  - **Power disconnect**: `IOKit` power-source monitoring for charger unplug events.
- **Input Triggers + 5-Second Grace Period**: Privacy-preserving keyboard/pointer activity detection (never logs or inspects keystrokes) gives you 5 seconds to unlock silently; if not unlocked in time—or if an Instant Trigger occurs during the Grace Period—an alert fires immediately.
- **Phone Alerts & Front-Camera Snapshots**: Auto-generates a 128-bit random `ntfy.sh` topic (`sf-<32 hex chars>`) on first launch, captures a front-camera JPEG (< 500 KB, 2-second timeout), uploads via HTTP `PUT`, and falls back immediately to a text-only alert if camera access or upload fails. Continuing triggers re-alert every 10 seconds (**Alert Cooldown**).
- **Toggleable Local Siren**: Defaults to **Off** for quiet spaces; when **On**, loops a synthesized dual-tone siren at forced maximum output volume until macOS is unlocked.
- **No Sleep Management**: Intentionally does not create `IOPMAssertion` locks so it never conflicts with [Amphetamine](https://apps.apple.com/app/amphetamine/id937984704) or `caffeinate`.

## How It Works

```
Disarmed ──(Arm)──▶ Arming Delay (5s) ──(0s)──▶ Lock Screen + Armed
   ▲                      │                         │         │
   │              (Cancel Arming)           (Input Trigger)  (Instant Trigger:
   │                      │                         ▼         motion / lid / power)
   └──────────────────────┴───────────────── Grace Period (5s) ──▶ Alert (+ Siren if On)
   ▲                                                │                     │
   └───────────────────────(Touch ID / Unlock)──────┴─────────────────────┘
```

## Requirements

- **macOS 14.0+** on **Apple Silicon** (tested on `Mac17,3`, macOS 27.0.1)
- **Swift 6.0+** (Xcode or Command Line Tools)
- The official **ntfy** app on [Android](https://ntfy.sh/docs/subscribe/phone/) or [iOS](https://ntfy.sh/docs/subscribe/phone/)
- *(Recommended)* **Amphetamine** or `caffeinate -i` to keep your Mac awake while the screen is locked

## Quick Start

### 1. Build and Run

```bash
git clone https://github.com/aliozdenisik/simplicity-first.git
cd simplicity-first
swift run SimplicityFirst
```

A shield icon appears in the macOS menu bar showing **Disarmed**.

### 2. Pair Your Phone

1. Click the **shield** icon → **Copy Topic**.
2. Open the **ntfy** app on your phone and subscribe to the copied topic (`sf-...`).
   - On Android, exempt `ntfy` from battery optimization and enable audible high-priority notifications for the **Max/Urgent** channel so alerts break through Doze mode.
3. Click **shield** → **Send Test Alert**.
   - Grant **Camera** permission when macOS prompts so snapshots can be attached.
   - Confirm the test alert and front-camera photo arrive on your phone.

### 3. Arm Before Stepping Away

- Click **shield** → **Arm** (you have 5 seconds to cancel or step away before macOS locks).
- Toggle **Siren: On** only when you want a loud local alarm in noisy environments.
- Return and unlock with **Touch ID** or your Mac password to disarm automatically.

## Architecture

The codebase is split into two SwiftPM targets around a single testing seam (`SystemBoundary`):

- `Sources/SimplicityFirstCore/` — Platform-agnostic domain logic (`GuardCoordinator`, `MotionDetector`, `LidAngleDetector`, `InputActivityTracker`, `PowerSourceTracker`, `TopicGenerator`) and thin macOS adapters (`LiveSystemBoundary`, `NtfyClient`, `KeychainTokenStore`, `FrontCameraCapture`, `MotionAndLidMonitor`, `InputActivityMonitor`, `PowerDisconnectMonitor`, `ScreenLockAdapter`, `LocalSirenPlayer`).
- `Sources/SimplicityFirst/` — Minimal `NSStatusItem` menu bar UI (`MenuBarController`, `main.swift`, embedded `Info.plist`).
- `Tests/SimplicityFirstTests/` — Deterministic end-to-end tests driving `GuardCoordinator` through a fake `SystemBoundary` (no hardware, network, or screen lock required).

Architecture Decision Records live in [`docs/adr/`](docs/adr/):
- [ADR-0001](docs/adr/0001-lock-screen-auth.md): Integrate arm/disarm with the macOS lock screen
- [ADR-0002](docs/adr/0002-no-sleep-management.md): Delegate sleep prevention to Amphetamine
- [ADR-0003](docs/adr/0003-native-swift-zero-deps.md): Native Swift menu bar app with zero external dependencies

## Testing

```bash
swift test
```

Runs 49 automated tests across 4 suites (`GuardCoordinatorTests`, `NtfyClientTests`, `LiveSystemBoundaryTests`, `MotionAndLidDetectorTests`) covering state transitions, timing, cooldowns, vibration filtering, lid deltas, `ntfy.sh` payload/attachment headers, camera fallback, and siren control.

## Privacy & Security Notes

- **No keylogging**: Input detection checks idle-time deltas via `CGEventSource` and never inspects, records, or transmits keycodes or typed characters.
- **Topic & token storage**: Your generated `ntfy.sh` topic is stored in `UserDefaults`; optional private-topic Bearer tokens are stored exclusively in the macOS Keychain (`kSecAttrAccessibleAfterFirstUnlock`).
- **Hosted `ntfy.sh` attachments**: On the public `ntfy.sh` free tier, uploaded snapshots are hosted at unauthenticated random `/file/<id>.jpg` URLs and expire automatically after 3 hours. Treat your topic name as a secret and never share it.
- **No network blocking**: Camera timeouts (2s) and `ntfy.sh` upload/network errors never stall arming, disarming, cooldowns, or siren playback.
