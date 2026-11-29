" Vim runs ftdetect files inside its own filetypedetect group
" vint: -ProhibitAutocmdWithNoGroup
autocmd BufRead,BufNewFile *.cap setfiletype ruby
