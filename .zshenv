# Enable iex history
export ERL_AFLAGS="-kernel shell_history enabled"

# User-wide npm installations (PATH entry lives in .zprofile)
export npm_config_prefix=~/.node_modules

# Android
export ANDROID_HOME=$HOME/Library/Android/sdk

# Sensitive variables go here
if [ -f ~/.env ]; then
  source ~/.env
fi
