# 04 — Physical Motion and Lid Angle Instant Triggers

**What to build:** Live physical movement (`accel`/`gyro`) and lid angle (`las`) monitoring via Apple Silicon `IOKit` (`IOHIDManager` / `AppleSPUHIDDevice`) while **Armed**, acting as **Instant Triggers** with a single fixed, calibrated motion threshold that ignores minor table vibrations (such as setting a cup down on a shared library table) while firing immediately when the MacBook is lifted, moved, or has its lid tilted.

**Blocked by:** 02 — Lock-Screen Arm/Disarm Lifecycle and Power-Disconnect Instant Trigger

**Status:** ready-for-agent

- [ ] Live sensor availability and HID report streaming for `accel`, `gyro`, and `las` (lid angle) are validated on the target Mac (`Mac17,3`, macOS 27.0.1) under standard user privileges, including behavior while the screen is locked. *(Unprivileged `IOHIDManager` + `AppleSPUHIDDriver` streaming verified; locked-screen live smoke test pending manual verification.)*
- [x] Motion exceeding the single fixed, calibrated threshold while **Armed** (or during **Grace Period**) immediately fires an **Instant Trigger** and dispatches a priority `5` **Alert**.
- [x] Minor desk vibrations below the calibrated threshold are filtered out and do not cause false alarms; no user-facing sensitivity sliders or preferences UI are added.
- [x] Lid angle change beyond a small fixed delta while **Armed** immediately fires an **Instant Trigger** and dispatches a priority `5` **Alert** before the lid fully closes.
- [x] Continuing motion or lid changes respect the 10-second **Alert Cooldown**.
- [x] Sensor monitoring stops cleanly when **Disarmed** to avoid unnecessary background CPU or battery use.
- [x] Automated `swift test` suite covers motion threshold filtering (ignoring minor vibration, firing on real movement), lid angle delta detection, and immediate firing / Grace Period preemption via `SystemBoundary`. *(Grace Period preemption integrates with Ticket 03.)*
