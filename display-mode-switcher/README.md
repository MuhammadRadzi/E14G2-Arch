# Display Mode Switcher

A Windows+P-like display mode menu for Hyprland. It uses `fuzzel` as the
picker to switch between the laptop display and an external monitor.

## Features

The script provides four options through `fuzzel --dmenu`, with the currently
active mode marked as `(active)`:

- **PC screen only** — only the laptop display is active
- **Duplicate** — mirrors the laptop display to the external monitor
- **Extend** — uses both displays side by side, placing the external monitor
  automatically to the right (`auto-right`) regardless of scaling or resolution
- **Second screen only** — only the external monitor is active (verifies the
  external display is active before disabling the laptop screen)

The script automatically detects the laptop (`eDP*` / `LVDS*`) and external
(HDMI, DisplayPort, USB-C) outputs through `hyprctl monitors all -j`. If no
external monitor is detected and the laptop display was previously disabled,
it automatically re-enables the laptop display.

## Requirements

- Hyprland (`hyprctl keyword monitor` — works with both `hyprland.conf` and
  Lua-based configs)
- `jq` — parses `hyprctl monitors all -j`
- `fuzzel` — dmenu launcher
- `notify-send` — usually provided by `libnotify`

## Installation

```bash
cp display-mode.sh ~/.config/hypr/hyprland/scripts/
chmod +x ~/.config/hypr/hyprland/scripts/display-mode.sh
```

Then bind the script to a key of your choice. For example, in
`keybinds.lua`:

```lua
hl.bind("SUPER + P", hl.dsp.exec_cmd(hyprScripts .. "/display-mode.sh"))
```

Or in a regular `hyprland.conf`:

```ini
bind = SUPER, P, exec, ~/.config/hypr/scripts/display-mode.sh
```
