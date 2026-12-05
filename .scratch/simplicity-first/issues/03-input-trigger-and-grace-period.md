# 03 — Keyboard/Pointer Input Trigger and 5-Second Grace Period

**What to build:** Privacy-preserving keyboard, mouse, and trackpad activity detection while **Armed** that acts as an **Input Trigger**, starting a 5-second **Grace Period** so the owner can wake the screen and unlock with Touch ID or their Mac password without false alarms — while alerting the phone if the Mac is not unlocked within 5 seconds or if an **Instant Trigger** interrupts the **Grace Period**.

**Blocked by:** 02 — Lock-Screen Arm/Disarm Lifecycle and Power-Disconnect Instant Trigger

**Status:** ready-for-agent

- [ ] Detects keyboard, mouse, and trackpad activity while **Armed** without recording, logging, or inspecting keystroke contents or typed characters.
- [ ] Any **Input Trigger** while **Armed** starts a 5-second **Grace Period** without firing an **Alert** immediately.
- [ ] Unlocking macOS before the 5-second **Grace Period** expires cancels the timer and transitions silently to **Disarmed** with zero alerts sent.
- [ ] If the 5-second **Grace Period** expires while still locked, fires a priority `5` **Alert** identifying input activity as the trigger reason (subject to the 10-second **Alert Cooldown**).
- [ ] Any **Instant Trigger** received during an active **Grace Period** immediately preempts the countdown and fires a priority `5` **Alert**.
- [ ] Automated `swift test` suite via `SystemBoundary` verifies: Grace Period start on input, silent disarm before 5 seconds, Alert firing at 5 seconds, and immediate preemption by an Instant Trigger.
- [ ] Live smoke test on the target Mac confirms input activity detection works reliably while the screen is locked without capturing keystroke contents.
