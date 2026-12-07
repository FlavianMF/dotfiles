# dotfiles

Reproducible development environment configuration. Clone and run `install.sh` to set up:

- **Shell**: zsh + Oh My Zsh + spaceship-prompt
- **Editor**: Neovim (LazyVim)
- **Multiplexer**: tmux + Catppuccin theme + plugins
- **Tools**: git, GitHub CLI (gh), Docker
- **Tools (optional)**: shellcheck (component `shellcheck`, apt or GitHub release binary)
- **AI harnesses**: Claude Code, Codex, OpenCode and Antigravity CLI sharing one `AGENTS.md`, one skills dir and the same MCPs (see [AI harnesses](#ai-harnesses))

## Quick Start

```bash
git clone <repo-url> ~/dotfiles
cd ~/dotfiles
./install.sh
```

Run it as your **normal user, without `sudo`**. The script calls `sudo` itself for the steps that need it (apt, `/opt`, `/etc/apt`) and prompts for your password. Running the whole script under `sudo` leaves root-owned files in your home and breaks later runs (see [Troubleshooting](#troubleshooting)). If `./install.sh` fails with `Permission denied` on a copy that lost the exec bit, use `bash install.sh`.

The script will:
1. Install system dependencies via apt
2. Install Neovim, Docker, and GitHub CLI
3. Set up Oh My Zsh with plugins and spaceship theme
4. Install and configure tmux with TPM and plugins
5. Create symlinks to all configs from this repo
6. Prompt for git identity (user.name, user.email)
7. Install all Neovim and tmux plugins

## What's Included

| Component | Source | Notes |
|-----------|--------|-------|
| `.zshrc` | `zsh/` | Oh My Zsh config with custom aliases and exports |
| `.tmux.conf` | `tmux/` | Catppuccin mocha theme, vim-tmux-navigator, plugins |
| `nvim/` | Entire LazyVim config | init.lua, plugins, lazy-lock.json (74 plugins pinned) |
| `.gitconfig` | `git/` | Includes gh auth, excludes user.name/email (set locally) |
| `git/ignore` | Global gitignore (`.config/git/ignore`) | Excludes Claude local settings |
| `claude/settings.json` | Claude Code config | Model (opus/xhigh, subagents on sonnet), plugins, hooks, deny list, statusline |
| `claude/CLAUDE.md` | `~/.claude/CLAUDE.md` | Imports `agents/AGENTS.md` + Claude-only notes |
| `agents/AGENTS.md` | Codex / OpenCode / Claude | Shared instructions (performance, security, git, design skills) |
| `codex/`, `opencode/`, `antigravity/` | `~/.codex`, `~/.config/opencode`, `~/.gemini/config` | Only when the component is selected or the tool is installed |
| `claude/hooks/jev-e.sh` | `~/.claude/hooks/` (directory link) | Runs only if jev-workflow is built (component `jev`) |
| `claude/rules/` | `~/.claude/rules/local` | Path-scoped C, Make and CMake rules (component `claudeskills`) |

## AI harnesses

One set of instructions, skills and MCPs for Claude Code, Codex, OpenCode and Antigravity CLI.

| Piece | Source of truth | How it gets installed |
|-------|-----------------|-----------------------|
| Instructions | `agents/AGENTS.md` | linked to `~/.codex/AGENTS.md`, `~/.config/opencode/AGENTS.md` and `~/.gemini/config/AGENTS.md`; imported by `claude/CLAUDE.md` (`@~/dotfiles/agents/AGENTS.md`) |
| Claude plugins | `enabledPlugins` + `extraKnownMarketplaces` in `claude/settings.json` | `install.sh` reconciles with `claude plugin list --json` (installs what's missing, warns about extras). A plugin declared `false` is installed but kept off at user scope, to be enabled per project. `make plugins-freeze` records versions in `claude/plugins.lock.json` |
| Skills | `~/.agents/skills` (canonical, read by Codex and OpenCode; Antigravity reads it through `~/.gemini/config/skills.json`, rendered with an absolute path) | `npx skills@<pinned> add ... -g`; shared skills get a link in `~/.claude/skills`. Skills Claude already gets from a plugin (impeccable, mattpocock, figma, typesafe) are installed for Codex/OpenCode/Antigravity only |
| `second-brain-sync` | `~/obsidian_vault/00_META/skills/second-brain-sync` | `~/.agents/skills/second-brain-sync` → vault, `~/.claude/skills/second-brain-sync` → `~/.agents/skills/...` |
| MCPs (Figma, Playwright, GitHub, rea) | Claude: plugins; Codex: `codex/config.base.toml`; OpenCode: `opencode/opencode.json`; Antigravity: `antigravity/mcp_config.base.json` (no GitHub) | GitHub MCP uses a PAT (`secrets/github-mcp.env`): the hosted server doesn't offer OAuth to these clients. Antigravity has no GitHub MCP: its docs don't say whether `mcp_config.json` expands env vars, and a literal token would land in a file on disk |
| REA reverse engineering (`rea` MCP + `reverse-engineer-anything` skill) | Claude: `claude mcp add -s user` in `install.sh`; Codex: `codex/config.base.toml`; OpenCode: `opencode/opencode.json`; Antigravity: `antigravity/mcp_config.base.json`; skill: `agents/skills/` | Pinned to `rea-agents@6.4.0`. The `hopper` component installs Hopper 6.4.2 demo (`/opt/hopper`), pinned by size + SHA-1, plus Xvfb deps; demo sessions last 30 min. Needs Ubuntu >= 24.04. ~170 tools: all exposed, no allowlist |
| Claude Code Router (`ccr` component) | `ccr/VERSION`, `ccr/install.sh`, `zsh/ccr.zsh` | Off by default. npm package pinned in `ccr/VERSION`, installed into `~/.local`. Providers, keys and routes live in CCR's own UI (SQLite), outside git. `ccrc` launches the `Claude Code` profile. See `ccr/README.md` |
| Obsidian (`obsidian` component) | `obsidian/install.sh`, `obsidian/VERSION`, `obsidian/SHA256` | Off by default (`./install.sh --with=obsidian`). amd64 AppImage in `~/.local/opt/obsidian` (no sudo), pinned by sha256; `make obsidian-update [VERSION=x.y.z]` rewrites the pin from the digest GitHub publishes. Creates the `~/.local/bin/obsidian` launcher and a desktop entry, and registers `~/obsidian_vault` (cloned by `install.sh`) in `~/.config/obsidian/obsidian.json` only when Obsidian has no config yet |
| Handy (`handy` component) | `handy/install.sh`, `handy/VERSION`, `handy/SHA256` | Off by default (`./install.sh --with=handy` or `make handy-install`). On WSL2, downloads `Handy_<version>_<arch>-setup.exe`, verifies sha256, and installs silently on Windows via `powershell.exe` (or pass `EXE=...`). On native Linux (or `--linux`), installs the pinned `.deb` via `sudo apt-get install -y` (or pass `DEB=...`). `make handy-update [VERSION=x.y.z]` rewrites the pins from GitHub releases |
| Antigravity CLI (`antigravity` component) | `antigravity/install.sh`, `antigravity/*.base.json`, `antigravity/skills.base.json`, `antigravity/render_config.sh` | Off by default. `agy` in `~/.local/bin`, sha512 checked against the upstream manifest. `agy` self-updates, so there is no version pin. Rules are linked into `~/.gemini/config`; `skills.json` (needs an absolute path), `mcp_config.json` and `settings.json` are rendered. See `antigravity/README.md` |
| Codex config | `codex/config.base.toml` (+ `codex/yolo.config.toml` profile) | rendered into `~/.codex/config.toml`, keeping machine-only keys such as `[projects.*]`. `make codex-drift` shows differences |
| OpenCode config | `opencode/opencode.json` | symlinked (OpenCode doesn't rewrite it). `OPENCODE_DISABLE_CLAUDE_CODE_SKILLS=1` in `.zshrc` avoids loading skills twice |

Components `codex`, `opencode`, `antigravity` and `harness2` are **off by default** (`./install.sh --with=codex,opencode,antigravity,harness2`); `codex` and `opencode` install from npm into `~/.local`, `antigravity` downloads a native binary into `~/.local/bin`, and all are skipped if already installed. Logins are manual: the install prints a checklist at the end.

Claude Code extras (all in `claude/`): `statusline.sh` (model, cwd, git branch/dirty, % context left), `hooks/` (compact suggestion after ~50 tool calls, opt-in format/typecheck on Stop, second-brain hints/reminder behind `SECOND_BRAIN_HOOKS=1`) and `contexts/` (session modes via the `claude-dev`, `claude-review`, `claude-research` aliases).

**Jev tools** (component `jev`, off by default): `./install.sh --harness-only --with=jev` clones (private repo) and builds [jev-workflow](https://github.com/FlavianMF/jev-workflow) in `~/projetos/agents/claude/jev-workflow` (override with `JEV_WORKFLOW_HOME`). `claude/hooks/jev-e.sh` is wired on `UserPromptSubmit` (timeout 2 s, `JEV_MODE_E=shadow` in `settings.json` `env`): in shadow mode it only appends a decision to `~/.local/state/jev-tools/log.jsonl` and prints nothing; it is a silent no-op without the build, without `TYPESAFE_API_KEY`, or when `JEV_TOOLS=0` / `JEV_TOOL_E=0` / the `DISABLED` marker is set.

**Deny lists** (same intent in the 4 harnesses): secrets reads (`~/.ssh`, `~/.aws`, `.env*`, `secrets/`), `curl | bash`, `ssh`/`scp`/`nc`, `rm -rf` (and variants), `sudo`, `chmod 777`. Claude: `permissions.deny`; OpenCode: `permission.bash`/`read`; Codex: sandbox + `codex/dotfiles.rules` (execpolicy, linked as `~/.codex/rules/dotfiles.rules`); Antigravity: `permissions.deny`/`ask` in `antigravity/settings.base.json`, merged into `~/.gemini/antigravity-cli/settings.json`.

Useful targets: `make harness`, `make harness-dry-run`, `make harness2-install`, `make harness2-update`, `make harness2-check`, `make plugins-freeze`, `make plugins-update`, `make codex-drift`, `make antigravity-config`, `make audit` (AgentShield, pinned, via npx) and `make lint`.

### Harness² (Google Research)

[Harness²](https://github.com/google-research/harness2) (Apache 2.0) is a recursive agent harnessing framework in an open world (component `harness2`, off by default: `./install.sh --with=harness2` or `make harness2-install`).
It is cloned into `~/projetos/agents/harness/harness2`, manages its virtualenv via `uv`, and links executables (`harness2`, `harness2-setup`, `harness2-check`, `harness2-demo`, `harness2-judge`, `harness2-report`, `harness2-bridge`) to `~/.local/bin`.
Configure credentials via `secrets/harness2.env` (template in `secrets/harness2.env.example`) and inspect with `make harness2-check`. See `harness2/README.md`.

> `claude plugin marketplace add` / `install` rewrite `~/.claude/settings.json`, which is this repo's file: they drop `autoUpdate: false` and flip declared-off plugins to `true`. `install.sh` puts both back; after any manual plugin command, check `git diff claude/settings.json`.

## What's NOT Included

These are intentionally excluded for security and machine-specific reasons:

- `.ssh/` — SSH keys (restore manually)
- `.docker/` — Docker credentials
- `.config/github-copilot/` — Copilot auth
- `.config/gh/hosts.yml` — GitHub auth tokens
- `.claude/.credentials.json` — Claude credentials
- `secrets/*.env` — API keys (only `secrets/*.env.example` is versioned; `.zshrc` sources every `secrets/*.env`)
- `~/.codex/auth.json`, OpenCode auth — harness logins
- `~/.local/share/nvim/` — Plugin installs (regenerated from `lazy-lock.json`)
- `.zsh_history`, `.bash_history` — Shell history
- All runtime/cache files

## Post-Installation

After running `install.sh`:

1. **Start a new shell or** `exec $SHELL` to reload configuration
2. **Restore SSH keys** to `~/.ssh/` manually
3. **Authenticate with GitHub**: `gh auth login`
4. **(Optional) Docker**: Run `newgrp docker` to avoid `sudo` for docker commands
5. **For zsh as default shell**: Script attempts `chsh -s $(which zsh)` (requires sudo)

## Git Identity

Git user name and email are stored in `~/.gitconfig.local` (not tracked in repo). The install script prompts for these values. To change later:

```bash
git config --global user.name "Your Name"
git config --global user.email "your.email@example.com"
```

## Symlink Strategy

All configs are symlinked from this repo to your home directory. This means:

- **Changes in `~/.zshrc` etc. directly modify the repo** — always test before pushing
- Use `git status` to see what changed
- Backup is created at `~/.dotfiles-backup/<timestamp>/` before first installation

## Customization

Edit config files in the repo directory and they'll take effect immediately (next shell/app reload). For example:

```bash
# Edit nvim config
$EDITOR ~/dotfiles/nvim/lua/config/options.lua

# Edit tmux
$EDITOR ~/dotfiles/tmux/.tmux.conf
```

Then commit and push to keep your setup in sync across machines.

## Troubleshooting

### `Permission denied` running install.sh
`chmod +x` rarely helps: the file is already executable in git. The usual cause is root-owned files in your home, left by an earlier `sudo ./install.sh`.

```bash
# 1. Find root-owned leftovers
find ~ -user root -not -path '*/.git/*' | head

# 2. Give them back to your user
sudo chown -R "$USER:$USER" ~/.local ~/.npm ~/.oh-my-zsh ~/.tmux ~/.cache \
  ~/.copilot ~/.dotfiles-backup ~/.gitconfig.local

# 3. Re-run as your normal user (no sudo)
cd ~/dotfiles && ./install.sh
```

Still failing? `bash -x ./install.sh 2>&1 | tail -20` shows the first `Permission denied` line and the path involved. Also make sure you run the checkout you expect (`/root/dotfiles` is not reachable by other users).

### Docker installation fails
On Ubuntu 24.04, the install script asks for your sudo password. Ensure your user has sudoers access, and run `./install.sh` as that user (not under `sudo`).

### Tmux plugins don't load
Run `prefix + I` inside tmux to install plugins manually (TPM should auto-install during setup).

### Neovim plugins missing
Inside nvim, run `:Lazy sync` to reinstall all plugins from `lazy-lock.json`.

### zsh doesn't use the config
Ensure symlink is correct: `readlink ~/.zshrc` should point to `<repo-path>/zsh/.zshrc`.

Start a fresh shell: `exec zsh`.

## System Requirements

- **OS**: Ubuntu 20.04 LTS or newer (uses `apt`)
- **Sudo access**: For system package installation and shell change

## Terminal Font

The zsh config expects **FiraCode Nerd Font Mono** for proper rendering of prompt symbols. Install it on your system or adjust `SPACESHIP_CHAR_SYMBOL` in `.zshrc`.

See `TERMINAL_FIX.md` for notes on terminal configuration. For a practical guide to tmux layouts, multi-pane workflows, and agent usage, see [TERMINAL_WORKFLOW.md](TERMINAL_WORKFLOW.md).
