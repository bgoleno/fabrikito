---
title: "A login shell on macOS builds `PATH` again, with the system's folders first"
applies: zsh, bash, macOS
checked: "zsh 5.9 and bash 3.2.57 on macOS 27, 2026-12"
source: "#307"
---

## The fact

On macOS, a login shell (`zsh -l`, `bash -l`, and the shell a terminal or a tmux pane starts by default)
runs the system profile (`/etc/zprofile` for zsh, `/etc/profile` for bash), which runs
`/usr/libexec/path_helper`. It builds `PATH` from `/etc/paths` and `/etc/paths.d`, and puts the folders
that were in `PATH` before after those. A folder put first on `PATH` by whoever started the shell is no
longer first. Other variables in the environment reach the shell as they were. A user's own profile
runs after the system's and can change `PATH` again.

## How to see it

In a folder you made for it. `HOME` is an empty folder, so no profile of your own runs.

```sh
mkdir -p "$PWD/home" "$PWD/first"
env -i HOME="$PWD/home" PATH="$PWD/first:/usr/bin:/bin" FOO=kept zsh -l -c 'echo "PATH=$PATH"; echo "FOO=$FOO"'
# PATH=/usr/local/bin:...:/usr/bin:/bin:/usr/sbin:/sbin:...:<this folder>/first
# FOO=kept
env -i HOME="$PWD/home" PATH="$PWD/first:/usr/bin:/bin" zsh -c 'echo "PATH=$PATH"'
# PATH=<this folder>/first:/usr/bin:/bin   (not a login shell)
env -i HOME="$PWD/home" PATH="$PWD/first:/usr/bin:/bin" FOO=kept /bin/bash -l -c 'echo "PATH=$PATH"; echo "FOO=$FOO"'
# the same as zsh -l
cat /etc/paths
```

## What it costs

A stand-in put first on `PATH` (a wrapper, a test double, a guard) is not the one the login shell runs:
the system's copy of that command is found first. Nothing says so, and the shell started without `-l`
runs the stand-in, so a check outside the login shell passes.

## Instead

A command run by its full path, or a `PATH` set inside the login shell after its profile has run
(`zsh -l -c 'PATH=<folder>:$PATH; <command>'`), runs the copy meant. A variable other than `PATH` reaches
the login shell unchanged.
