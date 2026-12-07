#!/bin/bash
# Testes de claude/statusline.sh (linha 2: second brain). Uso: bash tests/statusline_test.sh
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SL="$ROOT/claude/statusline.sh"
tmp="$(mktemp -d)"
trap 'chmod -R u+w "$tmp" 2>/dev/null || true; rm -r "$tmp"' EXIT
fail=0

export CLAUDE_CONFIG_DIR="$tmp/userconf"; mkdir -p "$CLAUDE_CONFIG_DIR"
export SECOND_BRAIN_STATE_DIR="$tmp/sb" HOME="$tmp/home"
mkdir -p "$tmp/sb" "$HOME"
export NO_COLOR=1
unset COLUMNS SECOND_BRAIN_HOOKS

expect() { if [[ "$2" != "$3" ]]; then echo "FALHA: $1 (obtido '$2', esperado '$3')"; fail=1; fi; }
proj="$tmp/proj"; git init -q "$proj"
json() { printf '{"model":{"display_name":"Sonnet"},"cwd":"%s","session_id":"%s","context_window":{"remaining_percentage":71.2}}' "$proj" "$1"; }
run() { json "$1" | bash "$SL"; }                # saída completa
last() { run "$1" | tail -n 1; }                  # linha 2

# Estrutura: duas linhas; a última é a do SB (fica logo acima do indicador de modo).
expect "duas linhas" "$(run s0 | wc -l | tr -d ' ')" 2
expect "linha 1 mantém modelo e contexto" "$(run s0 | head -n 1 | grep -c 'Sonnet.*ctx 71%')" 1
expect "sem arquivos" "$(last s0)" "SB —"

# Contagens.
printf 'a.md\nb.md\nc.md\n' >"$tmp/sb/s1.injected"; printf 'a.md\n' >"$tmp/sb/s1.opened"
expect "notas e aberta" "$(last s1)" "SB 3 notas · 1 aberta"
printf 'a.md\n' >"$tmp/sb/s1.injected"; printf 'a.md\nb.md\n' >"$tmp/sb/s1.opened"
expect "singular e plural" "$(last s1)" "SB 1 nota · 2 abertas"
: >"$tmp/sb/s1.injected"; rm "$tmp/sb/s1.opened"
expect "zero notas" "$(last s1)" "SB —"

# Fila de candidatos do `sb candidate`.
printf '{"id":"a"}\n' >"$tmp/sb/queue.jsonl"
expect "um candidato" "$(last s1)" "SB — · 1 candidato"
printf '{"id":"a"}\n{"id":"b"}\n' >"$tmp/sb/queue.jsonl"
expect "candidatos" "$(last s1)" "SB — · 2 candidatos"
expect "candidatos em forma curta" "$(COLUMNS=30 last s1)" "SB- C2"
: >"$tmp/sb/queue.jsonl"
expect "fila vazia não aparece" "$(last s1)" "SB —"
rm "$tmp/sb/queue.jsonl"

# Second brain desligado por SECOND_BRAIN_HOOKS=0; formas curtas; cores.
expect "SB off" "$(SECOND_BRAIN_HOOKS=0 last s1)" "SB off"
expect "forma curta" "$(COLUMNS=30 last s1)" "SB-"
expect "forma curta sem arquivos" "$(COLUMNS=30 last s0)" "SB-"
expect "NO_COLOR sem escapes" "$(run s1 | grep -c $'\033')" 0
expect "com cor há escapes" "$(json s1 | NO_COLOR='' bash "$SL" | grep -c $'\033')" 2

# session_id malicioso não escapa nem quebra; entrada inválida não falha.
expect "sid malicioso" "$(last '../../etc')" "SB —"
expect "entrada inválida: rc 0" "$(printf 'lixo' | bash "$SL" >/dev/null 2>&1; echo $?)" 0
expect "entrada vazia ainda imprime 2 linhas" "$(printf '' | bash "$SL" | wc -l | tr -d ' ')" 2

# Desempenho: média abaixo de 150 ms por execução (50 execuções).
printf 'a.md\n' >"$tmp/sb/sp.injected"; run sp >/dev/null
start=$(date +%s%N); for _ in $(seq 50); do run sp >/dev/null; done; end=$(date +%s%N)
avg=$(( (end - start) / 50 / 1000000 ))
[[ $avg -lt 150 ]] || { echo "FALHA: média ${avg} ms por execução"; fail=1; }

[[ $fail -eq 0 ]] && echo "ok" || exit 1
