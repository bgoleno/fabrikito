# Commands

What fabrikito needs, on macOS and on Linux, every `fabrikito` command and its options, which team file
a command uses, and the iTerm view. For what `up` does step by step, see [How it works](how-it-works.md).

## Requirements

macOS or Ubuntu 24.04 LTS, `tmux`, `claude` (Claude Code), `git` 2.36 or later (for
`git worktree list -z`), `gh`, and `ruby` (it parses the YAML: the system ruby on macOS, which ships
with it; Ubuntu's `ruby` package on Linux). Optional: a wrapper program that runs claude (see
`sessions.claude.wrapper`). A C compiler is needed only for `test/e2e.sh`.

**Memory** ([#667](../../../issues/667)):

- **8 GB of RAM is the minimum for fabrikito itself:** its test suite, and a team's sessions. With the
  default memory limits ([section 3 of the design](design-resources.md#3-the-limits-and-the-team-file)), the
  host keeps 25% of its RAM in reserve, and a seat's job may take 2.5 GB, with 1.0 GB more for the seat's
  `claude`. On 8 GB one team's limit is 6.0 GB, room for a job of that size and its `claude`.
- **A team needs that plus what its project's own builds and tests take,** which depends on the project.
  `check` says when the host falls short. Its team-limit warning says a team's limit is under a job of the
  default size and its `claude`; with the defaults, a single team gets it on a host under about 4.7 GB. Its
  sum warning says the teams' limits add up to more than RAM minus the reserve.
- **fabrikito's own suite still runs below 8 GB.** It refuses no host for its size, and neither do `check`
  and `up`. Six cases, in the config and warnings areas, accept the warning `check` rightly gives on a
  host under about 6.7 GB. It runs on its hosted macOS runner, which has 7 GB, where no such warning applies
  ([On a hosted macOS runner](testing.md#on-a-hosted-macos-runner)).

`check` prints a `host` line: the platform, then the version of bash, ruby, tmux, git, perl and claude,
each with the oldest version tested on that platform in brackets. It warns about a tool that is older
than that or missing, and refuses nothing for it: an older one may work, but no test runs it. (git older
than 2.36 is still refused where the worktrees are listed.) The oldest tested on macOS: bash 3.2,
ruby 2.6, tmux 3.7b, git 2.36, perl 5.34; on Ubuntu 24.04: bash 5.2, ruby 3.2, tmux 3.4, git 2.43,
perl 5.38; claude 2.1.316 on both.

`fabrikito` finds out which platform it is on from `uname -s`, with no setting to change it, and stops
on any other platform before it reads a team file: `error: unsupported platform: <name> (fabrikito runs
on macOS and Linux)`.

### Linux

Ubuntu 24.04 LTS is the only Linux that is tested. Install its packages:

```
sudo apt install tmux git ruby procps
sudo apt install build-essential      # only to run test/e2e.sh
```

and `gh` and Claude Code as their own instructions say. `procps` gives `ps`: a standard install has it,
a minimal or container image may not. `perl`, which `say` uses for its lock, comes with every Ubuntu
install (`perl-base` is an essential package). The versions tested are those of the 24.04 archive, the
oldest `check` names ([Requirements](#requirements)). Ubuntu 22.04 is not supported (its git, 2.34.1, is
older than 2.36), nor is any other distribution or WSL 2. To run a team on a machine you rent for a period
of work, see [A rented Linux host](rented-linux-host.md).

What differs from macOS:

- **No view.** There is no iTerm on Linux, so there is no view of all seats: `up` starts the seats,
  prints its `Attach with:` line as on macOS, then (unless `--no-view` or `display.iterm: false`) one
  line saying there is no view on Linux and how to attach, and exits 0. `view` exits 1: with no seat
  running it says so and names `up`; otherwise it prints the `attach` command for each running seat.
  `view --print` prints iTerm's AppleScript for the layout on both platforms and opens nothing, and
  `display.iterm` is otherwise ignored on Linux, so one team file works on either. Use
  `./fabrikito attach <role>`, or arrange the seats in your own terminal. `titles` works as on macOS.
- **The storage volume** is any mount point in the kernel's mount table: a second disk under `/mnt`
  (on a server, mount it through `/etc/fstab`), a drive under `/media/<user>`, or `/home` or `/` on a
  host with one disk. See [Storage on Linux](team-file.md#storage-on-linux).
- **The wrapper** (`sessions.claude.wrapper`) is used as on macOS when it is set. Linux has no privacy
  grants for it to hold, so a team does not need one; it is still a way to run claude through another
  program (`nice`, for example).
- **The team's own copy of `claude`** is kept on Linux too. macOS's privacy grants are not a reason
  there, but the others are: every seat runs one known version, and `status` can tell when a seat's
  file was replaced ([Updating Claude Code](updating-claude-code.md)). On Linux it is a copy
  (`cp --reflink=auto`, a clone where the file system can make one), and `status` finds the running
  file through `/proc/<pid>/exe`.
- **No `lsof`.** `up` and `migrate` find the processes at work in a worktree from `/proc/<pid>/cwd`,
  and `status` reads `/proc/<pid>/exe`, so Linux needs no `lsof` and that check has no time limit.
  `/proc` hides the working folder of some of your own processes (those that are not dumpable, such as
  `ssh-agent` and `gpg-agent`). `up` names each one on a `note:` line and does not count it.
  `migrate`, which removes files, refuses a worktree when such a process descends from the team's tmux
  server (or may: its chain of parents could not be read all the way), and names any other in a `note:`
  line.
- **`pause` reads its own chain of parents** in `/proc`, to tell that it does not run in a seat's session,
  and the chain of a run holding the run lock, to tell whether it is the team's. Where `/proc` is mounted
  with `hidepid` (any value but 0, proc(5)), a chain stops at the first process of another user above it,
  such as the `sshd` of your ssh session. `pause --yes` then refuses, naming the `hidepid` option as the
  cause. A run outside the team that holds the lock is refused as one that may be the team's when its
  chain reaches a process of another user, such as an `sshd`; one whose chain is all yours up to process
  1 (an orphaned run, whose parent has ended) gets the usual note that it is not the team's. On such a
  host, run `pause` as a member of the group named by `/proc`'s `gid=` mount option, or mount `/proc`
  without `hidepid`. Either costs the protection `hidepid` gives: a member of that group sees every
  process's `/proc` entries, other users' command lines included, and your seats get the group too once
  you log in again with it, so on a host you share with other users every seat sees their processes;
  mounting `/proc` without `hidepid` lets every user see them.
- **A UTF-8 locale.** `check` warns when the locale's character set is not UTF-8: `say` finds Claude
  Code's input box by the box-drawing characters it draws, and could refuse every send. Set
  `LANG=C.UTF-8`, or another UTF-8 locale, where `up` runs. The end-to-end test does not need one: it
  gives the same result under any locale ([On Linux](testing.md#on-linux)).
- **Not checked yet on a Linux host:** cross-session messaging between seats, `say` against a real
  Claude Code, and the seats' hooks. The end-to-end test runs on Linux with a stand-in `claude`
  ([Testing](testing.md#on-linux)); the check with a real one is still to come
  ([#382](../../../issues/382)).

## The commands

```
cp teams/example.yaml teams/team.yaml     then edit it: repo, project, storage, roles
./fabrikito check                        validate the team file, show where everything lives
./fabrikito up [role...]                 start the team (all roles, in file order)
./fabrikito status                       which seats are up, and where each works
./fabrikito status --idle                only the seats without work (nothing when every seat has work)
./fabrikito view                         open an iTerm tab with every running seat in a pane
./fabrikito titles                       set each running seat's terminal title (role | title | session)
./fabrikito say <role|all> "..."         type a message into a seat (seats use SendMessage)
./fabrikito flush <role>                 submit, with one Enter, a message fragment say itself left in a seat's
                                          input box (deletes nothing; refuses anything else)
./fabrikito attach <role>                attach your terminal (detach: ctrl-b d)
./fabrikito migrate [role...]            remove clean worktrees that are not on the storage volume
                                          (never one a running process works in)
./fabrikito down --yes [role...]         kill seats (worktrees are kept)
./fabrikito pause --yes [--force]        check the team, then stop it so it can resume on another host
./fabrikito notify <PR> <head> <reason>  tell the owner, through the notifier up recorded, that a PR
                                          needs them or was merged (a seat with may_merge: true runs it)
./fabrikito run-exclusive -- <command>   run a heavy command (a gate, an e2e run) one at a time on this
                                          host (or as many at once as run-exclusive.slots allows),
                                          waiting for the run before it (needs no team file)
./fabrikito run-exclusive --try -- <command>
                                          the same, but only if the lock is free now; else exit 75
./fabrikito -c path/to/other.yaml up     use a different team file
./fabrikito -c myteam attach qa          name a team in teams/ by its name: teams/myteam.yaml
```

Options:

- `up --no-view` starts the seats without opening the iTerm view.
- `up` resumes a worktree seat from the resume record `pause` wrote for it (`<state>/resume/<role>`,
  [Moving a team to another host](how-it-works.md#moving-a-team-to-another-host)), and only when it makes
  the seat's worktree ([#769](../../../issues/769)):
  - With a record that names a branch, it fetches `<remote>/<branch>`, checks that the recorded `head` is
    in it, and makes the worktree on a local branch of that name at the remote tip, with no upstream
    (`git worktree add --no-track -b <branch> <dir> <tip>`). It prints the branch and the tip, says how many
    commits the tip is past the recorded head when it is, and removes the record once the worktree is set
    up. It also names a record whose `forced` is not `none`, and one whose `base` is not the team file's.
    If `repo.copy` or `repo.bootstrap` then fails, the new worktree is removed, as for any seat, and so is
    the branch `up` made for it while it is still at that tip; the record is kept, and the next `up` makes
    both again ([#779](../../../issues/779)).
  - A local branch of that name is used when it is at the remote tip and checked out in no worktree, and
    is left as it is, its settings included, if the setup then fails. If it tracks a branch (one cut without
    `--no-track` tracks the base), or has a push remote of its own (`branch.<name>.pushRemote`), `up` unsets
    each once the setup is done and says so, so that a bare `git push` from the seat goes nowhere it did not
    name.
  - A record with an empty `branch` (a seat paused detached in the base) changes nothing: the worktree is
    made from the base, as with no record.
  - A worktree that is there is never altered: a record for its seat gives a notice, and is kept. The notice
    says why when `up` would refuse the record.
  - It refuses a record, naming it, why and what to do, when:
    - the record or the resume folder is a link or not a regular file (a folder), or the record cannot be
      read;
    - it names another role, or gives a key twice;
    - its `branch` is no branch name `git check-ref-format --branch` gives back as it is (or starts with
      `-`, or with `refs/` in any letter case), or is a name git already reads as another ref (`origin/main`,
      a tag);
    - its `branch` differs only in letter case, Unicode form or a character HFS+ ignores (`Main` beside `main`)
      from a local branch, from a remote-tracking branch under `origin/`, or from a branch on `origin` (listed
      with `git ls-remote` before the fetch), which a case-insensitive volume can keep as one ref: the seat's
      commits, or the fetch, would move the other one, `origin/main` included. The names are compared with no
      locale (Unicode decomposition, the invisible characters HFS+ leaves out of a name dropped, then upper case
      and case folding, so dotless i, U+0131, is taken as `i`), so a pair that a given volume keeps apart can be refused
      too. The local and remote-tracking branches are compared again after the fetch, for a twin made in the
      clone meanwhile ([#823](../../../issues/823)). A twin that is only a stale remote-tracking branch, of a branch
      `origin` no longer has, goes with `git fetch --prune origin`, which the refusal names;
    - its `branch` is not valid UTF-8, so it cannot be compared that way;
    - its `head` is not a full hex commit id;
    - its `remote` is not `origin`, or `repo.base` is not a branch of `origin`. `pause` records the remote of
      `repo.base`, and `origin` is the one remote whose URL `up` checks against `repo.github`, so with a base
      on another remote (`upstream/main`) or no remote-tracking branch, `up` resumes no seat on a branch;
    - the remote's branches cannot be listed, the remote branch is gone or cannot be fetched, or the recorded
      head is not in it;
    - this clone has a local branch of that name at another commit, or checked out in another worktree, or
      `git worktree add` cannot make the branch (a local branch named as one of its folders, `x` for
      `x/y`).

    That seat is not started and its record is kept; every other seat starts, and `up` ends by naming the
    refused seats and exits 1. Fix the record, or remove it to start the seat from the base, then run
    `up <role>`.
- `view --print` prints the AppleScript that would build the view, for every role in the team file,
  running or not, and opens nothing. Where the view would use the team's iTerm2 profile
  ([Scrollback](#scrollback)), it prints that file's path and content first, as comment lines, and
  writes nothing.
- `down` without `--yes` lists the seats it would kill and kills nothing. A `down` of the whole team
  also removes the team's iTerm2 profile, if `view` wrote one ([Scrollback](#scrollback)); without
  `--yes` it says it would.
- `pause` stops the whole team so that it can resume on another host ([#704](../../../issues/704);
  [Moving a team to another host](how-it-works.md#moving-a-team-to-another-host)). It takes no roles.
  - Run it from your own terminal, outside the team, and from a folder that is no seat's worktree. The
    `down` it runs would stop a seat's session that it runs in, so `pause --yes` refuses there (a dry run
    works). From a seat's shell, as for `up` and `down`, it needs the team file named with `-c`.
  - A team with a worktree seat whose storage volume is not mounted is refused before any check, even with
    `--force`: its worktrees cannot be read, and each seat would look like one with no worktree.
  - First it checks every seat while the seats run, and refuses, naming each failure, when:
    - a seat's progress note (`notes/<role>.md`) is missing, or its first line does not start with `Status: `;
    - a worktree seat's worktree has uncommitted or untracked files;
    - its branch has commits that are not on its remote branch, `<remote>/<branch>`, where `<remote>` is
      the remote of `repo.base`. That is what `git push origin <branch>:<branch>` updates. The branch's
      upstream is not used: a branch cut without `--no-track` has the base for it. `pause` does not
      fetch: it reads the remote branch as this clone last saw it;
    - its branch has no such remote branch, or `repo.base` is not a remote-tracking branch (a tag or a
      commit), so there is no remote to compare it with;
    - the worktree is detached at a commit not contained in `repo.base`;
    - a run of this team's holds a slot of the run lock (one whose process descends from the team's tmux
      server). A run of another team's is named in a note, since this `down` does not stop it. On the
      default tmux server, which other teams' seats may share, their runs descend from it too and are
      refused: wait for them, or pass `--force`. The lock checked is the one the environment of the shell
      that runs `pause` names (`FABRIKITO_RUN_LOCK`, or the default): a team whose seats set that variable
      is checked only if that shell sets it too.
  - A refusal stops nothing. Without `--yes` it is a dry run, as `down`'s is: it checks and says what it
    would do. `--force` skips the refusals, but never writes a record for a seat whose `HEAD` git cannot
    read, or where `<state>/resume/<role>` is not a regular file or `<state>/resume` not a folder. Found
    while the seats run, these refuse even with `--force`, and stop nothing; without `--force`, the
    refusal says so rather than suggesting it.
  - Then it runs `down --yes`, and checks each seat again on the head `down` left, since a seat works
    until it is stopped. This pass first waits a few seconds for the processes still working in a seat's
    worktree to end, and refuses one that does not (one a seat started, which outlived it), then reads the
    worktree. Each worktree seat that passes gets a resume record,
    `<state>/resume/<role>`: its `role`, `branch` (empty for one detached in the base), `head`, `base`,
    `remote`, `forced` (what `--force` skipped for it, or `none`), `host` (the host's id, as other records
    hold it) and `paused` (UTC). A `project` seat gets none. A seat that fails this pass gets no record,
    and `pause` exits 1 naming it, with the team down: fix it and run `pause` again, which writes the
    missing records. A worktree seat with no worktree gets none, and an earlier record of its is removed.
    If the storage volume is no longer mounted when this pass reads a worktree seat (it went away during
    `down`), that seat fails this pass, even with `--force`, and its earlier record is kept.
  - The handoff is not `pause`'s step. Ask every seat to run `fabrikito:handoff` (it commits and pushes
    its work and rewrites its note) before `pause`: `pause` checks the result and types into no seat.
- `down` stops the seats the team file names now. A seat started from an older version of the file
  (a role since removed or renamed, or a prefix or session name since changed) has a session name the
  file no longer gives. `down` and `status` find such a seat by the values `up` stores in each session:
  this team file's path, this team's state folder, its `repo.github` and a role, all four (a seat
  started from the file at another path, before it was moved or renamed, is not found). `status` names it on a `LEFTOVER`
  line with the team file that started it, `down` lists it, and `down --yes` stops it. `down --yes`
  with roles named stops those seats only. A session that matches in part, or is another team's, is
  left alone and not named. Better still, run `down` before such an edit and `up` after it.
- A seat's roster, prompt and permission rules are fixed when it starts: a change to the team file reaches
  no running seat. `status` and `check` say so, with a `NOTICE` line for each running seat that was started
  with files that have changed since ([#331](../../../issues/331)), naming what changed: the team file,
  its host file, `prompts.common`, `prompts.project`, or the role's own `prompt` file. The seat still runs
  with what it was started with. Nothing is blocked and no seat is restarted: restart the seat when it
  suits, with the two commands the line gives (`down --yes <role>`, then `up <role>`), and the line goes
  away. It also goes away when the files are as they were again.
  - `up` records a SHA-256 digest of each of those files for every seat it starts, in
    `<state>/started/<role>`, and `status` and `check` compare the record with the files there now. The
    record holds digests only, and a seat's settings deny `Edit` on it. An `up` that skips a running seat
    leaves that seat's record as it is. To know which seats run, `check` asks the team's tmux server on
    every run, as `status` does.
  - It is the files' bytes that are compared, and each file as a whole: a changed comment counts, and a
    change to one role in the team file names every running seat. A file made or removed counts as a
    change (a host file, say).
  - It is the files the team file names that are compared, wherever they are: the launcher's own
    `roles/*.md` too, when the team file names them as `prompts.common` or as a role's `prompt`, as
    `teams/example.yaml` does. An update of the launcher that changes one of them then names each running
    seat that reads it. Not compared: the launcher's code (`fabrikito`, `lib/`), the environment `up` ran
    in, and your own Claude settings.
  - No line is not proof that nothing changed. The record is a file in the state folder, which any
    process of yours can write (the `Edit` deny is an accident guard, see [Safety](safety.md)), and a seat
    started by a release that writes no record keeps the record an earlier start left.
  - A running seat with no record is named too, because a change could not be seen for it: a seat that an
    earlier release started, until it is restarted, or one whose record was removed. So is a seat whose
    record cannot be read.
- `status` prints a `NOTICE` for each claude process at work in a seat's worktree that is not on the seat's
  pane ([#928](../../../issues/928)). It is called a Claude Code background session (agent view) when it has
  no terminal or runs under Claude Code's `bg-pty-host` (as a session moved with `/bg` does), and another claude
  session, with its terminal, otherwise. The table, `say` and `down` do not reach either. `down` names the same processes for the seats it stops, and says it
  does not stop them. Only seats whose workdir is a worktree, and only this user's processes named `claude`,
  are looked at, in one `lsof` call (macOS) or from `/proc` (Linux). Nothing is stopped
  ([Troubleshooting](troubleshooting.md)).
- `status`'s TURN column says whether each seat that is up is in a turn, idle or waiting at a permission
  prompt, and since when ([#315](../../../issues/315)), so a seat idle for hours shows without reading its
  pane:
  - `working 12m (last 20s)`: in a turn that began 12 minutes ago, whose last event (a prompt, a tool
    call) was 20 seconds ago. `idle 3h`: its last turn ended 3 hours ago. Ages are in `s`, `m`, `h` and
    `d`.
  - `waiting 4m`: the seat has been at a permission prompt for 4 minutes, waiting on a person
    ([#863](../../../issues/863)). Claude Code's `Notification` event of type `permission_prompt` starts
    it; on 2.1.316 that type also came for a question the seat asks with AskUserQuestion, and for a
    prompt a background subagent raises after the turn ended. It has no stale form: a person may take
    hours, and no event comes meanwhile. Nothing fires when the person answers: the seat's next prompt,
    or the end of its next tool call, makes it `working` again (its age counted from then), and its next
    stop `idle`. No other notification type counts, the
    `idle_prompt` Claude Code sends about a minute after each turn included, and nor does one that 2.1.316
    did not show (an MCP server's dialog, a held message).
  - `no event 16m`: the seat read `working`, but its main conversation has fired no event for more than
    15 minutes, longer than a foreground command may run (Claude Code's Bash tool stops one at 2 minutes
    by default and at 10 at most, unless `BASH_MAX_TIMEOUT_MS` raises that). An interrupted turn (Escape)
    fires no event at all, and nor does a `claude` that died in a turn, so either shows this way once the
    15 minutes pass, and as `working` before (one that died while idle keeps reading `idle`). So does a
    turn that waits longer than that on one call of the main conversation: a command under a raised time
    limit, a foreground subagent (whose own events are not the seat's) or a long MCP call. A permission
    dialog or a question nobody answers reads `waiting` instead (above). Claude Code 2.1.335 and later fire an `Interrupt` event for an
    interrupted turn; the recorder is not wired on it, since the 2.1.316 this release is checked against
    has no such event.
  - `?`: no record (a seat started before this release, until it is restarted, or one whose hooks are
    off: `check` names those), or a record `status` will not read: a link, anything but a regular file
    with one name, or times from the future. `-`: the seat is down. A seat just started reads `idle` once
    its session has started.
  - What it misses. A seat whose turn ended while a subagent it started still runs reads `idle`: the
    subagent's events are not the seat's. A gated seat reads `idle` while its stop gate runs (up to
    `repo.gate_timeout`), and if the gate sends it back to work, until its next tool call; its `working`
    age then counts from that call, not from the start of the turn. A turn spent waiting on one long
    command reads `working`, with its last event as old as the command, until the 15 minutes pass.
    `waiting` comes some seconds after a prompt shows (6 in each case seen), so one answered at once may
    never show. A prompt answered yes fires nothing at the answer, so the seat reads `waiting` until the
    approved tool has finished: a test suite approved and then run for 12 minutes reads `waiting 12m`.
    After a subagent's prompt is answered, only the subagent's events follow, so the seat reads `waiting`
    until the subagent has finished, or until the seat's own next event. A prompt answered no, or closed
    with Escape, fires no event at all: the seat reads `waiting` until its next prompt, though it is at
    its input box. A `claude` that died at a prompt keeps reading `waiting` until the seat is restarted.
    Not seen on 2.1.316, and possible: a wait that ends while the prompt is still open, when a background
    subagent asks while the main turn still works (the main conversation's next tool call makes the seat
    `working`), or when a message is delivered while the dialog is open (any prompt event ends a wait).
    For the screen itself, attach to the seat.
  - Each seat's hook (`lib/turn_state.sh`, [The hooks](how-it-works.md#the-hooks)) writes
    `<state>/turns/<role>` at each `SessionStart`, prompt, tool call (`PostToolUse`, or
    `PostToolUseFailure` for one that failed), end of a turn (`Stop`, or `StopFailure` for a turn that
    ended on an API error, such as a rate limit) and permission prompt (`Notification`) of its main
    conversation:
    one line, written whole and renamed into place, never through a link or a file with a second name.
    A seat's settings deny `Edit` on the folder, and `up` removes a seat's record when it starts it (and
    refuses, before any seat starts, a folder at that name). A hook stopped at its 5-second limit can
    leave a temporary file (`.<role>.*.tmp`) in the folder, which `status` does not read.
    `status` shows only the state and ages it computes, nothing of the file as text. Reading the column
    types into no pane and makes no tmux call.
  - Usage is not in `status`: each seat's token and cost usage is read with `/usage` in that seat.
    fabrikito collects none and adds none up ([#863](../../../issues/863)).
- `status` and `check` print a `NOTICE` for each running seat of the team that last found it could not
  read its working folder, or its temp folder (`roles.<id>.tmpdir`), as that seat's own claude sees it
  ([#213](../../../issues/213)):
  `NOTICE w1: at 2026-12-23T09:30:00 (4m ago) the seat could not read its working folder (denied). See
  docs/troubleshooting.md: A seat that could read its worktree now gets "Operation not permitted". Do
  not move its work outside the team's worktrees.`
  - Why the seat checks and not `status`: macOS privacy grants (a removable volume) belong to the process
    tree a seat's claude runs in, not to the shell you run `status` from, which can read a folder the seat
    cannot. So each seat's hook (`lib/access_check.sh`, [The hooks](how-it-works.md#the-hooks)) lists the
    folders at each session start and each turn's end, and records what it found in
    `<state>/access/<role>`; `status` and `check` read that record.
  - The classes: `denied` (the listing was refused: macOS privacy, or the folder's mode), `missing`
    (not there: a volume that is not mounted, or a folder removed), `slow` (the listing did not end in 3
    seconds: a volume that hangs) and `error` (anything else). The fix is the troubleshooting entry's: a
    restart through the wrapper, after a handoff if the seat can still write its note. A listing blocked
    on a hung volume may not end even when it is killed, so while the volume hangs each turn can leave one
    such process for each folder that hangs, until the volume comes back or the seat is restarted.
  - The time and age are the record's. A seat that is idle is not checked until its next turn, so an old
    record can be out of date either way. When the state folder is on the volume that was lost, the hook
    cannot write and the record keeps its last time: an old age can mean that too.
  - **A folder the seat cannot enter** gives a notice from `status` itself, before the record's:
    `NOTICE w1: this shell cannot enter the seat's working folder (denied): its hooks cannot start there
    either, so it records no turn state or access check and its SendMessage sends are not logged. See
    docs/troubleshooting.md: ...`. Claude Code starts every hook in the seat's folder, so a seat that cannot
    enter it (the folder's mode, or a folder removed) runs none of its hooks and writes no record: the
    record's notice above never comes. `status` and `check` run as the seats' user, so for each running
    seat they try to enter its working folder and its temp folder, each in a process of its own that is
    given up on after 3 seconds (`slow`). As with the hook's listing, a process blocked on a hung volume may
    not end even when it is killed, so while the volume hangs each `status` or `check` can leave one such
    process for each folder that hangs, until the volume comes back. For `slow` and `error` the notice says
    the seat's hooks may hang or fail there, since that case was not seen. The temp folder alone gives the
    notice without the part about hooks. `check` leaves out a temp folder that its own temp-folder notice
    ([#940](../../../issues/940)) already named, with the folder and why; a temp folder that is missing gets
    no notice there, so it keeps this one. Entering a folder is not reading it: a folder that can be entered
    but not listed (the field case behind [#213](../../../issues/213)) is the record's to show, and macOS
    privacy grants can still differ between your shell and the seat's process tree either way.
  - No notice for a seat whose record says both folders were readable, a seat with no record (one started
    before this release, until it is restarted, or one whose hooks are off: `check` names those) or a
    seat that is down. A record that is a link, anything but a regular file with one name, or a line
    that is not a record, gives `NOTICE <role>: its access record cannot be read`.
  - At a session start (startup, resume, `/clear`, a compaction) the hook also prints one line into the
    seat's context when a folder cannot be read, so a seat back from a restart knows at once:
    `fabrikito: your working folder cannot be read from this session (denied). Tell the EM, and do not
    work outside your worktree.`
  - The record is written as the turn record is: whole, renamed into place, never through a link or a
    file with a second name. A seat's settings deny `Edit` on the folder, and `up` removes a seat's record
    when it starts it (and refuses, before any seat starts, a folder at that name). The hook lists each
    folder and nothing more: it writes nothing there and runs no git. Only computed values are printed.
- `status` starts its table with a **Seats without work** section when there is one
  ([#316](../../../issues/316), the design in [#312](../../../issues/312)): each seat that is up and idle
  by its TURN record, and whose progress note does not start with `Status: working`. `status --idle`
  prints only that section, and nothing at all when it is empty; with no such seat, `status` is as it was.
  `status --idle --tsv` prints the same seats as tab-separated lines (role, class, the time it has been idle
  since in seconds, the line), for the manager's reminder on its stop ([#317](../../../issues/317),
  [The reminder on the manager's stop](workflow.md#the-reminder-on-the-managers-stop)); on a failure it prints
  nothing and exits 1.
  The EM's `team-status` takes its list from `status --idle`. One line per seat: role, its turn, reason.
  ```
  Seats without work (up and idle, and the progress note does not say working):
    qa    idle 2h      available
    tl    idle 5m      blocked on: #12 at its head, for qa's check
    dw    idle 40m     no Status line
    fs1   idle 45m     says working, idle 45m
  ```
  - The reason comes from the first line of the seat's note (`<state>/notes/<role>.md`): `Status: free`
    reads `available`, `Status: waiting: <text>` reads `blocked on: <text>`, and any other line, an empty
    note or none reads `no Status line` (the seat's session-start hook asks it for one). A seat whose line
    says `working` is listed only once it has been idle longer than `display.idle_after` in the team file
    (default `30m`), as `says working, idle <age>`: a stalled seat or a stale note.
  - A seat that reads `no event` in the TURN column counts as idle since its last event: an interrupted turn
    fires no event, so the record cannot vouch that it is working. A seat with no record (`?`) is listed
    whatever its note says, as `no turn record (note: <reason>)`. A seat that is down is never listed, and
    neither is a seat waiting at a permission prompt ([#863](../../../issues/863)): it has work and is blocked
    on a person, which its TURN column already shows. A session with a seat's name that is another team's
    is not listed either: the record and note here are not its own, and the table's `NOTICE` names it.
  - The `<text>` is another seat's: `status` prints at most 200 characters of it (`...` after a cut),
    escaped as the message log escapes a field. A note that is a link or anything but a regular file is not
    read, and reads `note not read`. The seat's session-start hook does read through a link, so it does not
    ask that seat for a Status line: replace the link with the note itself.
  - What it cannot see. The note is the seat's own account: a line it did not rewrite is stale, and it
    cannot name work the seat was never told about. A seat that says `free` while a pull request waits on
    its verdict is listed as available (`team-status` marks it `idle but owes`). It sees what the TURN column
    sees, and misses what that misses (above). A seat waiting at a dialog other than a permission prompt or a
    question, which nobody answers, reads `working`, then `no event`.
- `up` starts no seat in an existing worktree where a process is already at work: a seat of the same
  team on another tmux server looks down from here, and a second session would start in its worktree.
  It asks `lsof` once, with a time limit (on Linux it reads `/proc` instead: see [Linux](#linux)),
  for the roles it would start (not for a seat that is up, nor for a `project` folder, where your own
  editor normally works), before it makes or starts anything.
  When a process works in one, it looks again a few times, a second apart (a seat that was just stopped
  takes a moment to go, and `down` followed by `up` is how a seat is restarted), then stops with the
  role, the folder and the pids, and starts none of the roles. It also stops when `lsof` gives no answer,
  when there is none (it takes `lsof` from `PATH`, or `/usr/sbin/lsof` when `PATH` has none), and for a
  worktree path it cannot match in what `lsof` prints (one with a backslash or a control character).
  There is no flag for it: stop the process (a seat started from another tmux server, a live test's or
  a dev server left running in the worktree), or run `up` from another folder if it is your own shell.
- A `project` seat's folder that is not there (a volume that is not mounted): `up`, `migrate` and
  `check` refuse, naming it. `down`, `status`, `say`, `flush`, `attach`, `view` and `titles` warn and go
  on, so a running team can still be listed, messaged and stopped, and `status` shows the folder as
  "(missing)". See [Troubleshooting](troubleshooting.md).
- `status` reads the screen of each running seat of the team, as `say` does before it types
  ([#232](../../../issues/232)). A seat whose screen does not end with its input box (a permission prompt,
  a dialog, a menu, copy mode, or a pane it cannot read) waits for a human, and cannot say so itself.
  `status` lists every such seat first (after only the line for the team's own server, with
  `sessions.tmux_server: own`), under the heading `Seats not at their input box (may be waiting on
  you):`, one line each: `<role>: not at its input box: ./fabrikito -c teams/<team>.yaml attach <role>`, which names the team file. It does not name
  the kind of prompt: attach and look. A seat at its input box is not listed, nor a seat that is down, nor
  another team's session with a seat's name. With no seat to list, the heading is not printed either.
- `attach` with no role attaches to the first role in the team file. Run from a pane of the seat's own
  tmux server, it switches your tmux client to the seat instead of attaching. Run from a pane of
  another tmux server (your own tmux, with the team on its own server), it stops and
  prints the command to run from a plain terminal, `tmux -S '<socket>' attach -t '=<session>:'`,
  because switching a client of the seat's server could move someone else's view.
- On the team's own server, the default since 0.5.0 (`sessions.tmux_server: own`, or no key:
  [The team file](team-file.md#its-parts)):
  - `check` prints the team's socket and its length against tmux's limit (`tmux      : its own server,
    socket ...`), and refuses a socket it cannot use. That socket is how you reach the team's server
    yourself: `tmux -S <socket> ls` lists its sessions. A plain `tmux` reaches another server. Every command that reaches the server refuses it
    too, before any tmux call. Each refusal names the two ways out: a shorter state folder, or
    `sessions.tmux_server: default`.
  - `status` starts with a line for the server: `tmux server: <socket>, running, pid <pid>`, or
    `not running`.
  - `up` starts the server with the first seat, sets tmux's `exit-empty` on, and records the server's
    pid in `<state>/tmux/server.pid`.
  - `down` kills the team's sessions by name on its socket and never the server, which ends by itself
    after its last session.
  - Upgrading from 0.4.0, where a team file without the key ran on the default server: `down --yes` the
    team with 0.4.0, upgrade, set `sessions.tmux_server: default` in the team file if you want the old
    place, then `up`. A team left running across the upgrade is not found by 0.5.0's commands, which
    look on its own server: stop it with 0.4.0 ([Release notes: 0.5.0](release-0.5.0.md)).
- `--real-team` (on `up`, `down`, `pause`, `say`, `flush`, `attach`, `view` and `titles`) says that a team
  file outside `teams/` is the real team's, and lifts the throwaway rule for it: the team runs where the
  team with that file runs, on the server in its state folder, or, with `sessions.tmux_server: default`,
  on the default tmux server. For a copy of a real team's file that is the real team's server. So it is
  only for a team meant to run there: see [Throwaway teams](#throwaway-teams). On `say`, `flush` and
  `attach` it must be the first argument. Before 0.5.0 it was `--default-socket`
  ([#323](../../../issues/323)): the old name still works in 0.5.0, in the same places, and prints a
  notice naming `--real-team`. It goes in the next release.
- `--state-from-env` (on `up`, `down`, `pause` and `migrate`) says that the state folder in `TEAM_STATE_DIR` is
  meant for a team file that has a state folder of its own: see
  [The state folder from the environment](#the-state-folder-from-the-environment).
- `-c` (or `--config`) comes before the command.
- `fabrikito` can be run through a symlink to its file (relative or absolute, or a chain of links, for
  example one in a folder on your `PATH`): it follows the links to the real file and finds its `lib/`
  beside that one ([#263](../../../issues/263)).
- `run-exclusive` takes the command after `--`, as an argument list. See
  [One heavy run at a time](gate.md#one-heavy-run-at-a-time) for the lock and what it covers.
- `notify <PR> <head> <reason>` ([#830](../../../issues/830)) tells the owner, through the notifier
  `up` recorded from the team file's `notify:` ([The team file](team-file.md#its-parts)), that a pull request
  needs them or was merged. Part A of the merge policy ([#828](../../../issues/828)).
  - **Who runs it:** a seat whose role has `may_merge: true` (`TEAM_ROLE`), from its own shell, which has
    `TEAM_CONFIG` too; anyone else is refused, as an accident guard. The record and the once-per-key ledger are
    the seat's team's: a `-c` or `TEAM_STATE_DIR` that disagrees with them is refused.
  - **Its arguments:** `<PR>` is the number, `<head>` the full 40-character commit SHA, and `<reason>` one
    of `gate-change`, `breaking-change`, `merge-rules`, `sec-needed`, `outside-author`, `reviewers-unclear`,
    `owner-question`, `check-failed`, `policy-off` or `merged`. Anything else is refused.
  - **The message** is written by the launcher, never the caller:
    `<owner/repo> PR #<n> at <7-char head> <fixed text for the reason>`, for example
    `acme/widgets PR #12 at 0123456 needs you: the gate changes`. It holds no title, branch, team name or
    path. A message that is not one line of printable ASCII, is over 200 characters, or starts with `-` is
    not sent.
  - **How it runs:** the recorded program and its arguments, then the message as one more argument, with no
    shell; stdin from `/dev/null`, in `/`, with its output kept, cut to 4 KiB, in
    `<state>/notify/output`. At `notify.timeout` the program and everything it started (its process group)
    are stopped (a child that leaves the group with `setsid` is not). The program is checked again before each
    send, by the rule `check` uses.
  - **Once per PR, head and reason:** a later call for the same three sends nothing, says so, and exits 0.
    The mark is written once a send succeeds, so two calls for one key at the same moment can both send: the
    one seat that merges is the caller it is made for.
  - **A failure** (an exit status other than 0, the time limit, a program or message refused, no record) is
    logged in `<state>/notify/log` with the time, PR, head, reason and status, and `notify` exits 1. That key
    is tried again at most once an hour. `status` prints a `NOTICE` naming the last failed send until a later
    one succeeds.

## Which team file

The team file is `-c`, else `$TEAM_CONFIG`, else `teams/team.yaml`. `up`, `down` and `migrate` take it
from `-c` alone in a shell that has `TEAM_ROLE` or `TEAM_CONFIG` set, which is a seat's shell or a live
test's: there they stop and ask for `-c`, because the fallback would be the real team (a seat's
`TEAM_CONFIG`, or `teams/team.yaml`), and one left-out `-c` would start or stop all of it. Your own
shell sets neither and keeps the fallback, and so do the other commands everywhere (a seat's `say`
finds its team through `TEAM_CONFIG`). `teams/example.yaml` documents every
key.

`-c` takes a team's name or a path ([#767](../../../issues/767)):

- **A name**, letters, digits, `.`, `_` and `-` with no `/`, is a team file in the `teams/` folder next
  to `fabrikito`, from any working folder: `-c myteam` is `teams/myteam.yaml`, and `-c myteam.yaml` or
  `-c myteam.yml` is the file of that name there. So `fabrikito -c myteam attach qa` attaches to the
  `qa` seat of the team in `teams/myteam.yaml`.
- **The working folder:** a name that is a file in `teams/` and also another file in the working
  folder is refused, naming both, since the two could be different teams. Say which: `-c ./myteam.yaml`
  for the working folder's file, or the `teams/` file's path. Run from inside `teams/`, where the two are
  one file, the name is read. With no such file in `teams/`, a name reads the working folder's file, as
  before.
- **A missing name** fails, naming where it looked and listing the teams `teams/` holds, each as `-c`
  takes it (a `.yml` file by its full name; host files, links out of `teams/` and names `-c` would read
  as a path are left out). It never falls back to `teams/team.yaml` or `TEAM_CONFIG`.
- **A name that would leave `teams/` is refused:** `.`, `..`, and a file in `teams/` that is a link to a
  file outside it. Where the team file is decides whether it is a real team's or a throwaway one
  ([Throwaway teams](#throwaway-teams)), so such a file is named by its path, and then counts as
  outside `teams/`.
- **A name ending in `.host`** (`-c myteam.host`, `-c myteam.host.yaml`) is refused, and the list of
  teams leaves such files out: `teams/<team>.host.yaml` is a team's host file, which keeps one host's
  paths beside the team file ([The host file](team-file.md#the-host-file)), never a team.
- **A value with a `/` in it** is a path, read as before, relative to the working folder.

What fabrikito prints or suggests afterwards (`check`'s and `status`'s lines, `ATTENTION` lines, the
command in a refusal) names the file the name resolved to, by its full path. Only `-c` takes a name:
`TEAM_CONFIG` is always a path. Team files other than the example, and anything under `projects/`, are git-ignored so each
project's specifics stay out of this repository. Keep a project's own prompts under `projects/<name>/`
and point the team file at them.

The team file's path may hold spaces and other printable characters, but no control character: no tab,
no line break, nor any other of U+0000 to U+001F and U+007F to U+009F
([#708](../../../issues/708)). Every command but `run-exclusive` (which reads no team file) stops on
such a path before it looks for the file, and names the path with the character escaped: fabrikito
prints the path in output and records that hold one value to a line, and in the commands it suggests.
This covers the path as you give it and the folder it resolves from, so a relative path from a working
folder with such a name is refused too. Move the team file, or rename the folder. A team that an
older version started from such a path is refused there as well, `down` included: stop its seats with
the version that started them, then move the file. A command fabrikito suggests names the launcher and the team file quoted for a shell, so a
path with a space pastes as one word. The state folder, a seat's folder, the claude path,
`status`'s `WORKDIR` and `EXE` columns, and the team-file value a config error quotes are shown escaped
wherever `check`, `status` or `up` prints them, so a tab or a bidi character in one cannot act on the
terminal; what fabrikito stores and uses is the value itself. Two kinds of line are printed as they are:
`check`'s allow, deny and ask lines, which show a role's permission rules as the team file writes them,
and the default tmux server's socket line, whose folder comes from `TMUX_TMPDIR` ([#561](../../../issues/561)).

The state folder's path is held to the same rule, whether the team file's `state:` key names it or
`TEAM_STATE_DIR` does ([#744](../../../issues/744)): with a control character in either, every command
that reads the team file stops before it reaches tmux or writes anything, names the key or the variable,
and shows the value escaped. Name a folder without one. A team that an older version started with such
a state folder is refused as well, `down` included: stop its seats with the version that started them.
Where a message names the state folder or a path in it (the message log, a seat's lock, the team's own
socket), any other character that could act on a terminal, such as a bidi mark, is shown escaped too.

## Throwaway teams

`up` takes a team file outside `teams/` for a throwaway one (a test) and will not start its seats where
the real team with that file runs: on the team's own server, the one in the state folder the file names,
or, with `sessions.tmux_server: default`, on your default tmux server. Run it with a state folder and a
server of its own (see [Live tests](testing.md#live-tests)), or pass `up --real-team` if the file is the
real team's. `down`
(with or without `--yes`), `say`, `flush`, `attach`, `view` and `titles` apply the same rule before any tmux call,
because a copy of a real team file shares its session prefix and would reach the real seats: kill them,
type into them, show them or relabel them ([#105](../../../issues/105), [#124](../../../issues/124)).
`status` only reads, and `migrate` keeps any worktree a running process works in, on whatever server
([#121](../../../issues/121)). It reads each worktree's path whole, so a path with a newline in it is
acted on under its full path and shown escaped, never split in two ([#134](../../../issues/134)).
`up --real-team` passes the option on to the view it opens. So a throwaway team file never goes in
`teams/`, neither this checkout's nor a worktree's copy of it: there every command takes it for a real
one. Put it in a temporary folder and run it on a private server.

On its own server, the real team with a file runs on the server in its state folder, and
a copy of the file resolves to the same folder, so to the same server ([#320](../../../issues/320)).
There a throwaway run needs a state folder of its own: `TEAM_STATE_DIR` naming a folder other than the
one the team file names itself (`test/live-env.sh run` sets one), and other than the one any team file
under this checkout's `teams/` names, a real team's ([#633](../../../issues/633)). The folders are
compared as the disk compares them, so another letter case names the same folder on a disk that folds
case, and the team files are every `.yaml` or `.yml` file under `teams/`, its subfolders included
([#646](../../../issues/646)).

A real team the launcher cannot see that way (its file is in another checkout's `teams/`, or
elsewhere) is kept apart by a record. Every `up` writes the path of its team file to `team-file` in
the state folder, and a throwaway run takes the folder `TEAM_STATE_DIR` names for its own only when:

- that record names its own team file (the same file on the disk, whatever the text of the path, so a
  link to the file or another spelling of its path is the same file), or
- the folder is not there yet, or is empty. A throwaway `up`, `say` or `flush` then makes the record
  before anything else, and never replaces one: when two runs with different team files find one empty
  folder at the same moment, the second stops at the first one's record.

A record that names another team file, a folder that holds anything and has no record, and a record
that is not one `up` wrote (a link, a FIFO, a folder, a file with a second name, or other text) all
refuse the run, from any checkout, before it writes anything into the folder or starts or reaches a
session. A real team's `up` in the folder its team file names itself replaces whatever is at
`team-file` with its own record, except a folder, which stops it. In a folder `TEAM_STATE_DIR` names
instead, `up` reads the record first, for every team file
([The state folder from the environment](#the-state-folder-from-the-environment)).

Past that, in such a run a session counts as the throwaway team's only when it was started with this
same team file (its `TEAM_CONFIG`, by real path), so the commands refuse another team's seats on that
server whatever shell or checkout runs them. `say` and `flush` make that check before they write
anything, so a refused one leaves nothing in the other team's state folder or message log
([The message log](messaging.md#the-message-log)). In a seat's shell the folder does not count for any
file other than that seat's own team file when `TEAM_STATE_DIR` names that seat's team folder, or when
the seat does not say which folder is its team's, because a real team's seats carry the variable too.
Otherwise the commands above refuse the same way, before any tmux call.

`--real-team` is the override, and here it runs the file on the server in its state
folder, where the real team with that file runs, so it is only for a team meant to run there: with it,
`up` writes its own record over the one that is there. It does not take `up` past the record in a folder
`TEAM_STATE_DIR` names that is not the team file's own: that takes `--state-from-env`
([The state folder from the environment](#the-state-folder-from-the-environment)). A `say` or `flush` as a live test
(`TEAM_ROLE=live-test`) is checked as a throwaway run with or without it
([`say`](messaging.md#say)), and where it is refused in the state folder its team file names itself,
it writes there only when the record says the folder is that file's
([The message log](messaging.md#the-message-log)).

Not covered: `status` and `migrate` do not apply the throwaway rule (above), and a team file under
`teams/` whose name does not end in `.yaml` or `.yml` is not found by the lookup. With
`sessions.tmux_server: default` the throwaway rule does not read the record: a throwaway run is kept apart
there by its tmux server (above), not by its state folder, and only `up`'s check below reads it.

### The state folder from the environment

`TEAM_STATE_DIR` wins over the team file, and it travels with a shell: the live-test helper sets it for
the command it runs, and `up` hands it to the seats of a team that was started with it. A real team's
file run from such a shell would have its settings, prompts, notes and message log written to that
other folder, and every seat's rules computed from it. So:

- `up`, `down` and `migrate`, in a shell that carries a team's variables (`TEAM_ROLE` or `TEAM_CONFIG`
  set: a seat's, or a live test's), refuse a team file whose own state folder (its `state` key, else
  the default) holds a team's state while `TEAM_STATE_DIR` names another folder. The message names
  both folders. Pass `--state-from-env` when the variable is meant; otherwise unset it, or name the
  team file you meant.
  A throwaway team file passes without the flag, because its own folder holds no team's state. Your
  own shell carries neither and is not refused.
- `up`, from any shell and for any team file, refuses a folder `TEAM_STATE_DIR` names that is not the
  one the team file names itself when the folder's record (`team-file`,
  [Throwaway teams](#throwaway-teams)) names another team file, when the folder holds anything and has
  no record, or when the record is not one `up` wrote (a link, a FIFO, a folder, a file with a second
  name, or other text). Otherwise it would write this team's settings, prompts, notes and message log
  into another team's state folder, replace that team's record with its own, and start its seats
  there. It refuses before it writes anything or makes any tmux call, and the message names the folder,
  the team file its record names, and how to go on: unset the variable, name the team file you meant
  with `-c`, or pass `--state-from-env` when the folder is meant. A folder that is missing or empty, or
  whose record names this team file (as the same file on the disk), is taken as before. A team file
  that has moved or been renamed since it started the folder is another file to the record, so `up`
  refuses that folder too until you pass `--state-from-env` once, which writes the new path as the
  record ([#694](../../../issues/694)). A throwaway team file on its own server (the default) is held
  to the throwaway rule instead, which refuses the same folders and takes no flag.
- Not covered by that: a real team that was never started has no state folder yet. The second line
  there is `up`'s check for a process at work in an existing worktree (above).
- `up` prints the state folder and where its name came from before it writes anything, and adds a line
  of its own when the name comes from the environment and the team file is in `teams/`. `check` warns
  when the variable and the `state` key name two folders and the key's holds a team's state.
- A seat started while the variable names another folder than the team file's own also gets Read and
  Edit denies on the team file's own state folder (its triage records, notes, message log and say
  records), as for another team's, so it cannot reach the real team's records by accident.

## The iTerm view

The view is macOS only: on Linux there is none ([Linux](#linux)).

`up` opens a new iTerm tab showing every running seat, unless `--no-view` is given or `display.iterm`
is `false`; `view` opens it any time. The primary seat (`display.primary`, default the first role) is
the left half at full height, since it is the one you talk to. The others fill rows on the right, two
per row, and an odd last seat gets a full-width row. The window is sized to the usable area of the
screen it is on (`display.window: full`). When iTerm's bounds of the window, or that usable area as
`lib/screen_bounds.js` gives it, is not four integers, the window is left at its size with one line,
`warning: left the iTerm window at its size: ... is not four integers: '<answer>'`, naming which
answer it was ([#947](../../../issues/947)); when the call that asks fails, the line is `warning: could
not resize the iTerm window`. Either way the tab is open: `view` exits 0, and `up` goes on. Each pane is a `tmux attach` to the seat's session, so
closing the tab detaches and never stops a seat. Each pane's header reads `<role> | <title> | <session>`:
the launcher sets tmux's `set-titles-string` on every seat (at start, and again by `view` or `titles`).
The first run asks macOS for permission to control iTerm.

### Scrollback

iTerm2 keeps each pane's scrollback in memory, and a profile set to unlimited scrollback keeps every
line a seat prints for as long as the tab is open ([#427](../../../issues/427)). So the view's panes use
an iTerm2 profile of the team's own, `fabrikito-<team id>`, which keeps `display.scrollback` lines
(default 1000):

- `view` writes the profile each time it is about to open the view, and so does the view `up` opens.
  `up --no-view`, `view --print` and `check` write nothing.
- It is one file, `fabrikito-<team id>.json`, in iTerm2's `DynamicProfiles` folder
  (`~/Library/Application Support/iTerm2/DynamicProfiles`), which iTerm2 reads again when it changes.
- The file holds the profile's name, its guid and the two scrollback settings, and nothing else: no
  command and no text to send. Everything else (font, colours, keys) comes from your default profile.
  It is written whole each time, as a new file renamed into place, so an edit of yours to it does not
  last: change `display.scrollback` instead.
- fabrikito writes no other iTerm2 file and changes no other profile or setting. It never makes the
  folder: where there is none, the panes use your default profile. It refuses a folder that is a link
  or is not yours, and a file at the profile's path that is a link; `view` then says so and opens the
  panes with your default profile.
- iTerm2 loads a new file of that folder a moment after it appears, so at a team's first view, and at
  the first one after a `down` of the whole team, it may not know the profile yet. When iTerm2 answers
  that it has no profile of that name, `view` waits a second and runs its script again, up to five
  times. It does so only when the script's first command failed, the one that opens the window or the
  tab: the script marks that failure itself (`fabrikito: the view opened nothing`), and nothing was
  opened by such a run. If iTerm2 still has none, `view` says so and opens the panes with your default
  profile. Any other failure of the script ends `view` as before, without a second run, a later
  command that names the profile included.
- A `down --yes` of the whole team (no role named) removes the file, by its exact path, before it
  stops the first seat: a `down` that one of the team's own seats runs ends when that seat is stopped.
  It removes only a profile that `view` recorded writing (the path, in the state folder's
  `iterm-profile`), and only while that path is still this team's profile path; otherwise it says
  which path it left alone. Another team's profile is never touched.
- No seat may edit the file, or any other file of that folder: each seat's settings deny `Edit` on the
  folder and everything in it ([Safety](safety.md)).
- `display.scrollback: inherit` turns this off: no file is written, and the panes use your default
  profile. `check` then warns when that profile keeps unlimited scrollback. It reads iTerm2's
  preferences for that and never writes them.

The seat's own tmux pane keeps `display.history` lines (default 10000): `up` sets tmux's
`history-limit` for each seat's session, never as a global option, so no other session on the server
changes.
