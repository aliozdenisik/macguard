# Simplicity First — Personal MacBook Anti-Theft Guard

Status: ready-for-agent

## Problem Statement

When coding in public spaces like libraries and cafes, stepping away from an unattended MacBook for a few minutes (e.g., to use the restroom) creates constant anxiety that someone might touch, tamper with, or walk off with the laptop before the owner notices. Existing solutions are either bloated, require custom mobile apps or paid accounts, or blast loud alarms in quiet libraries on minor bumps.

## Solution

**Simplicity First** is a minimal, native macOS menu bar application for personal use. Before stepping away, the owner clicks "Arm" in the menu bar; after a 5-second **Arming Delay**, macOS locks the screen and the app enters the **Armed** state. While **Armed**, any **Instant Trigger** (physical motion, lid angle change, or power disconnect) immediately dispatches an **Alert** with a front-camera snapshot to the owner's phone via `ntfy.sh`. Any **Input Trigger** (keyboard, mouse, or trackpad) starts a 5-second **Grace Period** so the owner can return and unlock macOS with Touch ID or their system password to return to **Disarmed** without false alarms; if not unlocked in time, an **Alert** fires. Continuing triggers re-alert every 10 seconds (**Alert Cooldown**). An optional, toggleable **Siren** (default off) can be enabled for noisy environments, playing at maximum volume until **Disarmed**.

## User Stories

1. As a MacBook owner, I want to launch the app and see a clean icon in the macOS menu bar, so that I can control protection without keeping a terminal or window open.
2. As a MacBook owner, I want the app to automatically generate a long, unguessable `ntfy.sh` topic on first launch and persist it, so that I can pair my phone in seconds without creating an account or editing config files.
3. As a MacBook owner, I want a "Copy Topic" button in the menu bar, so that I can easily paste the topic into the `ntfy` app on my phone.
4. As a MacBook owner, I want a "Send Test Alert" button in the menu bar, so that I can verify phone delivery and photo attachment before leaving my laptop unattended.
5. As a MacBook owner, I want to click "Arm" in the menu bar to start a 5-second **Arming Delay**, so that I have time to take my hands off the laptop and stand up without triggering a false alarm.
6. As a MacBook owner, I want the app to automatically lock the macOS screen when the **Arming Delay** finishes, so that my desktop and files are protected by macOS security while **Armed**.
7. As a MacBook owner, I want the menu bar icon to clearly reflect whether the app is **Disarmed**, counting down (**Arming Delay**), or **Armed**, so that I know the current protection state at a glance.
8. As a MacBook owner, I want to cancel arming during the 5-second **Arming Delay**, so that I can abort if I decide not to leave my desk.
9. As a MacBook owner, I want the app to automatically transition to **Disarmed** when I unlock macOS with Touch ID or my Mac password, so that I never have to manage or type a second app password.
10. As a MacBook owner, I want physical movement detected by the MacBook's accelerometer and gyroscope while **Armed** to act as an **Instant Trigger**, so that I am alerted immediately if someone lifts or moves my laptop.
11. As a MacBook owner, I want minor table vibrations (such as someone setting a coffee cup down on a shared library table) to be ignored by a calibrated motion threshold, so that I do not get false alarms while away.
12. As a MacBook owner, I want lid angle changes while **Armed** to act as an **Instant Trigger**, so that I am alerted immediately if someone starts closing my laptop lid.
13. As a MacBook owner, I want disconnecting the power adapter while **Armed** to act as an **Instant Trigger**, so that I am alerted immediately if someone unplugs my charger to take the laptop.
14. As a MacBook owner, I want keyboard, mouse, or trackpad input while **Armed** to act as an **Input Trigger** that starts a 5-second **Grace Period**, so that waking the screen to unlock with Touch ID or my password does not trigger a false alarm.
15. As a MacBook owner, I want an **Input Trigger** to fire an **Alert** if macOS is not unlocked within the 5-second **Grace Period**, so that I am notified if someone else tries to use my keyboard or trackpad.
16. As a MacBook owner, I want an **Instant Trigger** occurring during an active **Grace Period** to immediately fire an **Alert**, so that touching the trackpad and then grabbing the laptop cannot delay the warning.
17. As a MacBook owner, I want each **Alert** to include the trigger reason and a front-camera snapshot attached via `ntfy.sh`, so that I can immediately see on my phone who touched my laptop.
18. As a MacBook owner, I want the text **Alert** to still be delivered immediately if the front camera fails, lacks permission, or times out, so that a camera issue never blocks a theft warning.
19. As a MacBook owner, I want continuing triggers while **Armed** to send fresh **Alerts** (with new snapshots) at most once every 10 seconds (**Alert Cooldown**), so that my phone is not flooded with notifications while I still get updated photos if someone walks away with the laptop.
20. As a MacBook owner, I want a toggle in the menu bar to turn the **Siren** on or off (defaulting to off), so that I can stay silent in quiet libraries and enable an audible deterrent in noisier cafes.
21. As a MacBook owner, I want an enabled **Siren** to force system volume to maximum and sound a loud local alarm when an **Alert** fires, so that a thief cannot silence it with volume keys.
22. As a MacBook owner, I want an active **Siren** to stop immediately when I unlock macOS and enter **Disarmed**, so that I can silence it cleanly upon returning.
23. As a MacBook owner, I want the app not to manage macOS sleep behavior, so that it does not conflict with Amphetamine, which I already run.

## Implementation Decisions

- **Architecture & Tech Stack (ADR-0003):** Build as a native Swift macOS menu bar application with zero external dependencies, using only Apple system frameworks (`AppKit`, `IOKit`, `AVFoundation`, `CoreGraphics`, `CoreAudio`, `Foundation`).
- **Authentication & Lifecycle (ADR-0001):** Integrate **Disarmed** transitions directly with macOS screen unlock notifications (`com.apple.screenIsUnlocked`). Trigger macOS screen lock upon completing the 5-second **Arming Delay**. No custom PIN/password UI.
- **No Sleep Management (ADR-0002):** Do not create `IOPMAssertion` power assertions; rely on the owner's existing Amphetamine setup.
- **Core State Machine (`GuardCoordinator`):** Encapsulates all domain rules behind a single `SystemBoundary` protocol:
  - States: `disarmed`, `arming` (5s countdown), `armed`, `gracePeriod` (5s countdown on **Input Trigger**).
  - **Instant Trigger** (`motion`, `lidAngle`, `powerDisconnect`) in `armed` or `gracePeriod` immediately invokes alert dispatch (respecting the 10-second **Alert Cooldown**) and activates **Siren** if enabled.
  - **Input Trigger** (`keyboard`, `pointer`) in `armed` starts the 5-second **Grace Period**; if `gracePeriod` expires without unlock, invokes alert dispatch (respecting **Alert Cooldown**) and activates **Siren** if enabled.
  - Unlock event in any state immediately transitions to `disarmed`, cancels pending timers, and stops any active **Siren**.
- **Sensor & Input Adapters:**
  - Physical motion (`accel` / `gyro`) and lid angle (`las`) via `IOKit` `IOHIDManager` targeting `AppleSPUHIDDevice` with a single fixed, calibrated motion threshold (no user-facing sensitivity sliders).
  - Power disconnect detection via `IOKit` Power Sources (`IOPSNotificationCreateRunLoopSource`).
  - Keyboard and pointer input detection via `CoreGraphics` event tap or `IOHIDManager` input monitoring while **Armed**.
- **Alert & Camera Delivery:**
  - Topic auto-generated as a cryptographically random 32-character string prefixed with `sf-` on first launch and stored in `UserDefaults`.
  - Front-camera snapshot captured via `AVFoundation` with a short timeout (e.g., 2 seconds). If capture succeeds, send JPEG bytes as an `ntfy.sh` attachment (`PUT`/`POST` with `Filename`, `Title`, `Priority: urgent`, `Tags`); if capture fails or times out, immediately send a text-only `ntfy.sh` notification so delivery is never blocked.
- **Siren Playback:**
  - Synthesized or system high-urgency alarm loop played locally; while active, periodically enforces maximum output volume via `CoreAudio` until **Disarmed**.
- **Menu Bar UI:**
  - Single `NSStatusItem` with minimal menu items: status header, **Arm** / **Cancel Arming** action, **Siren** toggle (default off), **Copy Topic**, **Send Test Alert**, and **Quit**. No preferences window, no global hotkey listener.

## Testing Decisions

- **What makes a good test:** Tests verify observable external behavior of the guard lifecycle (state transitions, timing rules, alert dispatches, cooldowns, camera fallback, siren activation/deactivation) without asserting internal implementation details.
- **Single Testing Seam (`SystemBoundary`):** One boundary protocol injected directly beneath `GuardCoordinator` covering clock/timers, screen lock/unlock events, trigger stream, camera capture, alert delivery, and siren control.
- **Automated Test Coverage (`swift test`):** End-to-end unit/integration tests driving the real `GuardCoordinator` through a deterministic fake `SystemBoundary` (no real hardware, no real network, no actual screen locking). Covers:
  - Arming Delay completion locks screen and enters `armed`; canceling during delay returns to `disarmed` without locking.
  - Each **Instant Trigger** fires an **Alert** immediately in `armed` and preempts an active `gracePeriod`.
  - **Input Trigger** starts 5s **Grace Period**; unlocking before 5s disarms silently with zero alerts; expiring fires **Alert**.
  - **Alert Cooldown** suppresses duplicate alerts within 10s and fires a fresh alert with a new snapshot after 10s.
  - Camera failure/timeout still delivers a text-only **Alert**.
  - **Siren** only sounds when enabled, enforces max volume, and stops on `disarmed`.
  - "Send Test Alert" dispatches a test notification regardless of armed state.
- **Manual Smoke Verification:** Thin macOS hardware/OS adapters (`IOKit` sensors, `AVFoundation` camera, `ntfy.sh` HTTP, `CoreAudio` siren, TCC permissions) are verified directly on the target MacBook via a short live smoke test.

## Out of Scope

- Custom mobile app or self-hosted notification server.
- Sleep prevention (`IOPMAssertion`) — handled by Amphetamine.
- Custom PIN/password lock screen UI.
- User-configurable sensitivity sliders, custom timing settings, or preferences window.
- Global keyboard shortcut listener (menu bar click only).
- Multi-user distribution, App Store sandboxing, or notarization.

## Further Notes

- Hardware probe on `Mac17,3` (Apple Silicon, macOS 27.0.1) confirmed `IOHIDDeviceOpen` returns `kIOReturnSuccess` without root for `accel`, `gyro`, and `las`. During implementation of the motion sensor slice, verify live HID report streaming callbacks under standard user privileges; if SPU report streaming requires elevated privileges, evaluate minimal privilege handling before expanding scope.
