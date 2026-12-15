---
title: "A grep pattern that starts with a dash is read as options, and BSD and GNU grep then differ"
applies: grep, macOS, Linux
checked: "BSD grep 2.6.0-FreeBSD on macOS 27.3, GNU grep 3.8 on Debian 12, 2026-12"
source: "#665"
---

## The fact

grep reads a word that starts with `-` as options, also when it was meant as the pattern. What happens
then depends on the letters in the word and on the grep:

- An unknown letter, such as the `t` of `-tmp-x`: both greps refuse the call with `invalid option`, and
  exit 2.
- A `V`: macOS's grep (BSD grep) prints its version as soon as it reads the `V`, and exits 0 without
  reading its input. `-q` does not silence it. GNU grep reads the whole word first: when another letter
  in it fails, the call fails (for `-Volumes-x`, `-m` takes `es-x` as its count: `invalid max count`, exit
  2), and when every letter is valid, it prints its version and exits 0 too.
- Only valid option letters, such as `-x`: both greps take them as options and the next word as the
  pattern. A file name meant as the input becomes the pattern, and grep reads its standard input instead.

A pattern after `-e`, or after `--`, is read as a pattern whatever its first character, on both greps.

## How to see it

In a folder you made for it:

```sh
printf 'abc\n-Volumes-x\n-tmp-x\n' > in.txt
grep -qxF '-tmp-x' in.txt; echo "rc=$?"        # both: invalid option -- t, rc=2
grep -qxF '-Volumes-x' in.txt; echo "rc=$?"    # BSD: its version, rc=0. GNU: invalid max count, rc=2
grep -qxF '-Vx' in.txt; echo "rc=$?"           # both: the version, rc=0
echo in.txt | grep '-x' in.txt; echo "rc=$?"   # both: in.txt, rc=0 (the pattern was in.txt, the input stdin)
grep -xF -e '-Volumes-x' in.txt; echo "rc=$?"  # both: -Volumes-x, rc=0
grep -xF -- '-tmp-x' in.txt; echo "rc=$?"      # both: -tmp-x, rc=0
```

## What it costs

A pattern taken from a variable can start with a dash: a path with each `/` turned into `-` does. A check
such as `grep -q "$name"` then fails on one system and passes on another. With BSD grep and a value that
starts with `-V`, it exits 0 without looking at its input, so a check that should fail passes: a green
run that tested nothing. The same check on GNU grep, or with another value, fails with an option error
that reads like a broken test.

## Instead

`grep -e "$name"` and `grep -- "$name"` read the value as the pattern on both greps, whatever its first
character. `-e` can be given more than once, and each one names a pattern. After `--`, grep reads no more
options: the next word is the pattern, and the words after it are files.
