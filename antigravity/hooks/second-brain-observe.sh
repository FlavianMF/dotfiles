#!/bin/bash
# agy PostToolUse (todas as ferramentas): log de metadados de tool calls para o observer do second brain.
# agy Stop (arg `stop`): resume o log da sessão e enfileira candidatos (`sb observe summarize`).
#
# Converte o payload do agy (`conversationId`, `toolCall:{name,args}`) para o contrato de
# `sb.py observe record` (`session_id`, `tool_name`, `tool_input`, `tool_response`). Mapeia
# `read_file`/`view_file` para `Read` e repassa o caminho do arquivo e a resposta (para medir
# tamanho em `observe.py`), nunca comando nem conteúdo de `args`. Responde `{}`.
# Liga por padrão (o agy não tem `env` em settings); SECOND_BRAIN_HOOKS=0 ou SB_OBSERVE=0 desliga.
# Sempre exit 0.

done_() { echo '{}'; exit 0; }

[[ "${SECOND_BRAIN_HOOKS:-1}" == "0" ]] && done_
case "${SB_OBSERVE:-}" in 0|false|off|no) done_ ;; esac

vault="${SECOND_BRAIN_VAULT:-$HOME/obsidian_vault}"
sb="$vault/00_META/skills/second-brain-sync/scripts/sb.py"
[[ -f "$sb" ]] || done_
command -v python3 >/dev/null 2>&1 || done_
command -v jq >/dev/null 2>&1 || done_

if [[ "${1:-}" == "stop" ]]; then
    IFS=$'\t' read -r session cwd < <(
        jq -r '[(.conversationId // ""), (.workspacePaths[0] // "")] | @tsv' 2>/dev/null
    )
    session="${session//[^A-Za-z0-9_-]/}"
    [[ -n "$session" ]] || done_
    [[ -d "$cwd" ]] && cd "$cwd" 2>/dev/null || true
    timeout 5 python3 "$sb" observe summarize --session "$session" >/dev/null 2>&1
    done_
fi

payload="$(jq -c '{
    session_id: (.conversationId // ""),
    tool_name: (if (.toolCall.name == "read_file" or .toolCall.name == "view_file") then "Read" else (.toolCall.name // "") end),
    tool_input: {file_path: (.toolCall.args.Path // .toolCall.args.path // .toolCall.args.AbsolutePath // .toolCall.args.TargetFile // "")},
    tool_response: (.toolResponse // .toolResult // "")
}' 2>/dev/null)"
[[ -n "$payload" ]] || done_

printf '%s' "$payload" | timeout 2 python3 "$sb" observe record >/dev/null 2>&1
done_
