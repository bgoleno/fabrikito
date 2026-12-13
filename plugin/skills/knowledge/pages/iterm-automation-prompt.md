---
title: "Scripting iTerm needs a macOS Automation grant, and osascript waits while its prompt is open"
applies: iTerm, osascript, macOS
checked: "iTerm 3.7.9 on macOS 27.3, the line run once by the owner from an iTerm tab with iTerm running (no seat runs it, #510): it printed 1, rc 0, and no Automation prompt was shown, 2026-12"
source: "#510"
---

## The fact

An AppleScript sent to iTerm, by `osascript` or any other program, is an Apple event. macOS lets a
program send Apple events to another only with an Automation grant (System Settings, Privacy and
Security, Automation). The first time, macOS shows a prompt to allow it, and the sending call waits until
someone answers it. With nobody at the screen, it waits forever. A program refused the grant gets an
error instead.

## How to see it

A seat does not run this: the person at the Mac's screen does, since the prompt it can open is on that
screen, and answering it changes the Mac's privacy settings. A `tell` to an application that is not
running starts it first, so the call counts windows only when iTerm is already running. A time limit
that `perl` sets before it runs `osascript` stops the call when no answer comes.

```sh
perl -e 'alarm 30; exec @ARGV' osascript -e 'if application "iTerm2" is running then' -e 'tell application "iTerm2" to count windows' -e 'else' -e '"not running"' -e 'end if'; echo "rc=$?"
# a number, rc=0: the grant is there
# not running, rc=0: iTerm is not running, and nothing was sent to it
# an error, rc=1: the grant was refused
# nothing for 30 seconds, then rc=142 (SIGALRM): a prompt is waiting, or iTerm did not answer
```

## What it costs

A script that drives iTerm, run where nobody sees the screen, stops with no message and holds whatever
waits for it.

## Instead

A call with a time limit ends either way. Its result tells the grant apart from a waiting prompt, so a
script can say which and go on.
