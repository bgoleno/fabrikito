---
title: "tmux 3.4 gives a session's first pane the history limit in force when the pane was made"
applies: tmux
checked: "tmux 3.4 on Ubuntu 24.04 and tmux 3.8a on macOS 27, 2026-12"
source: "#836"
---

## The fact

On tmux 3.4, a pane takes its `history-limit` when it is made. So a `history-limit` set on a session with
`set-option` after `new-session` does not reach the session's first pane, which keeps the limit it was
made with (2000 by default); only a pane made after it, such as a new window's, gets the new value. That
holds when the `set-option` is chained in the same command as `new-session`
(`new-session ... \; set-option -t <session> history-limit N`) too. On tmux 3.8a, the first pane gets the
new value in both forms.

A global option set before the session exists reaches the first pane on both versions:
`start-server \; set-option -g history-limit N \; new-session ...`.

Not checked: the versions between 3.4 and 3.8a, and the number of lines a pane really keeps.
`#{history_limit}` is the limit the pane has, read back from it.

## How to see it

In a folder you made for it, with `TMUX` unset. Each case starts its own server on its own socket, with
no configuration file; each session's command ends after ten seconds, and its server with it.

```sh
unset TMUX
mkdir -p "$PWD/hl"
t() { s=$1; shift; tmux -S "$PWD/hl/$s" -f /dev/null "$@"; }
# set after new-session, then a new window
t A new-session -d -s a 'sleep 10'
t A set-option -t '=a:' history-limit 12345
t A new-window -d -t '=a:' 'sleep 10'
t A list-panes -s -t '=a:' -F 'window #{window_index}: #{history_limit}'
# 3.4: window 0: 2000, window 1: 12345.  3.8a: 12345 for both
# chained in the new-session command
t B new-session -d -s a 'sleep 10' \; set-option -t '=a:' history-limit 12345
t B display-message -p -t '=a:' '#{history_limit}'    # 3.4: 2000.  3.8a: 12345
# global, set before the session exists
t C start-server \; set-option -g history-limit 12345 \; new-session -d -s a 'sleep 10'
t C display-message -p -t '=a:' '#{history_limit}'    # 12345 on both
```

## What it costs

A script that raises the history limit for its session after starting it, so that a long output can be
scrolled back or captured with `capture-pane`, gets that limit on a newer tmux and not on 3.4. The first
pane still drops lines past 2000, and a test run on the newer version does not show it.

## Instead

Set the limit before the session's first pane exists, as a global option in the same command that starts
the server and the session: `start-server \; set-option -g history-limit N \; new-session ...`. The
global option then applies to every session that server makes. Where a global option is not wanted, set
the session's option and then make a new pane or window for the work: on 3.4, a pane made after the
option is set gets it, as the new window in the first case shows. Either way, read `#{history_limit}`
back from the pane to check it.
