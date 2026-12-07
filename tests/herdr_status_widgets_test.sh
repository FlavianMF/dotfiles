#!/usr/bin/env bash
# Validates Herdr TUI status widget scripts and herdr/config.toml tab_bar_right settings.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HEADROOM_SCRIPT="$ROOT/herdr/scripts/status-headroom.sh"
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
[[ -x "$HEADROOM_SCRIPT" ]] || { echo "FAIL: $HEADROOM_SCRIPT is not executable" >&2; exit 1; }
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

# 3. Headroom script checks (mocked curl)
cat >"$tmp_dir/bin/curl" <<'EOF'
#!/usr/bin/env bash
url=""
for arg in "$@"; do
    url="$arg"
done
case "$url" in
    */health)
        [[ "${MOCK_HEALTH_EXIT:-0}" -eq 0 ]] || exit "${MOCK_HEALTH_EXIT}"
        default_health='{"status":"healthy","ready":true}'
        printf '%s\n' "${MOCK_HEALTH_JSON:-$default_health}"
        ;;
    */stats)
        [[ "${MOCK_STATS_EXIT:-0}" -eq 0 ]] || exit "${MOCK_STATS_EXIT}"
        printf '%s\n' "${MOCK_STATS_JSON:-}"
        ;;
    *)
        exit 1
        ;;
esac
EOF
chmod +x "$tmp_dir/bin/curl"

assert_eq "$(PATH="$tmp_dir/bin:$PATH" MOCK_HEALTH_EXIT=7 bash "$HEADROOM_SCRIPT")" "󱚧 hr off" "headroom offline"
assert_eq "$(PATH="$tmp_dir/bin:$PATH" MOCK_HEALTH_JSON='{"status":"starting","ready":false}' bash "$HEADROOM_SCRIPT")" "󱚧 hr wait" "headroom starting"
assert_eq "$(PATH="$tmp_dir/bin:$PATH" MOCK_STATS_JSON='{"summary":{"compression":{"total_tokens_removed":20009}},"requests":{"total":44,"cached":39}}' bash "$HEADROOM_SCRIPT")" "󱚤 hr on 20k·89%" "headroom healthy stats"
assert_eq "$(PATH="$tmp_dir/bin:$PATH" MOCK_STATS_JSON='{"summary":{"compression":{"total_tokens_removed":191041}},"requests":{"total":332,"cached":291},"prefix_cache":{"compression_vs_cache":{"net_tokens":-46724}}}' bash "$HEADROOM_SCRIPT")" "󱚤 hr on 191k·88%·net:-47k" "headroom negative net"
assert_eq "$(PATH="$tmp_dir/bin:$PATH" MOCK_STATS_JSON='{"summary":{"compression":{"total_tokens_removed":20009}},"requests":{"total":44,"cached":39},"prefix_cache":{"compression_vs_cache":{"net_tokens":12400}}}' bash "$HEADROOM_SCRIPT")" "󱚤 hr on 20k·89%·net:+12k" "headroom positive net"
assert_eq "$(PATH="$tmp_dir/bin:$PATH" MOCK_STATS_JSON='{"summary":{"compression":{"total_tokens_removed":20009}},"requests":{"total":44,"cached":39},"prefix_cache":{"compression_vs_cache":{"net_tokens":0}}}' bash "$HEADROOM_SCRIPT")" "󱚤 hr on 20k·89%·net:0" "headroom zero net"
assert_eq "$(PATH="$tmp_dir/bin:$PATH" MOCK_STATS_JSON='{"summary":{"compression":{"total_tokens_removed":1500000}},"requests":{"total":10,"cached":10}}' bash "$HEADROOM_SCRIPT")" "󱚤 hr on 1.5M·100%" "headroom healthy megatokens"
assert_eq "$(PATH="$tmp_dir/bin:$PATH" MOCK_STATS_JSON='{"summary":{"compression":{"total_tokens_removed":0}},"requests":{"total":0,"cached":0}}' bash "$HEADROOM_SCRIPT")" "󱚤 hr on" "headroom healthy zero requests"
assert_eq "$(PATH="$tmp_dir/bin:$PATH" MOCK_STATS_EXIT=22 bash "$HEADROOM_SCRIPT")" "󱚤 hr on" "headroom healthy stats error"

# 4. TOML config validation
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
assert types == ["zoom", "hostname", "command", "command", "command", "command", "datetime"], types
assert "status-usage-limits.sh" in entries[2]["command"]
assert "status-headroom.sh" in entries[3]["command"]
assert "status-battery.sh" in entries[4]["command"]
assert "status-online.sh" in entries[5]["command"]
assert entries[6]["format"] == "󰭦 %Y-%m-%d 󰅐 %H:%M"

popup_cmds = [c for c in data["keys"]["command"] if c.get("key") == "prefix+u"]
assert len(popup_cmds) == 1, popup_cmds
assert popup_cmds[0]["type"] == "popup"
assert "usage-limits-popup.sh" in popup_cmds[0]["command"]
PY

echo "ok: herdr_status_widgets_test"
