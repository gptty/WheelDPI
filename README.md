# WheelDPI v1.2

Alternate between two sensor DPI settings on every vertical wheel step in either direction. Normal scrolling continues. Both Swift interfaces share the same Logitech HID++ 0x2201 implementation.

**Experimental** · Targets one Bluetooth Pebble M350s on Apple silicon with macOS 13 or later. Automatic startup was verified on a Pebble M350s with DPI A applied before the first scroll. A physical sleep and wake cycle remains untested.

## Build and run

Install Xcode Command Line Tools, then run from the repository root.

```sh
zsh Source/build.sh
open WheelDPI.app
```

Allow WheelDPI in System Settings → Privacy & Security → Input Monitoring and relaunch it. Choose two supported values and click **Start cycling**. If the current DPI equals A, the first step selects B. Otherwise it selects A. Stop or quit to restore the starting DPI. A disconnect or forced exit can prevent restoration.

## Menu bar and saved settings

Wheel DPI remembers the last two distinct DPI selections and checks them against the connected mouse on launch. Closing the window keeps the app running. Use **DPI** in the menu bar to start or stop cycling, reopen Settings, or quit. A dot indicates active cycling.

**Cycle at login and wake** launches Wheel DPI at sign-in and automatically starts cycling on launch and system wake. The app applies DPI A immediately and verifies the sensor value. The first wheel step selects B. If the mouse is unavailable, Wheel DPI retries every five seconds. Stop pauses cycling until the next wake or launch. Uncheck the option to disable automatic startup. A running session also reconnects on wake. If macOS asks for approval, review Login Items in System Settings. After a local rebuild you may need to grant Input Monitoring again.

## Terminal

Run only one interface at a time. Allow Input Monitoring for the terminal host if prompted and restart it. The first command lists supported values. Replace the example pair with two values from that list.

```sh
./wheel-dpi
./wheel-dpi 800 1600
```

Press Control-C to stop and request restoration.

## Tests

```sh
swiftc Source/Mouse.swift Source/Tests.swift -o wheel-tests
./wheel-tests
```

Tests cover HID++ packet encoding, DPI ranges, wheel reports and cycling without a mouse.
