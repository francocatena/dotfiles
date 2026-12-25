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
