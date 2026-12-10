ZSH=$HOME/.oh-my-zsh
ZSH_THEME='robbyrussell'

COMPLETION_WAITING_DOTS='true'

DISABLE_AUTO_UPDATE='true'
DISABLE_UNTRACKED_FILES_DIRTY='true'

[[ `tput colors` == '256' ]] || TERM=screen-256color
ZSH_TMUX_AUTOSTART='true'

plugins=(
  fcatena
  archlinux
  aws
  brew
  bundler
  docker
  docker-compose
  dotenv
  gcloud
  gem
  git
  kubectl
  mise
  mix
  npm
  opentofu
  rails
  ssh-agent
  terraform
  timer
  tmux
  zsh-autosuggestions
)

source $ZSH/oh-my-zsh.sh
