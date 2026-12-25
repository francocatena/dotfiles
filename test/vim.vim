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

  " whatever its name: none of it is run, nor entered
  let l:folder = $HOME . "/a\r:let g:pwned = 1\r|let g:pwned = 1|`b`"
  call mkdir(l:folder, 'p')
  execute 'edit' substitute(fnameescape(l:folder . '/file.txt'), "\r", "\<C-v>\r", 'g')
  call feedkeys(":let g:directory = '%%'\<CR>", 'xt')
  call assert_false(exists('g:pwned'))
  call assert_match('let\\ g:pwned', g:directory)
  execute 'edit' fnameescape($HOME . '/some dir/file.txt')

  " Y goes to the end of the line, the leader maps save
  call setline(1, 'one two')
  call feedkeys('0wY', 'xt')
  call assert_equal('two', @")
  call feedkeys(' w', 'xt')
  call assert_equal(['one two'], readfile(expand('%')))

  " Projects run nothing until trusted
  call mkdir($HOME . '/project/.git', 'p')
  call mkdir($HOME . '/project/lib', 'p')
  call mkdir($HOME . '/project-2', 'p')
  call s:FileType('project/lib/a.ex')
  call assert_equal([0, 'cd / && mix format -'], [b:ale_enabled, &formatprg])
  call assert_equal('Dispatch elixir %:S', DispatchCommand())
  call s:FileType('project/lib/a.js')
  call assert_equal([0, ''], [b:ale_enabled, DispatchCommand()])

  Trust
  call assert_equal([$HOME . '/project'], map(readfile($HOME . '/.local/state/vim/trusted'), {_, dir -> substitute(dir, '^/private', '', '')}))
  call assert_equal([1, 'Dispatch'], [b:ale_enabled, DispatchCommand()])
  call s:FileType('project/lib/a.ex')
  call assert_equal([1, 'mix format -'], [b:ale_enabled, &formatprg])
  call s:FileType('project-2/a.ex')
  call assert_false(b:ale_enabled, 'a folder whose name starts the same')

  execute 'Trust!' fnameescape($HOME . '/project')
  call s:FileType('project/lib/a.ex')
  call assert_equal([0, 'cd / && mix format -'], [b:ale_enabled, &formatprg])

  " Undo and swap files: only yours, and none for secrets
  for l:name in ['undodir', 'backup']
    call assert_equal('rwx------', getfperm($HOME . '/.vim/' . l:name))
  endfor
  for [l:name, l:undo] in [['.env', 0], ['.env.local', 0], ['server.pem', 0], ['secrets/a.yml', 0], ['plain.txt', 1]]
    set undofile
    call mkdir($HOME . '/undo/secrets', 'p')
    execute 'edit' fnameescape($HOME . '/undo/' . l:name)
    call assert_equal(l:undo && $HOME !~# '^/tmp/\|^/var/folders/', &l:undofile, l:name)
  endfor
  set noundofile
  execute 'edit' fnameescape($HOME . '/some dir/file.txt')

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
