---
title: "Scripting iTerm needs a macOS Automation grant, and osascript waits while its prompt is open"
applies: iTerm, osascript, macOS
checked: "not run: from fabrikito's own time limit on osascript and its message (iTerm 3.7.9 on macOS 27 in use), 2026-12"
source: "#510"
---

## The fact

An AppleScript sent to iTerm, by `osascript` or any other program, is an Apple event. macOS lets a
program send Apple events to another only with an Automation grant (System Settings, Privacy and
Security, Automation). The first time, macOS shows a prompt to allow it, and the sending call waits until
someone answers it. With nobody at the screen, it waits forever. A program refused the grant gets an
error instead.

## How to see it

macOS has no `timeout` command. A time limit that `perl` sets before it runs `osascript` stops the call
when no answer comes. The call only reads, but the first time it can open the prompt on the screen of
whoever is logged in.

```sh
perl -e 'alarm 30; exec @ARGV' osascript -e 'tell application "iTerm2" to count windows'; echo "rc=$?"
# a number, rc=0: the grant is there
# an error, rc=1: the grant was refused
# nothing for 30 seconds, then rc=142 (SIGALRM): a prompt is waiting, or iTerm did not answer
```

## What it costs

A script that drives iTerm, run where nobody sees the screen, stops with no message and holds whatever
waits for it.

## Instead

A call with a time limit ends either way. Its result tells the grant apart from a waiting prompt, so a
script can say which and go on.
