# WheelDPI

Alternate between two sensor DPI settings on every vertical wheel step in either direction. Normal scrolling continues. Both Swift interfaces share the same Logitech HID++ 0x2201 implementation.

**Experimental** · Targets one Bluetooth Pebble M350s on Apple silicon with macOS 13 or later. Simulated reports passed tests. Physical DPI changes and restoration still need verification with Input Monitoring enabled.

## Build and run

Install Xcode Command Line Tools, then run from the repository root.

```sh
zsh Source/build.sh
open WheelDPI.app
```

Allow WheelDPI in System Settings → Privacy & Security → Input Monitoring and relaunch it. Choose two supported values and click **Start cycling**. If the current DPI equals A, the first step selects B. Otherwise it selects A. Stop or quit to restore the starting DPI. A disconnect or forced exit can prevent restoration.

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
