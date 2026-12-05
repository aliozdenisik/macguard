# 06 — Toggleable Local Siren at Maximum Volume Until Disarmed

**What to build:** A toggleable **Siren** option in the menu bar (defaulting to off for quiet libraries) that, when enabled and an **Alert** fires, forces macOS speaker output volume to maximum and loops a loud local alarm sound until the owner unlocks macOS and returns to **Disarmed**.

**Blocked by:** 02 — Lock-Screen Arm/Disarm Lifecycle and Power-Disconnect Instant Trigger

**Status:** ready-for-agent

- [ ] Menu bar includes a **Siren** on/off toggle that defaults to **Off** on launch and clearly shows its current state.
- [ ] When **Siren** is **Off**, firing an **Alert** produces no local sound on the MacBook.
- [ ] When **Siren** is **On** and an **Alert** fires, the MacBook immediately loops a loud local alarm sound (using native macOS audio frameworks with zero external dependencies) and forces system output volume to maximum (re-enforcing maximum volume while active so volume keys cannot silence it).
- [ ] Unlocking macOS (**Disarmed**) immediately stops the **Siren** and restores normal idle state.
- [ ] Automated `swift test` suite via `SystemBoundary` verifies: Siren stays silent when toggled off, starts on Alert when toggled on, does not start during an un-expired Grace Period, and stops immediately on Disarmed.
- [ ] Live smoke test on the target Mac confirms audible playback, volume enforcement, and immediate stop on Touch ID unlock.
