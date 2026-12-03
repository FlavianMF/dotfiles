# dotfiles

This file governs work inside `/home/flv/dotfiles`.
Global cross-project agent rules live in [agents/AGENTS.md](agents/AGENTS.md).
Edit global agent instructions in [agents/AGENTS.md](agents/AGENTS.md), not here.

## Repository Layout

Active configurations live at the repository root:

- `zsh/`, `tmux/`, `nvim/`, `yazi/`, `git/`: shell, multiplexer, editor, file manager, and git configs.
- `claude/`, `codex/`, `opencode/`, `antigravity/`: AI harness configs, hooks, renderers, and per-project loaders.
- `agents/`: global `AGENTS.md`, trigger-loaded `docs/`, `local-llm/` templates, and custom `skills/`.
- `herdr/`, `traycer/`, `ccr/`, `handy/`, `obsidian/`, `harness2/`, `eim/`, `tailscale/`: tool installers and integrations.
- `bin/`, `lib/`, `systemd/`: executable CLIs, shared logging helpers, and user systemd units.
- `powershell/`, `homeassistant/`, `setup.*`, `install.ps1`: Windows host scripts and Home Assistant stack.
- `vendor/ecc/`: pinned subset of `affaan-m/ECC` (`c70874f`) and upstream language rules.
- `vendor/flows-editor/`: git submodule for the `flows-editor` workflow engine.
- `vault-en/`: standalone Python pipeline for translating `~/obsidian_vault` to English.
- `tests/`: pure-Bash test suites (`*_test.sh`) and live quota scripts in `tests/manual/`.

Ignore `config/` (`config/zsh/`, `config/tmux/`, `config/nvim/`).
`install.sh` symlinks the top-level directories, while `Makefile` `update` still writes to `config/`.

## Symlinks, Renders, and Live State

`install.sh` symlinks many repo files directly into `$HOME`:

- Edits in the main checkout change the live machine immediately.
- Edits in a linked git worktree stay inactive until merged into the main checkout.
- Run `./install.sh` as a normal user, never under `sudo`.
- Use `./install.sh --dry-run` or `./install.sh --harness-only` to preview or apply harness links safely.

Several harnesses rewrite their own config files and require explicit render or merge scripts:

- **Claude Code**: never run `claude plugin` CLI commands against symlinked `claude/settings.json` without checking `git diff`. Those commands strip `autoUpdate: false` and flip `false` plugins. Keep `ecc@ecc` set to `false` globally in [claude/settings.json](claude/settings.json).
- **Codex**: edit [codex/config.base.toml](codex/config.base.toml) and merge with `codex/render_config.py`. Check differences with `make codex-drift`.
- **OpenCode**: `opencode/render_agents.py` converts `vendor/ecc/agents/*.md` into OpenCode subagents. Keep `OPENCODE_DISABLE_CLAUDE_CODE_SKILLS=1` in [zsh/.zshrc](zsh/.zshrc) to prevent duplicate skill loading.
- **Antigravity (`agy`)**: run `make antigravity-config` from the main checkout, never a temporary worktree. `antigravity/render_config.sh` expands `@REPO@` in `hooks.json` to the active checkout path. Keep relative paths and globs out of `antigravity/settings.base.json`, and keep GitHub tokens out of `antigravity/mcp_config.base.json`.
- **Herdr and Cockpit**: run `make herdr-app-install` to copy `herdr/app/` to Windows and install `herdr/bin/herdr-app`. Upstream `cockpit update` or plugin updates overwrite `ADAPTADO para dotfiles` patches, so re-apply them with `make cockpit-update`.
- **Traycer**: `traycer/install_guide.sh` copies `agent-selection-guide.md` instead of symlinking. After Traycer host updates, re-run `traycer/install_agy_wrapper.sh` and `traycer/install_quota_enricher.sh`.
- **Headroom**: `claude/settings.json`, `opencode/opencode.json`, `antigravity/mcp_config.base.json`, and `traycer/setup_headroom.sh` route to `127.0.0.1:8787`. Ensure `~/.local/bin/headroom` runs outside this repo before starting those clients.

## Context Pointers

Read the matching reference before modifying these subsystems:

- If you change Claude or Antigravity hooks, read [agents/docs/claude-hooks.md](agents/docs/claude-hooks.md).
- If you change per-project ECC, plugin, or skill loaders, read [agents/docs/ecc-por-projeto.md](agents/docs/ecc-por-projeto.md) and [docs/skills.md](docs/skills.md).
- If you update vendored ECC files or rules, read [vendor/ecc/SOURCE.md](vendor/ecc/SOURCE.md).
- If you touch Headroom proxy integration, read [docs/headroom.md](docs/headroom.md) and [docs/decisoes.md](docs/decisoes.md).
- If you modify Herdr layouts, mods, or Cockpit patches, read [herdr/README.md](herdr/README.md).
- If you modify `bin/pc-ctl` or Windows sleep and power tasks, read [USAGE.md](USAGE.md).

## Script and Security Conventions

Follow these implementation constraints across scripts and configs:

- Track only `secrets/*.env.example` templates. Keep `secrets/*.env`, `.env*`, `homeassistant/.mcp.json`, and `homeassistant/mosquitto/config/password_file` out of git and agent context.
- Keep command and path deny lists aligned across `claude/settings.json`, `codex/dotfiles.rules`, `opencode/opencode.json`, and `antigravity/settings.base.json`.
- Expose web services only through `tailscale serve`, never `tailscale funnel`.
- In git-aware hook or project scripts, unset `GIT_DIR`, `GIT_WORK_TREE`, `GIT_COMMON_DIR`, and `GIT_INDEX_FILE`. Resolve shared repository paths with `--git-common-dir` so linked worktrees behave properly.
- Overwrite symlinked config files in place (`cat <<<"$out" > "$target"`), rather than replacing the symlink with `mv`.
- Indent `Makefile` recipes with tabs and declare non-file targets in `.PHONY`.
- Use Conventional Commits (`feat`, `fix`, `perf`, `refactor`, or `!:`/`BREAKING CHANGE`). `.github/workflows/release.yml` tags and releases `master` from commit prefixes.

## Verification

Run the checks for your scope before committing:

- `make lint`: runs `bash -n`, `zsh -n`, `shellcheck -S warning`, `jq empty`, `tomllib.load`, `py_compile`, and `opencode/render_agents.py --dry-run`.
- `make test`: runs all automated suites in `tests/*_test.sh`. Write new tests as pure-Bash scripts using `mktemp -d`, mocked `$HOME`, mocked `$PATH`, and no network calls.
- `make pc-ctl-test`: runs unit tests for `bin/pc-ctl`.
- `make flow-validate` and `make flow-test`: validate and test `vendor/flows-editor/`.
- `pytest vault-en/tests/test_vault_en.py`: runs unit tests for `vault-en/`.
- `make audit`: runs the pinned `ecc-agentshield` scan.
