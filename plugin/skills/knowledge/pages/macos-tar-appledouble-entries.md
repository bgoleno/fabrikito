---
title: "macOS tar adds a hidden `._` entry for each file with an extended attribute, and GNU tar extracts it"
applies: macOS, Linux
checked: "bsdtar 3.5.3 on macOS 27.3 and GNU tar 1.35 on Ubuntu 24.04, 2026-12"
source: "#844"
---

## The fact

macOS's `tar` (bsdtar) writes an extra AppleDouble entry, `._<name>`, into the archive before each file
or folder that carries an extended attribute, to hold that attribute. In the runs here every file and folder made carried
`com.apple.provenance`, which macOS sets itself, so every entry got one. bsdtar's own
`tar -tf` does not list these entries, and its own extraction folds them back into attributes. GNU tar
lists them and extracts them as ordinary files.

It was seen when a tree made with macOS `tar` was unpacked on Linux: 177 of its 354 entries were
AppleDouble files, counted with Python's `tarfile`. A `git archive` tar of the same tree held none.

`COPYFILE_DISABLE=1` in bsdtar's environment, or its `--no-mac-metadata` option, leaves them out.

Not checked: other macOS versions, and other tar programs on Linux. `xattr -c` did not remove
`com.apple.provenance` here, so a file with no attribute at all was not tried.

## How to see it

In a folder you made for it, on macOS, with Python 3. The folder name `t` and its files are made here.

```sh
mkdir t && printf 'a\n' > t/a.txt && printf 'b\n' > t/b.txt
xattr -w com.example.note hi t/a.txt
xattr -l t t/a.txt t/b.txt        # each carries com.apple.provenance; a.txt also com.example.note
tar -cf x.tar t
tar -tf x.tar                     # t/ t/b.txt t/a.txt
python3 -I -c 'import sys, tarfile; print([m.name for m in tarfile.open(sys.argv[1])])' x.tar
# ['._t', 't', 't/._b.txt', 't/b.txt', 't/._a.txt', 't/a.txt']
COPYFILE_DISABLE=1 tar -cf y.tar t
python3 -I -c 'import sys, tarfile; print([m.name for m in tarfile.open(sys.argv[1])])' y.tar
# ['t', 't/b.txt', 't/a.txt']
```

On Linux, `tar -xf x.tar` with GNU tar writes `._t`, `t/._a.txt` and `t/._b.txt` beside the real files;
`tar -xf y.tar` writes only `t`, `t/a.txt` and `t/b.txt`.

## What it costs

A tree packed on macOS and unpacked on Linux holds a `._` file beside each real one. A check that refuses
unexpected files fails, a glob or a `find` picks up files nobody wrote, and a count of entries is about
twice what it should be. Listing the archive with macOS `tar -tf` does not show it.

## Instead

To ship a tree from macOS to Linux, make the archive with `git archive` (it writes no attributes), or run
bsdtar with `COPYFILE_DISABLE=1` in its environment. Check the result with a reader other than bsdtar,
such as GNU tar's `tar -tf` or Python's `tarfile`, and look for names that start with `._`.
