#!/bin/bash
# agy Stop: lembra de destilar a sessão para o vault quando houve várias escritas
# e nenhum `vault_sync.py`, `sb.py sync` ou `sb.py candidate add`.
#
# Lê o estado que second-brain-count.sh grava (<estado>/agy/<conversationId>.state).
# Só age no fim normal (`terminationReason` = NO_TOOL_CALL). Lembra no máximo uma vez por sessão:
# imprime `{"decision":"continue","reason":...}`, que faz o agy responder ao lembrete.
# Qualquer outro caso imprime `{}` e deixa o agy parar.
# Liga por padrão; SECOND_BRAIN_HOOKS=0 desliga. Env: SECOND_BRAIN_MIN_EDITS (padrão 5).
# Apaga estados com mais de 7 dias. Sempre exit 0.

none() { echo '{}'; exit 0; }

[[ "${SECOND_BRAIN_HOOKS:-1}" == "0" ]] && none
command -v jq >/dev/null 2>&1 || none

vault="${SECOND_BRAIN_VAULT:-$HOME/obsidian_vault}"
[[ -d "$vault" ]] || none

IFS=$'\t' read -r session reason cwd < <(
    jq -r '[(.conversationId // ""), (.terminationReason // ""), (.workspacePaths[0] // "")] | @tsv' 2>/dev/null
)
session="${session//[^A-Za-z0-9_-]/}"

# Scan de projetos em segundo plano no fim da sessão, com paridade ao hook do Claude.
if [[ "$reason" == "NO_TOOL_CALL" && -d "$cwd" ]] && command -v sb >/dev/null 2>&1; then
    repo=""
    if common="$(git -C "$cwd" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; then
        case "$common" in
            */.git/modules/*) repo="$(basename "$common")" ;;
            *) repo="$(basename "$(dirname "$common")")" ;;
        esac
    fi
    [[ -z "$repo" ]] && repo="$(basename "$cwd")"
    if [[ -n "$repo" ]] && sb projects list --json 2>/dev/null | jq -e --arg r "$repo" '.[] | select(.slug == $r or .repo == $r)' >/dev/null 2>&1; then
        ( timeout 60 sb projects scan --project "$repo" >/dev/null 2>&1 & )
    fi
fi

[[ -n "$session" && "$reason" == "NO_TOOL_CALL" ]] || none

state_dir="${SECOND_BRAIN_STATE_DIR:-$HOME/.local/state/second-brain}/agy"
state="$state_dir/$session.state"
marker="$state_dir/$session.reminded"
[[ -f "$state" && ! -f "$marker" ]] || none
grep -qx s "$state" 2>/dev/null && none

min_edits="${SECOND_BRAIN_MIN_EDITS:-5}"
[[ "$min_edits" =~ ^[0-9]+$ ]] || min_edits=5
edits="$(grep -cx w "$state" 2>/dev/null)"
[[ "$edits" =~ ^[0-9]+$ ]] || none
(( edits >= min_edits )) || none

# O marker é a única proteção contra repetição (o agy não manda stop_hook_active).
# noclobber cria o arquivo de forma atômica: se ele existe ou não dá para criá-lo, não lembre.
( umask 077; set -C; : >"$marker" ) 2>/dev/null || none
find "$state_dir" -type f -mtime +7 -delete 2>/dev/null

msg="Esta sessão fez ${edits} edições (arquivos e comandos de escrita) e ainda não enfileirou nada para o second brain. Se a tarefa de dev terminou e gerou padrão, decisão ou armadilha reutilizável, enfileire com sb candidate add --body-file - para consolidação autônoma em segundo plano (não edite o vault diretamente). Se não houve nada reutilizável, apenas encerre sem comentar."
jq -cn --arg msg "$msg" '{decision: "continue", reason: $msg}'
exit 0
