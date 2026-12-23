---
title: "`git merge-tree --write-tree --quiet` can exit 0 on a merge that conflicts"
applies: git
checked: "git 2.54.0 (Apple Git-157) on macOS 27, 2026-12"
source: "#819"
---

## The fact

`git merge-tree --write-tree A B` exits 0 for a clean merge and 1 for a merge with conflicts, as its
manual's EXIT STATUS section says. With `--quiet`, which the manual describes as letting it "exit
early when it finds a conflict", the same conflicted merge can exit 0, as if it were clean.

It was seen when a folder changed on both sides sorts after the conflicted file's folder: a conflict in
`d/x`, plus a change on both sides to `e/y`. With the two folders swapped (the conflict in `e/x`, the
change on both sides in `d/`), with the change on both sides in a top-level file or inside `d/`, or with
`e/y` changed on one side only, `--quiet` exits 1, as it should.

A reading of git's `merge-ort.c` gives a likely cause. `process_entries` walks the changed paths in
reverse order, last path first, so a folder that sorts after the conflicted file is reached first. With
`--quiet` the walk stops at the first entry not marked clean. A folder changed on both sides is such an
entry: `process_entry` returns early for a folder without marking it clean, while a folder changed on one
side only can be resolved whole, and marked clean, before the walk. So the walk stops at that folder with
no conflict recorded yet, and the merge reports clean.

## How to see it

In a folder you make for it: it writes only there. Side `a` and side `b` each change line 1 of `d/x` (a
conflict) and a different line of `e/y` (a clean merge, but a change on both sides).

```sh
cd "$(mktemp -d)"
git init -q -b main r && cd r
git config user.name t && git config user.email t@t
mkdir d e && printf '1\n' > d/x && printf 'a\nb\nc\nd\ne\n' > e/y
git add -A && git commit -qm base
git switch -qc a && printf 'A\n' > d/x && printf 'A1\nb\nc\nd\ne\n' > e/y && git commit -qam a
git switch -q main && git switch -qc b && printf 'B\n' > d/x && printf 'a\nb\nc\nd\nE5\n' > e/y && git commit -qam b
git merge-tree --write-tree --quiet a b; echo $?
# 0
git merge-tree --write-tree --name-only a b; echo $?
# <tree id>
# d/x
#
# Auto-merging d/x
# CONFLICT (content): Merge conflict in d/x
# Auto-merging e/y
# 1
```

Not checked: other git versions, Linux, and whether git's maintainers already know of it.

## What it costs

A check that runs `git merge-tree --write-tree --quiet` to ask whether two branches merge cleanly says
yes for a merge that conflicts. It looks right in a simple test, since a conflict alone, or one in a
folder that sorts last, still exits 1.

## Instead

Do not rely on `--quiet`'s exit status. Run `git merge-tree --write-tree --name-only A B` and read its
exit status: 0 is a clean merge, 1 is a merge with conflicts, and anything else is an error. Its output
names the conflicted paths after the tree id; discard it (`> /dev/null`) when you need the status only.
