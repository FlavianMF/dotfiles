#!/bin/bash
# Testes TDD do wrapper bin/sb-nightly-triage e units systemd sb-triage/sb-garden
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'chmod -R u+w "$tmp" 2>/dev/null || true; rm -rf "$tmp"' EXIT

fail=0
expect() {
    if [[ "$2" != "$3" ]]; then
        echo "❌ FALHA: $1 (obtido: '$2', esperado: '$3')"
        fail=1
    else
        echo "✅ PASSOU: $1"
    fi
}

has() {
    if ! grep -F -q -- "$2" <<<"$3"; then
        echo "❌ FALHA: $1 (faltou '$2' em: $3)"
        fail=1
    else
        echo "✅ PASSOU: $1"
    fi
}

SB_TRIAGE="$ROOT/bin/sb-nightly-triage"
[[ -x "$SB_TRIAGE" ]] || { echo "❌ FALHA: bin/sb-nightly-triage não executável"; exit 1; }

out_help="$(bash "$SB_TRIAGE" --help 2>&1)"
has "help cita sb consolidate" "sb consolidate" "$out_help"
has "help cita --unattended" "--unattended" "$out_help"

rc=0
bash "$SB_TRIAGE" --arg-invalido >/dev/null 2>&1 || rc=$?
expect "opção desconhecida sai com 2" "$rc" "2"

rc=0
bash "$SB_TRIAGE" --limit abc >/dev/null 2>&1 || rc=$?
expect "limit não numérico sai com 2" "$rc" "2"

# Mock vault com sb.py fake que grava os argumentos recebidos
mock_vault="$tmp/vault"
mkdir -p "$mock_vault/00_META/skills/second-brain-sync/scripts"
sb_log="$tmp/sb_args.log"
cat >"$mock_vault/00_META/skills/second-brain-sync/scripts/sb.py" <<MOCK_SB
import sys
from pathlib import Path
Path("$sb_log").write_text(" ".join(sys.argv[1:]) + "\\n", encoding="utf-8")
MOCK_SB

mock_bin="$tmp/bin"
mkdir -p "$mock_bin"
power_log="$tmp/power.log"
cat >"$mock_bin/pc-ctl" <<MOCK_PC
#!/usr/bin/env bash
echo "\$@" >> "$power_log"
[[ "\${MOCK_PC_FAIL_RESTORE:-0}" == "1" && "\$*" == *"balanced"* ]] && exit 1
exit 0
MOCK_PC
chmod +x "$mock_bin/pc-ctl"

export PC_CTL_BIN="$mock_bin/pc-ctl"
export SECOND_BRAIN_STATE_DIR="$tmp/state"

# 1. Dry-run não aciona pc-ctl e omite --apply
: >"$power_log"
bash "$SB_TRIAGE" --dry-run --limit 7 --vault-path "$mock_vault" >/dev/null
expect "dry-run não altera energia" "$(wc -l <"$power_log" | tr -d ' ')" "0"
has "dry-run chama consolidate sem --apply" "consolidate --vault-path $mock_vault --limit 7 --profile coder7b" "$(cat "$sb_log")"
if grep -q -- "--apply" "$sb_log"; then
    echo "❌ FALHA: dry-run passou --apply"
    fail=1
else
    echo "✅ PASSOU: dry-run omitiu --apply"
fi

# 2. --unattended em bateria registra skipped-battery e sai 0
rc=0
SB_AC_STATUS=Discharging bash "$SB_TRIAGE" --unattended --vault-path "$mock_vault" >/dev/null || rc=$?
expect "unattended em bateria sai 0" "$rc" "0"
has "unattended em bateria registra skipped-battery" "skipped-battery" "$(cat "$SECOND_BRAIN_STATE_DIR/maintenance.jsonl")"

# 3. --apply com pc-ctl elevando e restaurando energia
: >"$power_log"
SB_AC_STATUS=Online bash "$SB_TRIAGE" --unattended --limit 15 --vault-path "$mock_vault" >/dev/null
has "apply chama consolidate --apply --unattended" "--apply --unattended" "$(cat "$sb_log")"
has "pc-ctl elevou para llm-boost" "power-mode llm-boost --ttl 2h" "$(cat "$power_log")"
has "pc-ctl restaurou para balanced" "power-mode balanced" "$(cat "$power_log")"

# 4. Falha ao restaurar energia registra power-restore-failed
MOCK_PC_FAIL_RESTORE=1 SB_AC_STATUS=Online bash "$SB_TRIAGE" --vault-path "$mock_vault" >/dev/null 2>&1 || true
has "falha ao restaurar registra power-restore-failed" "power-restore-failed" "$(cat "$SECOND_BRAIN_STATE_DIR/maintenance.jsonl")"

# 5. Units systemd existem e carregam EnvironmentFile opcional
for unit in sb-triage.service sb-triage.timer sb-garden.service sb-garden.timer; do
    [[ -f "$ROOT/systemd/user/$unit" ]] || { echo "❌ FALHA: faltou systemd/user/$unit"; fail=1; }
done
has "sb-triage.service usa EnvironmentFile=-" "EnvironmentFile=-%h/dotfiles/secrets/sb-triage.env" "$(cat "$ROOT/systemd/user/sb-triage.service")"
has "sb-garden.service usa EnvironmentFile=-" "EnvironmentFile=-%h/dotfiles/secrets/sb-triage.env" "$(cat "$ROOT/systemd/user/sb-garden.service")"

[[ "$fail" -eq 0 ]] && echo "🎉 sb_nightly_triage_test: ok"
exit "$fail"
