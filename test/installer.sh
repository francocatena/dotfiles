#!/bin/sh
# Tests for the dotfiles script, on a copy of this repository, with git and
# chsh stood in for

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

copy=$home/.dotfiles
# New files too, so a change can be tested before it is committed
tracked=$(git ls-files --cached --others --exclude-standard)

mkdir -p "$copy/.git"
# Submodules are listed as directories: only their name
printf '%s\n' "$tracked" | tar -c -n -T - -f - 2> /dev/null | tar -x -f - -C "$copy"

stub git <<'SH'
echo "$@" >> "$HOME/calls"
[ ! -e "$HOME/offline" ] || { echo 'no network'; exit 1; }
[ "$1" != clone ] || { mkdir -p "$3" && touch "$3/oh-my-zsh.sh"; }
SH

stub chsh <<'SH'
echo "chsh $*" >> "$HOME/calls"
SH

export SHELL=/bin/zsh

# dotfiles ANSWERS ACTION
dotfiles() { printf '%b' "$1" | "$copy/dotfiles" "$2" 2>&1; }

# Start over with an empty home
reset() {
  find "$home" -mindepth 1 -maxdepth 1 ! -name .dotfiles ! -name stubs -exec rm -rf {} +
}

linked() { [ -L "$home/$1" ] && [ "$copy/${2:-$1}" -ef "$home/$1" ] && echo yes; }

# A new box: oh-my-zsh and ssh are asked for

reset
output=$(dotfiles 'y\ny\n' install)
expect_text 0 "$?" 'an install ends well'
expect_match '*Installed, open a new terminal*' "$output" 'and says so'
expect_match '*clone https://github.com/ohmyzsh/ohmyzsh.git*submodule update --init*' \
  "$(cat "$home/calls")" 'oh-my-zsh and the submodules'

for file in .zshrc .tmux .tmux.conf .vim .gitconfig .config/ghostty .oh-my-zsh/custom/plugins/fcatena; do
  expect_text yes "$(linked "$file")" "$file is linked"
done
expect_text yes "$(linked .claude/settings.json claude/settings.json)" 'under another name'

# Everything these directories hold has its place in the home, so nothing new
# is left out of the list
for file in $(printf '%s\n' "$tracked" | grep -e '^\.config/' -e '^claude/'); do
  expect_text yes "$([ "$file" -ef "$home/$file" ] || [ "$copy/$file" -ef "$home/${file#claude/}" ] ||
    [ "$copy/$file" -ef "$home/$file" ] || [ "$copy/$file" -ef "$home/.$file" ] && echo yes)" "$file is in the home"
done

for file in .git .gitignore .gitmodules .github; do
  expect_text no "$([ -e "$home/$file" ] || echo no)" "$file is not linked"
done

for file in .config .claude .oh-my-zsh .config/opencode; do
  expect_text no "$([ -L "$home/$file" ] || echo no)" "$file stays yours"
done

broken=$(find "$home" -path "$copy" -prune -o -type l ! -exec test -e {} \; -print)
expect_text '' "$broken" 'no broken links'

# Its temporary file cannot be guessed, nor made for it beforehand
# shellcheck disable=SC2016
expect_text 1 "$(grep -c '^scratch=$(mktemp) || exit 1$' "$copy/dotfiles")" 'a temporary file of its own'
stub mktemp <<'SH2'
exit 1
SH2
expect_text 1 "$(dotfiles '' install > /dev/null; echo $?)" 'without one it stops'
rm "$home/stubs/mktemp"

# Again: nothing to ask nor to do

output=$(dotfiles '' install)
expect_match '*already linked*already included*' "$output" 'installed twice'
expect_match '*found ~/.oh-my-zsh*already using zsh*' "$output" 'nothing to install'
expect_text 1 "$(grep -c '^Include' "$home/.ssh/config")" 'ssh included once'

# What git runs before a push

hook=$copy/.git/hooks/pre-push
hooked() { [ ! -L "$hook" ] && [ -x "$hook" ] && cmp -s "$copy/hooks/installed-pre-push" "$hook" && echo yes; }
expect_text yes "$(hooked)" 'the push check is installed'
expect_match '*Push check*already installed*' "$output" 'once'
rm "$hook"; echo mine > "$hook"
expect_match '*overwrite */.git/hooks/pre-push?*skipped*' "$(dotfiles 'n\n' install)" 'one of yours is asked for'
expect_text mine "$(cat "$hook")" 'and stays'
dotfiles 'y\n' install > /dev/null
expect_text yes "$(hooked)" 'or is replaced'
rm "$hook"; ln -s ../../hooks/pre-push "$hook"
dotfiles 'y\n' install > /dev/null
expect_text yes "$(hooked)" 'also a link'
expect_match '#!/bin/sh*for each push*' "$(sed 's/before each/for each/' "$copy/hooks/pre-push")" 'without writing where it points to'

# Files of yours in the way

mine() {
  reset
  mkdir "$home/.oh-my-zsh"
  for file in .gemrc .inputrc .irbrc; do echo mine > "$home/$file"; done
}

contents() {
  for file in .gemrc .inputrc .irbrc; do
    if [ -L "$home/$file" ]; then printf 'linked '; else printf '%s ' "$(cat "$home/$file")"; fi
  done
}

mine; dotfiles 'n\n\ny\nn\n' install > /dev/null
expect_text 'mine mine linked ' "$(contents)" 'no, the default, yes'
mine; dotfiles 'a\nn\n' install > /dev/null
expect_text 'linked linked linked ' "$(contents)" 'all'
mine; output=$(dotfiles 'y\nq\n' install)
expect_text 'linked mine mine ' "$(contents)" 'quit'
expect_match '*Stopped' "$output" 'and says so'
mine; dotfiles '' install > /dev/null
expect_text 'mine mine mine ' "$(contents)" 'nobody to answer'

# oh-my-zsh turned down: its directory is not made, or it could not be
# installed later

reset; dotfiles 'n\nn\n' install > /dev/null
expect_text no "$([ -e "$home/.oh-my-zsh" ] || echo no)" 'no oh-my-zsh'
expect_text no "$([ -e "$home/.ssh/config" ] || echo no)" 'nor ssh options'

# ssh, with a configuration of yours that is itself a link

reset; mkdir "$home/.oh-my-zsh" "$home/.ssh" "$home/private"
echo 'Host example' > "$home/private/config"
ln -s "$home/private/config" "$home/.ssh/config"
dotfiles 'y\n' install > /dev/null
expect_text 'Include ~/.config/ssh/config  Host example' \
  "$(paste -s -d ' ' "$home/private/config")" 'ssh options go first'
expect_text yes "$([ -L "$home/.ssh/config" ] && echo yes)" 'and the link stays'
# shellcheck disable=SC2012
expect_match '-rw-------*' "$(ls -l "$home/private/config")" 'readable only by you'

# The shell

reset; mkdir "$home/.oh-my-zsh"
SHELL=/bin/bash dotfiles 'y\nn\n' install > /dev/null
expect_match "*chsh -s */zsh*" "$(cat "$home/calls")" 'switches to zsh'

# Updates

reset; mkdir -p "$home/.oh-my-zsh/.git"
output=$(dotfiles 'n\n' update)
expect_text 0 "$?" 'an update ends well'
expect_text "-C $home/.dotfiles pull
-C $home/.oh-my-zsh pull
submodule update --init
submodule update --remote" "$(cat "$home/calls")" 'what it updates'

touch "$home/offline"
output=$(dotfiles 'n\n' update)
expect_text 1 "$?" 'an update without network'
expect_match '*Finished with 4 error(s)' "$output" 'counts the errors'

expect_match 'usage: *' "$(dotfiles '' nothing)" 'usage'

# Piped from GitHub into sh: it runs the copy, its questions from the terminal

reset
cat > "$home/piped" <<SH
cd "$home" && sh < "$copy/dotfiles" > "$home/output" 2>&1
SH
tmux_ -f /dev/null new-session -d "sh '$home/piped'"
sleep 1
tmux_ send-keys n Enter n Enter n Enter
installed() { grep -c 'Installed, open a new terminal' "$home/output"; }
expect_soon 1 'piped into sh' installed

report
