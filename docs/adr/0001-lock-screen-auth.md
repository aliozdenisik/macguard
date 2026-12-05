# Integrate Arm/Disarm with macOS Lock Screen

Status: accepted

Simplicity First relies on macOS screen lock and unlock (Touch ID / system password) to disarm rather than implementing its own PIN or password screen. Using the OS lock screen avoids maintaining a separate authentication UI and prevents an attacker from bypassing protection by quitting the app (`Cmd+Q`) while the desktop is unlocked.
