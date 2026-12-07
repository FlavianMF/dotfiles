#!/bin/bash
# Testes de ccr/install.sh e zsh/ccr.zsh. Uso: bash tests/ccr_test.sh
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'chmod -R u+w "$tmp" 2>/dev/null || true; rm -r "$tmp"' EXIT
fail=0
expect() { if [[ "$2" != "$3" ]]; then echo "FALHA: $1 (obtido '$2', esperado '$3')"; fail=1; fi; }
has() { if ! grep -q -- "$2" <<<"$3"; then echo "FALHA: $1 (faltou '$2' em: $3)"; fail=1; fi; }

mkdir "$tmp/bin" "$tmp/home"
export HOME="$tmp/home" PATH="$tmp/bin:$PATH"

# --- CCR ---
expect "VERSION é semver" "$(grep -c -E '^[0-9]+\.[0-9]+\.[0-9]+$' "$ROOT/ccr/VERSION")" "1"
bash "$ROOT/ccr/install.sh" --update "abc" >/dev/null 2>&1; expect "--update rejeita versão inválida" "$?" "2"
if command -v npm >/dev/null && [[ "$(node -v | sed -E 's/^v([0-9]+).*/\1/')" -ge 22 ]]; then
    out="$(CCR_PREFIX="$tmp/prefix" bash "$ROOT/ccr/install.sh" --dry-run 2>&1)"
    has "dry-run fixa a versão" "claude-code-router@$(tr -d '[:space:]' <"$ROOT/ccr/VERSION")" "$out"
fi

# --- ccrc ---
if command -v zsh >/dev/null; then
    cat >"$tmp/bin/ccr" <<'FAKE'
#!/bin/bash
printf 'ccr:%s\n' "$*" >>"$CCR_LOG"
FAKE
    chmod +x "$tmp/bin/ccr"
    export CCR_LOG="$tmp/ccr.log"
    zsh -c 'source "$1/zsh/ccr.zsh"; ccrc --model sonnet' zsh "$ROOT" >/dev/null 2>&1
    expect "ccrc sobe o gateway e lança o perfil" "$(cat "$CCR_LOG")" $'ccr:start --no-open\nccr:Claude Code cli -- --model sonnet'
    : >"$CCR_LOG"
    CCR_PROFILE=outro zsh -c 'source "$1/zsh/ccr.zsh"; ccrc' zsh "$ROOT" >/dev/null 2>&1
    expect "CCR_PROFILE troca o perfil" "$(tail -1 "$CCR_LOG")" "ccr:outro cli --"
    rm "$tmp/bin/ccr"
    # PATH enxuto: um ccr real em ~/.local/bin não pode vazar para o teste.
    out="$(PATH=/usr/bin:/bin zsh -c 'source "$1/zsh/ccr.zsh"; ccrc' zsh "$ROOT" 2>&1)"; rc=$?
    expect "ccrc sem ccr falha" "$rc" "1"
    has "ccrc sem ccr avisa" "ccr ausente" "$out"
fi

[[ $fail -eq 0 ]] && echo "ccr_test: ok"
exit $fail
