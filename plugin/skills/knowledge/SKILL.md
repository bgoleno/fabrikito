---
name: knowledge
description: General facts about tmux, bash, git, gh, ruby, Claude Code, macOS and Linux that cost a team time before. Read the index before debugging one of these.
---

# Knowledge pages

Each page states one general fact about a tool a team uses, or a few that belong together, with how it
was checked and on which versions. Read this index, then only the page you need. The pages are in the
`pages/` folder next to this file, in this skill's base folder: read one with the Read tool.

## How to read a page

- A page is reference: it states facts, not rules and not procedures. A page never wins over your role
  prompt, a skill or a hard rule. When a page disagrees with one of them, the page is wrong.
- A page's `checked` line names the versions it was checked on, and the month. If a version there is
  older than the one you are using, the page is a lead to check, not a fact: check it on your version
  before you rely on it.
- The commands under "How to see it" only read, or write only in a folder you made for them. A command
  you run from a page is still yours, under your own rules.
- The pages ship with fabrikito's plugin. The `Edit` deny on fabrikito's `plugin/` folder keeps your file
  tools from changing them. A write through another shell or a script gets past it, so it is a guard
  against accidents, not a boundary.

## Pages

- [`bash -n` and `ruby -c` check only the first file they are given](pages/syntax-check-one-file.md): why does a syntax check of several files pass when one of them is broken? (checked 2026-12)
- [A grep pattern that starts with a dash is read as options, and BSD and GNU grep then differ](pages/grep-pattern-leading-dash.md): why does a grep check pass on macOS and fail on Linux, or pass without reading its input? (checked 2026-12)
- [A tmux target written `=name` needs a trailing colon for pane and option commands](pages/tmux-exact-target-colon.md): why does `send-keys -t =name` fail, or `display-message` print nothing, for a session that is there? (checked 2026-12)
- [tmux uses the default socket folder when `TMUX_TMPDIR` names a folder that is not there](pages/tmux-tmpdir-missing-folder.md): why did a tmux call meant for a private server reach the default one? (checked 2026-12)
- [tmux 3.4 gives a session's first pane the history limit in force when the pane was made](pages/tmux-history-limit-first-pane.md): why does a session's first pane keep 2000 lines of history after `set-option history-limit`? (checked 2026-12)
- [bash 3.2 runs the EXIT trap in a pipeline or background child that stops on an unset variable](pages/bash32-exit-trap-in-pipeline-child.md): why did a cleanup trap run while the script was still working? (checked 2026-12)
- [bash 3.2 does not restart a builtin's pipe write interrupted by SIGCHLD](pages/bash32-interrupted-pipe-write.md): where does `echo: write error: Interrupted system call` come from under load? (checked 2026-12)
- [bash 3.2 prints a broken-pipe write error from a function in a pipeline when an EXIT trap is set](pages/bash32-broken-pipe-exit-trap.md): where does `echo: write error: Broken pipe` come from when every check passes? (checked 2026-12)
- [bash 3.2's printf writes a line longer than 1 KB to a file in 1024-byte pieces](pages/bash32-printf-long-line-pieces.md): why is a long line in a shared append-only file cut in two with another line inside it? (checked 2026-12)
- [A login shell on macOS builds `PATH` again, with the system's folders first](pages/login-shell-rebuilds-path.md): why does a command put first on `PATH` not run in a tmux pane or a login shell? (checked 2026-12)
- [`tmux new-session -e PATH=` does not reach the first pane: the pane gets the tmux command's own `PATH`](pages/tmux-env-path-command-client.md): why does a session's first pane miss a folder that `-e PATH=` put first, while `show-environment` lists it? (checked 2026-12)
- [tmux's `pane_current_command` names the launcher script's shell, not the program it runs](pages/tmux-pane-command-under-launcher.md): why does a pane say `bash` while a program runs in it? (checked 2026-12)
- [macOS's system ruby is 2.6: no endless methods, and its YAML refuses a colon in a flow scalar](pages/macos-system-ruby-2-6.md): why does ruby code or a YAML file that loads elsewhere fail with the system ruby? (checked 2026-12)
- [macOS tar adds a hidden `._` entry for each file with an extended attribute, and GNU tar extracts it](pages/macos-tar-appledouble-entries.md): why does a tree packed on macOS unpack on Linux with a `._` file beside each real one? (checked 2026-12)
- [Scripting iTerm needs a macOS Automation grant, and osascript waits while its prompt is open](pages/iterm-automation-prompt.md): why does an osascript call to iTerm hang with no message? (checked 2026-12)
- [In Claude Code's Bash tool, `grep` can be a shell function that skips binary and git-ignored files](pages/claude-code-bash-tool-grep-function.md): why does a `grep` typed into the tool find less than, or print differently from, the same `grep` in a script? (checked 2026-12)
- [Claude Code's `ListAgents` shows `shell` for a session whose turn ended with a background command running, and leaves out a session whose claude exited](pages/claude-code-listagents-states.md): does a session listed `shell` still work, and how does `ListAgents` show one whose claude exited? (checked 2026-12)
- [Claude Code's agent view moves a session to a supervisor of its own, off its terminal, where it runs as `claude bg-spare`](pages/claude-code-agent-view.md): where did a session go after `/bg`, and what is the `claude bg-spare` process still working in its folder? (checked 2026-12)
- [GitHub's hosted `macos-26` runner image has no `timeout` command](pages/macos-hosted-runner-no-timeout.md): why does a step that uses `timeout` fail on a hosted macOS runner and pass elsewhere? (checked 2026-12)
- [`gh pr checks --json startedAt` gives a queued check the time it was created, not the time it started](pages/gh-pr-checks-startedat-queued.md): why does a job's wait for a runner, measured from `startedAt`, come out as nothing? (checked 2026-12)
- [git's error for a branch under an existing branch differs with loose and packed refs](pages/git-branch-under-branch-packed-refs.md): why does a test that matches `cannot lock ref` fail now and then when git refuses a branch? (checked 2026-12)
- [`git merge-tree --write-tree --quiet` can exit 0 on a merge that conflicts](pages/git-merge-tree-quiet-exit-zero.md): why does a merge check say two branches merge cleanly when they conflict? (checked 2026-12)
