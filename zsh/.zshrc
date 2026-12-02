# Sets up the interactive shell, tool discovery and the terminal color palette.
# Path to your Oh My Zsh installation.
export ZSH="$HOME/.oh-my-zsh"

# Set name of the theme to load --- if set to "random", it will
# load a random theme each time Oh My Zsh is loaded, in which case,
# to know which specific one was loaded, run: echo $RANDOM_THEME
# See https://github.com/ohmyzsh/ohmyzsh/wiki/Themes
ZSH_THEME=""

# Uncomment the following line to use case-sensitive completion.
CASE_SENSITIVE="true"

# Uncomment the following line to use hyphen-insensitive completion.
# Case-sensitive completion must be off. _ and - will be interchangeable.
# HYPHEN_INSENSITIVE="true"

# Uncomment one of the following lines to change the auto-update behavior
# zstyle ':omz:update' mode disabled  # disable automatic updates
zstyle ':omz:update' mode auto      # update automatically without asking
# zstyle ':omz:update' mode reminder  # just remind me to update when it's time

# Uncomment the following line to change how often to auto-update (in days).
zstyle ':omz:update' frequency 7

# Uncomment the following line if pasting URLs and other text is messed up.
# DISABLE_MAGIC_FUNCTIONS="true"

# Uncomment the following line to disable auto-setting terminal title.
# DISABLE_AUTO_TITLE="true"

# Uncomment the following line to enable command auto-correction.
ENABLE_CORRECTION="true"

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
HIST_STAMPS="%Y-%m-%d %H:%M:%S"

# Which plugins would you like to load?
# Standard plugins can be found in $ZSH/plugins/
# Custom plugins may be added to $ZSH_CUSTOM/plugins/
# Example format: plugins=(rails git textmate ruby lighthouse)
# Add wisely, as too many plugins slow down shell startup.
plugins=(git fzf zsh-interactive-cd colored-man-pages command-not-found zsh-completions zsh-autosuggestions)

export FZF_DEFAULT_OPTS="\
  --color=bg:#282828,fg:#ebdbb2,hl:#fb4934 \
  --color=bg+:#3c3836,fg+:#fbf1c7,hl+:#fb4934 \
  --color=info:#83a598,prompt:#fb4934,pointer:#fe8019 \
  --color=marker:#b8bb26,spinner:#fabd2f,header:#a89984"

source $ZSH/oh-my-zsh.sh

ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=#928374"
ZSH_THEME_GIT_PROMPT_PREFIX="%F{#928374}git:%f%F{#fe8019}"
ZSH_THEME_GIT_PROMPT_SUFFIX="%f "
ZSH_THEME_GIT_PROMPT_DIRTY="%F{#fb4934}*%f"
ZSH_THEME_GIT_PROMPT_CLEAN=""
PROMPT=$'%F{#b8bb26}%n@%m%f %F{#fb4934}%~%f %F{#928374}%D{%H:%M:%S}%f $(git_prompt_info)\n%F{#fb4934}❯%f '

# User configuration

# export MANPATH="/usr/local/man:$MANPATH"

# You may need to manually set your language environment
export LANG=en_US.UTF-8

# Preferred editor for local and remote sessions
if [[ -n $SSH_CONNECTION ]]; then
  export EDITOR='vi'
else
  export EDITOR='codium --wait'
fi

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

# Sourcing ENV configuration into the shell session
if [[ -f "$HOME/.local/bin/env" ]]; then
  . "$HOME/.local/bin/env"
fi

# Homebrew keeps rustup keg-only; expose its proxies and Cargo-installed tools.
typeset -U path
if [[ -n ${HOMEBREW_PREFIX:-} && -d "$HOMEBREW_PREFIX/opt/rustup/bin" ]]; then
  path=("$HOMEBREW_PREFIX/opt/rustup/bin" $path)
elif [[ -d /opt/homebrew/opt/rustup/bin ]]; then
  path=(/opt/homebrew/opt/rustup/bin $path)
elif [[ -d /usr/local/opt/rustup/bin ]]; then
  path=(/usr/local/opt/rustup/bin $path)
fi
path+=("${CARGO_HOME:-$HOME/.cargo}/bin")
export PATH

# Activating MISE at the start of the zsh session
if command -v mise >/dev/null 2>&1; then
  eval "$(mise activate zsh)"
fi

# Keep a stray Ctrl-d from exiting the shell.
setopt IGNORE_EOF

# One-line stamp; skip panes too narrow to hold "m config".
if [[ -o interactive && ${COLUMNS:-80} -ge 9 ]]; then
  printf '\033[38;2;251;73;52mm config\033[0m\n'
fi

