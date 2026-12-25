" Projects can bring code that runs when a file is opened (the linters ALE
" finds), dispatched (.projections.json) or formatted (.formatter.exs). None of
" it does until you trust the folder:
"
"   :Trust [folder]   trust it, and all below. By default the file's project
"   :Trust! [folder]  no more
"
" Settings are read before plugins, so these autocommands run before ALE's
let s:list = $HOME . '/.local/state/vim/trusted'

function! s:Folders() abort
  return filereadable(s:list) ? readfile(s:list) : []
endfunction

function! s:Folder() abort
  return resolve(&buftype ==# '' ? expand('%:p:h') : getcwd())
endfunction

function! Trusted() abort
  let l:folder = s:Folder() . '/'
  return !empty(filter(s:Folders(), {_, trusted -> stridx(l:folder, trusted . '/') == 0}))
endfunction

function! s:Project() abort
  let l:git = finddir('.git', fnameescape(s:Folder()) . ';')
  return l:git ==# '' ? s:Folder() : fnamemodify(l:git, ':p:h:h')
endfunction

function! s:Trust(remove, folder) abort
  let l:folder = a:folder ==# '' ? s:Project() : fnamemodify(expand(a:folder), ':p')
  let l:folder = substitute(resolve(l:folder), '/\+$', '', '')

  if l:folder ==# '' || !isdirectory(l:folder)
    echohl ErrorMsg | echomsg 'Not a folder to trust: ' . a:folder | echohl None
    return
  endif

  let l:folders = filter(s:Folders(), {_, trusted -> trusted !=# l:folder})
  call mkdir(fnamemodify(s:list, ':h'), 'p', 0700)
  call writefile(a:remove ? l:folders : l:folders + [l:folder], s:list)

  doautocmd <nomodeline> BufEnter
  if Trusted() && exists(':ALELint') == 2
    ALELint
  endif
  echomsg (a:remove ? 'No longer trusted: ' : 'Trusted: ') . l:folder
endfunction

command! -bang -nargs=? -complete=dir Trust call s:Trust(<bang>0, <q-args>)

augroup trust_settings
  autocmd!
  autocmd BufReadPre,BufNewFile,BufEnter,BufFilePost,FileType * let b:ale_enabled = Trusted()
augroup END
