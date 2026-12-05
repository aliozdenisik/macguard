# Simplicity First

A personal macOS anti-theft guard that monitors an unattended MacBook in public spaces and alerts the owner's phone upon physical tampering or unauthorized input.

## Language

**Armed**:
The active protection state in which triggers are monitored and can fire alerts.
_Avoid_: active, running, monitoring, locked

**Disarmed**:
The idle state in which triggers are ignored, restored automatically when the owner unlocks macOS.
_Avoid_: off, idle, paused, unlocked

**Arming Delay**:
The brief countdown after the owner initiates arming before the screen locks and triggers become active, giving the owner time to step away.
_Avoid_: warmup, startup delay, grace period

**Trigger**:
A physical or input event detected while armed that can initiate an alert. Divided into **Instant Triggers** and **Input Triggers**.
_Avoid_: sensor, signal, interruption

**Instant Trigger**:
A physical trigger (motion, lid angle change, or power disconnect) that fires an alert immediately without a grace period.
_Avoid_: hard trigger, critical trigger

**Input Trigger**:
A keyboard or pointer event while armed that starts the grace period rather than firing immediately.
_Avoid_: soft trigger, key event

**Grace Period**:
The short window following an input trigger during which unlocking macOS disarms silently without firing an alert.
_Avoid_: delay, timeout, cooldown

**Alert**:
A notification sent to the owner's phone when a trigger fires, optionally including a front-camera snapshot.
_Avoid_: alarm, ping, message

**Alert Cooldown**:
The minimum interval (10 seconds) between consecutive alerts while triggers continue firing, preventing notification flooding while keeping snapshots fresh.
_Avoid_: rate limit, throttle, grace period

**Siren**:
An optional, toggleable loud sound played locally on the MacBook speakers at maximum volume when an alert fires, stopping only when disarmed.
_Avoid_: alert, beep, chime
