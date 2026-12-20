---
title: "bash 3.2 runs the EXIT trap in a pipeline or background child that stops on an unset variable"
applies: bash 3.2, macOS
checked: "bash 3.2.57 on macOS 27, 2026-12"
source: "#306"
---

## The fact

Under `set -u`, when an unset variable ends a simple command in the child bash 3.2 forks for one part of a
pipeline (`a | b`) or for a command run with `&`, that child stops there and runs the shell's EXIT trap.
In that child, `BASH_SUBSHELL` is 0 and `$$` is the top shell's pid, as in the top shell itself, so the
trap cannot tell it is in a child from either. The top shell goes on and runs the trap again when it
ends. A child for `( ... )` does not run the trap.

bash 3.2 has no `BASHPID`. The pid of the shell a command runs in is the parent pid of a process that
replaces a command substitution, as `$(exec /bin/sh -c 'echo "$PPID"')` does. Without the `exec`, it is the
pid of the substitution's own child.

## How to see it

Anywhere: it only prints.

```sh
/bin/bash -c 'set -u; trap '"'"'echo "EXIT trap in $(exec /bin/sh -c "echo \$PPID"), BASH_SUBSHELL=$BASH_SUBSHELL, \$\$=$$"'"'"' EXIT
  echo "$nosuch" | cat; echo "top goes on"'
# nosuch: unbound variable
# EXIT trap in <a child pid>, BASH_SUBSHELL=0, $$=<the top pid>
# top goes on
# EXIT trap in <the top pid>, BASH_SUBSHELL=0, $$=<the top pid>
/bin/bash -c 'set -u; trap "echo EXIT trap" EXIT; echo "$nosuch" & wait; echo "top goes on"'
# EXIT trap, then top goes on, then EXIT trap
/bin/bash -c 'set -u; trap "echo EXIT trap" EXIT; ( echo "$nosuch" ); echo "top goes on"'
# top goes on, then EXIT trap once
```

## What it costs

A trap that cleans up (removes a scratch folder, stops a server) runs in the child while the top shell is
still working, and removes what the top shell is still using. A check of `BASH_SUBSHELL` or `$$` in the
trap does not stop it.

An EXIT trap also changes how a function in a pipeline ends when its reader exits first: see
[bash 3.2 prints a broken-pipe write error from a function in a pipeline when an EXIT trap is set](bash32-broken-pipe-exit-trap.md).

## Instead

A trap that compares the pid of the shell it runs in with the top shell's pid acts only in the top shell:

```sh
top() { [ "$(exec /bin/sh -c 'echo "$PPID"')" = "$$" ]; }
trap 'top && echo "clean up here"' EXIT
```
