nnoremap dgs :Git<CR>
nnoremap dgd :Gdiff<CR>
nnoremap dgc :Git commit<CR>
nnoremap dgb :Git blame<CR>
nnoremap dgl :Gclog<CR>

nnoremap dgp :Dispatch git push<CR>

augroup fugitive_settings
  autocmd!
  autocmd BufReadPost fugitive://* set bufhidden=delete
augroup END
