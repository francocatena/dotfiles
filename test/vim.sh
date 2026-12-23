#!/bin/sh
# Tests for .vim, in a Vim of its own: the checks are in vim.vim

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

ln -s "$root/.vim" "$home/.vim"

# Not compatible, as with a vimrc found by itself. No swap, undo nor viminfo files: they would go to the repository's .vim
vim_() { vim -N -u .vim/vimrc -i NONE -n -es "$@" < /dev/null 2>&1; }

# The plugins, and hlyank in an older Vim, may not be there
expect_text '' "$(vim_ -c 'qall!' | tr -d '\r' | grep '^E[0-9]*:' | grep -v '^E919')" 'starts without errors'

export VIM_TEST_OUTPUT="$home/output"
vim_ -S test/vim.vim > /dev/null
expect_text ok "$(cat "$home/output")" 'the settings'

report
