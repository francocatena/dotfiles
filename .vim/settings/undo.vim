" Maintain undo history between sessions
set undofile
set undodir=~/.vim/undodir

" It keeps the text of every file edited, also what was deleted: only for you
call setfperm(expand('~/.vim/undodir'), 'rwx------')

" And none for secrets and temporary files
augroup undo_settings
  autocmd!
  autocmd BufReadPre,BufNewFile,BufWritePre
        \ .env*,*.env,*.key,*.pem,*credential*,*secret*,*/secrets/*,/tmp/*,/private/tmp/*,/var/folders/*,/private/var/folders/*
        \ setlocal noundofile
augroup END
