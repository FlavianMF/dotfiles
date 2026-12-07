#!/bin/bash
# Claude Code statusline, duas linhas (o indicador de modo aparece logo abaixo da última):
#   1. modelo | cwd | branch + estado git | % de contexto restante | badge caveman
#   2. SB 3 notas · 1 aberta
# Lê o JSON de status do stdin (https://code.claude.com/docs/en/statusline).
# Nunca falha: qualquer campo ausente vira segmento vazio. NO_COLOR desliga as cores; com
# COLUMNS < 40 a linha 2 usa a forma curta (SB3).
#
# Linha 2 (sem fork no caso comum): "SB n
# notas" = notas injetadas no contexto (<sid>.injected); "n aberta" = abertas pelo agente
# (<sid>.opened, hook second-brain-note-opened.sh). "n candidatos" = linhas da fila do
# `sb candidate` (queue.jsonl); conta as vencidas também, `sb candidate list` mostra o exato.

input="$(cat)"

IFS=$'\x1f' read -r model cwd remaining sid < <(
    printf '%s' "$input" | jq -r '[(.model.display_name // .model.id // "?"), (.workspace.current_dir // .cwd // ""), (.context_window.remaining_percentage // ""), (.session_id // "")] | map(tostring) | join("\u001f")' 2>/dev/null
)
[[ -z "$model" ]] && model="?"
[[ -z "$cwd" ]] && cwd="$PWD"
sid="${sid//[^A-Za-z0-9_-]/}"

C_RESET=$'\033[0m'
C_DIM=$'\033[2m'
C_CYAN=$'\033[36m'
C_BLUE=$'\033[34m'
C_YELLOW=$'\033[33m'
C_GREEN=$'\033[32m'
C_RED=$'\033[31m'
C_MAGENTA=$'\033[35m'

if [[ -n "${NO_COLOR:-}" ]]; then
    C_RESET=""; C_DIM=""; C_CYAN=""; C_BLUE=""; C_YELLOW=""; C_GREEN=""; C_RED=""; C_MAGENTA=""
fi

# Segmento de conta/perfil ativo (via CLAUDE_CONFIG_DIR ou ~/.claude-active)
account_seg=""
profile_name=""
if [[ -n "${CLAUDE_CONFIG_DIR:-}" ]]; then
    profile_name="$(basename "$CLAUDE_CONFIG_DIR")"
    [[ "$profile_name" == ".claude" ]] && profile_name="default"
elif [[ -L "$HOME/.claude-active" ]]; then
    profile_name="$(basename "$(readlink -f "$HOME/.claude-active" 2>/dev/null)")"
fi
if [[ -n "$profile_name" && "$profile_name" != "default" ]]; then
    account_seg=" ${C_DIM}|${C_RESET} ${C_MAGENTA}@${profile_name}${C_RESET}"
fi

short_cwd="${cwd/#$HOME/\~}"

git_seg=""
if branch="$(git -C "$cwd" symbolic-ref --short -q HEAD 2>/dev/null || git -C "$cwd" rev-parse --short HEAD 2>/dev/null)" && [[ -n "$branch" ]]; then
    dirty=""
    if [[ -n "$(git -C "$cwd" --no-optional-locks status --porcelain 2>/dev/null | head -1)" ]]; then
        dirty="${C_YELLOW}*${C_RESET}"
    fi
    git_seg=" ${C_DIM}|${C_RESET} ${C_BLUE}${branch}${C_RESET}${dirty}"
fi

ctx_seg=""
if [[ -n "$remaining" && "$remaining" != "null" ]]; then
    pct="${remaining%%.*}"
    color="$C_GREEN"
    if [[ "$pct" =~ ^[0-9]+$ ]]; then
        (( pct <= 40 )) && color="$C_YELLOW"
        (( pct <= 20 )) && color="$C_RED"
    fi
    ctx_seg=" ${C_DIM}|${C_RESET} ${color}ctx ${pct}%${C_RESET}"
fi

# Badge do caveman: o diretório de cache muda de hash a cada versão do plugin,
# então localiza o script dinamicamente e usa o mais recente.
caveman_seg=""
# shellcheck disable=SC2012 # plugin cache paths are hash/version names, no odd chars
caveman_script="$(ls -t "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/plugins/cache/caveman/*/*/src/hooks/caveman-statusline.sh 2>/dev/null | head -1)"
if [[ -n "$caveman_script" && -f "$caveman_script" ]]; then
    badge="$(bash "$caveman_script" 2>/dev/null </dev/null)"
    [[ -n "$badge" ]] && caveman_seg=" $badge"
fi

# --- Linha 2: second brain ---------------------------------------------------------
sb_dir="${SECOND_BRAIN_STATE_DIR:-$HOME/.local/state/second-brain}"
narrow=0; [[ "${COLUMNS:-}" =~ ^[0-9]+$ && "$COLUMNS" -lt 40 ]] && narrow=1

sb_flag=""; [[ "${SECOND_BRAIN_HOOKS:-}" == 0 ]] && sb_flag=off

injected=0; opened=0
if [[ -n "$sid" ]]; then
    if [[ -r "$sb_dir/$sid.injected" ]]; then mapfile -t _i <"$sb_dir/$sid.injected"; injected=${#_i[@]}; fi
    if [[ -r "$sb_dir/$sid.opened" ]]; then mapfile -t _o <"$sb_dir/$sid.opened"; opened=${#_o[@]}; fi
fi
if [[ "$sb_flag" == off ]]; then
    if [[ $narrow -eq 1 ]]; then sb_seg="${C_DIM}SB-${C_RESET}"; else sb_seg="${C_DIM}SB off${C_RESET}"; fi
elif [[ -z "$sb_flag" && $injected -eq 0 && $opened -eq 0 ]]; then
    if [[ $narrow -eq 1 ]]; then sb_seg="${C_DIM}SB-${C_RESET}"; else sb_seg="${C_DIM}SB —${C_RESET}"; fi
elif [[ $narrow -eq 1 ]]; then
    sb_seg="${C_CYAN}SB${injected}${C_RESET}"
else
    noun="notas"; [[ $injected -eq 1 ]] && noun="nota"
    sb_seg="${C_CYAN}SB ${injected} ${noun}${C_RESET}"
    if [[ $opened -gt 0 ]]; then
        open_noun="abertas"; [[ $opened -eq 1 ]] && open_noun="aberta"
        sb_seg+=" ${C_DIM}·${C_RESET} ${C_CYAN}${opened} ${open_noun}${C_RESET}"
    fi
fi

candidates=0
if [[ -r "$sb_dir/queue.jsonl" ]]; then mapfile -t _c <"$sb_dir/queue.jsonl"; candidates=${#_c[@]}; fi
if [[ $candidates -gt 0 ]]; then
    if [[ $narrow -eq 1 ]]; then sb_seg+=" ${C_YELLOW}C${candidates}${C_RESET}"
    else
        cand_noun="candidatos"; [[ $candidates -eq 1 ]] && cand_noun="candidato"
        sb_seg+=" ${C_DIM}·${C_RESET} ${C_YELLOW}${candidates} ${cand_noun}${C_RESET}"
    fi
fi

printf '%s\n' "${C_CYAN}${model}${C_RESET}${account_seg} ${C_DIM}|${C_RESET} ${short_cwd}${git_seg}${ctx_seg}${caveman_seg}"
printf '%s\n' "${sb_seg}"
