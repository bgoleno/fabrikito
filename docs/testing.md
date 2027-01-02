# Testing

How to run a live test without touching the team you work with, and how the end-to-end test is built
and judged.

## Live tests

A live test (a throwaway team with a real `claude`, or anything else that starts tmux sessions) runs on a
private tmux server through `test/live-env.sh`, never on the server you work in:

```
d=$(test/live-env.sh new)                                  a private folder: tmux/, state/
test/live-env.sh run "$d" ./fabrikito -c /path/to/throwaway.yaml up
test/live-env.sh run "$d" tmux ls                          any command, with TMUX_TMPDIR=$d/tmux and
                                                           TEAM_STATE_DIR=$d/state (absolute), TEAM_VIEW=0,
                                                           TEAM_ROLE=live-test (the driver label), a calling
                                                           seat's own variables unset (below), and a run
                                                           lock of its own
test/live-env.sh down "$d"                                 stop its tmux server, remove the folder
```

A throwaway team file without `sessions.tmux_server` runs on a server of its own, as every team does since
0.5.0 ([#323](../../../issues/323)): its socket is `$d/state/tmux/server`, the path
`test/live-env.sh run "$d" ./fabrikito -c /path/to/throwaway.yaml check` prints. Reach it with
`test/live-env.sh run "$d" tmux -S "$d/state/tmux/server" ls`; a plain `tmux ls` there lists the private
server under `$d/tmux`, where only a team with `sessions.tmux_server: default` runs. `down` stops both. A
throwaway team that 0.4.0 started is on that private server, not on its own: stop it with 0.4.0's
`test/live-env.sh down` before you upgrade, as for a real team ([Release notes: 0.5.0](release-0.5.0.md)).

Always name the throwaway team file with `-c`. The helper drops a seat's `TEAM_CONFIG`, but without `-c`
the launcher would still fall back to `teams/team.yaml` next to it, which is where a real team's file
usually is. So `up`, `down` and `migrate` refuse to run without `-c` in the helper's environment, and in
a seat's ([Which team file](commands.md#which-team-file)).

Each call checks the folder on its own (made by `new`, its tmux folder not `/tmp`), so it works from a fresh
shell each time. Setting `TMUX_TMPDIR` by hand is easy to get wrong: tmux 3.7 follows `$TMUX` when it is set,
and falls back to the default server, silently, when `TMUX_TMPDIR` is empty or names a folder that does not
exist. A value with a colon is one folder to tmux, not a list, and a file there makes tmux fail every call; the
launcher follows the first and refuses the second ([#605](../../../issues/605), `sessions` in
`teams/example.yaml`). A throwaway team's worktrees on the volume are not removed by `down`; remove them by their paths.

`run` also puts the [tmux guard](#the-tmux-guard) first on `PATH`, for that folder: a tmux call the command
makes, or a command it runs makes, gets through only to a socket inside `$d`, whatever `TMUX`,
`TMUX_TMPDIR`, `-L` or `-S` it comes with. Any other call fails with a message that names it
(`tmux-guard: refused: tmux kill-server: ...`). The seats of a team started in the environment are held
too ([#353](../../../issues/353)): `run` names the guard's folder in `TMUX_GUARD_DIR`, and `up` then starts
each seat's pane in a bash that reads no startup file, with the guard first on `PATH`, puts it first again
in the seat's launch script, and has the session start hook put it first for the seat's Bash tool
([The tmux guard](#the-tmux-guard) says what each of the three depends on). Not held: a command that runs
tmux by its full path or sets its own `PATH`, and a shell a person starts by hand inside a pane, whose
startup files build `PATH` again. `run` sets no `HISTFILE`: what is typed into such a pane's bash is saved
where bash saves it by default, `~/.bash_history`, as the login shell's was saved to its own history file
before.

The helper refuses to work without the guard first. From a checkout whose path holds a colon, every command
is refused before anything is made: the guard's folder would go into `PATH` as two entries. And `run` and
`down` stop when the `tmux` a command finds is not the guard once it is on `PATH`, as it is when the shell
that calls the helper exported a function named `tmux`.

`run` also gives the environment a run lock of its own ([#348](../../../issues/348)): `FABRIKITO_RUN_LOCK`
names `$d/lock/run-exclusive.lock`, whatever the caller had, and so does the old name `FACTORY_RUN_LOCK`,
which a release from before the rename reads, and 0.4.0 when the new name is unset; 0.5.0 does not
([#911](../../../issues/911)). A `run-exclusive` inside the environment, such as the gate a
throwaway seat runs, then never takes a ticket in, or holds, the host's real lock
([One heavy run at a time](gate.md#one-heavy-run-at-a-time)), where it would wait behind the real team's
runs. Sessions on the environment's tmux server, a throwaway team's seats among them, have the variables
too. `down` removes the lock with the folder.

`run` gives the command the same environment whichever shell calls it, a seat's or a terminal's
([#329](../../../issues/329)). The private tmux server takes its environment from the run that starts it, and
every session on it, a throwaway team's seats among them, inherits that. So before it sets its own names,
`run` clears what makes a shell a seat's:

- every `TEAM_*` variable (it then sets `TEAM_STATE_DIR`, `TEAM_VIEW` and `TEAM_ROLE` as above);
- every variable whose name starts with `CLAUDE`, Claude Code's own process variables and any other
  `CLAUDE_*` setting among them, except the three below;
- `TMUX`, `TMUX_PANE`, `DISABLE_AUTOUPDATER` and a run-exclusive holder's marker
  (`FABRIKITO_RUN_EXCLUSIVE_HELD`, `FACTORY_RUN_EXCLUSIVE_HELD`);
- when it is called from Claude Code, what Claude Code's Bash tool sets beside its own names: `AI_AGENT`,
  `COREPACK_ENABLE_AUTO_PIN`, `NoDefaultCurrentDirectoryInExePath`, and `GIT_EDITOR` when it is `true`.

What a live test needs from its caller is passed on as the caller has it: `PATH` (where `claude` and the
other tools are, with the guard put first), `HOME` (Claude Code's settings and sign-in under `~/.claude`),
`TMPDIR`, the locale, `ANTHROPIC_*` and every other variable not named above. Three `CLAUDE` names are passed
on too, as what a throwaway `claude` needs to sign in and reach its service: `CLAUDE_CODE_OAUTH_*` (the
sign-in), `CLAUDE_CONFIG_DIR` (the folder that holds it, which `up` hands to a seat only when its own
environment has it) and `CLAUDE_CODE_USE_*` (the provider). The comment at the top of `test/live-env.sh`
gives the reason for each. A test that needs another variable passes it after `run`, for example
`test/live-env.sh run "$d" env NAME=value ./fabrikito ...`.

A `tmux kill-server` or `tmux kill-session` that a seat types is denied by a permission rule, with or
without `-S`, `-L` and `-t` ([Safety](safety.md)). `test/live-env.sh down` is how a test server is stopped,
and `test/live-env.sh run "$d" tmux kill-session -t <name>` ends one session on it.

`down` stops the servers first, each by its own socket, and then removes the folder. A program that the stop
ends can still write into the folder while it is being removed: a team's memory watcher writes its stop line
to `<state>/resources.log` as its session ends, and that can make the file again after the removal has
passed it ([#930](../../../issues/930)). So `down` removes the folder again while something is left, at most
10 times, 0.2 seconds apart, and stops at the first try that leaves nothing. If the folder is still there
after that, `down` exits non-zero and lists what is left.

## The end-to-end test

`env -u TMUX TEST_VOLUME=/Volumes/YourDrive test/e2e.sh` runs the launcher against a throwaway repo with a
stand-in `claude` on a private tmux server. That is the one command, for a seat and for anyone else.

### On Linux

The same suite runs on both platforms. A case that can run on one platform only prints
`skip: <name> (<platform> only: <why>)` on the other and is counted in the result line
([Its result](#its-result)).

`TEST_VOLUME` on Linux names a real mount point you can write to, mounted with `exec`, as on macOS it
names a mounted volume. A tmpfs does, and is what the CI job uses:

```
sudo mkdir -p /mnt/fab-e2e
sudo mount -t tmpfs -o "size=2g,exec,mode=0755,uid=$(id -u),gid=$(id -g)" fab-e2e /mnt/fab-e2e
env -u TMUX TEST_VOLUME=/mnt/fab-e2e test/e2e.sh
```

The end-to-end test needs no locale of its own. On macOS ([#366](../../../issues/366)) and on Linux
([#611](../../../issues/611)) it gives the same result with no locale, with `LC_ALL=C` and under a UTF-8
locale: its own checks read as UTF-8 whatever the locale. Without a UTF-8 locale on Linux, `check` prints
a warning about the locale in its host block, and the case that expects no warning at all leaves that one
out. `up` itself does need a UTF-8 locale on Linux ([Linux](commands.md#linux)).

One more thing the run needs, which a CI runner has and a minimal container may not
([#487](../../../issues/487)): **a home folder apart from the run's folders.** Some settings cases name
the home folder, and the folder that holds it, and expect the refusal that names the home folder. If that
holding folder also holds `TMPDIR` (where the run keeps its state folder) or the test volume, an earlier
refusal answers first (`... is this team's own state folder, holds it or sits inside it`) and the case
fails. The same goes for a `TMPDIR` inside the home folder. So keep `TMPDIR` and the test volume out of
`HOME` and out of the folder that holds `HOME`. A `HOME` of `/tmp/home`, with the test volume or `TMPDIR`
at `/tmp`, fails.

A run in a container, with the tmpfs above, that meets it:

```
export HOME=/tmp/h/home TMPDIR=/tmp/fab-e2e-tmp
mkdir -p "$HOME" "$TMPDIR"
env -u TMUX TEST_VOLUME=/mnt/fab-e2e test/e2e.sh
```

The smallest host the suite is supported on has 8 GB of RAM, as for running a team
([Requirements](commands.md#requirements), [#667](../../../issues/667)). Below that it still runs, and the
cases that run `check` still pass: they work out what it prints from the RAM the platform layer reads. On a
host where `check` rightly warns, a case that expects no warning expects that one (`small_host_warn` in
`test/e2e/lib.sh` for the warning one team gets). That is a host where one team's limit is under a job of
the default size and its `claude` (under about 4.7 GB), or under the 5 GB that one case sets as the team's
limit (under about 6.7 GB). The config area was run at 4 GB, 7.7 GB and 16 GB in a Linux container with a
faked `/proc/meminfo`, and the whole suite at 4 GB on macOS with the RAM the platform layer reads faked; the
hosted macOS runner has 7 GB ([On a hosted macOS runner](#on-a-hosted-macos-runner)).
No run has been made below 4 GB.

The run takes the host's run lock as it does on macOS ([One heavy run at a time](gate.md#one-heavy-run-at-a-time)).

A GitHub Actions job (`.github/workflows/linux.yml`) runs the syntax checks, `test/lint-portable.sh`
and the whole end-to-end test on `ubuntu-24.04`, on every pull request, every push to `main` and every
push to a `stack/` branch ([#732](../../../issues/732)), and by
hand (`gh workflow run linux.yml --ref <branch>`). Its check, `gate`, is required before a merge to
`main`.

The job runs the end-to-end test in lanes ([A run in lanes](#a-run-in-lanes), [#936](../../../issues/936)):
`E2E_JOBS` in the workflow file says how many. It is one run, under one run lock, with one `RESULT` line
that names its lanes, and it is the whole suite: the whole run a merge gate cites. In one shell the run
had grown past the job's time limit's margin; with 2 lanes it took 90 minutes on #936's pull request, where 3
took 96.

The job gives the end-to-end test a time limit of 205 minutes (`E2E_MINUTES` in the workflow file): set
for the run in one shell, the slowest green run on record 1.4 times over, for a slow runner, with room
for the suite to grow, and now a backstop. The measurements it rests on are in a comment beside it
([#689](../../../issues/689), [#787](../../../issues/787), [#936](../../../issues/936)).
A run that reaches the limit fails the check, but
it is not a failing case. The job then shows an error, `e2e stopped before its RESULT line`, among the
check's annotations and in its summary. The error names the limit, the area the run was in (in a laned
run, the area each stopped lane was in, as the run prints them once its lanes have stopped), and how many
`FAIL` lines it had printed until then. The same error, with the exit status in place of the limit, shows
a run that ended some other way before its `RESULT` line. A check that failed with a `RESULT` line and no
such error failed on its cases: look for its `FAIL` lines. The job as a whole has a limit too, 215 minutes
(`timeout-minutes`): only a backstop, 10 minutes past the test's.

That job is the reference setup for a Linux run: its mounts, its `TMPDIR` (with a comment that says
why) and its command are in [`.github/workflows/linux.yml`](../.github/workflows/linux.yml). It sets
no locale of its own. When a local Linux run fails where the job passes, compare its environment with the
job's first.

### On a hosted macOS runner

A second GitHub Actions job (`.github/workflows/macos.yml`, [#702](../../../issues/702)) runs the syntax
checks, `test/lint-portable.sh` and the whole end-to-end test on a GitHub-hosted macOS runner (`macos-26`,
arm64), on every pull request and every push to a `stack/` branch. The runner has 7 GB of RAM (its
`Show the tools` step prints `hw.memsize`), under the 8 GB the suite is supported on; the suite passes there
([#667](../../../issues/667)). Its check, `e2e-macos`, is not
required before a merge to `main` by GitHub, but the merge train needs its run on the stack's
`stack/` push to pass before it merges anything ([Before a merge](gate.md#before-a-merge)).

Both jobs run on a push to a `stack/` branch ([#732](../../../issues/732)) so that the merge train can
cite a whole run on the exact tree it merges: it pushes the top commit of the stack it gates to such a
branch. A push runs on the pushed commit itself, not on a merge with `main`, with the workflow files in
that commit. The run is cited by its commit, not by its branch. On a push, the macOS job's notice of how
long it waited for a runner says the event gives no time to compare with.

Such a runner has no volume but its boot disk, so the job makes the test volume: a blank APFS disk image,
attached at `/Volumes/fab-e2e`. With Homebrew it installs tmux, and GNU `timeout` for the time limit. It
puts `/usr/bin` and `/bin` first on `PATH`, so the launcher runs on the system ruby. The time limit is
this job's own: 240 minutes for the end-to-end test (`E2E_MINUTES`), found the same way as the Linux
job's, with the measurements it rests on in a comment beside it, and 250 for the job as a whole
(`timeout-minutes`). It runs in lanes as the Linux job does ([#936](../../../issues/936)), works as the
Linux job's does and shows the same error ([On Linux](#on-linux)).
The job also shows three notices among the check's annotations: the result line with the minutes the run
took, the second each area started at (lane by lane, each from its lane's start), and how long the job
waited for a runner.

In one shell a whole run there had grown to about three and a half hours by late December 2026, close
to the time limit; with 3 lanes it took 112 minutes on #936's pull request, where 2 took 146
([#936](../../../issues/936)). GitHub runs 5 macOS jobs at once for an account on its Free, Pro
and Team plans, so a sixth waits until one ends. A newer head of a pull request cancels the run for its
older head. A push to a `stack/` branch cancels only an older run on the same branch, so two stacks
pushed at once both run.

The run is not started from a tmux pane, so the one case that needs a tmux server among the run's
ancestors is a counted skip there: the result line has one `pass` fewer and one `skip` more than a run of
the same tree that a seat starts.

### One run at a time

The run takes the host's run lock itself ([#309](../../../issues/309)): after its first checks it starts
itself again under `fabrikito run-exclusive`, so only one heavy run loads the machine at a time
([One heavy run at a time](gate.md#one-heavy-run-at-a-time)), whoever starts it and without anyone having
to remember the lock. While another run holds the lock it waits, and prints who holds it and since when;
Ctrl-C or TERM while it waits ends it before anything is made. With no other run on the machine the lock
is free and the run starts at once. Started under `run-exclusive` already, it does not wait for itself.
Inside, the run uses a lock of its own for its run-exclusive cases, never the real one.

The run that starts after the wait reads the tree again, so it tests the tree as it is then. When the
tree is the top of a git checkout, the run notes its commit and its changed and new files before it
waits, and stops (exit 64, before anything is made) if either differs afterwards: a result for a commit
other than the one you queued is worse than none. It does not see a further edit to a file that was
already changed when the run was queued, and it checks nothing where git cannot describe the tree. So
for a run that will wait while you go on working, queue it from an export or a separate worktree of
the commit, and keep working in your own tree.

`E2E_NO_LOCK=1` (exactly `1`; any other value takes the lock) runs it without the lock:

```
E2E_NO_LOCK=1 env -u TMUX TEST_VOLUME=/Volumes/YourDrive test/e2e.sh
```

That is right only where no other heavy run can be on the machine and the lock is in the way: a CI
runner or a container that runs one job and has no home folder the lock's file can be made in. On a
machine you share with a team, or with your own second terminal, leave it out: a free lock costs nothing.
The stand-in runs inside `test/e2e-exit-trap.sh` set it too, as they take a few seconds and start nothing.
It is also how to trace a whole run: `bash -x test/e2e.sh` traces only up to the lock step, where the
run starts itself again, and with `E2E_NO_LOCK=1` there is no second start.

### More than one run at a time

A host with spare cores and memory can let more than one heavy run hold the lock at once
([#559](../../../issues/559)). The number is in a file next to the lock, `run-exclusive.slots`, which holds
a whole number and nothing else. The file and its folder must be yours alone, or every run refuses
them, so make them under a umask that leaves the group and others out (a umask of 0002, Ubuntu's for
users, would leave the file writable by its group). On macOS:

```
(umask 077; mkdir -p "$HOME/Library/Application Support/fabrikito" && echo 2 > "$HOME/Library/Application Support/fabrikito/run-exclusive.slots")
```

On Linux:

```
(umask 077; mkdir -p "$HOME/.local/state/fabrikito" && echo 2 > "$HOME/.local/state/fabrikito/run-exclusive.slots")
```

`echo` into a file that is already there keeps its mode: if one was made before with another umask, run
`chmod 600` on it. With no file the number is 1, and runs go one at a time as before. `fabrikito check` shows the number in force and where it came from, on its `run lock` line.

- The file is the host's setting, for every team and seat of this user. No team file sets it.
  `FABRIKITO_RUN_SLOTS` can only lower it, never raise it, and only for the runs that set it: a run with
  `FABRIKITO_RUN_SLOTS=1` competes for the first place alone, so runs that all set it go one at a time,
  while the total on the host never goes above the file's number.
- A value that is not a whole number from 1 to the host's core count, in the file or the variable, is
  refused before anything runs, naming the value and where it came from. So is a file that is a link,
  another user's, or writable by its group or others.
- Runs still go in the order they came: the earliest waiting run takes the first free place it may
  take. A run lowered to 1 at the head of the queue waits for the first place even while another is
  free, and the runs behind it wait with it. A waiting run names who holds each place. The e2e's own lock step and `fabrikito run-exclusive` follow the same
  number; a run started inside one that holds a place (a gate calling it again) takes no second place,
  and `E2E_NO_LOCK=1` still runs without the lock.
- A 0.4.0 run takes the same places as a run of this version, and in place 1 it also takes the old-name
  lock of a checkout from before the rename ([#273](../../../issues/273)). This version takes no old-name
  lock ([#911](../../../issues/911)), so a run of a checkout from before 0.4.0 does not count against the
  number. A run of 0.3.0 reads no number: its runs still go one at a time among themselves.
- A number lowered while runs hold the places above it does not end them: they finish, and no run that
  starts afterwards takes those places. A run already waiting when it was lowered keeps the number it
  read when it started, and may still take one of them.

What to watch with 2 or more:

- **Memory.** A whole e2e run uses about half a core and starts many short processes. Check the free
  memory while two run (`vm_stat` on macOS, `free -m` on Linux): a host that starts to swap is slower
  with two runs than with one. The Linux container runs use memory of their own (#490 is a case that
  fails on a host with about 8 GB).
- **The [#101](#the-one-failure-to-rerun) failure.** More runs at once means more load, and under heavy load
  a run can fail one assertion with `echo: write error: Interrupted system call`. That exact message is
  the one failure to rerun. Any other failure that appears only with two runs at once is a real
  finding: report it with the number in force and the load at the time.

What two runs at once keep apart ([#701](../../../issues/701)). Each item is the run's own, so two runs on one
host, from one checkout or two, on one test volume, cannot damage each other's:

- **The scratch folder.** `mktemp -d` under `TMPDIR` makes it, with a name no other run under that `TMPDIR`
  has. Its name is the run's name below.
- **The test volume.** The run's folder there is `Projects/_teamtest-<run's name>-<pid>`, and every other
  folder a case makes outside the scratch folder is named the same way (`_teamtest-state-<name>-<pid>`,
  `e2e-ks-<name>-<pid>`). Neither part is enough alone: two runs in separate pid namespaces (containers)
  that share one volume can have the same pid, and the run's name is unique only among runs under one
  `TMPDIR` (each seat has its own). On one host the pid tells two runs apart.
- **The tree under test.** No case writes into it. A case that needs a `.state` beside an install makes a
  copy of the install in the scratch folder. The run fails if it made a `.state` in the tree. If the tree
  already had one, it only notes a change there, since a team may run from that checkout.
- **tmux.** `TMUX_TMPDIR` is in the scratch folder, the tmux guard's roots are the scratch folder, and the
  run stops servers only by a socket under it.
- **Processes.** Watchers are found under the scratch folder and stopped by pid. No case stops a process
  by a pattern that another run's could match.
- **Git and gh.** Git reads a config file in the scratch folder and no system config. No case calls `gh`.
- **The stand-in claude and other built programs.** They are built in the scratch folder.
- **The run lock.** The run holds one place of the host's lock. Its cases use a lock in the scratch folder.
- **Ports.** No case listens on or connects to one.
- **The user's home.** The home check counts only history lines that name this run, and fails only on a
  new entry of the home. Another run makes none, so a second run never makes it fail.
- **The Claude config folder.** No case writes there: the run clears `CLAUDE*`, and the stand-in claude
  writes nothing.

The exclusive area runs two stub runs of `test/e2e.sh` at once on 2 places and checks that each has its own
scratch folder, test volume folder, tmux folder, guard roots, git config, history file and lock. It also
checks that the run that ends first removes its folders and leaves the other's. A control with one place
shows the second run waiting. Every wait in these cases ends on what it waits for, never on time, as the
area's other cases. Another case fails if an e2e file names something by the pid without the reason
`# pid-name-ok: <reason>` on that line.

### Its temp folder

The run works in a scratch folder under `TMPDIR`, and removes it at the end. `TMPDIR` can be directly on a
volume, or the default temp folder. It needs no symlink: the run makes its own, `<scratch>/l -> r`, because
the launcher's rules cover a path both as configured and as its real path, and the cases that check both
need two spellings to differ wherever the run is ([#249](../../../issues/249)). A case that removes the
scratch folder by hand removes `$T_TOP`, since `$T` is the link.

A `TMPDIR` can be at most 65 characters, in the spelling you give and as its real path, with a user id of
three digits: tmux refuses a socket path over 103 characters, and the run adds 38. The teams the run starts
on a server of their own (`sessions.tmux_server: own`, [#320](../../../issues/320), the default since 0.5.0:
the run's other team files set `sessions.tmux_server: default`, the server the run's scratch folder holds,
[#323](../../../issues/323)) have their socket at
`<state>/tmux/server` under the scratch folder, at most 36 characters past `TMPDIR`, so the same limit covers
them; a team of yours with that key has its own limit, which `check` shows. A longer `TMPDIR` is refused
at once, with the limit for your user id, and makes nothing. Folders outside `TMPDIR` are `TEST_VOLUME`'s
throwaway folder, named after the scratch folder and the run's pid, and `test/live-env.sh`'s own under `/tmp`; the run
removes both.

### The paths it takes, and its repositories

The run takes three paths from outside: `TEST_VOLUME`, `TMPDIR` and the checkout it is started from. It uses
them in commands, puts the last two into `PATH`, and writes all three into the scripts and the team file it
makes. So it refuses, before it makes anything, a path that holds whitespace, a glob character
(`* ? [ ]`), a colon, or a character a shell reads as syntax (`` $ ` " ' \ ; & | < > ( ) ``): for
`TMPDIR` and the checkout in the spelling you give and as the real path. `TEST_VOLUME` and `TMPDIR` must
also be absolute. A volume named `Backup 1` cannot be the test volume. The surest paths hold only
letters, digits and `. _ - /`: the refusal lets a comma or a brace through, and those cut a value in
the team file the run writes.

Its git commands act on the repositories it makes in its scratch folder and nowhere else. Every
`GIT_*` variable the run inherits is cleared at the start, before its first git command: started from a
git hook, a bisect or rebase step or an alias, a run would otherwise commit and push in the repository
those variables name. The setup's git commands name their repository with `-C`, the run stops when
`git init`, `git clone` or the first commit fails, and it stops when the repository it made keeps its git
folder outside the scratch folder. Once the scratch folder exists, git's search for a repository stops
there (`GIT_CEILING_DIRECTORIES`), so a command in a folder where no repository was made finds none, and
not one that `TMPDIR` is inside. The areas' `rm`, `rmdir` and `git worktree remove` quote every path
they take: `test/e2e-removes.sh` scans for one that does not, in a whole run through `test/e2e-entry.sh`
and in a narrowed run as a case of `test/e2e.sh` ([A run of some areas](#a-run-of-some-areas)).

`test/e2e-entry.sh` checks all of this, and the run includes it as one case. Like
`test/e2e-exit-trap.sh` it runs `test/e2e.sh` from a scratch tree with stub areas and stand-ins that
record: for `mktemp`, `mkdir`, `rm`, `rmdir`, `ln`, `chmod`, `cc` and `git`. Its stand-in `git` acts only
inside the test's own folders, so it can run alone and against another copy of the file:
`test/e2e-entry.sh /path/to/an/older/e2e.sh`.

### Where the cases live

The cases live in `test/e2e/`, one file per area, and `test/e2e.sh` sources them in the order of its
`AREAS` list, in one shell, after one shared setup ([#70](../../../issues/70)). A new case goes in its
area's file. A new file must be added to `AREAS`, or the run stops: it never skips a file it was not told
about. Each file's last line is `e2e_end=<its name>`, and the run stops when a file does not get there (a
heredoc that never ends, a top-level `return`, `continue` or `break`), so no part of an area is skipped
in silence. Every assertion prints a name of its own: a name printed twice fails the run
([#163](../../../issues/163)), because a diff of two runs' PASS lines could not tell the two apart.

An area relies on what the areas before it leave: a helper one of them defines, a seat it left running, a
file in the scratch folder, a role it added to the team file. So a new area also states what it needs, in
`E2E_NEEDS` in `test/e2e.sh`, one line `<area>: <the areas it needs>` ([#429](../../../issues/429)). The run
checks that every name there is an area and that each area comes after what it needs in `AREAS`.

### A run of some areas

`E2E_AREAS` runs only the areas it names, and the areas they need, which the run adds itself:

```
E2E_AREAS="say boxtext" env -u TMUX TEST_VOLUME=/Volumes/YourDrive test/e2e.sh
```

The areas run in the order of `AREAS`, after the same setup as a whole run, and the run says which it added
as needed. It takes the host's run lock as a whole run does, for less time. A name that is not an area (a
file `test/e2e/<area>.sh` other than `lib.sh`) is refused at once, exit 64, before the run waits for the
lock or makes anything. Without `E2E_AREAS`, or with it empty, the run is the whole suite. Setting `AREAS`
in the environment changes nothing: `test/e2e.sh` sets its own list.

Each area marks where it starts, `=== area <name> (at <n>s)`, and a narrowed run ends its result line with
the areas it ran:

```
RESULT pass=<n> fail=0 skip=<n> (narrowed by E2E_AREAS: ran only launch settings say)
```

so it cannot pass for a whole run. A narrowed run is what an author posts at each head, for the areas a
change touches ([On a pull request](gate.md#on-a-pull-request)). The merge gate always runs the whole suite:
a narrowed run does not stand in for it.

A narrowed run also checks the text of every test file, whichever areas it ran
([#760](../../../issues/760)). Two checks read every area file, and each lives in an area a narrowed run
may leave out:
- the scan that no `rm`, `rmdir` or `git worktree remove` takes an expansion without quotes is
  `test/e2e-entry.sh`'s, which only the `live` area runs;
- the scan that no folder or file is named by the pid alone, unless its line ends with
  `# pid-name-ok: <reason>`, is the `exclusive` area's ([#701](../../../issues/701)).

A narrowed run therefore runs both scans itself (`test/e2e-removes.sh` and `test/e2e-pid-names.sh`),
over `test/e2e.sh` and every area file, each as one case of its own:

```
--- the text of test/e2e.sh and every area file (a narrowed run)
PASS a narrowed run scans test/e2e.sh and every area file: no rm, rmdir or git worktree remove takes an expansion without quotes
PASS a narrowed run scans test/e2e.sh and every area file: none names a folder or file by the pid without saying why
```

So a change to a test file needs no extra area for its text to be checked: the areas the change touches
are enough, and a defect in the file fails the author's run. A whole run does not add these two cases,
since its `live` and `exclusive` areas run the same scans. A narrowed run's count has these two cases
more than the same areas gave before #760, which matters only when it is compared with an older narrowed
run of the same areas.

`E2E_NEEDS` was checked by running each area alone, with what it needs, and comparing its PASS, FAIL and
skip lines (from its `=== area` line to the next) with those of the same area in a whole run of the same
commit, on macOS. To check a new area, or a change to what an area relies on, do the same: the same lines
in both runs means the area has what it needs, on that platform. An area that needs something not in its
line usually stops with `unbound variable` or `command not found`, or fails a case that passes in a whole
run.

### A run in lanes

`E2E_JOBS=<n>` runs the suite, or the areas `E2E_AREAS` names, in n lanes at once
([#146](../../../issues/146)). Unset, empty or 1 is the run as above: one shell, every area in order. The
default stays that, and so does the gate's command in CLAUDE.md.

```
E2E_JOBS=4 env -u TMUX TEST_VOLUME=/Volumes/YourDrive test/e2e.sh
```

- **The lanes:** the run takes the host's run lock once, as one heavy run, then splits the areas into n lanes.
  Each lane is `test/e2e.sh` again, with `E2E_AREAS` set to the areas it owns, so it adds what they need
  (`E2E_NEEDS`) as any narrowed run does. Each has its own scratch folder, throwaway repository, tmux server,
  state folder and volume folder. The run says which areas each lane owns and which it runs only as needed.
- **How the areas are split:** heaviest first, each into the lane where it, with what it needs, makes the least
  time. The weights are seconds measured on one whole run, in `test/e2e.sh`. They only balance the lanes: an area
  with no weight, or a stale one, is still given to a lane. A lane the split leaves with no area is not started
  (an empty `E2E_AREAS` would make it a whole run), so a run can have fewer lanes than `E2E_JOBS`.
- **What is counted:**
  - each area's lines in the lane that owns it only, never in a lane that ran it as needed;
  - the setup checks before the first area and the closing checks after the last (`=== end of areas`), which every
    lane makes, from the first lane, and a FAIL among them from any lane;
  - the two text scans a narrowed run adds, from the first lane, when the laned run is narrowed by `E2E_AREAS`, as
    a run in one shell would make them. A laned run of the whole suite does not count them from its lanes: its
    `live` and `exclusive` areas make them.
- **What fails the run:** no failure a lane reports is dropped. A FAIL the driver does not count (in an area a lane
  ran as needed, or in the scans of a laned run of the whole suite) is shown, marked, and the lane whose RESULT
  line counts it is one failure more. So is a lane that ends without a RESULT line (a crash, an abort, a kill),
  with its last lines shown, a lane that exits non-zero with none of its failures counted, and a name two lanes
  print.
- **The output:** each lane's lines, lane by lane once all are done, so lines never mix, then the time the run
  took and one result line that sums the lanes and names them:

  ```
  RESULT pass=<n> fail=0 skip=<n> (E2E_JOBS=4: 4 lanes)
  ```

  A laned run of the whole suite prints the same sorted set of PASS lines as a run in one shell of the same commit.
- **Load:** n lanes run n runs' worth of seats, tmux servers and git work at once. Under heavy load a case can
  fail for time alone ([#101](../../../issues/101), [The one failure to rerun](#the-one-failure-to-rerun)).
  A laned run's FAIL counts as a FAIL in a run in one shell does: both CI jobs run in lanes, and their run is
  the whole run a merge gate cites ([#936](../../../issues/936)).
- **Stopped:** a laned run stopped from outside (TERM, as a CI job's time limit sends, INT or HUP) sends TERM to
  each lane still running, then still prints each lane's lines, with `stopped in area <area>` in the header of a
  lane it stopped, and ends with `ABORTED: the laned run was stopped ...` and no `RESULT` line. A TERM to the driver
  alone stops each lane's shell, whose exit trap removes what it made, as a TERM to a run in one shell does; what a
  case started in the background gets the TERM when it goes to the run's whole process group, as CI's `timeout`
  sends it. If the lanes take longer to stop than `timeout` waits before its KILL (two minutes in the CI jobs),
  nothing of the lanes is printed, and the job's error names no area.

`test/e2e-lanes.sh` checks the split, the counting, each way a lane fails the run, and the run lock taken once,
with stub areas and the stand-ins of `test/e2e-exit-trap.sh`, so it starts no tmux server; the `live` area
runs it as one case.

### What it covers

Each area file says what it covers in the comment at its top, under the line that says it is sourced
by `test/e2e.sh`. Those comments are the list, kept next to the cases they describe. To read them all,
each file's whole leading comment, however many lines it has:

```
awk 'FNR == 1 { print "==> " FILENAME } /^#/ { print; next } { nextfile }' test/e2e/*.sh
```

`test/e2e/lib.sh` holds the helpers more than one area uses, and `test/e2e/fake-claude.c` is the
stand-in `claude`.

### Its result

The exit code is authoritative: `test/e2e.sh` exits 0 only when it reaches the end with every
assertion passed (`RESULT pass=<n> fail=0 skip=<n>`), and non-zero when any assertion fails or the run
stops early (a setup error, a signal). A skip is a case that cannot run on this platform, such as a
macOS-only case on Linux: it prints `skip:` with its reason and is counted, so a run whose cases were
all skipped cannot read as a pass. `skip=<n>` is left out of the line when nothing was skipped. A run
that stops early still removes what it made and says `ABORTED` on stderr. That makes it safe as a
`repo.gate` command, which is judged by its exit code.

### Its own tmux server, and no other

The run stops its tmux server by its socket (`tmux -S <scratch>/tmux/tmux-<uid>/default kill-server`), only
when that socket is there, and before it removes the scratch folder ([#306](../../../issues/306)). It never
runs a bare `tmux kill-server`: that finds its server through `TMUX_TMPDIR`, and once the folder is gone
tmux falls back to the default server. Only the shell that started the run cleans up. bash 3.2 runs the
exit trap in a child too, when an unset variable ends a command in a pipeline
(`echo "$out" | grep -q "$unset"`), and such a child now removes nothing and stops nothing.

The run's other servers go the same way ([#345](../../../issues/345)):
- **Every tmux socket under the scratch folder** is the run's own. Before the folder is removed, each such
  server is stopped by its socket (`-S`), skipping a socket or a folder that is a link. That covers the
  teams on a server of their own (`<state>/tmux/server`) and the servers the `live` area starts on sockets of
  its own. It happens both at the end and when the run stops early.
- **The `live` area's `test/live-env.sh` environments** live under `/tmp`, outside the scratch folder. The
  area writes each one down in `<scratch>/live-envs` as it makes it, with `TERM` and `INT` held off until it
  has. A run stopped anywhere in the area brings each listed environment down with `test/live-env.sh down`,
  which stops its server by its socket and removes its folder. `down` refuses a folder that `new` did not
  make.
- **The guard stays in force throughout:** the cleanup reaches no socket outside the run's folders and the
  environments it lists.

`test/e2e-exit-trap.sh` checks this, and the run includes it as one case. It runs `test/e2e.sh` from a
scratch tree where the areas are stubs, with a stand-in `tmux` that records each call and runs nothing. It
starts no tmux server, so it can run alone, and against another copy of the file:
`test/e2e-exit-trap.sh /path/to/an/older/e2e.sh`.

### The tmux guard

Exporting `TMUX_TMPDIR` keeps a run's tmux calls private only while nothing goes wrong: one bare `tmux`
call after the folder is gone, or with `TMUX` set, reaches the default server. So the `tmux` first on the
`PATH` of a run is a guard, `test/guard/tmux` ([#307](../../../issues/307)). It is the tmux of the test's
own shell, of every area file and of the launcher under test, which inherit that `PATH`. A new area file
gets all of this without doing anything.

A seat does not inherit that `PATH`: its pane runs the user's login shell, whose startup files build `PATH`
again with the system's folders first. So `up` starts the seats of a guarded run another way
([#353](../../../issues/353)), and in such a seat the guard depends on no startup file leaving `PATH`
alone. A run is guarded when `TMUX_GUARD_ROOTS` is set, `TMUX_GUARD_DIR` (which `test/e2e.sh` and
`test/live-env.sh run` export) names an absolute folder with no colon and no control character, and the
`tmux` that `up` itself finds is the file in that folder. A run that sets `TMUX_GUARD_ROOTS` and names a
folder that cannot be one `PATH` entry (a relative path, or one with a colon or a control character) meant
to be guarded and cannot be: `up` stops there, before it starts a seat, and says so. In a guarded run:

- **The pane's shell.** `up` gives the pane a command of its own: the bash it runs under itself, with
  `--noprofile --norc -i`, so it reads no startup file. This depends on the command reaching tmux as
  separate arguments: tmux then runs it directly. A command given as one string would be run by the
  user's default shell with `-c`, and a zsh there reads `.zshenv` before the bash starts. The guard is first
  on the pane's `PATH`, and `TMUX_GUARD_DIR` and `TMUX_GUARD_ROOTS` come with it, as do `TMUX_GUARD_REAL`
  and `TMUX_GUARD_LOG` when they are set. tmux gives the first pane of a new session the `PATH` of the
  client that made it, whatever `-e PATH=` says (seen on tmux 3.4 and 3.8a), so `up` makes that one call
  with the guard first on its own `PATH` as well. `BASH_ENV` and `ENV` are empty there: a bash or sh script
  reads the file they name at its start, after its caller set `PATH`, so that file could put another tmux
  first. `PROMPT_COMMAND` is empty there too: an interactive
  bash runs it before each prompt, startup files or none, so one left in the tmux server's environment
  could do the same. Where `up` makes the seat another pane for its history limit (`display.history`, on
  a tmux that gives a session's first pane no limit of its own, seen on 3.4), that pane is started with
  the same command and the same `PATH`, and takes the other values from the session's environment.
- **The seat's program.** The launch script unsets `BASH_ENV` and `ENV` and exports the guard first on
  `PATH` again, with the guard's variables, `TEAM_TMUX_GUARD` (the guard's folder) and `TMUX_GUARD_DIR`
  (the same folder: an `up` run from inside the seat is then a guarded run too).
- **The memory watcher's session** ([#900](../../../issues/900)). `up` starts it as it starts a seat's
  pane: its command as separate arguments, the bash `up` runs under with `--noprofile --norc -c`, which execs
  the watcher's ruby, so no startup file is read; the guard first on `PATH`, on that call's own `PATH` too;
  the guard's variables; `BASH_ENV`, `ENV` and `PROMPT_COMMAND` empty. A tmux that the watcher, or a `say` it
  runs for a notice, finds is then the guard.
- **The seat's tool calls.** Claude Code runs the file `CLAUDE_ENV_FILE` names before each command of its
  Bash tool, whose shell may have built `PATH` again. The session start hook (`lib/session_start.sh`)
  appends one line to that file, which puts the guard first. This depends on Claude Code running that
  file after the startup file of the tool's own shell, not before it: in the other order the startup file
  would build `PATH` after the line. It writes the line only in a seat that has
  both `TEAM_TMUX_GUARD` and `TMUX_GUARD_ROOTS`, only for a folder that holds a `tmux` to run, and only to
  a regular file or one that is not there yet; it prints nothing for it.

Any other run, a normally started team first of all, gets none of this: the pane runs the user's login
shell, the launch script only unsets `TEAM_TMUX_GUARD`, `BASH_ENV` and `ENV` stay as they are, and the hook
writes nothing. So every seat of an e2e run starts in that one bash, but for two in the launch area (the
cases named "a run that is not guarded"), started with `TMUX_GUARD_DIR` unset and with it naming another
folder: they keep a seat started in the user's login shell in every run. The stand-in `claude` also puts the
guard first on its own `PATH` when it starts, as it did before `up` did.

What the guard itself does with a call, in a seat as anywhere else in a run:

- The guard works out the socket a call would use as tmux does (`-S`, else `-L`, else the one `TMUX` names, else
  `tmux-<uid>/default` under `TMUX_TMPDIR`), without tmux's fallback to `/tmp`.
- The call is passed on to the real tmux only when that socket is inside one of the run's own folders
  (`TMUX_GUARD_ROOTS`: the scratch folder for `test/e2e.sh`, the environment's folder for
  `test/live-env.sh run`), every link resolved, and always with `-S` and that socket. The folder of the
  user's own servers, `/tmp/tmux-<uid>`, is never accepted, whatever the roots.
- With no socket named, tmux checks its folder `tmux-<uid>` before every call: a folder, not a link, owned
  by the user, with no permission for others. With `-S` it skips that check, so the guard makes it itself for
  such a call and refuses as tmux would, with tmux's message ([#516](../../../issues/516)). The launcher
  names its socket with `-S` and makes the same check itself ([#319](../../../issues/319)): the cases in
  `test/e2e/live.sh` show `up` refused with that folder a link and with unsafe permissions.
- Any other call fails, with a message that names it and the reason, and is recorded
  (`TMUX_GUARD_LOG`). A run fails at its end if the guard refused a call that no case asked for.
- With no root that exists, every call is refused. The guard is in the tree and not in the scratch folder,
  so it is still the tmux on `PATH` after the scratch folder is removed, for a job the run left behind too.
- A run that cannot make the folder `TMUX_TMPDIR` names stops there, before its first tmux call.
- A stand-in `tmux` that an area puts first on `PATH` and that passes calls on is built on
  `command -v tmux`, which is the guard, so its calls are judged too.
- A call that goes to another server on purpose says so where it is made: through `test/live-env.sh run`,
  or with `TMUX_GUARD_ROOTS` naming the other folder beside the `TMUX_TMPDIR` that sends it there.
- A command run with `env -i` loses the guard's variables and is refused, so it passes
  `TMUX_GUARD_ROOTS` on, as it passes `TMUX_TMPDIR`.

It guards against mistakes, not against a process that means to get out: a call to the real tmux by its
full path is not held. In a seat of a guarded run, these are not held either, as the guard is then not the
`tmux` they run:

- a command or a script that sets its own `PATH`;
- a shell a person starts by hand inside the pane (a login shell, a new window or pane of the session):
  its startup files build `PATH` again;
- a shell function named `tmux` that was exported into the tmux server's environment: the pane's bash, and
  every bash started from it, imports the function and runs it in place of any file on `PATH`. `up` does
  not clear it as it does `BASH_ENV`, `ENV` and `PROMPT_COMMAND`: bash keeps an exported function in the
  environment under a name of its own making (`BASH_FUNC_tmux%%` on bash 3.2.57 and 5.2), and a function
  named for any other command a script runs would do as much.

The seats of a run that is not guarded are not held at all: a team started with `TMUX_GUARD_DIR` unset, or
by a launcher from before [#353](../../../issues/353).

In a pane `TMUX` names the pane's own server, so a bare tmux call there stays on it; the call that can get
out is one that unsets `TMUX` or names another socket.

A job a run left behind is held for as long as the tree the run started from is there. Remove that tree
(an export in a temporary folder, say) or switch it to a commit without the guard while such a job is
still running, and the guard is gone from the job's `PATH`: the next `tmux` on it is the real one. So stop
what a run left behind before you remove the tree it ran from.

A case that makes a call the guard must refuse first checks that its `tmux` is the guard
(`command -v tmux`), and fails without making the call if it is not; where it can, it makes a call that
only reads. Otherwise a guard that is missing sends the very call that proves it to the user's own server.

`test/e2e-tmux-guard.sh` checks the guard call by call, for `tmux ls` and `tmux kill-server`: what it
refuses and what it passes on, and the same through `test/live-env.sh run` and `down`. The real tmux
behind the guard is a stand-in that records and runs nothing, so it starts no server and can run alone, on
another copy of the guard too: `test/e2e-tmux-guard.sh /path/to/a/guard`. `test/e2e-exit-trap.sh` has the
cases with the run's folders removed mid-run and with a job left behind after the exit trap. The run
includes both scripts, and its `guard` area checks the guard with the real tmux behind it, with calls that
only read.

The launcher's own refusal of the default server (`up`, `down`, `say` and the others, for a team file
outside `teams/`) is tested without the guard in the way: those cases put a stand-in tmux of their own
before it on `PATH`, one that records and runs nothing or passes on to the run's socket, and they look for
the launcher's message, which the guard never prints.

### The one failure to rerun

One failure is not ours to fix ([#101](../../../issues/101)). Under heavy load (a load average of about
40, many seats gating at once), a run can fail one assertion, and its output then shows
`fabrikito: line <n>: echo: write error: Interrupted system call`. macOS's own bash (3.2) does not
restart a write into a pipe that a child's exit (SIGCHLD) interrupts, and its `echo` does not retry.
Under `set -e` the failed write then ends the command with exit 1. The same can happen to any
fabrikito output into a pipe, such as a seat's Bash tool. Rerun when that exact message is in the
output. It is the only failure where a green rerun is the right answer. For any other failure, a
green rerun is not evidence.

## The portability lint

`test/lint-portable.sh` is a check of the gate ([#380](../../../issues/380)). It fails on a platform's own
form of a command (`stat -f`, `sed -i` and the like, [design-linux.md](design-linux.md), section 2) anywhere
but `lib/platform.sh` and `lib/platform.rb`, where such forms belong, so a BSD or GNU form cannot come back
into shared code unseen. It reads `fabrikito` and every file under `lib/` and `test/`, and skips a line
that is only a comment of the file. A heredoc's lines are not the file's comments: in a heredoc that
writes a script (its first line starts with `#!`) only the lines that start with `#` are skipped, as
that script's comments, and its other lines, and every line of any other heredoc, are read
([#438](../../../issues/438)). A line that must name the form (a message that names a tool, a stand-in, a
case that proves a helper matches the raw form) ends with a marker a reviewer sees in the diff,
`# portable-ok: <why>` (`// portable-ok:` in a `.js` or `.c` file); the marker counts only at the end of
the line. It prints `file:line: form: text` for each line it finds and exits 1, or exits 0 when there is
none. A form it does not know still fails the Linux CI job, which runs the whole gate on Linux
([On Linux](#on-linux)).
