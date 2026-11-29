set autoread

augroup refresh_settings
  autocmd!
  autocmd FocusGained,BufEnter * :silent! !
augroup END
