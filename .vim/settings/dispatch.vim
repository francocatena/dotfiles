augroup dispatch_settings
  autocmd!
  autocmd FileType elixir let b:dispatch = 'elixir %'
  autocmd FileType ruby let b:dispatch = 'ruby %'
augroup END

" What a project says to run (.projections.json) only counts once you trust it:
" see trust.vim. Until then a file runs by itself
function! DispatchCommand() abort
  if Trusted()
    return 'Dispatch'
  endif
  return index(['elixir', 'ruby'], &filetype) < 0 ? '' : 'Dispatch ' . &filetype . ' %:S'
endfunction

function! s:Dispatch() abort
  let l:command = DispatchCommand()
  if l:command ==# ''
    echo 'Not in a trusted folder, see :Trust'
  else
    execute l:command
  endif
endfunction

nnoremap <silent> d<CR> :call <SID>Dispatch()<CR>
