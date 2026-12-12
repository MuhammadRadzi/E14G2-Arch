#!/bin/bash
set -euo pipefail

# Check required dependencies
for dep in hyprctl jq fuzzel notify-send; do
    if ! command -v "$dep" >/dev/null 2>&1; then
        echo "Missing dependency: $dep" >&2
        exit 1
    fi
done

# Toggle off if fuzzel is already open
if pkill -x fuzzel 2>/dev/null; then
    exit 0
fi

MONITORS_JSON=$(hyprctl monitors all -j)

LAPTOP=$(jq -r '[.[] | select(.name | test("^(eDP|LVDS)"))][0].name // empty' <<< "$MONITORS_JSON")
EXTERNAL=$(jq -r '[.[] | select(.name | test("^(eDP|LVDS|HEADLESS-)") | not)][0].name // empty' <<< "$MONITORS_JSON")

if [ -z "$LAPTOP" ]; then
    notify-send "Display Mode" "Laptop display (eDP) not found"
    exit 1
fi

apply_monitor() {
    local spec="$1"
    if ! hyprctl keyword monitor "$spec" >/dev/null 2>&1; then
        notify-send "Display Mode" "Failed to apply: $spec"
        return 1
    fi
}

wait_active() {
    local target="$1"
    local i
    for i in $(seq 1 30); do
        if hyprctl monitors -j | jq -e --arg n "$target" 'any(.[]; .name == $n and (.disabled | not))' >/dev/null 2>&1; then
            return 0
        fi
        sleep 0.1
    done
    return 1
}

# If no external monitor is connected, ensure the laptop display is enabled
if [ -z "$EXTERNAL" ]; then
    LAPTOP_DISABLED=$(jq -r --arg n "$LAPTOP" '.[] | select(.name == $n) | .disabled' <<< "$MONITORS_JSON")
    if [ "$LAPTOP_DISABLED" = "true" ]; then
        apply_monitor "$LAPTOP,preferred,0x0,auto"
        notify-send "Display Mode" "No external monitor detected — re-enabled $LAPTOP"
    else
        notify-send "Display Mode" "No external monitor detected"
    fi
    exit 0
fi

# Detect current active mode for menu indicator
detect_mode() {
    local lap_dis ext_dis ext_mir
    lap_dis=$(jq -r --arg n "$LAPTOP" '.[] | select(.name == $n) | .disabled' <<< "$MONITORS_JSON")
    ext_dis=$(jq -r --arg n "$EXTERNAL" '.[] | select(.name == $n) | .disabled' <<< "$MONITORS_JSON")
    ext_mir=$(jq -r --arg n "$EXTERNAL" '.[] | select(.name == $n) | .mirrorOf' <<< "$MONITORS_JSON")

    if [ "$lap_dis" = "false" ] && [ "$ext_dis" = "true" ]; then
        echo "PC screen only"
    elif [ "$lap_dis" = "true" ] && [ "$ext_dis" = "false" ]; then
        echo "Second screen only"
    elif [ "$ext_mir" = "$LAPTOP" ]; then
        echo "Duplicate"
    elif [ "$lap_dis" = "false" ] && [ "$ext_dis" = "false" ]; then
        echo "Extend"
    fi
}

CURRENT=$(detect_mode)
MODES=("PC screen only" "Duplicate" "Extend" "Second screen only")

MENU=""
for mode in "${MODES[@]}"; do
    if [ "$mode" = "$CURRENT" ]; then
        MENU+="$mode (active)"$'\n'
    else
        MENU+="$mode"$'\n'
    fi
done

CHOICE=$(printf '%s' "$MENU" | fuzzel --dmenu --prompt "Display Mode: " || true)
[ -z "$CHOICE" ] && exit 0
CHOICE="${CHOICE% (active)}"

case "$CHOICE" in
  "PC screen only")
    apply_monitor "$LAPTOP,preferred,0x0,auto" || exit 1
    if ! wait_active "$LAPTOP"; then
        notify-send "Display Mode" "Failed to enable $LAPTOP; keeping $EXTERNAL active"
        exit 1
    fi
    apply_monitor "$EXTERNAL,disable" || exit 1
    ;;
  "Duplicate")
    apply_monitor "$LAPTOP,preferred,0x0,auto" || exit 1
    wait_active "$LAPTOP" || exit 1
    apply_monitor "$EXTERNAL,preferred,auto,auto,mirror,$LAPTOP" || exit 1
    ;;
  "Extend")
    apply_monitor "$LAPTOP,preferred,0x0,auto" || exit 1
    wait_active "$LAPTOP" || exit 1
    apply_monitor "$EXTERNAL,preferred,auto-right,auto" || exit 1
    wait_active "$EXTERNAL" || true
    ;;
  "Second screen only")
    apply_monitor "$EXTERNAL,preferred,0x0,auto" || exit 1
    if ! wait_active "$EXTERNAL"; then
        notify-send "Display Mode" "Failed to enable $EXTERNAL; keeping $LAPTOP active"
        exit 1
    fi
    apply_monitor "$LAPTOP,disable" || exit 1
    ;;
  *)
    exit 0
    ;;
esac

notify-send "Display Mode" "$CHOICE ($EXTERNAL)"
