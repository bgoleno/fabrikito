---
title: "In Claude Code's Bash tool, `grep` can be a shell function that skips binary and git-ignored files"
applies: Claude Code, zsh, macOS
checked: "Claude Code 2.1.316 with zsh 5.9, bash 3.2.57 and BSD grep 2.6.0-FreeBSD on macOS 27.3, 2026-12"
source: "#668"
---

## The fact

In a Claude Code session whose shell is zsh, the Bash tool runs each command in a shell that loads the
session's shell snapshot. There, `grep` is a shell function, not the system's `grep`: `type grep` says
`grep is a shell function from <snapshot file>`. The function runs a bundled ugrep (7.8.4 here) with
options of its own:

- it skips binary files without a word, whether found by `-r` or named on the command line, and binary
  input on a pipe too;
- under `-r` it skips the files that a `.gitignore` anywhere in the searched tree names, and searches
  hidden files, leaving out `.git` and the other version-control folders (`.svn`, `.hg`, `.bzr`, `.jj`,
  `.sl`). A git-ignored file named on the command line is searched;
- it prints paths found by `-r` without the leading `./`;
- it reads options as ugrep does, so an option the system's `grep` refuses can mean something else
  (`-t` takes a file type), and errors read differently.

For a few options (`-z`, `-Z`, `--null` among them) the function hands the command to the system's
`grep`. `\grep` still runs the function in zsh; `command grep` and the binary's full path run the
system's `grep`.

`find` and `rg` are shell functions in the same tool too: `find` runs a bundled bfs (4.1.1 here). The
`find` commands tried for this page (`-name`, `-E`, `-regex`) printed the same in the tool and in a
script; other options were not compared.

None of this reaches a script, `bash -c` or `zsh -c`: they do not load the snapshot, so `grep` and `find`
there are the system's. `git grep` is git's own search, not the function, so the function does not
change it either.

Not checked: a session whose shell is bash, and Linux.

## How to see it

In the Bash tool, in a folder you made for it:

```sh
printf 'ignored.txt\n' > .gitignore
echo needle > ignored.txt; echo needle > kept.txt; printf 'needle\0bin\n' > bin.dat
type grep                      # grep is a shell function from <snapshot file>
grep --version | head -1       # ugrep 7.8.4 ...
grep -rn needle . | sort       # kept.txt:1:needle   (nothing else, and no message)
grep -c needle bin.dat; echo "rc=$?"   # rc=1, no count
grep -n needle ignored.txt     # 1:needle   (named, so searched)
command grep -rn needle . | sort
# ./ignored.txt:1:needle
# ./kept.txt:1:needle
# Binary file ./bin.dat matches
bash -c 'type grep; grep -rn needle . | sort'
# grep is /usr/bin/grep, then the same three lines as command grep
```

## What it costs

A search typed into the tool can find nothing where a script finds something, with no message to say
a file was left out. A check for a word across a tree misses it in binary files and in git-ignored
folders. A command tried in the tool and then put in a script, or the other way round, prints
differently, so a page, a test or a log that shows one grep's output does not match the other.

## Instead

`command grep`, or the binary's full path (`/usr/bin/grep` on macOS), runs the system's `grep` in the
tool, binary and git-ignored files included. A command run through `bash -c`, or in a script, sees the
same `grep` the script will. `type grep` says which one a shell will run.
