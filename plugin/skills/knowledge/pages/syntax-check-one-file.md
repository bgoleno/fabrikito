---
title: "`bash -n` and `ruby -c` check only the first file they are given"
applies: bash, ruby
checked: "bash 3.2.57 and ruby 2.6.10 on macOS, 2026-12"
source: "#328"
---

## The fact

`bash -n a.sh b.sh` reads only `a.sh`. bash takes its first operand as the script and the ones after it
as that script's arguments (`$1`, `$2`), so `b.sh` is never parsed. `ruby -c a.rb b.rb` does the same:
`b.rb` becomes the script's `ARGV`. Both exit 0 when the first file is valid, whatever the others hold.

## How to see it

In a folder you made for it:

```sh
printf 'echo ok\n' > good.sh
printf 'if then\n' > bad.sh
bash -n good.sh bad.sh; echo "rc=$?"    # rc=0: bad.sh was not read
bash -n bad.sh good.sh; echo "rc=$?"    # a syntax error, rc=2
printf 'puts 1\n' > good.rb
printf 'def x(\n' > bad.rb
ruby -c good.rb bad.rb; echo "rc=$?"    # Syntax OK, rc=0
```

## What it costs

A check written over a glob, such as `bash -n lib/*.sh`, passes with a broken file anywhere after the
first one. The syntax error then shows up later, in review or in a run.

## Instead

Given one file per call, each checks that file. A loop that calls it once for each file, and keeps a
failure, checks them all:

```sh
bash -c 'rc=0; for f in "$@"; do bash -n "$f" || rc=1; done; exit $rc' check lib/*.sh
bash -c 'rc=0; for f in "$@"; do ruby -c "$f" || rc=1; done; exit $rc' check lib/*.rb
```
