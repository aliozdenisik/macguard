# 05 — Front-Camera Snapshot Attachment with Text-Only Fallback

**What to build:** Captures a front-camera JPEG snapshot (preferably below 500 KB, with a short capture timeout) whenever a security **Alert** or **Send Test Alert** fires, uploads it directly via HTTP `PUT` to hosted `ntfy.sh` using native `URLSession`, and immediately falls back to a text-only **Alert** if camera capture or image upload fails — after verifying `ntfy.sh` attachment access control behavior.

**Blocked by:** 02 — Lock-Screen Arm/Disarm Lifecycle and Power-Disconnect Instant Trigger

**Status:** ready-for-agent

- [ ] Verify `ntfy.sh` attachment access control behavior (per https://docs.ntfy.sh/privacy/ and hosted plan rules) before enabling live photo uploads, and document the verified behavior in the ticket comments.
- [ ] On every fired **Alert** (including re-alerts after the 10-second **Alert Cooldown**) and **Send Test Alert**, captures a single front-camera frame via `AVFoundation` with a short timeout (e.g., 2 seconds).
- [ ] Compresses the snapshot as JPEG targeted below 500 KB and uploads it directly via native `URLSession` HTTP `PUT` to `ntfy.sh` with priority `5` (for security alerts), trigger reason title/message, and optional Keychain auth token.
- [ ] If camera permission is denied, camera capture fails/times out, or image upload fails, immediately falls back to sending a text-only priority `5` **Alert** so warning delivery is never blocked.
- [ ] Network or upload failures never block or stall the guard lifecycle (arming, disarming, cooldown, or siren).
- [ ] Automated `swift test` suite via `SystemBoundary` verifies: JPEG attachment dispatch on capture success, immediate text-only fallback on capture failure/timeout, fallback on upload failure, and fresh snapshots on post-cooldown re-alerts.
- [ ] Live smoke test on the target Mac and Android phone confirms JPEG attachment arrives and renders cleanly while the phone is locked.

## References
- https://docs.ntfy.sh/publish/
- https://docs.ntfy.sh/privacy/
- https://ntfy.sh/#pricing
