---
title: "`tmux new-session -e PATH=` does not reach the first pane: the pane gets the tmux command's own `PATH`"
applies: tmux
checked: "tmux 3.4 on Ubuntu 24.04 and tmux 3.8a on macOS 27.3, 2026-12"
source: "#867"
---

## The fact

A pane that a `tmux` command run from a shell makes (`new-session`, `new-window`) gets the `PATH` of
that `tmux` command, whatever `-e PATH=` says. So `tmux new-session -e PATH=<value>` does not set `PATH`
in the session's first pane. The same holds for a window that a later `tmux new-window` makes, with or
without its own `-e PATH=`: it gets that command's `PATH`. Other `-e` variables reach the pane as given.

The session's environment does hold the `-e` value (`show-environment` prints it). On tmux 3.4, a window
made by a key binding in an attached client got it.

It was seen with a probe on a private tmux server, on both versions, while building #353.

Not checked: other tmux versions; a `tmux` command run from inside a pane of another tmux server, or of
the same one; a key binding on tmux 3.8a.

## How to see it

In a folder you made for it, whose path has no space, with no tmux server running from it. Each server
has its socket in the folder and ends when its sessions' `sleep 10` does.

```sh
printf '%s\n' 'printf "%s: %s FOO=%s\n" "$1" "${PATH%%:*}" "$FOO" >> "$2"; sleep 10' > p.sh
P=$PATH
PATH="$PWD/client:$P" tmux -f /dev/null -S "$PWD/s1" new-session -d -s t \
  -e "PATH=$PWD/given:$P" -e FOO=bar "sh $PWD/p.sh first $PWD/out"
sleep 1
PATH="$PWD/client2:$P" tmux -S "$PWD/s1" new-window -t =t: -e "PATH=$PWD/given:$P" "sh $PWD/p.sh window $PWD/out"
sleep 1
tmux -S "$PWD/s1" show-environment -t =t: PATH | cut -d: -f1
# PATH=<this folder>/given
env PATH="$PWD/given:$P" tmux -f /dev/null -S "$PWD/s2" new-session -d -s u \
  -e "PATH=$PWD/given:$P" "sh $PWD/p.sh both $PWD/out"
sleep 1
cat out
# first: <this folder>/client FOO=bar
# window: <this folder>/client2 FOO=bar
# both: <this folder>/given FOO=
```

`p.sh` writes the first folder of the pane's `PATH`. The pane takes the folder that was first on the
`tmux` command's `PATH`, not the one `-e PATH=` gave.

## What it costs

A program meant to run first on the pane's `PATH` (a wrapper, a guard, a test double) is not first in a
pane the session was made with, though `show-environment` says it is. Nothing reports it. A check made in
a window opened from an attached client sees the `-e` value and passes.

## Instead

Give the `tmux` command that makes the pane the same `PATH` as well, for each pane:
`env PATH=<value> tmux new-session -e PATH=<value> ...`, and the same for `new-window`. Keep `-e PATH=` so
the session's environment holds it too. Read the pane's own `PATH` back from a command in the pane, not
from `show-environment`.
