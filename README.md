# Silakka54 Overlay (macOS)

Always-on-top visual overlay for Silakka54.

The overlay updates in real time for:
- active layer changes
- key press/release highlighting

![Overlay screenshot](<assets/overlay.gif>)

## What This Repo Contains

- macOS overlay app source (`Sources/`).
- prebuilt firmware files (`firmware/`):
  - `firmware/silakka54_vial_left.uf2`
  - `firmware/silakka54_vial_right.uf2`
- firmware source snapshot used to build those UF2 files (`firmware/source/`).

## Requirements

- macOS 13+
- Xcode Command Line Tools (or full Xcode)
- Silakka54 keyboard flashed with the bundled left/right UF2 firmware

## Flash Firmware (Left + Right)

Flash each half separately in bootloader mode:

1. Flash `firmware/silakka54_vial_left.uf2` to the left MCU.
2. Flash `firmware/silakka54_vial_right.uf2` to the right MCU.

## Build Overlay

```sh
swift build -c release
```

## Run Overlay

```sh
./.build/release/silakka54-overlay
```

Behavior:
- A floating click-through overlay appears.
- Menu bar item `Silakka54` lets you toggle click-through or quit.
- Pressed keys are highlighted live.
- Displayed layer follows firmware layer reports live.

## Debug Mode

Runs without UI and logs layer transitions:

```sh
./.build/release/silakka54-overlay --no-ui
```

## Raw HID Protocol (Used By This Project)

Interface:
- VID/PID: `0xFEED` / `0x1212`
- Usage Page/Usage: `0xFF60` / `0x61`
- Report size: 32 bytes

Device → host packets:
- Layer report: `byte0=0x01`, `byte1=reason (0x00 boot, 0x01 change)`, `byte2=active_layer`
- Key event: `byte0=0x02`, `byte1=pressed (0x01 down, 0x00 up)`, `byte2=row`, `byte3=col`

## Notes

- Key legends are fetched live through VIA over Raw HID when available.
- If a layer has no live VIA legend cache, the app uses built-in fallback legends.
- If `keyboards/silakka54/keyboard.json` is found in the current/parent directories, layout geometry is loaded from it; otherwise the built-in fallback geometry is used.
