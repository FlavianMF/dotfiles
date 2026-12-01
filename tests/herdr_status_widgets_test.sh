#!/usr/bin/env bash
# Validates Herdr TUI status widget scripts and herdr/config.toml tab_bar_right settings.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BAT_SCRIPT="$ROOT/herdr/scripts/status-battery.sh"
NET_SCRIPT="$ROOT/herdr/scripts/status-online.sh"
CFG="$ROOT/herdr/config.toml"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

assert_eq() {
    local actual="$1" expected="$2" label="$3"
    if [[ "$actual" != "$expected" ]]; then
        printf 'FAIL [%s]: got %q, expected %q\n' "$label" "$actual" "$expected" >&2
        exit 1
    fi
}

# 1. Battery script checks
[[ -x "$BAT_SCRIPT" ]] || { echo "FAIL: $BAT_SCRIPT is not executable" >&2; exit 1; }
[[ -x "$NET_SCRIPT" ]] || { echo "FAIL: $NET_SCRIPT is not executable" >&2; exit 1; }

mkdir -p "$tmp_dir/power/BAT1"
printf '65\n' >"$tmp_dir/power/BAT1/capacity"
printf 'Charging\n' >"$tmp_dir/power/BAT1/status"
assert_eq "$(HERDR_POWER_SUPPLY_DIR="$tmp_dir/power" bash "$BAT_SCRIPT")" "󰂄 65%" "battery charging"

printf '8\n' >"$tmp_dir/power/BAT1/capacity"
printf 'Discharging\n' >"$tmp_dir/power/BAT1/status"
assert_eq "$(HERDR_POWER_SUPPLY_DIR="$tmp_dir/power" bash "$BAT_SCRIPT")" "󰂃 8% !" "battery critical"

printf '50\n' >"$tmp_dir/power/BAT1/capacity"
printf 'Discharging\n' >"$tmp_dir/power/BAT1/status"
assert_eq "$(HERDR_POWER_SUPPLY_DIR="$tmp_dir/power" bash "$BAT_SCRIPT")" "󰁽 50%" "battery mid"

mkdir -p "$tmp_dir/empty_power"
assert_eq "$(HERDR_POWER_SUPPLY_DIR="$tmp_dir/empty_power" bash "$BAT_SCRIPT")" "" "battery absent"

# 2. Online script checks (mocked ping)
mkdir -p "$tmp_dir/bin"
cat >"$tmp_dir/bin/ping" <<'EOF'
#!/usr/bin/env bash
exit "${MOCK_PING_EXIT:-0}"
EOF
chmod +x "$tmp_dir/bin/ping"

assert_eq "$(PATH="$tmp_dir/bin:$PATH" MOCK_PING_EXIT=0 bash "$NET_SCRIPT")" "󰖩 on" "online ok"
assert_eq "$(PATH="$tmp_dir/bin:$PATH" MOCK_PING_EXIT=1 bash "$NET_SCRIPT")" "󰖪 off" "online fail"

# 3. TOML config validation
python3 - "$CFG" <<'PY'
import sys, tomllib

with open(sys.argv[1], "rb") as f:
    data = tomllib.load(f)

ui = data["ui"]
assert ui["tab_bar_position"] == "top", ui.get("tab_bar_position")
assert ui["hide_tab_bar_when_single_tab"] is False
assert ui["tab_bar_right_separator"] == " │ ", repr(ui.get("tab_bar_right_separator"))

entries = ui["tab_bar_right"]
types = [e["type"] for e in entries]
assert types == ["zoom", "hostname", "command", "command", "datetime"], types
assert "status-battery.sh" in entries[2]["command"]
assert "status-online.sh" in entries[3]["command"]
assert entries[4]["format"] == "󰭦 %Y-%m-%d 󰅐 %H:%M"
PY

echo "ok: herdr_status_widgets_test"
