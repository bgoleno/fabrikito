# Troubleshooting

Each entry gives what you see, why it happens in a line, and what to do. The page it links to explains
the mechanism and has the exact rules.

## Starting a team

### `up` stops: "storage volume ... is not mounted"

The launcher never puts a worktree on another disk. Mount the volume named in `storage.volume`, then
run `up` again. See [The team file](team-file.md). On a Linux server, a drive under `/media/<user>` is
mounted only when someone logs in to a desktop: mount it through `/etc/fstab` instead
([Storage on Linux](team-file.md#storage-on-linux)).

### `fabrikito` stops: "unsupported platform"

fabrikito runs on macOS and Linux, and stops on any other platform before it reads a team file. See
[Requirements](commands.md#requirements).

### `view` exits 1 on Linux: "no view on Linux"

There is no iTerm view on Linux. Attach to a seat with `./fabrikito attach <role>`, or arrange the seats
in your own terminal. `up` prints the same line and starts the seats anyway. See
[Linux](commands.md#linux).

### `up` stops: "refusing to start seats for ... on the default tmux server"

The team file is outside `teams/`, so the launcher takes it for a throwaway copy, and a copy would
reach the real team's seats. `down`, `say`, `flush`, `attach`, `view` and `titles` refuse it the same way. Run
a test team on a private server with `test/live-env.sh`, as the message shows. If the team file is the
real team's, pass `--real-team` (before 0.5.0, `--default-socket`, which still works with a notice). See
[Throwaway teams](commands.md#throwaway-teams).

On the team's own server, the default since 0.5.0, the message says instead that the team "would run on the server in its
state folder", and why the state folder is not one of its own (`TEAM_STATE_DIR` is not set, names the
folder the team file names itself or the one a team file in `teams/` names, or this shell is a seat of
that team). It also says so when the state folder "belongs to the team file ...": the folder's record
(`team-file`, written by every `up`) names another team file, so the folder is that team's
([#646](../../../issues/646)). A run that passes that rule but finds a seat started with another team
file stops with "session ... was started with the team file ..., not with this throwaway team's file":
the state folder is a real team's that this checkout's `teams/` does not hold
([#633](../../../issues/633)). The fix is the same: run it with `test/live-env.sh`, which gives it a
state folder of its own. `--real-team` runs the file on the server in its state folder, where
the real team with that file runs, so pass it only for a team meant to run there.

"is not empty and has no record of the team file that started it", or "is not one up wrote": the
state folder holds files but no usable `team-file` record, so the run cannot tell that the folder is
its own. A throwaway team started by a release before the record was kept ([#646](../../../issues/646))
is in that state, and so is a test folder you filled by hand. For a team that is still up from the
older release, stop it with `test/live-env.sh down "$d"`, or with `down --real-team` under the same
`TEAM_STATE_DIR`, then start again in a new folder from `test/live-env.sh new`. For a folder you
prepared by hand, start from an empty one and let the first `up` write the record, or run that first
`up` with `--real-team` once you have checked the folder is yours.

A `say` or `flush` as `live-test` with `--real-team` and no `TEAM_STATE_DIR` prints the same
reasons about "the state folder this team file names itself". The label is refused there whatever the
record says (run the test with `test/live-env.sh run`); the reason only tells why the refusal was not
written to that folder's message log, which may be another team's.

"belongs to the team file ..., which took it first": two throwaway runs with different team files took
one new state folder at the same moment, and the other one made its record first. Give this team file
a state folder of its own (`test/live-env.sh new`).

### `check` or `up` stops: "refusing to ... with sessions.tmux_server: own"

The team runs on a tmux server of its own, at `<state>/tmux/server`, and that socket cannot be used.
Every command that reaches the server stops the same way, before any tmux call; `check` prints the
socket and its length first. The message says which:

- "the socket path ... is too long for tmux (N bytes, at most M)": tmux takes at most 103 bytes on
  macOS and 107 on Linux, and the path is the state folder's real path plus `/tmux/server`.
- "the socket folder ... is a link", "is not a folder", "is not yours", "is open to others than you
  (mode ...)" or "holds a link named server": tmux checks the folder it makes for itself, but not one
  named with `-S`, so fabrikito does, since whoever can write in the folder could put another server's
  socket there.

Give the team a shorter state folder (`state:` in the team file, or `TEAM_STATE_DIR`) whose `tmux/`
folder, if there, is a folder of yours with mode 700, or run the team on the default server
(`sessions.tmux_server: default`). `up` makes the folder itself, with mode 700, when it is not there.
Switch a running team only after `down` ([The team file](team-file.md#its-parts)).

### After the upgrade to 0.5.0, `status` shows a running team's seats down

The team was started by 0.4.0 or older, on the default tmux server, and its team file has no
`sessions.tmux_server`. Since 0.5.0 that means the team's own server ([#323](../../../issues/323)), so
every command looks there and finds none of the running seats. `up` starts no seat at all when a seat it
would start has a worktree that a running seat works in ("no seat was started"); only when every seat it
would start works in a project folder does it start them, each a second session beside the running one,
and with no watcher of its server until `up` runs again after the old team stops ([Release notes:
0.5.0](release-0.5.0.md)). There is no carry-over: stop the team
with the old version (`down --yes` from a checkout of 0.4.0, with the same team file), then `up` with
0.5.0. To keep the team on the default server instead, set `sessions.tmux_server: default` in the team
file; the running seats are then found again. The seats of a team on its own server are not in a plain
`tmux ls`: reach them with `tmux -S <the socket check prints> ls`
([Release notes: 0.5.0](release-0.5.0.md)).

### `up` stops: "'`<role>`' already has a worktree elsewhere"

The repository has a worktree with this seat's folder name at another path, from an older layout for
example. Stop the seat, then run `./fabrikito migrate <role>`, which removes that worktree so that
`up` makes a new one in the right place. `migrate` refuses, and says why, a worktree with uncommitted
or untracked files, a branch checked out, or commits that are not in the base, and any worktree a
running process works in: move that work by hand first. See [The commands](commands.md#the-commands).

When the message goes on "registered but not on disk", no worktree with that name is there: the
repository only still lists one, as a checkout copied from another host lists that host's worktrees.
`migrate` has nothing to move then. If the path is on a volume that is not mounted, mount it and run
the same `up` command again. Otherwise first list what prune would drop, with
`git -C <the project's checkout> worktree prune -n -v`: it drops the listing of every worktree git cannot
see. If it names only worktrees that are gone, run `git -C <the project's checkout> worktree prune`, then
the same `up` command again.

When the message goes on "up cannot tell whether it is on disk", `up` could not look the path up: a
folder above it cannot be entered by this user, or macOS keeps it from programs started from tmux (see
[A seat gets "Operation not permitted"](#a-seat-gets-operation-not-permitted-on-downloads-or-a-removable-volume)).
The worktree may still be there. Look at the path from a shell that
can read it, and do not run `git worktree prune` for it: prune would drop the listing of a worktree that
is there. `migrate` meets the same case on a line `skip <role>: cannot tell whether <path> is there`, and
removes nothing for that seat; the same advice holds.

### `up` stops: "cannot list the worktrees ... (needs git 2.36 or later)"

The launcher reads worktree paths with `git worktree list -z`, which git 2.36 added. Update git. See
[Requirements](commands.md#requirements).

### A command stops: "refusing to ...: TMUX_TMPDIR (...) is not a folder"

The team runs on the default tmux server (`sessions.tmux_server: default`), `TMUX` names no socket, and
`TMUX_TMPDIR` names
something that is there but is no folder, such as a file. tmux itself fails every call that names no
socket then, so `check`, `up` and every command that reaches the server refuse before any tmux call
([#605](../../../issues/605)). Point `TMUX_TMPDIR` at a folder, or unset it to use the server under
`/tmp`.

### `up` stops: "claude not found on PATH" or "could not read the version"

Claude Code is not installed, is not on the `PATH` of the shell you run `fabrikito` from, or `up`
caught it in the middle of a reinstall. Install Claude Code or add it to that `PATH`; after an update,
wait for it to finish. Then run `up` again.

### `check` or `up` says the team file "is not valid YAML: ... found unexpected ':'"

The system ruby (2.6) does not accept an unquoted URL inside a YAML flow mapping, such as
`project: { name: Board, url: https://... }`. Quote the URL, or write the mapping in block style, as
`teams/example.yaml` does.

### `up` prints "ATTENTION `<role>` is not at its input box (a startup dialog?)"

A seat started in a folder Claude Code has not seen stops at a trust dialog until a human answers it
once (and the first run in bypass mode shows a warning). Run the `attach` command the line gives (it names
the team file with `-c`), answer the dialog, and detach with ctrl-b d. See [Safety](safety.md).

### The iTerm view does not open: "osascript timed out after 30s"

macOS only. The first run asks macOS for permission to control iTerm, and a permission prompt that nobody has
answered blocks AppleScript. Answer the prompt (or allow your terminal to control iTerm under
System Settings, Privacy & Security, Automation), then run `./fabrikito view`. The seats are running
either way. See [The iTerm view](commands.md#the-iterm-view).

### A seat gets "Operation not permitted" on `~/Downloads` or a removable volume

macOS only. A seat started from tmux has no responsible app, so macOS does not give it the privacy grants your
terminal has. Set `sessions.claude.wrapper` to a program that holds the grants and runs claude. A
shell function in `~/.zshrc` does not help: the seat's launch script runs under bash. See
[The team file](team-file.md).

### Every worktree gets a full copy of its packages

Tools that hard-link from a shared store (pnpm, uv) can link only within one volume. With the store on
the internal disk and the worktrees on another volume, each worktree gets full copies. Point the store
at the worktree volume from `repo.bootstrap`. See [Package stores](team-file.md#package-stores).

## Running seats

### `attach` stops: "refusing to attach from a pane of another tmux server"

You ran `attach` from inside tmux, on another server than the seat's: your own tmux, with the team on
`sessions.tmux_server: own`, or a live test's server. Switching a client there could move someone
else's view, so `attach` stops and prints the command to use instead. Run it from a plain terminal,
not inside tmux: `tmux -S '<socket>' attach -t '=<session>:'`.

### `status` or `up` says "NOTICE the team's tmux server stopped unexpectedly"

The team's tmux server ended without `down`, and every seat ended with it. The notice gives the time the
watcher saw the stop and the path of its record. Read the record to see how long the server ran, and its
snapshot of the processes running a moment after the stop: a script still running there, and its working
folder, can name the seat that stopped the server. Every seat but the role with id `em` is denied `Read` on
the record, so a seat looking into a stop asks the EM for its lines. `up` starts
the team again, and the notice then goes away. If the notice says no stop was recorded, either the machine
restarted or the watcher was not running. A team that `down` stopped gets no notice: on the default server,
`status` says that `down` stopped the seats and, once that server has ended too, that it has since ended. See
[The watcher of the tmux server](how-it-works.md#the-watcher-of-the-tmux-server).

### `status` or `check` says a seat "was started with files that have changed since"

The team file, its host file or a prompt file it names is not what it was when `up` started that seat. The
line names which. The seat still runs with the roster, prompt and permission rules of its start, and nothing
restarts it. When you want the seat to run with the files as they are now, stop and start it with the two
commands the line gives: `down --yes <role>`, then `up <role>`. If the change was not meant, put the file
back as it was and the line goes away. After an update of the launcher the line can name every seat: a team
file that names the launcher's `roles/*.md` as its prompts, as `teams/example.yaml` does, has those files
compared too. A line that says `up` left no record, or that the record cannot be
read, means a change could not be seen for that seat (an earlier release started it, or the record in
`<state>/started/` was removed or replaced): a restart of the seat writes a new record. See
[Commands](commands.md).

### `status` says "claude process ... works in its worktree", or `down` says it does not stop it

A claude process is at work in that seat's worktree, and it is not the one on the seat's pane
([#928](../../../issues/928)). "A Claude Code background session" means the seat, or someone, used agent
view (`/bg`, the detach key on an empty prompt, or `claude --bg`), and the session moved to Claude Code's
supervisor, which runs it apart from the pane. `status` calls a process that when it has no terminal, when
its name has a `bg-` word, or when it runs under Claude Code's `bg-pty-host`, which gives each background
session a terminal of its own (seen on Claude Code 2.1.316: a seat moved with `/bg` ran as `claude
bg-spare` under one). It keeps working after its pane and the team's tmux server are gone. A line that
says "another claude session" names a terminal: a claude session started from a terminal in that folder.

- What it means for the team: `status`'s table, `say` and `down` look at the seat's pane only, so they
  do not see it. A message from `say` goes to the pane, not to it, and `down` leaves it running. Two
  agents may now share one worktree.
- What carries over to a session moved with `/bg` or the detach key: Claude Code's docs list the flags
  that do. They are `--settings` (so the seat's permission rules), `--setting-sources`, `--mcp-config`,
  `--strict-mcp-config`, `--add-dir`, `--plugin-dir`, `--fallback-model` and
  `--allow-dangerously-skip-permissions`, plus the permission mode. `--append-system-prompt`, which carries
  the team instructions, is not in that list. The docs do not say it is dropped, and the live check for
  #928 did not test it. Until that is known, take it that a background session may work without the team's
  hard rules in its context. A session started with `claude --bg` starts as a new session in that folder
  would, with none of the seat's flags. Claude Code's docs say such a session moves into a folder under
  `.claude/worktrees/` before it edits. That folder is inside the seat's worktree, so `status` still
  names the session.
- How to end one: `claude agents` lists the background sessions. `claude agents --json` lists them with
  each one's id, pid and working folder, and also lists interactive sessions with a running process, the
  seats' own among them (its `kind` field tells them apart). `claude stop <id>` ends one. Match the pid in
  the notice to find its id. Each config folder has its own supervisor, so if `up` ran with
  `CLAUDE_CONFIG_DIR` set (the seats get the same one), run `claude agents` and `claude stop` with that
  `CLAUDE_CONFIG_DIR` too: without it they do not see the seats' sessions. fabrikito ends none itself,
  since the owner keeps background sessions allowed. To keep a team from using agent view, set
  `disableAgentView: true` in settings that apply to its seats, or set the environment variable
  `CLAUDE_CODE_DISABLE_AGENT_VIEW` to `1` for them.

`status` looks only in the worktrees of the seats whose workdir is a worktree, and names only this user's
processes that Claude Code runs as `claude`. A note that it "could not look" means `lsof` (macOS) or
`/proc` (Linux) gave no answer, or the worktree's path cannot be matched in its list. See
[Safety](safety.md).

### `up` warns "no watcher of the team's tmux server is running"

The watcher of the team's last run was still running when `up` started, and had not ended after `up` waited
for it: usually an `up` run at once after `down`. The seats run, but a stop of their server is not recorded:
if it stops, `status` says that no stop was recorded and the watcher was not running, not that `down` stopped
the seats. Run `up` again once `status` shows `watcher: not running`: it starts a watcher for the running seats.

### A seat is silent and does not answer

It may be waiting at a permission prompt: an ask rule still prompts in every mode, bypass
included, and a seat at a prompt waits for a human. `say` will not deliver to it there. Attach to the
seat and answer the prompt. See [Safety](safety.md).

### `status` lists a seat under "Seats not at their input box (may be waiting on you)"

That seat's screen does not end with its input box: it is at a permission prompt, a dialog or a menu,
someone is scrolling its pane (copy mode), or its pane could not be read. A seat there waits for a human
and cannot say so, not even in its note. Run the `attach` command its line gives, answer or leave what
is on the screen (q leaves copy mode), and detach with ctrl-b d. The heading is gone from the next
`status` once no seat is listed under it.

### A prompt names a rule, but its reason is about parsing

A prompt such as `Permission rule ... requires confirmation`, with a reason like "expansion
obfuscation" or "shell operators that require approval", means the command's text matched an ask
rule. Claude Code could not parse the command, so it matched the rule against the whole text. Run
`git push origin <branch>:<branch>` as a command of its own, and avoid a subshell `( ... )`. See
[Safety](safety.md).

### `status` shows a worktree as "(missing)"

The seat's worktree folder is not there, for example because the storage volume is not mounted. Mount
the volume. A worktree seat should stop and tell the EM rather than work elsewhere. See
[The commands](commands.md#the-commands).

### A seat that could read its worktree now gets "Operation not permitted"

macOS only. A seat that worked in its worktree earlier now gets "Operation not permitted" (EPERM) from
`ls`, git or its Read tool there, while the volume is still mounted. The cause is not known in every case
([#213](../../../issues/213)).
- **Seen by `status` and `check`.** Each seat's access check lists its working folder, and its temp folder
  when it has one, at each session start and each turn's end, from the seat's own process tree
  ([The hooks](how-it-works.md#the-hooks)). When it could not, `status` and `check` print
  `NOTICE <role>: at <time> (<age> ago) the seat could not read its working folder (...)`, which points here.
  The age says how fresh that is: a seat idle since then has not checked again.
- **A folder the seat cannot even enter.** Then no hook of the seat starts (Claude Code starts each in
  the seat's folder), so it records nothing, and the notice above never comes. `status` and `check` try
  to enter each running seat's folders themselves and print `NOTICE <role>: this shell cannot enter the
  seat's working folder (...)`, which points here too. While that lasts, a hook that cannot start logs
  nothing: the seat's turn state stops and its `SendMessage` sends are not logged. Its pane shows
  `Stop hook error` with `EACCES` and `posix_spawn`. Look at the folder's mode (`ls -ld`) and that it is
  still there, then restart the seat as below.
- **Confirm it.** Ask the seat to run `ls` in its worktree (with `say`, or attach to it). Check that
  `mount` lists the volume, so this is not the "(missing)" case above. Listing the folder from your own
  terminal proves nothing: your terminal has privacy grants the seat does not. Then run `status`: `REPLACED`
  in the EXE column means the executable the seat runs was swapped under it, which can stop its grants
  (see [`status` shows `REPLACED`](#status-shows-replaced-or-up-prints-attention--has-been-replaced)).
- **Recover by restarting the seat.** If the seat can still write its progress note, have it run
  `/fabrikito:handoff` first. Its commit fails while the folder cannot be read, but its uncommitted
  changes stay in the worktree. Then run `./fabrikito down --yes <role>` and `./fabrikito up <role>`. A
  seat that gets the error from its first start lacks the grants altogether: see
  [the `sessions.claude.wrapper` entry](#a-seat-gets-operation-not-permitted-on-downloads-or-a-removable-volume).
- **Do not move the work elsewhere.** Do not clone the repository, or work, outside the team's
  worktrees, not even for a night. The stop gate runs only in the seat's worktree, and the denies that
  guard a worktree's agent settings do not cover a clone's. A seat in this state should stop and tell
  the EM.

### "roles.`<id>`.workdir.path is not a directory"

A `project` seat's folder is not there, for example because its volume is not mounted. `up`, `migrate`
and `check` stop with this line: starting a seat there, or making its folder, could land on the wrong
disk. `down`, `status`, `say`, `flush`, `attach`, `view` and `titles` print it as a warning and go on, so
a running team can still be listed, messaged and stopped; `status` shows the folder as "(missing)". Mount
the volume, or correct the path in the team file.

### A seat starts without its progress note

With `disableAllHooks: true` in `~/.claude/settings.json`, seats without a gate get no session-start
hook, so no note and no message logging. `check` prints a `hooks` line naming them. See
[Progress notes](workflow.md#progress-notes).

### A seat keeps being sent back by the gate

The gate fails at each stop while the seat has uncommitted changes. Read the full log,
`.state/<team>/gate/<role>.log`, and fix the cause; "gate timed out" means the gate ran past
`repo.gate_timeout`. If the seat is stopping on purpose (waiting for an answer, or with a test red
before the fix), it should say so in its report. See [The gate](gate.md) for the limit
on send-backs.

## Messages

### `check` warns: "seat-to-seat messages will be held"

Some seats run in `bypassPermissions` and others in a prompting mode. Messages between the two
classes wait at an approval dialog in the receiver's pane and are dropped when it expires, so in an
unattended team they are lost. Give every seat a `permission_mode` of the same
class, or set `crossSessionInbound`. See [Which messages are held](messaging.md#which-messages-are-held).

### `say` refuses to send

`say` types into a seat only when the seat's screen is Claude Code's input box, ready for input, and it
gives the reason when it refuses:

- "screen not recognised as ready": a permission prompt, a menu or a dialog, the held-message dialog
  included. Attach, deal with it, and send again.
- "the input box ... is not empty": someone is typing, or an earlier message was not sent. Wait and
  try once more later; do not loop (a repeat of the same text within 300 seconds is refused as a repeat,
  and `status` shows a notice for the seat after three refusals). If the text is a fragment `say` itself
  left, `./fabrikito flush <role>` submits it, deleting nothing; text someone typed is theirs, and the
  owner can attach and submit or clear it. See [`say`](messaging.md#say).
- "in copy mode": someone is scrolling. Leave copy mode with q.
- "shows Claude Code's diff panel notice": the pane is too short, even after `say` grew it for the
  check. Make it 110 columns wide or more, or 16 rows or more, or close the diff panel in the seat.
- "has no claude process running (its pane is at a shell)": the text would run as a shell command.
  Start the seat again (`down --yes <role>`, then `up <role>`).
- "is down": the seat is not running. Start it with `up <role>`.
- "the message is empty or only whitespace": the text given to `say` was empty, often an unset
  variable in a script. Nothing was typed. Check what the caller passes.
- "another say is typing into <role> and did not finish within 20 seconds": try again. "is not a
  regular file: remove it": something other than a plain file sits at the seat's lock path,
  `.state/<team>/say/<role>.lock`; remove it.
- "does not show the message after the paste ... text left in input box": no Enter was sent, and
  the text goes out with the next Enter in that seat. If it is `say`'s own text, `./fabrikito flush
  <role>` submits it (one Enter, nothing deleted); otherwise attach and send or clear it.
- "does not show just the message's label after its paste ... so the message was not pasted": after
  pasting `[from <role>]`, `say` found something else in the box (the label cleared or swallowed,
  other text, a dialog), so it did not paste the message. Attach, clear the box, and send again.
- "the message's label was pasted into <role> but the message was not": tmux failed between the
  label's paste and the message's (the seat's session ended, for example). Only `[from <role>]` is in
  the box, and no Enter was sent. Attach and clear it, then send again. "could not paste into the
  input box": tmux failed before anything reached the box. Send again.

A refused message is logged as `NOT-DELIVERED`. If `say` refuses every seat after a Claude Code update,
the update has changed how the input box is drawn, and `fabrikito` needs updating. See
[`say`](messaging.md#say).

### `status` says "NOTICE the last notification failed"

The owner's notifier ([#830](../../../issues/830)) did not get a message to you: the program exited with a
status other than 0 or hit `notify.timeout`, or `fabrikito notify` refused the program or the message, or
found no record of the notifier. The notice names the PR, the reason, the time and the status. Read
`<state>/notify/log` for every failed send, and `<state>/notify/output` for what the program printed the
last time it ran (cut to 4 KiB). Test the program by hand from a terminal, with a message of your own as
its last argument and the fixed environment it runs with (`notify` in
[The team file](team-file.md#its-parts)). A changed `notify:` takes effect only at the next `up` of a role
with `may_merge: true` run from outside every seat. The same PR, head and reason is tried again at most
once an hour, and the notice shows until a later notification is sent. See
[`notify`](commands.md#the-commands) and [The owner's notifier](safety.md#the-owners-notifier).

## After a Claude Code update

### `status` shows `REPLACED`, or `up` prints "ATTENTION ... has been replaced"

The executable that seat runs was swapped under it, and macOS may stop its privacy grants (the
worktree volume, for example). Restart the seat: `./fabrikito down --yes <role>`, then
`./fabrikito up <role>`. To update every seat, run `claude update` in your own shell, then
`down --yes` and `up`. See [Updating Claude Code](updating-claude-code.md).

### `up` stops: "... is not a copy of ..."

The file at the team's copy of claude, `.state/<team>/bin/claude-<version>-<os>-<machine>/claude`, is runnable but
differs from the shared executable of that version, or is a hard link (a file with a second name), so
`up` would have every seat run something that may not be that claude. Either it was put there (by a
seat or a person: find out which before going on), or the shared claude changed without a new version,
as a reinstall under way can: then retry `up` once it is done. `up` does not replace the file, because
a running seat may be using it. Once `status` shows no seat running it, remove that exact file and run
`up` again, which makes a fresh copy ([#208](../../../issues/208)). A symlink there is refused the same
way ([#194](../../../issues/194)).

### `.state/<team>/bin/` takes a lot of disk space

Each old copy of claude holds about 310 MB once the shared file has moved on, and nothing removes
them. When `check` lists a copy with no running seat, remove that folder by its exact path. See
[Updating Claude Code](updating-claude-code.md).

## Tests and live tests

### `test/e2e.sh` fails one assertion with "echo: write error: Interrupted system call"

Under heavy load, macOS's bash 3.2 does not restart a pipe write that a child's exit interrupts
([#101](../../../issues/101)). Rerun the test. This is the only failure where a green rerun is the
answer: for any other failure, a green rerun is not evidence. See [The one failure to rerun](testing.md#the-one-failure-to-rerun).

### A test command reached the real team's tmux server

tmux follows `$TMUX` when it is set, and falls back to the default server, without a word, when
`TMUX_TMPDIR` is empty or names a folder that does not exist. Run live tests through
`test/live-env.sh`, which unsets `TMUX`, points `TMUX_TMPDIR` at a folder of its own and checks that
folder on every call. It also puts a guard first on `PATH`, which fails any tmux call that would use a
socket outside that folder. See [Live tests](testing.md#live-tests).

## For contributors

These cost time when changing `fabrikito` or its tests.

- **A tmux target written `=name`** matches the session name exactly, but pane and option commands
  need a trailing colon (`=name:`). In zsh, quote it: zsh expands an unquoted `=name` to a command
  path and fails with "name not found".
- **`pane_current_command` says `bash`** while claude runs under a bash launcher. Tell whether claude
  runs from the processes on the pane's tty instead.
- **`say` must refuse a pane at a shell** (the text would run) **and one at a startup dialog** (the
  Enter would pick "No, exit").
- **System ruby is 2.6:** no endless method definitions. The code runs on macOS's bash 3.2 and Ruby 2.6
  and on Ubuntu 24.04's bash 5.2 and Ruby 3.2, so it uses nothing newer than bash 3.2 and Ruby 2.6.
- **A command whose form differs between macOS and Linux** (`stat -f` and `stat -c`, `date -r`,
  `shasum`, `lsof`, `/proc`, a `/Volumes/` path) goes behind a function in `lib/platform.sh` or
  `lib/platform.rb`, never in a caller. GNU `stat -f %l f` reads `%l` as a second file name: it
  prints the file system's details for `f` and exits 1, so a caller that reads its output gets text,
  not a number (the old hard-link check got that text and failed open: the guard was off for a file
  with two links).
- **A view window stretched across every display** comes from sizing it with Finder's desktop
  bounds, which span all displays. Window sizing uses NSScreen (`lib/screen_bounds.js`) instead.
- **Scripting iTerm needs a macOS Automation grant,** and a pending prompt blocks `osascript`
  forever, so run it with a time limit.
