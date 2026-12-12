# PATH changes live here: on macOS /etc/zprofile runs path_helper after
# .zshenv, demoting anything added to PATH there.

# Keep PATH free of duplicates (nested login shells, tmux)
typeset -U path PATH

# The following lines were added by Docker Desktop to add commands to your PATH.
export PATH="$PATH:/Users/franco/.docker/bin"
# End of Docker Desktop section.

if [ -x /opt/homebrew/bin/brew ]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
fi

export PATH="/usr/local/bin:$PATH"
export PATH="/opt/homebrew/opt/postgresql@19/bin:$PATH"

# Allow npm binaries to be avaliable on user's path
# See: https://wiki.archlinux.org/index.php/Node.js_#Allow_user-wide_installations
export PATH="$HOME/.node_modules/bin:$PATH"

# Commands of these dot files (word, ...)
export PATH="$HOME/.dotfiles/bin:$PATH"

# Unity CLI
if [ -f "$HOME/.unity/env" ]; then . "$HOME/.unity/env"; fi

# Android
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
