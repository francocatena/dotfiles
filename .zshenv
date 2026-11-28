# Enable iex history
export ERL_AFLAGS="-kernel shell_history enabled"

# User-wide npm installations (PATH entry lives in .zprofile)
export npm_config_prefix=~/.node_modules

# K8s config files
export KUBECONFIG=KUBECONFIG:$HOME/.kube/config:$HOME/.kube/configs/teiqui-aws-kubeconfig.yaml

# Helm config
export HELM_TLS_ENABLE="true"
export HELM_TLS_HOSTNAME="localhost"

# ZSH autosuggestions config
export ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=10"

# Android
export JAVA_HOME=/opt/homebrew/opt/openjdk@21
export ANDROID_HOME=$HOME/Library/Android/sdk

# Sensitive variables go here
if [ -f ~/.env ]; then
  source ~/.env
fi
