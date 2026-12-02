#!/usr/bin/env bash
# Prints Headroom proxy status and compression/cache summary for Herdr's tab_bar_right widget.
set -euo pipefail

base_url="${HERDR_HEADROOM_URL:-http://127.0.0.1:8787}"
base_url="${base_url%/}"
timeout_sec="${HERDR_HEADROOM_TIMEOUT:-1}"

format_tokens() {
    local n="${1:-0}"
    local sign=""
    if (( n < 0 )); then
        sign="-"
        n=$(( -n ))
    fi
    if (( n >= 1000000 )); then
        awk -v s="$sign" -v v="$n" 'BEGIN { printf "%s%.1fM", s, v / 1000000 }'
    elif (( n >= 1000 )); then
        awk -v s="$sign" -v v="$n" 'BEGIN { printf "%s%dk", s, int((v + 500) / 1000) }'
    else
        printf '%s%s' "$sign" "$n"
    fi
}

format_signed_tokens() {
    local n="${1:-0}"
    if (( n > 0 )); then
        printf '+%s' "$(format_tokens "$n")"
    else
        format_tokens "$n"
    fi
}

if ! health_json="$(curl -fsS --max-time "$timeout_sec" "$base_url/health" 2>/dev/null)" || [[ -z "$health_json" ]]; then
    printf '󱚧 hr off\n'
    exit 0
fi

if ! health_state="$(jq -r '[(.status // ""), ((.ready // false) | tostring)] | @tsv' <<<"$health_json" 2>/dev/null)" || [[ -z "$health_state" ]]; then
    printf '󱚧 hr off\n'
    exit 0
fi

status=""
ready=""
IFS=$'\t' read -r status ready <<<"$health_state" || true
if [[ "$status" != "healthy" || "$ready" != "true" ]]; then
    printf '󱚧 hr wait\n'
    exit 0
fi

stats_json="$(curl -fsS --max-time "$timeout_sec" "$base_url/stats" 2>/dev/null || true)"
if [[ -n "$stats_json" ]] && stats_vals="$(jq -r '[((.summary.compression.total_tokens_removed // 0) | floor), ((.requests.total // 0) | floor), ((.requests.cached // 0) | floor), (if .prefix_cache.compression_vs_cache.net_tokens == null then "none" else (.prefix_cache.compression_vs_cache.net_tokens | floor | tostring) end)] | @tsv' <<<"$stats_json" 2>/dev/null)"; then
    IFS=$'\t' read -r tokens_removed total_req cached_req net_tokens <<<"$stats_vals"
    if (( total_req > 0 )); then
        cache_pct=$(( (cached_req * 100 + total_req / 2) / total_req ))
        saved_fmt="$(format_tokens "$tokens_removed")"
        if [[ "$net_tokens" != "none" ]]; then
            net_fmt="$(format_signed_tokens "$net_tokens")"
            printf '󱚤 hr on %s·%d%%·net:%s\n' "$saved_fmt" "$cache_pct" "$net_fmt"
        else
            printf '󱚤 hr on %s·%d%%\n' "$saved_fmt" "$cache_pct"
        fi
        exit 0
    fi
fi

printf '󱚤 hr on\n'
