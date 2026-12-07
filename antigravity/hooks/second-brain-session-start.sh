#!/bin/bash
# agy SessionStart: injeta no contexto as notas do vault mais relevantes para o repo atual.
#
# Lê o JSON do agy no stdin (`workspacePaths`) e imprime `{"injectSteps":[...]}`; sem nota
# imprime `{}`. Delega a busca a session_hint.sh (contrato: <repo_basename> -> no máximo 5 linhas).
# Liga por padrão (o agy não tem `env` em settings); SECOND_BRAIN_HOOKS=0 desliga.
# Sempre exit 0.

none() { echo '{}'; exit 0; }

[[ "${SECOND_BRAIN_HOOKS:-1}" == "0" ]] && none
command -v jq >/dev/null 2>&1 || none

vault="${SECOND_BRAIN_VAULT:-$HOME/obsidian_vault}"
hint="$vault/00_META/skills/second-brain-sync/scripts/session_hint.sh"
state_dir="${SECOND_BRAIN_STATE_DIR:-$HOME/.local/state/second-brain}"
repo_root="$(cd "$(dirname "$(readlink -f -- "${BASH_SOURCE[0]}")")/../.." 2>/dev/null && pwd -P)"
alert_line=""
if [[ -f "$repo_root/lib/sb-alerts.sh" ]]; then
    # shellcheck source=/dev/null
    source "$repo_root/lib/sb-alerts.sh"
    alert_line="$(sb_collect_alerts "$state_dir")"
fi

input="$(cat)"
cwd="$(printf '%s' "$input" | jq -r '.workspacePaths[0] // empty' 2>/dev/null)"
out=""
if [[ -f "$hint" && -d "$cwd" ]]; then
    # Nome do repo principal, mesmo dentro de um worktree (mesma lógica do hook do Claude).
    repo=""
    if common="$(git -C "$cwd" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; then
        case "$common" in
            */.git/modules/*) repo="$(basename "$common")" ;;
            *) repo="$(basename "$(dirname "$common")")" ;;
        esac
    fi
    [[ -z "$repo" ]] && repo="$(basename "$cwd")"

    real_cwd="$(cd "$cwd" 2>/dev/null && pwd -P)"
    real_vault="$(cd "$vault" 2>/dev/null && pwd -P)"
    if [[ -n "$real_cwd" && "$real_cwd" != "$real_vault" && "$real_cwd" != "$real_vault"/* ]]; then
        out="$(timeout 4 bash "$hint" "$repo" 2>/dev/null | head -n 5)"
    fi
fi

[[ -z "$out" && -z "$alert_line" ]] && none

if [[ -n "$out" ]]; then
    session="$(printf '%s' "$input" | jq -r '.conversationId // empty' 2>/dev/null)"
    session="${session//[^A-Za-z0-9_-]/}"
    if [[ -n "$session" ]] && (umask 077; mkdir -p "$state_dir") 2>/dev/null; then
        seen_file="$state_dir/$session.seen"
        injected_file="$state_dir/$session.injected"
        injected="$(printf '%s\n' "$out" | sed -n 's/.* — \(.*\) (\([^()]*\))$/\1/p')"
        [[ -n "$injected" ]] && printf '%s\n' "$injected" >>"$seen_file" 2>/dev/null
        while IFS= read -r note; do
            [[ -n "$note" ]] && ! grep -qxF -- "$note" "$injected_file" 2>/dev/null && printf '%s\n' "$note" >>"$injected_file"
        done <<<"$injected"
        chmod 600 "$seen_file" "$injected_file" 2>/dev/null
    fi
fi

parts=()
[[ -n "$alert_line" ]] && parts+=("$alert_line")
if [[ -n "$out" ]]; then
    parts+=("$(printf 'Second brain: notas do vault relacionadas a "%s" (abra só se forem relevantes à tarefa):\n%s' "$repo" "$out")")
fi
text="$(printf '%s\n' "${parts[@]}")"
jq -cn --arg t "$text" '{injectSteps: [{systemMessage: {systemMessage: $t}}]}'
exit 0
