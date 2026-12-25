augroup elixir_settings
  autocmd!
  " The project's options are code (.formatter.exs, mix.exs), so away from it
  " until you trust it: see trust.vim
  autocmd FileType,BufEnter * if &filetype ==# 'elixir' |
        \ let &l:formatprg = (Trusted() ? '' : 'cd / && ') . 'mix format -' | endif

  " TODO: check if this is still needed once in a while
  autocmd BufRead,BufNewFile *.eex,*.heex,*.leex,*.sface,*.lexs set filetype=eelixir
augroup END
