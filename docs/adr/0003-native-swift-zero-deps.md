# Native Swift Menu Bar App with Zero External Dependencies

Status: accepted

Simplicity First is built as a standalone native Swift macOS menu bar app using only Apple system frameworks (`AppKit`, `IOKit`, `AVFoundation`, `CoreGraphics`, `Foundation`). Avoiding Python/Electron wrappers keeps macOS TCC permissions (Camera, Input Monitoring), lock-screen event hooks, and IOKit sensor access direct and low-maintenance.
