---
title: "GitHub's hosted `macos-26` runner image has no `timeout` command"
applies: GitHub Actions, macOS, Homebrew
checked: "the hosted image macos-26-arm64 20261207.0551.1 (macOS 26.7.3, build 25G342, runner 2.338.2) with Homebrew's coreutils 9.12_1, read from a job's log; macOS 27.3 (build 26C60) for the comparison, 2026-12"
source: "#716"
---

## The fact

A job on GitHub's hosted `macos-26` runner finds no `timeout`: `command -v timeout` prints nothing
there and fails. Nothing on the job's `PATH` provides one, on macOS 26.7.3.

GNU's `timeout` is part of coreutils. Homebrew's coreutils (9.12 here) puts it in Homebrew's `bin`
folder under two names, `timeout` and `gtimeout`. Homebrew's note after the install says that the
commands macOS provides too were installed with the prefix `g`; `timeout` got both names.

macOS 27.3 has a `timeout` of its own, `/usr/bin/timeout`. It is not GNU's: it refuses `--version`,
and its usage line names `-f`, `-k`, `-p`, `-s` and `-v`, each with a long form. At the limit it
ends the command and exits 124.

Not checked: the other hosted macOS images, a Mac with macOS 26 that is not a hosted runner, and
which names Homebrew's coreutils installs on macOS 27.

## How to see it

Anywhere: it only reads, and the two timed commands end by themselves. The runner's lines come from
steps that ran under bash; after the install, one `command -v` call that named both printed the two
paths. The macOS 27.3 lines are the same in `sh`, bash and zsh.

```sh
sw_vers -productVersion
command -v timeout; echo "rc=$?"
# macOS 26.7.3 on the hosted runner, as the image comes: nothing, and a failing status
# the same job after it installed Homebrew's coreutils: /opt/homebrew/bin/timeout
# macOS 27.3: /usr/bin/timeout, rc=0
command -v gtimeout; echo "rc=$?"
# the runner, as the image comes: not read
# the same job after the install: /opt/homebrew/bin/gtimeout
# macOS 27.3: nothing, rc=1
timeout --version 2>&1 | head -1
# macOS 27.3: timeout: unrecognized option `--version'
timeout 1 sleep 5; echo "rc=$?"
# macOS 27.3: rc=124
perl -e 'alarm 1; exec @ARGV' sleep 5; echo "rc=$?"
# macOS 27.3: rc=142 (128 + 14, SIGALRM)
```

## What it costs

A script or a workflow step that limits a command with `timeout` passes on Linux and on a Mac that
has one. On the hosted `macos-26` runner the shell finds no such command (bash says
`timeout: command not found` and gives 127), so the step fails before the command it was to limit
has run. A script that reads `timeout --version` to tell which one it has gets an error from
macOS 27's.

## Instead

A job that installs Homebrew's coreutils has GNU's `timeout`, as `timeout` and as `gtimeout`. A
script that asks `command -v` for `timeout` and then for `gtimeout` finds one on the runner after
that install and on macOS 27.3. `perl` sets a time limit with no install: `alarm` before `exec`
ends the command by SIGALRM at the limit, and the shell reports 142. That line was run on
macOS 27.3, not on the runner image.
