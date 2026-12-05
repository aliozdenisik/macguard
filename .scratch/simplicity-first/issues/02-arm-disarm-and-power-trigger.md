# 02 — Lock-Screen Arm/Disarm Lifecycle and Power-Disconnect Instant Trigger

**What to build:** End-to-end **Armed** / **Disarmed** lifecycle integrated with the macOS lock screen (per ADR-0001) and no sleep management (per ADR-0002), wired to the first real **Instant Trigger** (power adapter disconnect) with a 10-second **Alert Cooldown**. Clicking **Arm** in the menu bar starts a cancellable 5-second **Arming Delay**, locks macOS, and enters **Armed**; unplugging power immediately dispatches a priority `5` **Alert** to the owner's Android phone; unlocking macOS with Touch ID or system password automatically returns to **Disarmed**.

**Blocked by:** 01 — Menu Bar Skeleton and Hosted `ntfy.sh` Android Pairing

**Status:** ready-for-agent

- [ ] Lock-screen trigger and `com.apple.screenIsUnlocked` notification compatibility are validated on the target Mac (`Mac17,3`, macOS 27.0.1).
- [ ] Clicking **Arm** in the menu bar starts a 5-second **Arming Delay** with a clear menu bar indicator and a **Cancel Arming** action; canceling returns to **Disarmed** without locking the screen.
- [ ] When the 5-second **Arming Delay** completes, macOS locks the screen and the app enters **Armed** (reflected in the menu bar icon).
- [ ] Unlocking macOS (Touch ID or system password) automatically transitions the app to **Disarmed** and cancels any active timers.
- [ ] Disconnecting the MacBook power adapter while **Armed** fires an **Instant Trigger**, immediately dispatching a priority `5` **Alert** via `ntfy.sh` without blocking the guard lifecycle on network errors.
- [ ] **Alert Cooldown** suppresses duplicate alerts within 10 seconds of a fired **Alert**, and dispatches a fresh **Alert** if triggers continue after 10 seconds.
- [ ] Does not create `IOPMAssertion` or manage macOS sleep behavior (delegated to Amphetamine).
- [ ] Automated `swift test` suite via `SystemBoundary` verifies: Arming Delay completion and cancellation, automatic disarm on unlock, immediate power-disconnect firing, 10-second Alert Cooldown behavior, and non-blocking alert failure handling.
