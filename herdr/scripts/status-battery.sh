#!/usr/bin/env bash
# Prints battery icon and percentage for Herdr's tab_bar_right command widget.
set -euo pipefail

power_dir="${HERDR_POWER_SUPPLY_DIR:-/sys/class/power_supply}"
bat_dir="$(find "$power_dir" -maxdepth 1 -name 'BAT*' 2>/dev/null | sort | head -n1 || true)"
[[ -z "$bat_dir" || ! -r "$bat_dir/capacity" ]] && exit 0

cap="$(tr -d '[:space:]' <"$bat_dir/capacity")"
[[ "$cap" =~ ^[0-9]+$ ]] || exit 0

status="unknown"
[[ -r "$bat_dir/status" ]] && status="$(tr '[:upper:]' '[:lower:]' <"$bat_dir/status" | tr -d '[:space:]')"

if [[ "$status" == "charging" || "$status" == "full" ]]; then
    icon="󰂄"
elif (( cap <= 10 )); then
    icon="󰂃"
elif (( cap <= 25 )); then
    icon="󰁻"
elif (( cap <= 50 )); then
    icon="󰁽"
elif (( cap <= 75 )); then
    icon="󰁿"
else
    icon="󰂁"
fi

if (( cap <= 10 )) && [[ "$status" != "charging" && "$status" != "full" ]]; then
    printf '%s %s%% !\n' "$icon" "$cap"
else
    printf '%s %s%%\n' "$icon" "$cap"
fi
