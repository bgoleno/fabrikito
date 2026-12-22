---
title: "git's error for a branch under an existing branch differs with loose and packed refs"
applies: git, macOS
checked: "git 2.54.0 (Apple Git-157) on macOS 27, 2026-12"
source: "#785"
---

## The fact

git refuses a branch whose name sits under an existing branch (`tt/x` beside `tt`), and the reverse (`a`
beside `a/b`). The words of its error depend on how the repository stores that existing ref:

- **Loose** (a file under `.git/refs/heads/`, as `git branch` writes it):
  `fatal: cannot lock ref 'refs/heads/tt/x': 'refs/heads/tt' exists; cannot create 'refs/heads/tt/x'`
- **Packed** (a line in `.git/packed-refs`, after `git pack-refs --all` or `git gc`), and in a
  repository made with `--ref-format=reftable`:
  `fatal: 'refs/heads/tt' exists; cannot create 'refs/heads/tt/x'`

`git branch`, `git switch -c` and `git worktree add -b` print the same line, on stderr, in both cases.
Their exit status does not change with it: 128 for `branch` and `switch -c`, 255 for `worktree add`,
which also prints `Preparing worktree (new branch 'tt/x')` on stderr first and leaves no worktree behind.

Refs can be packed without a command of your own. With no maintenance settings in the git config,
`git maintenance run --auto` packed every loose ref of a repository once it held 16 loose branches, and
left 15 alone. A `git fetch` runs that maintenance, whether or not it brings in anything: in a clone
with 202 loose branches, one fetch packed them all. In a clone with 15, a fetch that brought in nothing
left them loose, and one that brought in a commit packed them; that fetch had also written a loose
`refs/remotes/origin/main`. A fresh `git clone` keeps the checked-out branch loose, and a `git branch`
after it writes a loose ref.

## How to see it

In a folder you make for it: it writes only there.

```sh
cd "$(mktemp -d)"
git init -q -b main r && cd r
git -c user.name=t -c user.email=t@t commit -q --allow-empty -m one
git branch tt
git branch tt/x
# fatal: cannot lock ref 'refs/heads/tt/x': 'refs/heads/tt' exists; cannot create 'refs/heads/tt/x'
git pack-refs --all
git branch tt/x
# fatal: 'refs/heads/tt' exists; cannot create 'refs/heads/tt/x'
git worktree add --no-track -b tt/x -- ../w main
# Preparing worktree (new branch 'tt/x')
# fatal: 'refs/heads/tt' exists; cannot create 'refs/heads/tt/x'
cd .. && git init -q -b main m && cd m
git -c user.name=t -c user.email=t@t commit -q --allow-empty -m one
for i in $(seq 15); do git branch "b$i"; done
git -c maintenance.autoDetach=false maintenance run --auto
ls .git/refs/heads | wc -l
# 0: the 16 loose branches are now in .git/packed-refs
```

## What it costs

A test that matches `cannot lock ref` passes while the repository's refs are loose and fails once they
are packed, with no change to the test or the code under test. Whether they are packed depends on what
ran in that repository before, such as a fetch's automatic maintenance, so the failure comes and goes.

## Instead

Match the part both forms hold, `cannot create 'refs/heads/<name>'`, as a fixed string
(`grep -F "cannot create 'refs/heads/tt/x'"`). Or check the outcome rather than the words: the command
fails, and `git rev-parse --verify -q refs/heads/tt/x` still fails after it. A test that must see one
form makes it so first: `git pack-refs --all` for the packed form.
