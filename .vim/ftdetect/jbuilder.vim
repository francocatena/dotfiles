" Vim runs ftdetect files inside its own filetypedetect group
" vint: -ProhibitAutocmdWithNoGroup
autocmd BufRead,BufNewFile *.jbuilder setfiletype ruby
