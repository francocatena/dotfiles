" Run by vim.sh. Leaves ok, or what failed, in $VIM_TEST_OUTPUT
scriptencoding utf-8

set noundofile

function! s:FileType(name) abort
  execute 'edit' fnameescape($HOME . '/' . a:name)
  return &filetype
endfunction

function! s:Test() abort
  " File types
  call assert_equal('ruby', s:FileType('deploy.cap'))
  call assert_equal('ruby', s:FileType('show.json.jbuilder'))
  call assert_equal('eelixir', s:FileType('page.html.heex'))

  call writefile(['{', '  // comment', '  "a": 1,', '}'], $HOME . '/a.jsonc')
  call assert_equal('jsonc', s:FileType('a.jsonc'))
  call assert_equal('// %s', &commentstring)
  call assert_notmatch('Error', synIDattr(synID(3, 9, 1), 'name'), 'a trailing comma')

  " Two spaces, no tabs
  edit a.txt
  call assert_equal([2, 1], [&tabstop, &expandtab])

  " Trailing whitespace, in new windows too
  new
  call assert_equal(1, len(filter(getmatches(), {_, match -> match.group ==# 'ExtraWhitespace'})))
  close

  " %% on the command line is the directory of the file
  call mkdir($HOME . '/some dir', 'p')
  execute 'edit' fnameescape($HOME . '/some dir/file.txt')
  call feedkeys(":let g:directory = '%%'\<CR>", 'xt')
  call assert_equal(escape(expand('%:h'), ' \') . '/', g:directory)

  " Y goes to the end of the line, the leader maps save
  call setline(1, 'one two')
  call feedkeys('0wY', 'xt')
  call assert_equal('two', @")
  call feedkeys(' w', 'xt')
  call assert_equal(['one two'], readfile(expand('%')))

  " The status line's name
  call assert_match('file\.txt$', FilenameStatus())
  call setline(1, 'changed')
  call assert_match('file\.txt +$', FilenameStatus())
  setlocal readonly
  call assert_match('^⭤ .*file\.txt +$', FilenameStatus())
  enew!
  call assert_equal('[No Name]', FilenameStatus())
endfunction

try
  call s:Test()
catch
  call add(v:errors, v:throwpoint . ': ' . v:exception)
endtry

call writefile(empty(v:errors) ? ['ok'] : v:errors, $VIM_TEST_OUTPUT)
qall!
