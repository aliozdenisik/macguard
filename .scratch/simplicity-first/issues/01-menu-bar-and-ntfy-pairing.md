# 01 — Menu Bar Skeleton and Hosted `ntfy.sh` Android Pairing

**What to build:** A minimal, dependency-free native Swift macOS menu bar app that pairs with the owner's Android phone via hosted `ntfy.sh` (free tier) using native `URLSession`. On first launch, it generates and persists a cryptographically random topic (at least 128 bits of entropy), supports optional authenticated private topics with access tokens stored in macOS Keychain, and lets the owner copy the topic and send a test alert to verify live delivery on Android — while establishing the single `SystemBoundary` test seam and automated test suite.

**Blocked by:** None — can start immediately.

**Status:** ready-for-agent

- [ ] App launches as a native Swift macOS menu bar app (`NSStatusItem`) with zero external dependencies and displays its current state (**Disarmed**).
- [ ] On first launch, generates and persists a cryptographically random `ntfy.sh` topic with at least 128 bits of entropy (e.g., `sf-` prefix plus ≥16 cryptographically random bytes).
- [ ] Menu bar includes **Copy Topic**, **Send Test Alert**, and **Quit** actions; no preferences window or global hotkey listener.
- [ ] Publishing uses Swift's native `URLSession` directly against hosted `ntfy.sh` (no SDK, custom backend, or self-hosted infrastructure; free hosted plan only).
- [ ] Supports optional authenticated private topics, reading/storing access tokens securely in macOS Keychain (never in `UserDefaults` or plaintext files).
- [ ] Genuine security **Alerts** use `ntfy` priority `5` (`urgent`); test alerts clearly identify themselves as test messages.
- [ ] Network failures (offline, timeout, non-2xx responses) are handled asynchronously without crashing or blocking the app or guard lifecycle.
- [ ] Establishes the single `SystemBoundary` testing seam beneath `GuardCoordinator` with passing `swift test` tests covering topic entropy/persistence, Keychain token handling, priority `5` payload construction, and non-blocking network error handling.
- [ ] Android pairing and live delivery verified on the target Android phone using the official `ntfy` app: Instant Delivery enabled, notification permissions granted, `ntfy` exempted from battery optimization, security notification channel configured for audible high-priority alerts, and delivery confirmed with the phone locked and in Doze mode.

## References
- https://docs.ntfy.sh/publish/
- https://docs.ntfy.sh/subscribe/phone/
- https://docs.ntfy.sh/privacy/
- https://ntfy.sh/#pricing
