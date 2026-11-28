# Franco Catena Dot Files

These are configuration files to set up a system the way I like it =)

## Some assumptions

- You have installed **zsh**, **tmux** and **git** (optionally **xsel**)

In an Archlinux based OS should be

```console
$ sudo pacman -S zsh tmux git xsel
```

And in a Debian based OS

```console
$ sudo apt-get install zsh tmux git xsel
```

## Installation

Run the following commands in your terminal. It will prompt you before anything
destructive. Check out the [dotfiles][] script to see exactly what it does.

[dotfiles]: https://github.com/francocatena/dotfiles/blob/master/dotfiles "dotfiles"

```console
$ git clone git://github.com/francocatena/dotfiles ~/.dotfiles
$ cd ~/.dotfiles
$ git submodule update --init
$ ./dotfiles install
```

After installing, open a new terminal window to see the effects
(in some cases you must close all of your active sessions)

## Update

Pulls the repository, oh-my-zsh and the submodules, and links whatever is new

```console
$ ~/.dotfiles/dotfiles update
```
