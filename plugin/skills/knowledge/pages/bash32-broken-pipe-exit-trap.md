---
title: "bash 3.2 prints a broken-pipe write error from a function in a pipeline when an EXIT trap is set"
applies: bash 3.2, macOS
checked: "bash 3.2.57 and zsh 5.9 on macOS 27, 2026-12"
source: "#776"
---

## The fact

When the reader of a pipeline exits before the writer is done, as `grep -q` does at its first match or
`head -1` after one line, the writer's next write meets a closed pipe. Without a trap, the child bash 3.2
forks for the writer is ended by SIGPIPE there, silently, with status 141.

When the shell has an EXIT trap set and the writer is a shell function called as the pipeline's part
(`w | grep -q a`), the `echo` or `printf` builtin that meets the closed pipe prints
`echo: write error: Broken pipe` (or `printf: ...`) instead. The child then stops before its next command,
with status 141, or with status 1 when that write was the function's last command. The reader's status is
unchanged, so a check made with it still passes or fails as before; only the message is extra.

Seen only in that case. With the same EXIT trap, a brace group, a `for` loop, a function called inside a
brace group, or an external `/bin/echo` as the writer ends silently with 141. An INT or ERR trap alone does
not do it. zsh 5.9 with the same function and trap ends silently with 141.

It needs a write after the reader has exited, so it shows only when the writer still has output by then:
a writer whose lines each wait on something (a command, a file, a lock) hits it, a fast one whose output
reaches the pipe before the reader exits does not. In a test run it comes and goes with what else is
running.

## How to see it

Anywhere: it only prints. Each line's writer writes `a`, waits, and writes `b` and `c` to a reader that
exits at `a`.

```sh
/bin/bash -c 'trap ":" EXIT; w() { echo a; sleep 0.2; echo b; echo c; }; w | grep -q a; echo "${PIPESTATUS[*]}"'
# /bin/bash: line 0: echo: write error: Broken pipe
# 141 0
/bin/bash -c 'w() { echo a; sleep 0.2; echo b; echo c; }; w | grep -q a; echo "${PIPESTATUS[*]}"'
# 141 0, and no message: no EXIT trap
/bin/bash -c 'trap ":" EXIT; { echo a; sleep 0.2; echo b; echo c; } | grep -q a; echo "${PIPESTATUS[*]}"'
# 141 0, and no message: a brace group, not a function
/bin/bash -c 'trap ":" EXIT; w() { echo a; sleep 0.2; echo b; }; w | grep -q a; echo "${PIPESTATUS[*]}"'
# /bin/bash: line 0: echo: write error: Broken pipe
# 1 0: the failed write was the function's last command
/bin/bash -c 'trap ":" EXIT; w() { echo a; sleep 0.2; echo b; echo c; }; w | grep a >/dev/null; echo "${PIPESTATUS[*]}"'
# 0 0, and no message: the reader reads to the end
/bin/bash -c 'trap ":" EXIT; w() { echo a; sleep 0.2; echo b; echo c; }; w | grep z >/dev/null; echo "${PIPESTATUS[*]}"'
# 0 1: no match still fails
```

## What it costs

A script whose checks all pass prints a write error that names the builtin and a line number in the
writer, not the reader that closed the pipe. It shows in some runs and not others, which makes it look
like a fault in the writer or a flaky host. It is a cousin of the `Interrupted system call` error in
[bash 3.2 does not restart a builtin's pipe write interrupted by SIGCHLD](bash32-interrupted-pipe-write.md),
and the EXIT trap that brings it is the one whose run in a pipeline child is described in
[bash 3.2 runs the EXIT trap in a pipeline or background child](bash32-exit-trap-in-pipeline-child.md).

## Instead

Let the reader read the whole input when the writer may still write: `grep pattern >/dev/null` rather
than `grep -q pattern`. Its exit status is the same, 0 on a match and 1 on none, and the writer never
meets a closed pipe. Reading the writer's output into a variable first (`out=$(w)`) or from a process
substitution (`done < <(w)`) reads it to the end too.
