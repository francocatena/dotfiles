let g:rustfmt_autosave = 1

augroup rust_settings
  autocmd!
  autocmd FileType wit setlocal shiftwidth=4 softtabstop=4 expandtab
augroup END
