if has('syntax')
  syntax on
endif

if has('multi_byte')
  set encoding=utf-8
  setglobal fileencoding=utf-8
  set fileencodings=ucs-bom,utf-8,latin1
  set nobomb
endif

if has('mouse')
  set mouse=nv
endif

if has('spell')
  set spell
  set spelllang=en
endif

" Paint with the terminal's own 16 colours (its Solarized theme) instead of
" solarized8's exact ones, so Vim matches the terminal around it. Its
" background stays the terminal's too: most Solarized terminal themes turn
" colour 8, Solarized's background, into a visible grey
let g:solarized_use16 = 1
let g:solarized_termtrans = 1

" For the same reason the selection, drawn with colour 8, would show grey on
" grey: draw it on the terminal's background instead, as Solarized means to
augroup solarized_terminal
  autocmd!
  autocmd ColorScheme solarized8 highlight Visual cterm=reverse ctermfg=10 ctermbg=NONE
augroup END

set background=dark
silent! colorscheme solarized8

set ruler
set cursorline

if exists('+relativenumber') && exists('+number')
  set relativenumber
  set number
end

" Do not show splash screen
set shortmess+=I

" Tab-completion in command-line mode
set wildmode=full
set wildmenu

" No break the lines nor the words
set wrap
set linebreak

set nrformats-=octal

set hlsearch
set incsearch
set showmatch
set hidden
set nofoldenable
set ttyfast

set showcmd

" Highlight trailing whitespace
highlight ExtraWhitespace ctermbg=red guibg=red
match ExtraWhitespace /\s\+$/

" Status line
set showtabline=2
set laststatus=2

set listchars=tab:▸\ ,eol:¬
