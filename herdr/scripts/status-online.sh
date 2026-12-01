#!/usr/bin/env bash
# Prints online/offline status icon for Herdr's tab_bar_right command widget.
set -euo pipefail

target="${HERDR_ONLINE_TARGET:-1.1.1.1}"
timeout_sec="${HERDR_ONLINE_TIMEOUT:-2}"

if ping -c 1 -W "$timeout_sec" "$target" >/dev/null 2>&1; then
    printf '󰖩 on\n'
else
    printf '󰖪 off\n'
fi
