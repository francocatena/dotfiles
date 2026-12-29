# Dotfiles

[![Lint](https://github.com/francocatena/dotfiles/actions/workflows/lint.yml/badge.svg)](https://github.com/francocatena/dotfiles/actions/workflows/lint.yml)

zsh, tmux, Vim, Ghostty, Claude Code and OpenCode, set up the way I like
them =) For the latest macOS, Ubuntu and Arch, with zsh, tmux and git installed.
Older versions are not supported.

## Install

```console
$ curl -fsSL https://raw.githubusercontent.com/francocatena/dotfiles/master/dotfiles | sh
```

It clones to `~/.dotfiles` and asks before replacing anything ([see
how](dotfiles)). Open a new terminal afterwards.

## Update

```console
$ ~/.dotfiles/dotfiles update
```

Or just `dfu` once installed.

## Commands

In [bin](bin), each explained at its top:

- `word`: look up an English word for the vocabulary list
- `heavy`: queue full test suites, so that only a few run at once
- `reopen`: bring back the tmux tabs and their Claude Code sessions after a restart
- `tab-watch`, `tab-seen`, `tab-remote`: tell which tabs and CI runs need a look,
  clear the mark of finished tabs, turn on Remote Control in idle ones

## Trust

Vim runs nothing a project brings (its linters, `.projections.json`, formatter
options) until you say `:Trust` in it, or `:Trust ~/some/folder` for all below.
`:Trust!` takes it back.

## Test

```console
$ test/run.sh
```

Or only some of them: `test/run.sh windows word`. They need jq, tmux, Vim, zsh
and [Bun](https://bun.sh), and touch nothing of yours.
