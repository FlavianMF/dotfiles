# Hooks do Claude Code

Leia antes de mudar, silenciar ou depurar um hook.

A fonte de verdade é `claude/settings.json`, que `~/.claude/settings.json` aponta por link. Os scripts moram em `~/.claude/hooks/`. Todo hook sai com 0. O único que pode adiar o fim da sessão é o `second-brain-stop.sh`.

## Hooks registrados

| Evento | Hook | Função |
|---|---|---|
| SessionStart | `second-brain-session-start.sh` | Injeta notas do vault relacionadas ao repo. |
| SessionStart | `herdr-agent-state.sh session` | Informa o estado do agente ao Herdr. |
| SessionStart | `cockpit-patch.sh` e `cockpit-plugin-patch.sh` | Reaplicam os patches do cockpit. |
| UserPromptSubmit | `second-brain-prompt-hint.sh` | Dica do vault por prompt. |
| UserPromptSubmit | `sb-router.sh` | Sugere delegar busca ampla a um subagente menor. |
| PostToolUse | `suggest-compact.sh` | Sugere `/compact` depois de muitas tool calls. |
| PostToolUse | `second-brain-observe.sh` | Registra metadados das tool calls. |
| PostToolUse (`Read\|Bash\|Grep`) | `second-brain-note-opened.sh` | Registra as notas do vault que o agente abriu. |
| PostToolUse (`Read`) | `sb-ctxpack.sh read` | Grava caminho e hash dos arquivos lidos. |
| SubagentStart | `sb-ctxpack.sh render` | Injeta o pacote de contexto no subagente. |
| SubagentStop | `sb-ctxpack.sh finding` | Grava a conclusão do subagente. |
| Stop | `second-brain-observe.sh stop` | Resume o log da sessão e enfileira candidatos. |
| Stop | `second-brain-stop.sh` | Lembra de enfileirar candidatos (`sb candidate add`). |

## Second brain (`SECOND_BRAIN_HOOKS=1`)

- O SessionStart injeta notas do vault relacionadas ao repo.
- O Stop lembra de enfileirar candidatos depois de 5 edições (arquivos e Bash de escrita). Ajuste com `SECOND_BRAIN_MIN_EDITS`. O lembrete aparece uma vez por sessão.
- O comando `/review-web` (ou `/sb-review`) inicia a interface web FastAPI (`sb review web`) para triar candidatos no navegador.
- Desligue por projeto: `"env": {"SECOND_BRAIN_HOOKS": "0"}` em `.claude/settings.local.json`.
- Desligue um hook só: `SB_OBSERVE=0` para o `observe`, `SB_ROUTER=0` para o `sb-router`.

### `second-brain-prompt-hint`

O hook fica desligado por padrão. Ele exige `SECOND_BRAIN_HOOKS=1` e `SECOND_BRAIN_PROMPT_HINT=shadow` ou `active`. No modo `shadow` ele só grava um log local.

### `sb-ctxpack`

O hook passa o que a sessão principal leu para os subagentes. O modo vem de `SB_CTXPACK`: `shadow` (padrão), `active` ou `0`. O hook grava caminho e hash, nunca conteúdo. Ele descarta a conclusão do subagente se o scan achar segredo.

## `sb-router` (UserPromptSubmit)

Quando o pedido é busca ampla, leitura de muitos arquivos ou tarefa mecânica, o hook injeta uma linha. A linha sugere delegar a "Explore ou um subagente de modelo menor". O hook usa regex, sem modelo, e não troca o modelo do turno. Pedido de decisão, arquitetura ou revisão nunca recebe a linha. O intervalo mínimo é `SB_ROUTER_GAP` prompts (padrão 4).

## `suggest-compact` (PostToolUse)

O hook conta tool calls por sessão em `~/.local/state/claude-hooks/compact/` e ignora subagentes. Ele sugere compactar na chamada `COMPACT_SUGGEST_THRESHOLD` (padrão 50). Depois repete a cada `COMPACT_SUGGEST_INTERVAL` (padrão 25). Quando o aviso chegar, aplique a regra de fronteira de fase do `AGENTS.md`.

## `herdr-agent-state` (SessionStart)

O Herdr instala e gerencia este script (`HERDR_INTEGRATION_ID=claude`). Uma reinstalação da integração sobrescreve o arquivo. Ponha hooks próprios ao lado dele, nunca dentro.

## `cockpit-patch` e `cockpit-plugin-patch` (SessionStart)

O `cockpit update` e o `/plugin update` recopiam o mod e o plugin do upstream e apagam os patches do dotfiles. Os dois scripts devolvem os patches. Eles são idempotentes: um arquivo com o marcador "ADAPTADO para dotfiles" fica como está. Se o upstream mudou e um patch não aplica, o script avisa e sai com 2. Em 2026-12, 6 de 17 patches falham no upstream 1.10.0, então os scripts continuam necessários.

## Plugins que registram hooks

| Plugin | Estado | Observação |
|---|---|---|
| `fast-jev-compaction` | Ligado | Vence o `effortless` em `session.compact`. |
| `effortless` | Ligado | Perde `session.compact` para o `fast-jev-compaction`. |
| `ste80` | Ligado | Injeta as regras STE-80 no primeiro prompt. O SessionStart saiu do `hooks.json`. |
| `cockpit` | Ligado | Hooks `herdr.ts` e `sidebar.ts`, com patch. |
| `impeccable` | Desligado no escopo user | Veja `design-skills.md`. |
| `cc-plugin-promos@builtin` | Desligado | Mantenha desligado. |

### Ordem de `session.compact`

O `fast-jev-compaction` roda antes do `effortless` e vence. Não há dano. Os limites efetivos são:

- O Jev compacta a 60% da janela.
- O aviso "swamp" do `effortless` aparece a 70%.

## Hooks removidos em 2026-12

Estes hooks não existem mais. Não procure por eles no `settings.json`.

- `jev-e` e `jev-route` (modo sombra do Jev).
- `format-typecheck` no Stop (`CLAUDE_FORMAT_TYPECHECK` saiu do `env`).
- `sb-prune`.
- `claude-state` (tmux).
- Os hooks do Traycer e do ECC (`ecc-session-start`).
- Os mods `over9k-todos` e `epic` do app Herdr.

Para o motivo de cada corte, leia `~/projetos/.scratch/auditoria-claude-code/plano-final.md`.
