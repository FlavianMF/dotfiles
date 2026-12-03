# shellcheck shell=bash
# Shared alert helper for second-brain SessionStart hooks (Ticket 08).
# Emits one line on stdout when sync, maintenance, circuit, or budget needs attention.

sb_collect_alerts() {
    local state_dir="${1:-${SECOND_BRAIN_STATE_DIR:-$HOME/.local/state/second-brain}}"
    local alerts=()
    local sync_out m_ev circ_open now_ts bud_hit

    if [[ -f "$state_dir/sync.jsonl" ]]; then
        sync_out="$(tail -n 1 "$state_dir/sync.jsonl" 2>/dev/null | jq -r '.outcome // empty' 2>/dev/null)"
        if [[ "$sync_out" == "push-failed" || "$sync_out" == "refused-dirty" ]]; then
            alerts+=("$sync_out")
        fi
    fi

    if [[ -f "$state_dir/maintenance.jsonl" ]]; then
        m_ev="$(tail -n 1 "$state_dir/maintenance.jsonl" 2>/dev/null | jq -r '
            if (.power_restore_ok == false) or (.outcome == "power-restore-failed") then "power-restore-failed"
            elif (.outcome == "aborted-errors") or (.outcome == "sync-failed") or (.outcome == "partial-error") then "maintenance:" + .outcome
            else empty end' 2>/dev/null)"
        [[ -n "$m_ev" ]] && alerts+=("$m_ev")
    fi

    if [[ -f "$state_dir/jev_circuit.json" ]]; then
        now_ts="$(date +%s)"
        circ_open="$(jq -r --argjson now "$now_ts" 'if ((.open_until // 0) | tonumber) > $now then "circuit-open" else empty end' "$state_dir/jev_circuit.json" 2>/dev/null)"
        [[ -n "$circ_open" ]] && alerts+=("$circ_open")
    fi

    if [[ -f "$state_dir/jev_budget.json" ]]; then
        bud_hit="$(jq -r 'if ((.cap_usd // 0) > 0) and (((.spent_usd // 0) / .cap_usd) >= 0.80) then "typesafe-budget-" + ((((.spent_usd // 0) / .cap_usd) * 100) | floor | tostring) + "pct" else empty end' "$state_dir/jev_budget.json" 2>/dev/null)"
        [[ -n "$bud_hit" ]] && alerts+=("$bud_hit")
    fi

    if [[ "${#alerts[@]}" -gt 0 ]]; then
        local joined
        joined="$(IFS=', '; printf '%s' "${alerts[*]}")"
        printf 'Second brain ALERT: %s (run sb status)\n' "$joined"
    fi
}
