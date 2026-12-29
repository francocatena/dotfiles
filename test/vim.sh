#!/bin/sh
# Tests for .vim, in a Vim of its own: the checks are in vim.vim

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

ln -s "$root/.vim" "$home/.vim"

# What ALE runs on an Elixir file once its folder is trusted. The real ones
# would still be starting when Vim quits, and leave an erl_crash.dump
for program in elixir mix; do stub "$program" < /dev/null; done

# Not compatible, as with a vimrc found by itself. No swap, undo nor viminfo files: they would go to the repository's .vim
vim_() { vim -N -u .vim/vimrc -i NONE -n -es "$@" < /dev/null 2>&1; }

expect_text '' "$(vim_ -c 'qall!' | tr -d '\r' | grep '^E[0-9]*:')" 'starts without errors'

export VIM_TEST_OUTPUT="$home/output"
vim_ -S test/vim.vim > /dev/null
expect_text ok "$(cat "$home/output")" 'the settings'

report
