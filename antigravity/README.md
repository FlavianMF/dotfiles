# Antigravity CLI (`agy`)

Google's terminal agent. Optional component, off by default.

## Install

```bash
make antigravity-install            # or ./install.sh --harness-only --with=antigravity
make antigravity-config             # reapply MCPs and permissions
```

`antigravity/install.sh` does what the upstream `curl ... | bash` installer does: read the
platform manifest, check the sha512, extract, copy `agy` to `~/.local/bin`. It skips the final
`agy install` step. That step appends a PATH export to `~/.zshrc` and `~/.bashrc`, and
`~/.zshrc` here is a symlink into this repo. `~/.local/bin` is already on `PATH` in `zsh/.zshrc`.

`agy` updates itself in the background, so the manifest version is not a pin. The install
only checks that the download matches what the manifest says.

## What goes where

| Piece | Source | Target | How |
|-------|--------|--------|-----|
| Instructions | `agents/AGENTS.md` | `~/.gemini/config/AGENTS.md` | link |
| Skills | `antigravity/skills.base.json` | `~/.gemini/config/skills.json` | render; points at `$HOME/.agents/skills` (agy rejects `~`) |
| MCPs | `antigravity/mcp_config.base.json` | `~/.gemini/config/mcp_config.json` | merge (`agy mcp add` rewrites it) |
| Hooks | `antigravity/hooks.base.json` | `~/.gemini/config/hooks.json` | render; `@REPO@` becomes the repo root |
| Permissions | `antigravity/settings.base.json` | `~/.gemini/antigravity-cli/settings.json` | merge (agy persists grants there) |

`render_config.sh` keeps keys that exist only on the machine and unions the
`permissions.deny`/`ask`/`allow` arrays. It never removes a rule, so delete retired ones by hand.

## Second brain and quality hooks

Five second-brain hooks and one optional format/typecheck hook run from `antigravity/hooks/`:

- `second-brain-session-start.sh` (`SessionStart`) injects the vault notes for the repo of
  `workspacePaths[0]` and alerts on maintenance/sync/budget failures. It prints `{"injectSteps":[...]}`, or `{}` when there is no output.
- `second-brain-prompt-hint.sh` (`PreInvocation`) wraps `prompt_hint.sh` with per-turn deduplication
  on `(initialNumSteps, sha256(lastUserInput))` in `~/.local/state/second-brain/agy/<conversationId>.prompt`.
  Defaults to `SECOND_BRAIN_PROMPT_HINT=active` (set `0`, `off`, or `shadow` in shell env to override).
- `second-brain-count.sh` (`PostToolUse`) counts the session's writes in
  `~/.local/state/second-brain/agy/<conversationId>.state`. It stores one letter per event, never
  the command. A write is an edit tool or a `run_command` that matches the Claude hook's regex.
  A `run_command` with `vault_sync.py`, `sb.py sync` or `sb.py candidate add` marks the session as synced.
- `second-brain-note-opened.sh` (`PostToolUse`) updates note-open tracking.
- `second-brain-observe.sh` (`PostToolUse` and `Stop` with `stop`) logs tool call metadata via
  `sb.py observe record` (mapping `read_file`/`view_file` to `Read`) and runs `sb.py observe summarize` on stop.
- `second-brain-stop.sh` (`Stop`) reminds you once per session to queue candidates. It acts only
  on a normal end (`terminationReason` is `NO_TOOL_CALL`), with at least `SECOND_BRAIN_MIN_EDITS`
  writes (default 5) and no sync. It prints `{"decision":"continue","reason":...}`, so `agy` answers
  the reminder before it stops. It deletes state files older than 7 days.
- `format-typecheck.sh` (`Stop`) runs project format/typecheck commands when `CLAUDE_FORMAT_TYPECHECK=1`
  is set in the environment or `.claude/settings.local.json`. Off by default.

## Cockpit title hook

`cockpit-title.sh` (`SessionStart` and `Stop`) gives the agent its conversation title in the cockpit's
`Agents` list, in the Herdr app. The cockpit names only what a plugin reports, and `agy` has none. The
hook reads the title from `~/.gemini/antigravity-cli/conversation_summaries.db` (read-only) and writes it as
`task` into the hub's `agents` document with `cockpit store patch agents`, under `app:<machine>/<terminal>`
(`HC_TERMINAL_ID` plus the machine `herdr-app ls` reports). The title appears after the first answer, so a
new conversation shows its number until the first `Stop`. The hook prints `{}` and always exits 0.
`COCKPIT_AGY_NAMES=0` turns it off.

The hooks run by default, because `agy` has no `env` block in its settings. Set
`SECOND_BRAIN_HOOKS=0` in your shell to turn all of them off (or `SB_OBSERVE=0` for `second-brain-observe.sh`).

Run `make antigravity-config` from the main checkout. The rendered `hooks.json` holds absolute
paths into the checkout that ran it. A deleted worktree breaks those paths. The render warns on stderr when the checkout is a
linked worktree or when a rendered command is not executable. The warning does not fail the render.

Out of scope: parsing `transcriptPath` in Stop. `agy` has no stable transcript format, so the
Stop hook counts through `second-brain-count.sh` and never parses `transcriptPath`.

## Differences from the other harnesses

- **No GitHub MCP.** The docs don't say whether `mcp_config.json` expands `${VAR}`, and
  `agy mcp add --header` writes the literal token to disk. To add it anyway:
  `agy mcp add --header "Authorization: Bearer <PAT>" github https://api.githubcopilot.com/mcp/`.
- **No agent files.** agy rejects markdown agents, so ECC agents are not linked.
- **No Claude plugins.** agy gets the same skills Codex and OpenCode get.
- **Deny list.** Native `permissions.deny` rules (`action(target)` grammar, deny beats ask beats
  allow). Paths in `read_file`/`write_file` rules must be absolute (`@HOME@/...`) because the `agy`
  terminal sandbox (`exebox`) rejects relative paths (`non-absolute file path`, e.g. `read_file(.env)`)
  and globs (`globs not supported`), and already blocks `.env` inside the sandbox by default.
  `curl`/`wget` are `ask` rules; the pipe-to-shell deny is a best-effort regex.
- **Figma OAuth.** Authenticate under Customizations in `agy`.
- **Rule size.** agy truncates each rules file at 24 KB. `agents/AGENTS.md` is about 7 KB.

## Not verified

The regex deny rule may not match `curl x | bash`. Run `/permissions` in `agy` to check.

`skills.json` once held `~/.agents/skills`. agy logged `must be an absolute path` and `/skills`
listed only the built-in skills. `render_config.sh` now writes the absolute path and replaces
the old symlink. After the fix, `agy -p` listed 60 skills, including the symlinked ones
(`second-brain-sync`, `search-first`, `eval-harness`), so agy follows the symlinks.
