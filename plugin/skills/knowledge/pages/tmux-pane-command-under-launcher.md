---
title: "tmux's `pane_current_command` names the launcher script's shell, not the program it runs"
applies: tmux, bash
checked: "tmux 3.8a and bash 3.2.57 on macOS 27, 2026-12"
source: "#510"
---

## The fact

`#{pane_current_command}` is the name of the process in the foreground of the pane's terminal. A
non-interactive bash script runs its commands in its own process group, so while a launcher script
(`#!/bin/bash` that starts a program and waits for it) runs a program in a pane, the foreground process
is the script's bash, and `pane_current_command` says `bash`. When the script replaces itself with
`exec <program>`, it says the program's name. The processes on the pane's terminal (`#{pane_tty}`) name
both.

## How to see it

In a folder you made for it, with `TMUX` unset, on a server of its own. Each session ends with its
`sleep`, and the server with it.

```sh
unset TMUX
printf '#!/bin/bash\nsleep 15\nexit 0\n' > "$PWD/launcher"; chmod +x "$PWD/launcher"
tmux -S "$PWD/s" new-session -d -s l "$PWD/launcher"
tmux -S "$PWD/s" new-session -d -s e 'exec sleep 15'
sleep 1
tmux -S "$PWD/s" display-message -p -t '=l:' '#{pane_current_command}'   # bash
tmux -S "$PWD/s" display-message -p -t '=e:' '#{pane_current_command}'   # sleep
t=$(tmux -S "$PWD/s" display-message -p -t '=l:' '#{pane_tty}')
ps -t "${t#/dev/}" -o pid=,ppid=,comm=                                  # /bin/bash, and sleep as its child
```

## What it costs

A check that looks for a program by `pane_current_command` does not find it while a launcher runs it, and
takes the pane for one at a shell prompt, or the other way round.

## Instead

The processes on the pane's terminal, listed with `ps -t <tty>`, name the program whether a launcher runs
it or not.
