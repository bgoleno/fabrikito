---
title: "tmux uses the default socket folder when `TMUX_TMPDIR` names a folder that is not there"
applies: tmux
checked: "tmux 3.8a on macOS 27, 2026-12"
source: "#306"
---

## The fact

tmux keeps its sockets in `$TMUX_TMPDIR/tmux-<uid>/`. When `TMUX_TMPDIR` is empty, or names a folder that
is not there, tmux uses `/tmp/tmux-<uid>/` instead, with no warning: the folder of the default server,
the one a user's own terminal sessions run on. A `-L <label>` names a socket inside that folder, so it
moves with it. Only `-S <path>` names the socket itself.

## How to see it

In a folder you made for it, with `TMUX` unset. No server is started: each call fails to connect, and its
message names the socket it tried.

```sh
unset TMUX
mkdir -p "$PWD/tt"
TMUX_TMPDIR="$PWD/tt" tmux -L probe has-session        # error connecting to <this folder>/tt/tmux-<uid>/probe
TMUX_TMPDIR="$PWD/missing" tmux -L probe has-session   # error connecting to /private/tmp/tmux-<uid>/probe
TMUX_TMPDIR= tmux -L probe has-session                 # error connecting to /private/tmp/tmux-<uid>/probe
tmux -S "$PWD/missing/s" has-session                   # error connecting to <this folder>/missing/s
```

## What it costs

A script that means to keep to a private server, by `TMUX_TMPDIR` and a folder it has not made yet or has
removed, reaches the default server instead. A command meant to stop or change its own sessions then acts
on the sessions of the user's own terminal.

## Instead

`tmux -S <path>` reaches the socket at that path and nowhere else: when nothing is there, the call fails.
