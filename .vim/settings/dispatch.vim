augroup dispatch_settings
  autocmd!
  autocmd FileType elixir let b:dispatch = 'elixir %'
  autocmd FileType ruby let b:dispatch = 'ruby %'
augroup END
