---
title: "Claude Code's `ListAgents` shows `shell` for a session whose turn ended with a background command running, and leaves out a session whose claude exited"
applies: Claude Code
checked: "Claude Code 2.1.316 on macOS 27, 2026-12"
source: "#927"
---

## The fact

`ListAgents` lists the other Claude Code sessions on the machine, each with a state. Claude Code's
description of the tool does not say what the states mean. On 2.1.316 they were seen as:

- `busy`: the session is in a turn. A command its Bash tool runs in the foreground keeps it `busy` for as
  long as the command runs: a four-minute command was `busy` at each of three looks in its first minute
  and a half.
- `idle`: the turn is over and nothing the session started is running.
- `waiting`: the session is at a permission prompt. Nobody may be there to answer it.
- `shell`: the turn is over, and a command the session started in the background (the Bash tool's
  `run_in_background`) is still running. The session's own status line then reads `1 shell`. A message sent
  to it is answered at once, and it is `idle` again once the command ends.
- `offline`: seen only for Remote Control sessions.

A session whose claude has exited is not in the list at all, with no state. Under tmux its pane stays, back
at the shell prompt, so the tmux session is still there.

A session in the background (Claude Code's agent view) is listed, with `bg` in place of `interactive`, a
state and no `tmux` column: two were seen so, one `shell` and one `waiting`.

The row's `tmux <session>:@<window>.%<pane>` names no tmux server: sessions on two servers can both show
`@0.%0`.

## How to see it

With two throwaway sessions in folders you made for them, on a tmux server of their own if you use tmux,
call `ListAgents` from a third session while you:

- ask the first to run a command of a few minutes that does real work, in the foreground. It is `busy`
  throughout;
- ask it to run the same command in the background and end its turn. It is `shell`. Message it, and it
  answers. Once the command ends it is `idle`;
- ask the second to run a command its permission mode asks about. It is `waiting` until the prompt is
  answered (Esc cancels the call);
- type `/exit` in the second. It is no longer listed.

## What it costs

`shell` read as "at a shell prompt", the state of a pane whose program has exited, makes a working session
look gone. A session that is really gone leaves no row, so there is no state to read: it is easy to miss,
and its tmux session can still be listed as up.

## Instead

Take `shell` as a working session. To tell whether a session's claude still runs, look for a claude process
among the processes on the session's terminal (`ps -t <its tty>`), not at the `ListAgents` state and not at
whether its tmux session is there. A session in the background runs off its terminal, so finding no claude there
does not show that it exited: `claude agents` lists background sessions.
