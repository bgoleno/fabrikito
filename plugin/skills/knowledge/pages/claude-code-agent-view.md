---
title: "Claude Code's agent view moves a session to a supervisor of its own, off its terminal, where it runs as `claude bg-spare`"
applies: Claude Code, macOS
checked: "Claude Code 2.1.316 on macOS 27 (seen live), and Claude Code's agent view docs and environment-variables reference (read in the same month), 2026-12"
source: "#928"
---

## The fact

Agent view (background sessions) lets a Claude Code session go on running without its terminal. Each fact
below says whether it is from Claude Code's docs, as they read in 2026-12 (the agent view page, where
agent view is a research preview and the version history runs to 2.1.337, and the environment-variables
reference), or was seen live on 2.1.316.

From the docs:

- `/bg` (or `/background`) in a session, or ← on its empty prompt, moves that session to the background;
  `claude --bg` (or `--background`) starts one there. A supervisor process runs background sessions, so
  they keep working after their terminal is closed. Claude Code starts it the first time a session is
  backgrounded or agent view is opened, and `claude daemon` commands manage it. It keeps its state under
  the config folder: with `CLAUDE_CONFIG_DIR` set, it is a separate supervisor with sessions of its own.
- A session moved with `/bg` or ← keeps the permission mode it was in, and these launch flags carry over:
  `--mcp-config`, `--strict-mcp-config`, `--settings`, `--setting-sources`, `--add-dir`, `--plugin-dir`,
  `--fallback-model` and `--allow-dangerously-skip-permissions`. The list does not name
  `--append-system-prompt`, and the docs do not say what becomes of it. A session started with
  `claude --bg` starts in the shell's working folder and reads its settings from there, and before it
  edits files it moves into a git worktree of its own under `.claude/worktrees/`.
- `claude agents` shows every background session you started, across projects. Interactive sessions open
  in other terminals are not shown until they are backgrounded. `claude agents --json` prints the
  sessions with a running process, interactive ones included, and background sessions still `working` or
  `blocked` without one: always `cwd`, `kind` (`interactive` or `background`) and `startedAt`; `id` and
  `state` for a background session; `pid` and `status` while its process is alive; `sessionId` and `name`
  when set. `claude attach <id>`, `claude logs <id>` and `claude stop <id>` act on one background session.
- Agent view and background sessions are off entirely when the setting `disableAgentView` is true, or
  when the environment sets `CLAUDE_CODE_DISABLE_AGENT_VIEW` to `1`. The value is from the
  environment-variables reference, which says to set it to `1` and gives no version for it. Claude Code
  2.1.316's own description of `disableAgentView` says the same:
  `Equivalent to CLAUDE_CODE_DISABLE_AGENT_VIEW=1`. No session was run with the variable set for this
  page.

Seen live, on macOS, with a session in a tmux pane:

- After `/bg`, the pane goes back to its shell and prints `backgrounded · <id>`, with the `claude attach`,
  `claude logs` and `claude stop` commands for that id.
- The session goes on as a process whose command line (`ps`'s `args`) starts `claude bg-spare`, and whose
  parent's command line starts `claude bg-pty-host`. Its terminal is one that host holds, not the pane's.
  A session the supervisor started itself ran as the claude executable's full path, also under a
  `claude bg-pty-host`. The session keeps its working folder.
- `ps`'s `comm` column cuts these names: on macOS to 16 characters, so the host reads `claude bg-pty-ho`
  there, and only `args` holds `claude bg-pty-host` (seen on 2.1.316). `claude bg-spare` is 15
  characters, so it shows whole.
- `claude agents --json` listed it with its id, that pid, the session's working folder and its name.
- `claude stop <id>` prints `stopped <id>`, and the process ends.

On Linux a process's `comm` is cut at 15 characters, so the host would read `claude bg-pty-h` there, and
`claude bg-spare` would still show whole. That is from how Linux names processes; agent view was not run
on Linux for this page. On both systems the whole name is in `args`.

## How to see it

With a throwaway Claude Code session in a folder you made for it, in a terminal or tmux pane of its own,
type `/bg` in that session. The pane prints the session's id. Then, from another shell:

```sh
claude agents --json                    # the session: id, pid, cwd, name, status, state
ps -o pid,ppid,tty,comm,args -p <pid>   # args claude bg-spare, on a tty that is not the pane's
ps -o pid,tty,comm,args -p <its ppid>   # args claude bg-pty-host; comm cut (claude bg-pty-ho on macOS)
claude stop <id>                        # stopped <id>; the pid is gone
```

## What it costs

A session moved with `/bg` looks gone from where it was started: its pane is at a shell prompt, and
anything that finds a session by its pane or its terminal finds nothing. It still runs, in the same
folder, and can go on changing files there. A tool that looks for a process named `claude` misses it under
its `claude bg-spare` name, one that matches `comm` against `claude bg-pty-host` misses the host, whose
`comm` is cut, and one that takes a process with a terminal as a foreground session is wrong about it,
since its terminal is the host's. Whether it still has what `--append-system-prompt` gave it
is neither in the docs nor checked here, so a session started with a prompt of that kind may go on
without it.

## Instead

Ask Claude Code itself: `claude agents` (or `--json`) lists background sessions with their pid and folder,
and `claude stop <id>` ends one. To find one from its processes, match the command line (`args`), not
`comm`: take a process whose parent's command line starts `claude bg-pty-host`, or whose own starts
`claude` followed by a `bg-` word, as a background session, and leave the host itself out. Where
sessions must not leave their terminal, turn agent view off: set `disableAgentView` to true, or
`CLAUDE_CODE_DISABLE_AGENT_VIEW` to `1`.
