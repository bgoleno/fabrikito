# The gate

The repository's pass/fail command, and how a seat is held to it when it stops with uncommitted work.

`repo.gate` is the repository's pass/fail command. A role with `gate_on_stop: true` gets a Stop hook in
its generated settings (`lib/stop_gate.sh`): whenever the seat ends a turn with uncommitted changes in
its working tree, the hook runs the gate there, and if it fails the seat is sent back to work with the
command, the last 60 lines of its output and the path of the full log (`.state/<team>/gate/<role>.log`).
Roles without the switch never run it. The example gives it to the engineers and qa.

## How it behaves

- Only uncommitted work is gated at a stop: a clean tree, including committed but unpushed work, ends
  the turn normally. Committed work is gated again when the author runs the gate on the PR's head. A
  `git status` that fails (a corrupt index, say) counts as uncommitted work: the gate runs, and a
  send-back says status failed. The hook's git calls do not run a repository's fsmonitor program;
  clean filters stay on, because status needs them for a correct answer ([#104](../../../issues/104)).
- Only the seat's configured working tree is checked. Work left in another tree, such as a worktree
  Claude Code made for a subagent or for `EnterWorktree` under `<repo>/.claude/worktrees/`, is not
  gated.
- A seat whose configured folder cannot be entered, or is not in a git work tree, is never gated: the
  hook lets its stops through. `check` warns about a project seat with `gate_on_stop` in such a folder,
  and notes a project folder whose repository's `origin` does not name `repo.github`, reading the
  folder's `.git` and config as files, so it runs nothing there ([#408](../../../issues/408)).
- The gate catches mistakes, not a seat that edits the gate. It runs the scripts in the seat's own tree
  (a Makefile, test scripts), at the stop and outside Claude Code's permission rules: no prompt, no
  deny or ask rule, no auto-mode classifier. A seat that changes those files decides whether its gate
  passes and what runs at its next stop, so for a seat that is not in bypass mode, permission to edit
  its tree becomes commands that run unprompted at the stop. The real check is on the pull request:
  the review, where a check removed or narrowed is blocking unless an issue asks for it, and the whole
  gate the engineering manager runs once on the stack of cleared pull requests, before the merges it
  makes through `fabrikito:merge-train` ([Before a merge](#before-a-merge)). The author runs the gate
  at each head, with the test suite narrowed to the parts the change touches, and reviewers cite that
  run ([On a pull request](#on-a-pull-request)).
- A seat also stops on purpose: to wait for an answer or a review, or with a test red before the fix.
  After `repo.gate_max_blocks` (default 3) failed gates in a row in one turn, the next stop in that turn
  goes through without running the gate again, with a note that the gate is still failing. Every
  send-back tells the seat that, if it is stopping on purpose, it should say so in its report, and
  gives the limit (this moved here from the shared prompt, [#117](../../../issues/117); the let-through's
  note is shown to the user, not to the seat). Each new turn starts from zero, so a seat that lives
  for days is never gated off for good. The count is in the state folder, which seats cannot edit through Claude
  Code's tools; a passing gate or a clean tree resets it. A script can still write it, or run the hook
  with made-up input, like every other "a script can do it" limit under [Safety](safety.md). Run by hand
  with no hook input, `lib/stop_gate.sh` runs the gate and reports but leaves the count alone. Claude
  Code also ends such a loop itself after 8 continuations with no tool call in between (raise it with
  `CLAUDE_CODE_STOP_HOOK_BLOCK_CAP`).
- The hook never writes or reads its state through a link ([#194](../../../issues/194)). A symlink, a
  hard link, or anything other than a folder or a regular file, at `.state/<team>/gate/` or at the
  role's log or count in it, is refused: no gate runs and nothing is written. The seat is sent back,
  told to report it; in a turn the hook has already sent back, the stop goes through with a note naming
  it. Only a seat could put one there; do not delete the file (it may be the real one, with a second name
  made elsewhere): remove the other name, or move this file aside.
- The gate runs with a time limit (`repo.gate_timeout`, default 600 s) in a process group of its own,
  which is killed whole when the time is up. A program that detaches from that group (a daemon, a tmux
  server) is not killed.
- The hook inherits the seat's environment, which runs inside tmux: a gate that must not touch the
  team's tmux server unsets `TMUX` itself, as this repository's does.
- The gate runs at every such stop, so a slow gate (this repository's e2e takes over a minute) makes
  those stops slow.
- A gated seat's settings set `disableAllHooks: false`, so a `.claude/settings.json` in the project
  cannot switch the gate off. That also turns the user's own hooks back on for that seat if
  `~/.claude/settings.json` had switched them all off. A seat without a gate gets the same key
  unless your own settings switch all hooks off when `up` writes its settings, so a settings file
  in its folder cannot switch its session-start note and message log off either.
- The stop gate runs under the [run-exclusive](#one-heavy-run-at-a-time) lock, and never waits for it
  ([#236](../../../issues/236)):
  - **Lock free:** the hook takes it (`run-exclusive --try`), runs the gate, and lets it go when the gate
    ends, however it ends: a pass, a failure, or a kill by `repo.gate_timeout`. A gate command that takes
    the lock itself, as this repository's `test/e2e.sh` does ([#309](../../../issues/309)), runs at once
    inside it, as any nested run does. A gate that outlasts the TERM at its time limit gets KILL, and its
    holder record is then left behind, naming a dead pid, which every reader takes as no holder.
  - **Lock held**, or another run waiting for it: no gate runs. The seat is sent back at once, and told
    three things: the holder's pid, its role when that is a role id, and since when. It is also told that
    the run is not its to stop, and to stop again when that run is done, or to run the gate itself under
    `fabrikito run-exclusive`, which waits its turn.
  - **Only checked text reaches the seat:** the holder can be any run on the host. Its team file, folder
    and command are its own text, so they reach no seat. `fabrikito run-exclusive --holders` shows them.
  - **The count:** the stop does not count toward `repo.gate_max_blocks`. As at a gate's run, the first
    stop of a turn starts the count from zero. A wait would count against `repo.gate_timeout` and come back
    as a failing gate, sending the seat back for a failure that is not real.
  - **On a busy host the stop gate seldom runs.** A seat that stops on purpose while another run holds the
    lock is sent back each time, until Claude Code's own limit of 8 continuations ends the loop. So on a
    host where heavy runs hold or queue for the lock most of the time, a stop seldom runs the gate.
  - The hook's log then holds only the line that says who holds the lock, in place of the last gate's
    output.
  - A gate whose command never started (a `ruby` that cannot be run) is a failing gate, never a pass.

## On a pull request

The Stop hook gates uncommitted work in a seat. A pull request is gated by its author and by the
engineering manager, at the pace every seat's prompt states once, in its generated **Testing** section
([#640](../../../issues/640)). `lib/team_config.rb` writes that section into every seat's prompt, after
the shared and project text and before the role's own, so a team whose `prompts.common` is its own file,
or none, gets it too. `fabrikito:ready-for-review`, `fabrikito:review-pr`, `fabrikito:verify-behavior`,
`fabrikito:start-task` and `fabrikito:merge-train` point to it rather than copy it, and keep their
procedure: how a result is posted and cited, what counts as a change to the gate, the bisection and the
base citation line. The team file's `testing.pace` picks the process the section states, one of three
presets ([Testing](team-file.md#testing), [#735](../../../issues/735)). The list below describes `balanced`,
the one a team without the key gets (the owner's decisions, [#419](../../../issues/419) and
[#431](../../../issues/431)):

- before a task, a seat does not run the whole gate on the base: it cites the base's merge gate and runs
  the gate's quick checks there;
- at each head, the author runs every check the base defines, with the test suite narrowed to the parts
  the change touches by the repository's own option (its contribution guide names it), and whole where it
  cannot be narrowed and for a change to the gate; runs the new cases red on the old code; and posts each
  result with the parts it ran and its counts;
- reviewers and QA cite that run, and run the suite again only when the review finds a reason;
- before merging, the engineering manager stacks the cleared pull requests on the base and runs the whole
  gate once on the stack; on a failure it runs the gate on part of the stack to find the pull request at
  fault (`fabrikito:merge-train` step 6). [Before a merge](#before-a-merge) says how.

The section names no option of this launcher's, since every team's prompt has it. In this repository the
option is `E2E_AREAS`: the areas whose files the change edits or that read a file it edits, and the run
adds the areas they need. For a change to a test file, that is the areas whose files it edits. A
narrowed run also scans `test/e2e.sh` and every area file for a remove of an expansion without quotes
and for a folder or file named by the pid alone, whichever areas it ran ([A run of some
areas](testing.md#a-run-of-some-areas), [#760](../../../issues/760)). So the author need not add the
`live` or `exclusive` area, which hold those scans in a whole run.

This repository's gate is four checks, listed in `CLAUDE.md` and the pull request template: `bash -n`
over every bash file, `ruby -c` over `lib/*.rb` (one call per file), `test/lint-portable.sh` (no
platform's own form outside `lib/platform.sh` and `lib/platform.rb`, [The portability
lint](testing.md#the-portability-lint)), and the end-to-end test, which `E2E_AREAS` narrows to some
areas ([A run of some areas](testing.md#a-run-of-some-areas)). The Linux CI job
(`.github/workflows/linux.yml`) runs all four on every pull request ([On Linux](testing.md#on-linux)).

## Before a merge

The engineering manager merges through `fabrikito:merge-train`, which gates the pull requests it is
given as one stack, each merged onto the ones before it in a scratch clone. Each gets the gate's quick
checks there (every check but the test suite). The test suite runs once, on the top of the stack, before
any of them merges: one whole run per stacked batch, the owner's pace ruling
([#453](../../../issues/453), confirmed with the bisection below for [#431](../../../issues/431)). The
run is always the whole suite: a result line that names the parts it ran is a failure of the train. A
lower merge of the stack has no whole run of its own.

The whole run is in CI or on the host ([#715](../../../issues/715), [#733](../../../issues/733)):

- **In CI,** where a workflow file of the base runs the suite on a push to a `stack/` branch. The train
  pushes the top of the stack to a `stack/` branch of its own and waits for the run of each such
  workflow on that commit; the host does not run the suite. In this repository both CI jobs do, `gate`
  on Linux and `e2e-macos` on macOS ([On a hosted macOS runner](testing.md#on-a-hosted-macos-runner)),
  and both runs must pass. What makes a run count (its workflow and job, its event and branch, its
  commit and tree, its conclusion, a first attempt, a RESULT line that names no narrowing) is in
  `fabrikito:merge-train` step 6, "In CI": a run that falls short of it clears nothing, such as a run
  started by hand. At its end, whatever ended it, the train deletes the `stack/` branches it pushed, and
  a `-base` branch it took as its own (step 11). The runs stay on GitHub, cited by URL, commit and
  tree.
- **On the host,** where no workflow of the base runs on such a push: the engineering manager runs the
  suite on the top of the stack in its scratch clone.

If the whole run fails, the engineering manager bisects the stack: it runs the suite on the merge of
the pull request halfway down, and halves again toward the failure, until it finds the first pull
request whose tree fails over a tree that passed. The pull requests below that one are cleared by the
passing run and merge; the train stops at the one at fault. A bisection run that fails in a way the
top's run did not, or a failure it cannot place, stops the train before any merge. The bisection runs on
the host for a failure on the host's own platform, and in CI, one step at a time, for a failure on macOS
only when the host is not a Mac; any other failure stops the train before any merge. After a bisection
on the host, the commit that clears the pull requests gets a whole run in CI of its own, where the base
has such a workflow (step 6).

Before any merge, the counts of the run that clears the pull requests are compared with the base's last
whole run, from its merge gate comment. Only runs of the same platform and source are compared: where
the whole run was in CI, its macOS counts are compared with the base's CI macOS run, and where the base
has none, the train runs one on the base itself. A lower pass count, or a lower pass and skip count
together, stops the train before any merge, unless a pull request in the stack removes or skips a case
under an issue that asks for that. Where the base has no whole run of its own (its comment cites `none`,
or the owner merged it by hand), the host's comparison uses the newest whole run on record for a commit
under the base, and the pull requests merged since must explain any drop too. With no whole run on
record, the engineering manager stops and asks the owner.

After the train, the engineering manager posts one merge gate comment on each pull request it merged.
Its first line starts with `em merge gate`. It has a line for each merge (head, tree, merge commit, and
`whole run:` with the result on the merge that run tested, `none` on every lower one) and ends with two
lines of its own:

```
CI whole runs: <workflow file> <run URL> at <commit>, tree <tree> (<its RESULT line>); ...
Base citation for new work: main <merge commit>, <pass>/<fail>/<skip>
```

The base citation line names the merge the whole run belongs to: the top of the stack, or after a
bisection, the highest pull request its passing run cleared. Its counts are the CI macOS run's where the
whole run was in CI, and the host's run's otherwise. The line before it, `CI whole runs:`, cites each
CI run the train counted, with its URL, commit, tree and RESULT line, or reads
`CI whole runs: none, the host ran the whole run`. The base citation line reads
`Base citation for new work: none` when the train stopped before that merge. A seat starting new work on that commit cites it instead of running
the whole gate on the base (`fabrikito:start-task`).
A seat whose base is any other commit, a lower merge of a stack included, asks the engineering manager.
The skill's step 10 gives the exact lines.

## One heavy run at a time

Every seat running a full gate or test run at once loads a machine until timing tests fail for no
other reason ([#214](../../../issues/214)). `fabrikito run-exclusive -- <command> [args...]` runs one such
command at a time across every seat of every team on the host, and the owner's shell:

```
./fabrikito run-exclusive -- make check
```

One at a time is the default. A host with spare cores and memory can allow more at once
([#559](../../../issues/559)): a whole number in the file `run-exclusive.slots`, next to the lock (below), is
how many runs hold the lock at once, each in a place of its own. `FABRIKITO_RUN_SLOTS` can lower that number
for the runs that set it, never raise it. `fabrikito check` shows the number in force on its `run lock` line.
[More than one run at a time](testing.md#more-than-one-run-at-a-time) says how to make the file safely and
what to watch, and what two e2e runs at once keep apart.

This repository's own `test/e2e.sh` needs no `run-exclusive` in front: it takes the lock itself
([Testing](testing.md#one-run-at-a-time)). With one in front, that outer `run-exclusive` waits its turn like any other run, and the step inside then
does not wait a second time.

- **It waits, and never fails for a busy lock.** It prints who holds the lock (role, team file, pid,
  folder), since when and the command, then a reminder every 5 minutes, and "got the lock" when its
  turn comes. Ctrl-C while waiting exits 130 without running anything.
- **`--try` does not wait** ([#236](../../../issues/236)): `fabrikito run-exclusive --try -- <command>` takes the
  lock only if it can at once, and is for a caller whose wait would count against a time limit (the
  [stop gate](#how-it-behaves)).
  - **Lock free:** the command runs as above, with the same holder record and nesting, and the same release.
  - **Lock not free:** nothing runs and it exits 75 (`EX_TEMPFAIL`, "try again later"), with one line on
    stderr naming the holder and since when. It counts as not free while another run holds it, or while a
    run is waiting in the queue, so it never passes a waiting run. On the default lock it needs the
    old-name lock too, on the same terms.
  - **Telling 75 apart:** a command can exit 75 itself. A caller that must tell the two apart has the
    command mark that it started, as `lib/stop_gate.sh` does.
- **The command** is an argument list, not a shell string (write a pipeline as `bash -c '...'`). It
  runs in the caller's process group, so a pager or a prompt works at a terminal and Ctrl-C reaches it.
  The exit status is the command's, or 128 plus the signal that ended it. It needs no team file, so it
  works from any checkout.
- **First come, first served** ([#283](../../../issues/283)). Waiting runs get the lock in the order they
  arrived, so a run that starts later never passes one that is already waiting (a merge gate is not
  starved by later runs). Each waiting run takes a ticket, a file named by its arrival time in a
  folder next to the lock (`run-exclusive.lock.queue/`), and keeps it locked while it waits; only the
  earliest live ticket tries the lock, every 2 seconds. A run that ends while waiting (Ctrl-C, TERM)
  gives up its place at once. One killed with SIGKILL loses it as soon as the next poll finds its ticket
  unlocked (within 2 seconds): the system drops the lock with the process, so a killed run leaves
  nothing that blocks the ones behind it or a later run. The waiting message says how many runs are
  ahead. The folder is removed when the last waiting run leaves. A run started before this was added
  does not take a ticket and can still pass the queue, until it ends.
- **The lock** is one file per user, `~/Library/Application Support/fabrikito/run-exclusive.lock` on
  macOS and `~/.local/state/fabrikito/run-exclusive.lock` on Linux, outside every team's state and
  checkout. Teams on one machine share the user, so they share the lock.
  `FABRIKITO_RUN_LOCK` names another file, by an absolute path (the e2e uses its own). The folder is made
  owner-only when it is created, and a lock file or folder that is a symlink, or a lock file that is a
  hard link, is refused. So is a lock folder that another user owns, or that its group or others can
  write ([#392](../../../issues/392)): whoever can write in it could replace the lock file, and two runs
  would then hold two different locks. This holds for the default folder, the old-name one and one named by
  `FABRIKITO_RUN_LOCK`. The run exits 1 before its command starts, naming the folder and the fix (`chmod
  go-w <folder>`, or a lock in a folder of your own). An ACL that lets others write in the lock folder is
  refused too, naming its entries and the fix (`chmod -R -N <folder>` on macOS, which clears the lock
  file's ACL as well, `setfacl -b <folder>` on Linux). On macOS, so is a lock file whose own ACL lets
  others remove it, change its ACL or change its owner, since a file's delete right needs no write on its
  folder. So is a lock file another user owns, who could give themselves that right. So is a lock folder
  in a folder that others could move it out of: one owned by another user (root aside), one whose group or others can write it without the sticky bit, or one whose ACL lets others
  add or remove a folder there ([#405](../../../issues/405)). An ACL entry for the owner, inherited or
  not, or for the user who runs the lock, does not count. Only that one folder is read, not the
  folders above it. Linux reads an ACL with `getfacl`; on a host without it, the other checks still hold,
  and a refusal says the ACL was not read. These checks read owners and modes, and so keep out nobody on a
  volume mounted `noowners` (Finder's "ignore ownership on this volume"), where every user is the owner: a
  lock that `FABRIKITO_RUN_LOCK` names on such a volume is not protected by any of them. Use the default
  lock there, or a volume that keeps ownership. Never remove the lock file while a run holds it: a run that starts after that
  does not wait for the one holding it, and the holder can only say so when it ends. If the holder
  record next to the lock (`run-exclusive.lock.holder`) cannot be written (a full disk), nothing runs:
  the run exits 1 and says why, since a nested run could not otherwise see that its parent holds the lock.
- **The lock ends with the command.** It is released when the command ends or when its run is killed:
  - A kill of the caller's process group (the stop gate's time limit, or closing the terminal) reaches
    the run and the command alike.
  - TERM, INT or HUP sent to the run alone is passed on to the command, and continues it if it had
    stopped. A signal sent to the whole group therefore reaches the command twice: a command that
    cleans up on a signal should not let the second cut that short.
  - A run killed with SIGKILL has its lock dropped by the system. If the SIGKILL went to the run alone,
    its command is not stopped and can overlap the next run.
  - A stopped run keeps the lock: one suspended with Ctrl-Z, or a background job (`... &`) whose command
    touched the terminal. Use `fg` or `kill %1` in its shell, or close that terminal. From another
    shell, a stopped run acts on TERM only once continued: `kill -TERM <pid>; kill -CONT <pid>`, with the
    pid the waiting message shows. A stopped run that is waiting does not hold up the line: a waiting run
    touches its ticket every 2 seconds, and one untouched for 10 seconds is dropped from the queue. When
    it is continued it takes a new place at the end.
  - The lock is never handed to the command, so a daemon it leaves running (a tmux server) does not
    hold it.
- **No allow rule for it.** `fabrikito` adds none, and a team file should not: Claude Code's allow rules
  match the start of a command, so a rule for `run-exclusive` would also allow whatever command it wraps.
- **Nested runs** (a gate script that calls `run-exclusive` again) run at once instead of waiting for
  themselves, but only while the run that holds the lock is alive. A program left running from an
  earlier run keeps its variable, and that alone does not skip the lock.
- **The old names** ([#273](../../../issues/273)). Before the rename to fabrikito the lock folder was
  `~/Library/Application Support/software-factory/` (macOS only: no Linux host had a lock before the
  rename, so on Linux there is no old folder to hold) and the variables were `FACTORY_RUN_LOCK` and
  `FACTORY_RUN_EXCLUSIVE_HELD`. In 0.4.0, the first release with the new names, the old ones still work,
  so that a checkout that has not been updated and one that has still exclude each other and nest. The
  release after 0.4.0 is to remove them:
  - The old variables are read when the new ones are not set (the new one wins when both are). The old
    `FACTORY_RUN_EXCLUSIVE_HELD` of a parent run is accepted as the new one is.
  - On the default lock, a run also takes the old file (`software-factory/run-exclusive.lock`) once it has
    the new one, and writes the old holder record and sets the old variable for its command. A run of an
    older checkout, which knows only the old file, then waits for it, and it waits for that run. The old
    file has the older checkout's queue beside it, and the run takes a place in it as a run of that
    checkout does: nobody is passed in the old queue. Its place there dates from the moment it got the
    new lock, not from its arrival, so runs of an older checkout that came in meanwhile go first. While
    it waits there, its messages name the old-name lock and who holds it.
  - While it waits there it already holds the new lock, and its holder record is written, so a run of
    this version that arrives is told who it waits for. Its waiting lines also say that this holder has
    not started its command yet, and who holds the old-name lock (an unknown holder when that record
    cannot be read); once the holder has both locks they name it as any holder
    ([#390](../../../issues/390)). A run stopped at that point (Ctrl-Z) therefore
    keeps the new lock, and runs of this version wait for it, where a stopped run that only waits in a
    queue holds nobody up.
  - A lock named by a variable is one file for both versions only when the old variable names it, or
    both do. An older checkout does not read `FABRIKITO_RUN_LOCK`: with only that one set it stays on
    the old default lock, and the two versions no longer exclude each other. While checkouts of both
    ages are in use, set both variables to the same path.
  - **Migration:** nothing to do on the default lock. A lock named by a variable needs both names while
    checkouts of both ages are in use (the bullet above;
    [Release notes: 0.4.0](release-0.4.0.md#when-you-upgrade)). The first run creates `fabrikito/`
    beside the old folder. The old folder `~/Library/Application Support/software-factory/` is made
    again by every run of this version on the default lock for as long as the fallback exists, so
    deleting it has to wait for the release after 0.4.0, which is also to remove the old variables, the
    old file and this paragraph.
