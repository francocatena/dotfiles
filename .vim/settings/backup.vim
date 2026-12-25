set nobackup
set writebackup

set directory=~/.vim/backup//

" Swap files hold the text being edited: only for you
call setfperm(expand('~/.vim/backup'), 'rwx------')
