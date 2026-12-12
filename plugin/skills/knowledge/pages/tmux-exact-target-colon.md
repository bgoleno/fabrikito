---
title: "A tmux target written `=name` needs a trailing colon for pane and option commands"
applies: tmux, zsh
checked: "tmux 3.8a and zsh 5.9 on macOS 27, 2026-12"
source: "#510"
---

## The fact

A tmux target `=name` matches the session named exactly `name`, where a bare `name` would also match a
session whose name starts with it. Commands that take a session, such as `has-session`, accept `=name`.
Commands that take a pane or a window, such as `send-keys` and `display-message`, and option commands,
such as `show-options`, need `=name:` with the colon:

- `send-keys -t =name` fails with `can't find pane: =name`;
- `show-options -t =name` fails with `no such session: =name`;
- `display-message -p -t =name` prints an empty line and exits 0, so nothing says it went wrong.

In zsh, a word that starts with `=` and is not quoted is replaced by the path of the command of that name
(`=ls` becomes `/bin/ls`), and is an error when there is no such command: `zsh: name not found`.

## How to see it

In a folder you made for it, with `TMUX` unset, on a server of its own. Each session ends with its
`sleep`, and the server with it.

```sh
unset TMUX
tmux -S "$PWD/s" new-session -d -s abc 'sleep 20'
tmux -S "$PWD/s" new-session -d -s abcdef 'sleep 20'
tmux -S "$PWD/s" has-session -t '=abc'; echo "rc=$?"                     # rc=0
tmux -S "$PWD/s" has-session -t 'abcd'; echo "rc=$?"                     # rc=0: a prefix of abcdef
tmux -S "$PWD/s" has-session -t '=abcd'; echo "rc=$?"                    # rc=1: no session named abcd
tmux -S "$PWD/s" send-keys -t '=abc' ''; echo "rc=$?"                    # can't find pane: =abc
tmux -S "$PWD/s" send-keys -t '=abc:' ''; echo "rc=$?"                   # rc=0
tmux -S "$PWD/s" display-message -p -t '=abc' '#{session_name}'          # an empty line
tmux -S "$PWD/s" display-message -p -t '=abc:' '#{session_name}'         # abc
tmux -S "$PWD/s" show-options -t '=abc' status; echo "rc=$?"             # no such session: =abc
zsh -f -c 'echo =abc'; echo "rc=$?"                                      # zsh:1: abc not found
```

## What it costs

A command meant for one session's pane fails, or, with `display-message`, reads nothing and goes on as if
the session had answered. Written without the `=`, a target can reach another session whose name starts
with the same letters. In zsh, an unquoted `=name` fails before tmux runs.

## Instead

`=name:` names the session exactly and is taken by session, window, pane and option commands alike.
Quoted (`'=name:'`), zsh passes it to tmux as it is.
