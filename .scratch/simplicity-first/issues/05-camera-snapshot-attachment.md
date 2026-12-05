# 05 — Front-Camera Snapshot Attachment with Text-Only Fallback

**What to build:** Captures a front-camera JPEG snapshot (preferably below 500 KB, with a short capture timeout) whenever a security **Alert** or **Send Test Alert** fires, uploads it directly via HTTP `PUT` to hosted `ntfy.sh` using native `URLSession`, and immediately falls back to a text-only **Alert** if camera capture or image upload fails — after verifying `ntfy.sh` attachment access control behavior.

**Blocked by:** 02 — Lock-Screen Arm/Disarm Lifecycle and Power-Disconnect Instant Trigger

**Status:** ready-for-agent

- [x] Verify `ntfy.sh` attachment access control behavior (per https://docs.ntfy.sh/privacy/ and hosted plan rules) before enabling live photo uploads, and document the verified behavior in the ticket comments.
- [x] On every fired **Alert** (including re-alerts after the 10-second **Alert Cooldown**) and **Send Test Alert**, captures a single front-camera frame via `AVFoundation` with a short timeout (e.g., 2 seconds).
- [x] Compresses the snapshot as JPEG targeted below 500 KB and uploads it directly via native `URLSession` HTTP `PUT` to `ntfy.sh` with priority `5` (for security alerts), trigger reason title/message, and optional Keychain auth token.
- [x] If camera permission is denied, camera capture fails/times out, or image upload fails, immediately falls back to sending a text-only priority `5` **Alert** so warning delivery is never blocked.
- [x] Network or upload failures never block or stall the guard lifecycle (arming, disarming, cooldown, or siren).
- [x] Automated `swift test` suite via `SystemBoundary` verifies: JPEG attachment dispatch on capture success, immediate text-only fallback on capture failure/timeout, fallback on upload failure, and fresh snapshots on post-cooldown re-alerts.
- [ ] Live smoke test on the target Mac and Android phone confirms JPEG attachment arrives and renders cleanly while the phone is locked.

## References
- https://docs.ntfy.sh/publish/
- https://docs.ntfy.sh/privacy/
- https://ntfy.sh/#pricing

## Comments
- **Verified `ntfy.sh` attachment privacy, access control & hosted limits** (against `https://docs.ntfy.sh/publish/`, `https://docs.ntfy.sh/privacy/`, and `https://ntfy.sh/#pricing`):
  - **Topic Access Control**: Public `ntfy.sh` topics are unauthenticated and rely on high-entropy topic names (`sf-<32+ hex chars>`). Optional paid reserved topics support `Authorization: Bearer <token>` ACLs.
  - **Attachment URL Access Control**: Uploaded attachments are served at `https://ntfy.sh/file/<random-id>.<ext>` and are **unauthenticated** once the URL is known (protected by random ID obscurity, not gated by topic `Authorization` headers).
  - **Retention & Transport**: All traffic uses HTTPS/TLS; messages are cached for 12 hours and attachments are automatically deleted after 3 hours.
  - **Free-Tier Limits**: 2 MB max per attachment (20 MB total per visitor), 250 messages/day (burst 60, refills 1 per 5s). Targeting JPEG snapshots below 500 KB stays comfortably within the 2 MB per-file limit.
  - **HTTP `PUT` Attachment Format**: Raw binary JPEG bytes in request body with `Filename: snapshot.jpg`, `Title`, `Message`, `Priority`, `Tags`, and optional `Authorization: Bearer <token>`. Non-ASCII characters are avoided in headers (ASCII shortcodes used in `Tags`).
