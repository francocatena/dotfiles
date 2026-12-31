ZSH=$HOME/.oh-my-zsh
ZSH_THEME='robbyrussell'

COMPLETION_WAITING_DOTS='true'

DISABLE_AUTO_UPDATE='true'
DISABLE_UNTRACKED_FILES_DIRTY='true'

ZSH_TMUX_AUTOSTART='true'

plugins=(
  fcatena
  archlinux
  aws
  brew
  bundler
  docker
  docker-compose
  gcloud
  gem
  git
  kubectl
  mise
  mix
  npm
  opentofu
  rails
  timer
  tmux
  zsh-autosuggestions
)

# macOS runs its own ssh-agent, and ssh keeps passphrases in the Keychain
[[ $(uname) == Linux ]] && plugins+=(ssh-agent)
# One that runs already, such as this machine's forwarded over ssh, is used
zstyle ':omz:plugins:ssh-agent' honor-existing yes

source $ZSH/oh-my-zsh.sh

# The brew plugin's goes through bu, which the bundler plugin takes for its own
alias bubu='brew update && brew upgrade'
