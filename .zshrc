ZSH=$HOME/.oh-my-zsh
ZSH_THEME='robbyrussell'

COMPLETION_WAITING_DOTS='true'

DISABLE_AUTO_UPDATE='true'
DISABLE_UNTRACKED_FILES_DIRTY='true'

UNBUNDLED_COMMANDS=(knife)

[[ `tput colors` == '256' ]] || TERM=screen-256color
ZSH_TMUX_AUTOSTART='true'

# Better Docker completion, remove once in a while to check if it's fixed
zstyle ':omz:plugins:docker' legacy-completion yes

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
  yarn
  zsh-autosuggestions
)

source $ZSH/oh-my-zsh.sh
