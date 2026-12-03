#!/bin/bash
# agy PreInvocation: injeta dicas L1 do second brain via prompt_hint.sh com dedup por turno.
#
# stdin: JSON do agy (`conversationId`, `workspacePaths`, `lastUserInput`, `initialNumSteps`).
# stdout: `{"injectSteps":[{"systemMessage":{"systemMessage":...}}]}` ou `{}`.
# Opt-out: SECOND_BRAIN_HOOKS=0 desliga; SECOND_BRAIN_PROMPT_HINT (padrão `active`; aceita `shadow`/`off`).
# Sempre exit 0.

none() { echo '{}'; exit 0; }

[[ "${SECOND_BRAIN_HOOKS:-1}" == "0" ]] && none
mode="${SECOND_BRAIN_PROMPT_HINT:-active}"
[[ "$mode" == "shadow" || "$mode" == "active" ]] || none
command -v jq >/dev/null 2>&1 || none

vault="${SECOND_BRAIN_VAULT:-$HOME/obsidian_vault}"
hint="$vault/00_META/skills/second-brain-sync/scripts/prompt_hint.sh"
[[ -f "$hint" ]] || none

IFS=$'\t' read -r session cwd step prompt_b64 < <(
    jq -r '[
        (.conversationId // ""),
        (.cwd // (.workspacePaths[0] // "")),
        ((.initialNumSteps // "") | tostring),
        ((.lastUserInput // "") | @base64)
    ] | @tsv' 2>/dev/null
)
session="${session//[^A-Za-z0-9_-]/}"
[[ -n "$session" && -n "$prompt_b64" ]] || none
prompt="$(printf '%s' "$prompt_b64" | base64 -d 2>/dev/null)" || none
[[ -n "$prompt" && "$prompt" != /* ]] || none

# Deduplica por turno: agy chama PreInvocation antes de cada step com o mesmo lastUserInput.
state_root="${SECOND_BRAIN_STATE_DIR:-$HOME/.local/state/second-brain}"
agy_dir="$state_root/agy"
(umask 077; mkdir -p "$agy_dir") 2>/dev/null || none
prompt_file="$agy_dir/$session.prompt"
prompt_hash="$(printf '%s' "$prompt" | sha256sum 2>/dev/null | awk '{print $1}')"
tuple="${step}:${prompt_hash}"
if [[ -f "$prompt_file" ]] && [[ "$(cat "$prompt_file" 2>/dev/null)" == "$tuple" ]]; then
    none
fi
(umask 077; printf '%s\n' "$tuple" >"$prompt_file") 2>/dev/null || none
chmod 600 "$prompt_file" 2>/dev/null || true
find "$agy_dir" -maxdepth 1 -name '*.prompt' -mtime +7 -delete 2>/dev/null || true

payload="$(jq -cn --arg sid "$session" --arg cwd "$cwd" --arg p "$prompt" '{session_id: $sid, cwd: $cwd, prompt: $p}')"
out="$(printf '%s' "$payload" | SECOND_BRAIN_HOOKS=1 SECOND_BRAIN_PROMPT_HINT="$mode" timeout 2 bash "$hint" 2>/dev/null)"
[[ -n "$out" ]] || none

jq -cn --arg t "$out" '{injectSteps: [{systemMessage: {systemMessage: $t}}]}'
exit 0
