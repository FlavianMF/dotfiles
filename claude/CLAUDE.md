@~/dotfiles/agents/AGENTS.md

# Exclusivo do Claude Code

- **Subagentes** rodam em `sonnet` por padrão (`CLAUDE_CODE_SUBAGENT_MODEL`). Passe `model`
  explícito só quando a tarefa exigir julgamento de `opus`.
- **Skills de plugin** aparecem com prefixo (`impeccable:impeccable`,
  `mattpocock-skills:tdd`, `ste80:ste-docs`). As regras valem pelo nome base.
- **`suggest-compact`:** quando o hook avisar, aplique a regra de fronteira de fase.
- **`git-ops`:** commit, merge, push, status e rebase mecânicos vão para o agente `git-ops`
  (haiku). Se a sessão já tem o contexto, faça um commit simples direto.
- **Hooks:** antes de mudar, silenciar ou depurar um hook (second brain, `sb-router`,
  `suggest-compact`, plugins), leia `~/dotfiles/agents/docs/claude-hooks.md`.
- **Herdr no WSL (`HERDR_ENV` vazio):** o Herdr é o app do Windows. Para abrir sessão ou pane, use `herdr-app` (nunca o CLI `herdr`), rode `herdr-app ls` antes e `hc read <terminal>` depois. Receita: `~/.claude/projects/-home-flv-outlet-promo/memory/reference-herdr-app-abrir-sessao-claude.md`.