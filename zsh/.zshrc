# If you come from bash you might have to change your $PATH.
# export PATH=$HOME/bin:$HOME/.local/bin:/usr/local/bin:$PATH

# Path to your Oh My Zsh installation.
export ZSH="$HOME/.oh-my-zsh"

# Set name of the theme to load --- if set to "random", it will
# load a random theme each time Oh My Zsh is loaded, in which case,
# to know which specific one was loaded, run: echo $RANDOM_THEME
# See https://github.com/ohmyzsh/ohmyzsh/wiki/Themes
ZSH_THEME="spaceship"

# Spaceship Prompt Configuration
# NOTA: Use FiraCode Nerd Font no seu terminal para melhor renderização dos símbolos
SPACESHIP_PROMPT_ORDER=(
  user
  dir
  host
  git
  hg
  exec_time
  line_sep
  jobs
  exit_code
  char
)

SPACESHIP_USER_SHOW=always
SPACESHIP_PROMPT_ADD_NEWLINE=false
SPACESHIP_CHAR_SYMBOL="❯"
SPACESHIP_CHAR_SUFFIX=" "
SPACESHIP_CHAR_COLOR="green"
SPACESHIP_GIT_BRANCH_COLOR="blue"
SPACESHIP_DIR_COLOR="cyan"

# Set list of themes to pick from when loading at random
# Setting this variable when ZSH_THEME=random will cause zsh to load
# a theme from this variable instead of looking in $ZSH/themes/
# If set to an empty array, this variable will have no effect.
# ZSH_THEME_RANDOM_CANDIDATES=( "robbyrussell" "agnoster" )

# Uncomment the following line to use case-sensitive completion.
# CASE_SENSITIVE="true"

# Uncomment the following line to use hyphen-insensitive completion.
# Case-sensitive completion must be off. _ and - will be interchangeable.
# HYPHEN_INSENSITIVE="true"

# Uncomment one of the following lines to change the auto-update behavior
# zstyle ':omz:update' mode disabled  # disable automatic updates
# zstyle ':omz:update' mode auto      # update automatically without asking
# zstyle ':omz:update' mode reminder  # just remind me to update when it's time

# Uncomment the following line to change how often to auto-update (in days).
# zstyle ':omz:update' frequency 13

# Uncomment the following line if pasting URLs and other text is messed up.
# DISABLE_MAGIC_FUNCTIONS="true"

# Uncomment the following line to disable colors in ls.
# DISABLE_LS_COLORS="true"

# Uncomment the following line to disable auto-setting terminal title.
# DISABLE_AUTO_TITLE="true"

# Uncomment the following line to enable command auto-correction.
# ENABLE_CORRECTION="true"

# Uncomment the following line to display red dots whilst waiting for completion.
# You can also set it to another string to have that shown instead of the default red dots.
# e.g. COMPLETION_WAITING_DOTS="%F{yellow}waiting...%f"
# Caution: this setting can cause issues with multiline prompts in zsh < 5.7.1 (see #5765)
# COMPLETION_WAITING_DOTS="true"

# Uncomment the following line if you want to disable marking untracked files
# under VCS as dirty. This makes repository status check for large repositories
# much, much faster.
# DISABLE_UNTRACKED_FILES_DIRTY="true"

# Uncomment the following line if you want to change the command execution time
# stamp shown in the history command output.
# You can set one of the optional three formats:
# "mm/dd/yyyy"|"dd.mm.yyyy"|"yyyy-mm-dd"
# or set a custom format using the strftime function format specifications,
# see 'man strftime' for details.
# HIST_STAMPS="mm/dd/yyyy"

# Would you like to use another custom folder than $ZSH/custom?
# ZSH_CUSTOM=/path/to/new-custom-folder

# Which plugins would you like to load?
# Standard plugins can be found in $ZSH/plugins/
# Custom plugins may be added to $ZSH_CUSTOM/plugins/
# Example format: plugins=(rails git textmate ruby lighthouse)
# Add wisely, as too many plugins slow down shell startup.
plugins=(
	git
	zsh-syntax-highlighting
	zsh-autosuggestions
)

source $ZSH/oh-my-zsh.sh

# User configuration

# export MANPATH="/usr/local/man:$MANPATH"

# You may need to manually set your language environment
# export LANG=en_US.UTF-8

# Preferred editor for local and remote sessions
# if [[ -n $SSH_CONNECTION ]]; then
#   export EDITOR='vim'
# else
#   export EDITOR='nvim'
# fi

# Compilation flags
# export ARCHFLAGS="-arch $(uname -m)"

# Set personal aliases, overriding those provided by Oh My Zsh libs,
# plugins, and themes. Aliases can be placed here, though Oh My Zsh
# users are encouraged to define aliases within a top-level file in
# the $ZSH_CUSTOM folder, with .zsh extension. Examples:
# - $ZSH_CUSTOM/aliases.zsh
# - $ZSH_CUSTOM/macos.zsh
# For a full list of active aliases, run `alias`.
#
# Example aliases
# alias zshconfig="mate ~/.zshrc"
# alias ohmyzsh="mate ~/.oh-my-zsh"



# Development Tools
export EDITOR='nvim'
export VISUAL='nvim'

# Paths
export PATH="$PATH:/opt/nvim-linux-x86_64/bin"
export PATH="$HOME/.local/bin:$PATH"
export PATH="$PATH:$HOME/.cargo/bin"
[[ -d /usr/lib/wsl/lib ]] && export PATH="/usr/lib/wsl/lib:$PATH"
[[ -d /usr/local/cuda/bin ]] && export PATH="/usr/local/cuda/bin:$PATH"
if [[ -z "${HERDR_APP_HOME:-}" ]]; then
  for _herdr_app_dir in /mnt/c/Users/*/.config/herdr-app(N/); do
    export HERDR_APP_HOME="$_herdr_app_dir"
    break
  done
  unset _herdr_app_dir
fi

# Local secrets (gitignored, per-machine — see dotfiles/secrets/)
for _secret_env in "$HOME/dotfiles/secrets/"*.env(N); do
  source "$_secret_env"
done
unset _secret_env

# AI harnesses (Claude Code / Codex / OpenCode) — ver dotfiles/agents/AGENTS.md
# OpenCode lê skills de ~/.agents/skills; sem isto leria também ~/.claude/skills
# (que só tem links para ~/.agents/skills) e carregaria cada skill em dobro.
export OPENCODE_DISABLE_CLAUDE_CODE_SKILLS=1
# Modos de sessão do Claude Code (contexto extra no system prompt)
alias claude-dev='claude --append-system-prompt-file "$HOME/dotfiles/claude/contexts/dev.md"'
alias claude-review='claude --append-system-prompt-file "$HOME/dotfiles/claude/contexts/review.md"'
alias claude-research='claude --append-system-prompt-file "$HOME/dotfiles/claude/contexts/research.md"'

# ECC automático em projetos web/C/Node backend (função claude); ver zsh/ecc-auto.zsh
[[ -r "$HOME/dotfiles/zsh/ecc-auto.zsh" ]] && source "$HOME/dotfiles/zsh/ecc-auto.zsh"

# Multi-contas Claude Code (cswitch, claude @perfil, cswap); ver zsh/claude-accounts.zsh
[[ -r "$HOME/dotfiles/zsh/claude-accounts.zsh" ]] && source "$HOME/dotfiles/zsh/claude-accounts.zsh"

# ccrc: Claude Code pelo Claude Code Router (componente opcional ccr); ver zsh/ccr.zsh
[[ -r "$HOME/dotfiles/zsh/ccr.zsh" ]] && source "$HOME/dotfiles/zsh/ccr.zsh"

# Teclado ABNT2 no WSLg (apps X11); ver zsh/wsl-keyboard.zsh
[[ -r "$HOME/dotfiles/zsh/wsl-keyboard.zsh" ]] && source "$HOME/dotfiles/zsh/wsl-keyboard.zsh"

# URL do Ollama do Windows para o opencode/Traycer; ver zsh/ollama.zsh
[[ -r "$HOME/dotfiles/zsh/ollama.zsh" ]] && source "$HOME/dotfiles/zsh/ollama.zsh"

# Helpers de LLM local (RTX 5050 / llama.cpp); ver zsh/llm-blackwell.zsh
[[ -r "$HOME/dotfiles/zsh/llm-blackwell.zsh" ]] && source "$HOME/dotfiles/zsh/llm-blackwell.zsh"

# Harness² (Recursive Agent Harnessing); ver zsh/harness2.zsh
[[ -r "$HOME/dotfiles/zsh/harness2.zsh" ]] && source "$HOME/dotfiles/zsh/harness2.zsh"

# Aliases
alias vim='nvim'
alias vi='nvim'
alias sudo='sudo '

# Terminal with FiraCode Nerd Font
alias zutty-fira='zutty --font "FiraCode Nerd Font Mono" --font-size 11'

export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

# ESP-IDF / EIM (Espressif) — activate on demand: run `get_idf` before working on ESP32 projects
get_idf() {
    local script
    script=$(command ls "$HOME"/.espressif/tools/activate_idf_*.sh 2>/dev/null | head -n1)
    if [[ -n "$script" ]]; then
        \. "$script"
    else
        echo "No ESP-IDF activation script found in ~/.espressif/tools/. Run 'eim install --config eim_config-linux.toml' first." >&2
    fi
}

# >>> ESP-IDF EIM PATH >>>
# Added by ESP-IDF extension so the EIM CLI can be launched directly.
case ":$PATH:" in
  *:"/usr/bin":*) ;;
  *) export PATH="/usr/bin:$PATH" ;;
esac
# <<< ESP-IDF EIM PATH <<<
#
if command -v yazi &> /dev/null; then
    function y() {
        local tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
        yazi "$@" --cwd-file="$tmp"
        if cwd="$(cat -- "$tmp")" && [ -n "$cwd" ] && [ "$cwd" != "$PWD" ]; then
            builtin cd -- "$cwd"
        fi
        rm -f -- "$tmp"
    }
fi

export PATH="$PATH:/home/flv/bin"

[ -x /home/linuxbrew/.linuxbrew/bin/brew ] && eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"

# pnpm
export PNPM_HOME="$HOME/.local/share/pnpm"
case ":$PATH:" in
  *":$PNPM_HOME:"*) ;;
  *) export PATH="$PNPM_HOME:$PATH" ;;
esac
# pnpm end

# opencode
export PATH=/home/flv/.opencode/bin:$PATH
export DEPLOY_LOCAL_BACKUP_RECIPIENT=E52D565998C3E5D0153A9CDEF3D9C274ED30B8AD

# bun completions
[ -s "/home/flv/.bun/_bun" ] && source "/home/flv/.bun/_bun"

# bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"
