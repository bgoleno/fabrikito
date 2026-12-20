---
title: "bash 3.2 does not restart a builtin's pipe write interrupted by SIGCHLD"
applies: bash 3.2, macOS
checked: "bash 3.2.57 and zsh 5.9 on macOS 27, 2026-12"
source: "#101"
---

## The fact

When a bash 3.2 builtin such as `echo` or `printf` writes to a pipe that is full, the write waits for the
reader. If a child of that shell ends while it waits, the SIGCHLD interrupts the write, and bash 3.2 does
not try it again: the builtin prints `echo: write error: Interrupted system call` and the rest of its
output is lost. The pipeline's exit status is the last command's, so it can still be 0.

It needs a full pipe and a child ending at that moment, so it shows under load, now and then, and not on
an idle host.

## How to see it

Anywhere: it writes only to a pipe. Each line starts three short children and writes 200000 bytes to a
reader that waits a second first.

```sh
/bin/bash -c 'big=$(printf "%0200000d" 0); { sleep 0.1 & sleep 0.2 & sleep 0.3 & echo "$big"; wait; } | { sleep 1; cat >/dev/null; }'
# /bin/bash: line 0: echo: write error: Interrupted system call
/bin/bash -c 'big=$(printf "%0200000d" 0); { sleep 0.1 & printf "%s\n" "$big"; wait; } | { sleep 1; cat >/dev/null; }'
# /bin/bash: line 0: printf: write error: Interrupted system call
/bin/bash -c 'big=$(printf "%0200000d" 0); { sleep 0.1 & /bin/echo "$big"; wait; } | { sleep 1; cat >/dev/null; }'
# nothing: /bin/echo is not the builtin
zsh -f -c 'big=$(printf "%0200000d" 0); { sleep 0.1 & echo "$big"; wait; } | { sleep 1; cat >/dev/null; }'
# nothing
```

## What it costs

A script that works on an idle host fails now and then under load, with a message that names neither
the script's own line nor a cause. A rerun usually passes, which hides it.

`echo: write error: Broken pipe` is another message, with another cause: a reader that exited first. See
[bash 3.2 prints a broken-pipe write error from a function in a pipeline when an EXIT trap is set](bash32-broken-pipe-exit-trap.md).

## Instead

An external command (`/bin/echo`, `cat`) writing the same text does not lose it, and zsh 5.9's builtin
does not either. A small write that fits in the pipe does not wait, so it is not interrupted.
