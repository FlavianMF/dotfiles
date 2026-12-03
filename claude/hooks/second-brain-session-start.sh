#!/bin/bash
# SessionStart: injeta no contexto as notas do vault mais relevantes para o repo atual.
#
# Só roda com SECOND_BRAIN_HOOKS=1. Delega a busca ao script do vault
# (contrato: session_hint.sh <repo_basename> imprime no máximo 5 linhas e sai 0).
# Silencioso se o vault ou o script não existirem. Sempre exit 0.

[[ "${SECOND_BRAIN_HOOKS:-0}" == "1" ]] || exit 0

input="$(cat)"
vault="${SECOND_BRAIN_VAULT:-$HOME/obsidian_vault}"
hint="$vault/00_META/skills/second-brain-sync/scripts/session_hint.sh"
[[ -f "$hint" ]] || exit 0

cwd=""
command -v jq >/dev/null 2>&1 && cwd="$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)"
[[ -d "$cwd" ]] || cwd="${CLAUDE_PROJECT_DIR:-$PWD}"

# Nome do repo principal, mesmo dentro de um worktree (usa o diretório do .git comum).
# Repo comum ou worktree: <repo>/.git. Submódulo (ou worktree dele): <super>/.git/modules/<nome>,
# onde o nome do repo é o último componente. Não use --show-toplevel: num worktree ele devolve
# o nome do diretório do worktree, que não casa com a proveniência dos manifests.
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
state_dir="${SECOND_BRAIN_STATE_DIR:-$HOME/.local/state/second-brain}"

repo_root="$(cd "$(dirname "$(readlink -f -- "${BASH_SOURCE[0]}")")/../.." 2>/dev/null && pwd -P)"
alert_line=""
if command -v jq >/dev/null 2>&1 && [[ -f "$repo_root/lib/sb-alerts.sh" ]]; then
    # shellcheck source=/dev/null
    source "$repo_root/lib/sb-alerts.sh"
    alert_line="$(sb_collect_alerts "$state_dir")"
fi
[[ -n "$alert_line" ]] && printf '%s\n' "$alert_line"

[[ -n "$real_cwd" && ( "$real_cwd" == "$real_vault" || "$real_cwd" == "$real_vault"/* ) ]] && exit 0

out="$(timeout 4 bash "$hint" "$repo" 2>/dev/null | head -n 5)"
[[ -z "$out" ]] && exit 0

# Registra o que o L0 mostrou no arquivo de dedupe do L1 (prompt_hint.sh); numa sessão que
# volta de compactação a janela perdeu o conteúdo, então o arquivo recomeça vazio.
if command -v jq >/dev/null 2>&1; then
    session="$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null)"
    session="${session//[^A-Za-z0-9_-]/}"
    source_kind="$(printf '%s' "$input" | jq -r '.source // empty' 2>/dev/null)"
    state_dir="${SECOND_BRAIN_STATE_DIR:-$HOME/.local/state/second-brain}"
    if [[ -n "$session" ]] && (umask 077; mkdir -p "$state_dir") 2>/dev/null; then
        seen_file="$state_dir/$session.seen"
        injected_file="$state_dir/$session.injected"
        [[ "$source_kind" == "compact" ]] && : >"$seen_file" && : >"$injected_file"
        injected="$(printf '%s\n' "$out" | sed -n 's/.* — \(.*\) (\([^()]*\))$/\1/p')"
        [[ -n "$injected" ]] && printf '%s\n' "$injected" >>"$seen_file" 2>/dev/null
        # `.injected` = o que de fato entrou no contexto (a linha de status conta este arquivo), sem repetir.
        while IFS= read -r note; do
            [[ -n "$note" ]] && ! grep -qxF -- "$note" "$injected_file" 2>/dev/null && printf '%s\n' "$note" >>"$injected_file"
        done <<<"$injected"
        chmod 600 "$seen_file" "$injected_file" 2>/dev/null
    fi
fi

printf 'Second brain: notas do vault relacionadas a "%s" (abra só se forem relevantes à tarefa):\n%s\n' "$repo" "$out"
exit 0
