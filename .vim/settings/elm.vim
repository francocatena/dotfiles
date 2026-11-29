let g:elm_format_autosave = 1
let g:elm_setup_keybindings = 0

augroup elm_settings
  autocmd!
  autocmd FileType elm setlocal tabstop=4 shiftwidth=4 softtabstop=0
augroup END
