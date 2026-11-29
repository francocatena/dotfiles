augroup elixir_settings
  autocmd!
  autocmd FileType elixir setlocal formatprg=mix\ format\ -

  " TODO: check if this is still needed once in a while
  autocmd BufRead,BufNewFile *.eex,*.heex,*.leex,*.sface,*.lexs set filetype=eelixir
augroup END
