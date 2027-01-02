# Release notes: 0.5.0

For someone who runs a team on 0.4.0. **0.5.0 is not released yet:** there is no tag `v0.5.0`, and
this page grows as changes merge to `main`. It says what changed after the tag `v0.4.0` that a team
notices, what to do when you upgrade, and what the release still does not do. The latest release is
0.4.0 ([Release notes: 0.4.0](release-0.4.0.md), [Project facts](facts.md#status)).

## Highlights

<!-- written to be copied to a public page as it is: no links, paths or names; update at the last pass before the tag -->

- **Each team runs on a tmux server of its own.** By default the seats now run on a server at a socket in
  the team's state folder, so a `tmux kill-server` aimed at another server leaves them running. A record
  says when the team's server stopped, and whether `down` did it. This is a breaking change: stop each
  running team with the old release before you upgrade, or set the key that keeps it on the default server.
- **Move a team to another host.** `fabrikito pause --yes` checks that every seat's work is pushed, stops
  the team and writes a record for each worktree seat; `up` on the new host resumes each one from it. A host file
  beside the team file gives each host its own paths, and a new page covers running a team on a rented
  Linux machine.
- **Testing at a pace you choose.** Every seat's prompt has a Testing section that says what is run
  before a task, at each change and before a merge. The `testing` key picks one of three paces,
  thorough, balanced or lean, and a team's merge gate may be a CI run.
- **Review sized to the risk.** A change gets one reviewer by default, and QA or security joins when the
  change touches permissions, hooks or merge steps. The manager balances the work across the seats and
  ends every message to you with what waits on you.
- **More guardrails.** `check` and `up` refuse a prompt hidden in the claude arguments, warn about project
  settings that redirect a seat or run commands, and refuse a team file or state folder path with a
  control character in it. Seats' file tools are denied more of the repository's git
  files, and, with a `releases` key, the code of the release checkouts. Claude Code's agent teams are off in every seat unless the team
  file turns them on.
- **Hear when a PR needs you.** A `notify` key names a program that a seat allowed to merge runs to tell
  you a PR needs you or was merged, and `status` says when a send failed.
- **Seats tag their messages to each other.** With `message_check: warn`, each message from a seat to a
  teammate carries a tag made with the team's key, and the seat that receives it is told whether the tag
  verified.
- **Seats get only the tools you grant.** A seat loads no tool server, connector or browser tools of
  yours unless the team file names them for that role, and is denied a fixed list of Claude Code's tools
  that publish or send through your account. A tool Claude Code adds later, and the remote option of its
  subagent tool, are not covered.
- **See which seats are idle or waiting on you.** `status` shows whether each seat is working or idle and
  since when, lists the seats without work, and lists first every seat stopped at a prompt or dialog.
  The manager can be reminded of the seats without work each time it ends a turn.
- **A memory watcher.** It samples each seat's processes and tells a seat when it nears its memory limit.
- **A machine account for the seats.** A new page explains running the seats under a separate GitHub
  account, and what changes for merging.

## When you upgrade

**Breaking: a team runs on a tmux server of its own** ([#323](../../../issues/323), below). A team file
without the key `sessions.tmux_server` runs its seats on a server at `<state>/tmux/server`, in the team's
state folder, where 0.4.0 ran them on the default tmux server. There is no carry-over: 0.5.0 does not
look for a running team on the default server. So, for each team whose file leaves the key out:

1. Stop the team with 0.4.0: `./fabrikito -c <team file> down --yes`.
2. Upgrade.
3. If the team is to stay on the default tmux server, set `sessions.tmux_server: default` in its team
   file.
4. Run `up` with 0.5.0.

A team left running across the upgrade is not found by 0.5.0's commands until it is stopped with
0.4.0: `status` shows its seats down, `say` reaches none of them, and `up` starts no seat at all when a
seat it would start has a worktree that a running process still works in. Only when none has (every seat
it would start works in a project folder, or `up <role>` names only such seats) does it start them, each
a second session beside its 0.4.0 one. That team then runs without a watcher of its server (`up` warns
that the watcher of its last run had not ended): a stop of its server is not recorded until `up` is run
again after the 0.4.0 team is stopped. A throwaway team that 0.4.0
started under `test/live-env.sh` is the same: stop it with 0.4.0's `test/live-env.sh down`. After the
upgrade, a plain `tmux ls` does not list a team's seats: `check` prints the socket, and
`tmux -S <socket> ls` lists them. `--default-socket` is now `--real-team`; the old name still works in
0.5.0, with a notice.

Two more things change for a file without the key. A team whose state folder is deep enough that
`<state>/tmux/server` is longer than tmux allows is refused by `check` and `up`, which name the length
and the limit: give it a shorter `state:`, or set `sessions.tmux_server: default`. And a team file
outside `teams/` run with only a private `TMUX_TMPDIR`, which 0.4.0's throwaway refusal offered, is now
refused until `TEAM_STATE_DIR` names a state folder of its own (`test/live-env.sh run` sets it).

Beyond that, run `./fabrikito check` once: 0.5.0 refuses a
`sessions.claude.args` that holds a prompt, or an item with a line break ([#154](../../../issues/154),
below), which 0.4.0 passed on to every seat. It also refuses a role's `session:` that holds a `.` or
a `:`, or starts with `$` ([#461](../../../issues/461)). If yours does, change the name. A seat 0.4.0 started
under the old name keeps running: `status` lists it as a LEFTOVER of the team, and `down --yes` stops it.
`check` also refuses two roles that resolve to one working folder when either is a worktree seat (for
example a copied role block that kept its `workdir.name`), and a link at a worktree seat's path
([#411](../../../issues/411), [#710](../../../issues/710), below): give each role a folder of its own.
And `up` refuses an existing git tree at a worktree seat's path that is not a worktree of `repo.path` of
its own, where 0.4.0 started the seat in it. Move it aside, with the command the message gives, and run
`up` again: `up` then makes the worktree.
A `session:` that holds a `#` is refused too ([#709](../../../issues/709), below): change it as for a `.`.

A team file path that holds a control character (a tab, a line break, any of U+0000 to U+001F and
U+007F to U+009F) is refused by every command but `run-exclusive` ([#708](../../../issues/708), below).
A team that 0.4.0 started from such a path is refused there too, `down` included: stop its seats with
0.4.0 (`./fabrikito -c <team file> down --yes`) before you upgrade, then move the team file or rename its folder
([Which team file](commands.md#which-team-file)).
The state folder's path is held to the same rule, whether `state:` or `TEAM_STATE_DIR` names it
([#744](../../../issues/744), below): a team started by an older version with a control character in its
state folder is refused by every command, `down` included. Stop its seats with 0.4.0 before you upgrade,
then name a folder without one.

`-c` with a bare name (no `/`) now reads that team's file in `teams/` when there is one, and otherwise
the working folder's file, as before ([#767](../../../issues/767), below). If the working folder holds a different file of that name, the command is refused, naming both:
write `-c ./<name>` for the working folder's file.

A role's `tmpdir` must now end in `/<team>/<role>`, in that order, for example
`/Volumes/YourDrive/tmp/example/fs1` ([#251](../../../issues/251), below). 0.4.0 took a path with the team
and the role as folders anywhere in it. Every command refuses another layout when it loads the team file,
`down` and `status` included, naming the form and the path: change the key first, even with a 0.4.0 team
still running, and move the folder's files if you keep them. `check` and `up` also refuse a link, or a
name that is not a folder, anywhere from the volume down to the seat's `claude/` folder. Two team files with
the same `team:` now share every temp folder of the roles they both have, and `check` warns about it
([#827](../../../issues/827)): give each team file a `team:` of its own.

A team you start with `TEAM_STATE_DIR` naming a folder other than the team file's own needs one flag the
first time ([#694](../../../issues/694), below). 0.4.0 wrote no record of the team file in a state
folder, so `up` finds such a folder not empty and with no record, and refuses it. Pass
`up --state-from-env` once, when the folder is meant: `up` then writes the record, and later runs need no
flag. The same holds after you move or rename the team file.

One case needs a step: a team on the default server, run from a shell outside tmux whose `TMUX_TMPDIR`
names a folder with a colon in its name, or a file. 0.4.0 ran such a team on the server under `/tmp`;
0.5.0 reads `TMUX_TMPDIR` as tmux does ([#605](../../../issues/605), below), so it looks for the seats
under the folder with the colon, or refuses to run. Stop such a team with 0.4.0 (`./fabrikito down --yes`)
before you upgrade. A folder with a colon can then stay: `up` starts the team there. A file must
go: point `TMUX_TMPDIR` at a folder, or unset it, then run `up`. If the step is skipped, 0.5.0 does not
see the running seats: with a folder with a colon, `status` shows no seat and `down --yes` stops nothing
and exits 0; with a file, every command that reaches the server refuses, `down` included, and `check`
stops at its `tmux` line naming the file. An `up` run then, with a folder with a colon, looks for the
seats on that folder's server while the 0.4.0 seats keep running under `/tmp`. If a seat it would start
has a worktree that a running process still works in, it starts no seat at all. Otherwise it starts the
seats it was asked for on that server, so a seat that works in a project folder runs a second time
beside its 0.4.0 session (for example with `up <role>` naming only such seats). With `TMUX_TMPDIR` unset, 0.5.0 finds the seats 0.4.0 started
under `/tmp`. A value with a colon that names nothing still means `/tmp`, as before, and a shell inside
tmux reads no `TMUX_TMPDIR`: neither needs the step.

If you turned on Claude Code's agent teams for your own sessions, seats no longer get them: a seat the
team file does not give `agent_teams: true` gets `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=0` in its
settings, which outrank yours ([#12](../../../issues/12), below). Set the key for a seat that should have
them.

After the upgrade, `status` and `check` name every seat that 0.4.0 started: 0.4.0 left no record of the
files a seat was started with, so a change to them cannot be seen ([#331](../../../issues/331), below).
Restart each seat when it suits (`down --yes <role>`, then `up <role>`) and the line goes away. Until
then `status`'s TURN column reads `?` for such a seat, since it has no turn hook ([#315](../../../issues/315)).

A seat no longer loads the tool servers (MCP) of your own Claude Code configuration, your plugins or your
account's connectors, nor the browser tools, and it is denied Claude Code's account tools (`Artifact` and
the others), from its next `up` ([#242](../../../issues/242), [#897](../../../issues/897), below). Run
`check`: each seat's `mcp` line reads `none`, and a `note` with the line to add for a role whose `allow`
names a server's tools without a grant. Grant what a seat needs under `mcp_servers` and the role's `mcp:`
list, or `mcp: inherit` for a seat that should keep everything. A team-level `deny` on the account tools
can stay, except on a name a role is granted.

The names the rename kept for 0.4.0 are gone ([#911](../../../issues/911)): `factory.sh` (call
`fabrikito`), `FACTORY_SAY_RESEND_WINDOW` and `FACTORY_SAY_NOTICE_COUNT` (use the `FABRIKITO_SAY_*`
names), `FACTORY_RUN_LOCK` and `FACTORY_RUN_EXCLUSIVE_HELD` (use `FABRIKITO_RUN_LOCK`), and
run-exclusive's old-name lock in `~/Library/Application Support/software-factory/`. Where a lock is named
by `FACTORY_RUN_LOCK` alone, name it by `FABRIKITO_RUN_LOCK`. A 0.4.0 run on the same host still takes
the same default lock first, so 0.4.0 and 0.5.0 heavy runs still wait for each other. A checkout from
before 0.4.0 knows only the old lock and no longer does: update it before running it beside 0.5.0
([The old names](gate.md#one-heavy-run-at-a-time)).

If you ran `main` before the tag: a throwaway team (a team file outside `teams/`) with
`sessions.tmux_server: own` that was started before [#646](../../../issues/646) merged has no record
of its team file in its state folder (below), so its next command is refused: the folder "is not empty and has no record of the team file that
started it". Stop it with `test/live-env.sh down` or with `down --real-team` under the same
`TEAM_STATE_DIR`, then start again in a new folder ([Troubleshooting](troubleshooting.md#up-stops-refusing-to-start-seats-for--on-the-default-tmux-server)).

To move a running team from one server to the other later, stop it first: run `./fabrikito down --yes`,
then change `sessions.tmux_server` and run `up`. Each command looks for the seats on the server the key names,
so with the key changed under a running team the running seats are not found. `up` then starts no seat
at all when a seat it would start has a worktree that a running seat works in; only when every seat it
would start works in a project folder does it start them, each a second session beside the running one,
and without a watcher of the new server, as above.

## New

**A tmux server of the team's own** ([#320](../../../issues/320))

- `sessions.tmux_server: own` in the team file runs the seats on a tmux server of the team's own, with
  its socket at `<state>/tmux/server` in the team's state folder. Every command finds it from the team
  file alone. A `tmux kill-server` aimed at another server, such as one with `TMUX` unset in a plain
  terminal, ends none of the team's seats. `default` keeps the server a plain `tmux` reaches, as
  before. Since [#323](../../../issues/323), `own` is also the value when the key is absent (Changed,
  below). The key is documented in
  [`teams/example.yaml`](../teams/example.yaml).
- `check` and `up` refuse a socket path longer than tmux allows (103 bytes on macOS, 107 on Linux), and
  a `tmux/` folder in the state folder that is a link, is not a folder, is not yours, is open to others,
  or holds a link named `server`. The refusal names the two ways out: a shorter state folder, or the
  default server. `up` makes the folder with mode 700.
- `up` starts the server with an environment of its own: it leaves out the seat's `TEAM_*` variables
  (but `TEAM_ROLE=live-test`), `TMUX`, `TMUX_PANE` and Claude Code's process variables, so a seat on it
  does not inherit those of the shell that ran `up`. A `TMPDIR` or `CLAUDE_CODE_TMPDIR` of the user's
  own stays and reaches a seat with no `tmpdir`, as on the default server; a seat's own temp folders
  go. A seat's launcher marks its temp folder in `TEAM_TMPDIR`, and each of the two goes while it is
  that folder or under it, also after the seat changed it ([#630](../../../issues/630),
  [#645](../../../issues/645)). The paths are compared as written and as the disk takes them, so a value
  that reaches the folder through a link, in other letter case on a volume that does not tell case
  apart, or spelled with `//`, `.` or `..`, goes too ([#676](../../../issues/676)). A value with a part
  not made yet also goes when a program that makes it one folder at a time (`mkdir -p`) would land in
  the seat's folder ([#687](../../../issues/687), [Safety](safety.md)). A seat started before the upgrade has no mark until it is restarted:
  until then the two go only while `CLAUDE_CODE_TMPDIR` is its `TMPDIR`'s `claude/`.
  The server ends when its last seat does, and its pid is in `<state>/tmux/server.pid`.
- `status` prints the server's line: `tmux server: <socket>, running, pid <n>`, or `not running`.
- `attach` from a pane of another tmux server refuses, since switching that client could move someone
  else's, and prints the command to run from a plain terminal: `tmux -S '<socket>' attach -t '=<session>:'`.
- `down` ends each seat's session by name and never stops the whole server.
- A team file outside `teams/` with this key runs only with a state folder of its own, named by
  `TEAM_STATE_DIR` (`test/live-env.sh run` names one). A `TEAM_STATE_DIR` that names the state folder
  of a team file in `teams/` is not one: the refusal names that file ([#633](../../../issues/633)). In
  such a throwaway run, every command that checks sessions takes a session started from another team
  file, or with none stored, for another team's, and refuses to act on it. `--real-team` lets the
  file run anyway, on the server in its state folder, which for a copy of a real team's file is the real
  team's server: so the flag is only for a team meant to run there.
- Every `up` records in the state folder which team file started it (`team-file`). A throwaway run takes
  the folder `TEAM_STATE_DIR` names only when that record names its own team file, or the folder is new
  or empty, and refuses a folder another team file started, from any checkout, before it writes there.
  A refused `say` or `flush` leaves nothing in the other team's state folder or message log, a live test
  with `--real-team` is checked the same way, and the lookup of real teams' files enters subfolders
  of `teams/` ([#646](../../../issues/646), [Throwaway teams](commands.md#throwaway-teams)).
- Session names stay machine-wide in `SendMessage`, so `sessions.prefix` must stay unique on the host
  with either value.
- The reference pages describe the key where it applies ([#624](../../../issues/624)): the
  [team file](team-file.md#its-parts), [Commands](commands.md), [How it works](how-it-works.md),
  [Messaging](messaging.md), [Safety](safety.md), and two new
  [Troubleshooting](troubleshooting.md#check-or-up-stops-refusing-to--with-sessionstmux_server-own)
  entries, for the refusals of `check` and `up` and of
  [`attach`](troubleshooting.md#attach-stops-refusing-to-attach-from-a-pane-of-another-tmux-server).

**`check` and `up` name project settings that redirect a seat or run commands** ([#591](../../../issues/591))

- A seat started in a trusted folder applies that project's `.claude/settings.json` and
  `.claude/settings.local.json`. `check` and `up` print a warning naming such a file in the main checkout
  or a seat's folder when it sets an API endpoint, a provider, a key or token, custom headers, a proxy,
  a CA setting or a telemetry endpoint in `env`, or a key that runs a command or loads servers and
  plugins (`hooks`, `apiKeyHelper`, `statusLine` and others). The warning names the key, never its
  value, and a file it cannot read as JSON is named too. It is a warning only: review the file before
  answering the seat's trust dialog. The full list is in [Safety](safety.md); a file it does not name
  still needs that review.

**A record of when the team's tmux server stopped** ([#324](../../../issues/324), [#648](../../../issues/648), [#310](../../../issues/310), [#325](../../../issues/325))

- `up` starts a watcher, one small process per state folder, that outlives the terminal that ran `up`.
  When the team's tmux server ends, it writes a record to `<state>/watch/stops/<time>.txt`, owner-only:
  when it saw the stop, the server's pid and how long it ran, and the class. `expected` means `down`
  stopped the last of the team's seats, and the record names who ran it; `unexpected` means the server
  ended without `down`, whether its last session closed, it was killed or it crashed, which cannot be
  told apart. The class rests on a mark `down` writes, so it is evidence, not proof.
- `status` shows `watcher: running, pid <n>` or `watcher: not running`. After an unexpected stop,
  `status` and `up` print `NOTICE the team's tmux server stopped unexpectedly at <time>, without down
  (record: <path>)` until the team runs again. With no record, they say whether the machine restarted or
  the watcher was not running. On the default server, which runs on after `down`, the watcher ends at
  `down`, and `status` says that `down` stopped the seats and, later, that the server has since ended.
- An `up` run right after `down` waits up to 5 seconds for the last run's watcher to end. If it has not,
  `up` warns `no watcher of the team's tmux server is running`, and a stop of that server is not recorded
  until `up` runs again ([Troubleshooting](troubleshooting.md#up-warns-no-watcher-of-the-teams-tmux-server-is-running)).
- The record of an `unexpected` stop ends with a snapshot of the processes running a moment after it: the
  user's own whose command is `tmux`, the launcher, `test/e2e.sh` or `test/live-env.sh`, or whose first
  arguments name the team's socket, each with its pid, parent, start time, working folder and command line
  cut to 300 characters, at most 200 of them, within 5 seconds. It never says who made the call; the folder
  of a script still running is what names a seat. An `expected` stop has no snapshot.
- Every seat is denied `Edit` on the records only fabrikito writes: `watch/`, `tmux/`, `say/` and
  `say-refusals.log`. Every seat but the role with id `em` is also denied `Read` on `watch/stops/`, since a
  snapshot holds other processes' command lines: a seat looking into a stop asks the EM ([Safety](safety.md)).
- The watcher makes no tmux call, and it records only: it starts and stops nothing and tells nobody at the
  moment of the stop. See [The watcher of the tmux server](how-it-works.md#the-watcher-of-the-tmux-server).

**`status` and `check` name a seat started with files that have changed since** ([#331](../../../issues/331))

- A seat's roster, prompt and permission rules are fixed when it starts. `up` now records a SHA-256 digest
  of the team file, its host file and the prompt files for each seat it starts, in `<state>/started/<role>`,
  and `status` and `check` print a `NOTICE` for each running seat whose files differ, naming which, with
  the `down --yes <role>` and `up <role>` that restart it. Nothing is blocked and no seat is restarted.
- Each file is compared whole, by its bytes, so a changed comment counts, and a change to one role in the
  team file names every running seat. The launcher's own `roles/*.md` count when the team file names them.
  A running seat with no record, or one that cannot be read, is named too. Seats are denied `Edit` on the
  records ([Commands](commands.md), [Troubleshooting](troubleshooting.md#status-or-check-says-a-seat-was-started-with-files-that-have-changed-since)).

**A machine account for the seats** ([#503](../../../issues/503))

- A new page, [A machine account for the seats](machine-account.md), describes running a team's seats
  under a separate GitHub account: GitHub's rules for one, the token, your steps, keeping your own
  credentials out of the seats' reach, and what changes for merging.

**A `releases:` key denies the seats the code of the release checkouts** ([#195](../../../issues/195))

- `releases:`, in the team file or its host file, names the folder that holds one fabrikito checkout per
  release. Every seat gets an `Edit` deny on each checkout's `fabrikito`, `factory.sh`, `lib/`, `roles/`,
  `plugin/`, `teams/` and `projects/`, as globs, so a checkout added there later is covered too. A team
  that does not run from a checkout in the folder is also denied each checkout's `.state/`.
- `check` prints a `releases` line, warns about a child of the folder that is not a fabrikito checkout and
  about a link that leads out of it, and counts the new denies in each seat's `added:` line. `check` and
  `up` refuse a value that is not a path in `state:`'s form, `/`, a folder that is not there, a folder that
  is or holds the storage volume, and one that is, holds or sits inside `repo.path`, a seat's working
  folder, the state folder or a seat's temp folder.
- The denies guard the `Edit` tool against accidents, not git or a command that writes another way
  ([Safety](safety.md)). [Running a team from a pinned release](pinned-release.md) now uses the key in
  place of the deny it had you add by hand. Without the key, nothing changes.

**A `message_check` key and a team key** ([#332](../../../issues/332))

- `message_check: off | warn | enforce` in the team file; absent is `off`. `warn` makes the team key and
  tags each seat's messages to teammates, and each seat checks the tag of each message that arrives
  ([#333](../../../issues/333), [#334](../../../issues/334), below). `check` and `up` refuse `enforce`. Any
  other value, a bare `on` or `yes` included, is refused by every command. `check` prints a `messages`
  line only when the mode is not `off`, saying what `warn` does in this version.
- With the mode not `off`, `up` makes a 32-byte key in `<state>/key/team.key` (mode 600, in a folder of
  mode 700) before any seat starts. With no seat of the team running, a new key replaces an old one; `up
  <role>` keeps the key the running seats use, and refuses, starting no seat, when seats run and there is
  no key. A full `down --yes` that leaves nothing of the team running removes the key, whatever the mode.
  `status` says whether a key exists and since when, and never prints it.
- The team's seats are denied `Read` and `Edit` on the key folder, and every seat gets a `Read` deny on
  the `key/` folder of each other team it knows of, observed teams included. `check` and `up` refuse a key
  folder or file that is a link, not yours, or open to group or others. One OS user runs every seat, so the denies are an accident
  guard ([Safety](safety.md), [The team file](team-file.md#its-parts)).
- With the mode `off` or absent, a team's own rules, launch script, prompt and `check` output are as
  before. A team that has other teams gets the `Read` deny on their key folders.

**Seats tag their messages to teammates** ([#333](../../../issues/333))

- With `message_check: warn`, a hook in each seat's settings adds one last line to a message to a
  teammate: `[fabrikito tag v1 team=<team> role=<role> sent=<time> mac=<32 hex digits>]`, the first 32 hex
  digits of an HMAC-SHA256 made with the team key. The sending seat sees only its own text, and a
  message to anyone else (a subagent, an outside session, another team's seat) goes out untouched.
- At every session start each seat records its messaging address in `<state>/addresses/<role>`, and at
  the session's end it removes that record if it is its own. The hook reads the records to tell a
  teammate's address from an outside one. Seats are denied `Edit` on the folder.
- In a seat the team file sets to auto mode, the hook also allows the tagged send, which auto mode then
  does not review, and `check` names each such seat. The hook tags in `bypassPermissions`, `default`,
  `acceptEdits`, `dontAsk` and `auto` ([#915](../../../issues/915)). `check` and `up` refuse the message
  check for a seat set to another mode (`plan`, `manual`), and for a seat in auto mode with a `deny` or
  `ask` rule on `SendMessage` ([Tagged messages](messaging.md#tagged-messages)).

**Each seat checks the tag of each message that arrives** ([#334](../../../issues/334))

- With `message_check: warn`, each seat's `UserPromptSubmit` hook (`lib/message_check.sh`) checks the tag
  of each peer's message that arrives and adds one line of context for it: `verified`, with the sender's
  role and team, the time sent and who delivered it, or `NOT verified`, with why (no tag, a tag that does
  not match, a tag that names no role of this team). It never blocks a message. Typed input, `say`, the
  kickoff and Claude Code's own notices get no line.
- The tag binds neither the recipient nor an age, so a message sent again or forwarded whole still
  verifies; the line then says it was delivered by another session than the one of the role the tag names.
  The shared prompt says a peer's message, one that arrives as a cross-session message, counts as from the
  team only when a verified line names it and does not say so, so in `warn` a peer's message that went out
  untagged does not count. Messages from the members of an agent team a seat starts arrive as teammate
  messages, not cross-session ones, and the rule and the hook leave them alone ([#906](../../../issues/906)).
- Each message that does not verify, and each check that fails, is one line in
  `<state>/message-check.log`, never with the text. Seats are denied `Edit` on it, and `status` shows a
  notice with the count and the time of the last line. The sender is told nothing
  ([Checked on arrival](messaging.md#checked-on-arrival)).

**The owner's notifier** ([#830](../../../issues/830))

- `notify:` in the team file names a program, with its arguments and an optional `timeout`, that tells
  you a PR needs you or was merged. A seat with `may_merge: true` runs
  `fabrikito notify <PR> <head> <reason>`, with a reason from a fixed list (`gate-change`, `sec-needed`,
  `merged` and others). The program gets the message as its last argument, with no shell
  ([The commands](commands.md#the-commands)).
- `check`, `up` and every send refuse a program that is not an absolute path to a regular executable
  file, or whose real path is inside a folder a seat writes. What runs is what `up` recorded: a changed
  `notify:` takes effect at the next `up` of a role with `may_merge: true` run from outside every seat.
  The program's output, cut to 4 KiB, is kept in `<state>/notify/output`, which every seat can read
  ([The owner's notifier](safety.md#the-owners-notifier)).
- A failed send is written to `<state>/notify/log`, and `status` prints a `NOTICE` about it until a later
  send succeeds ([Troubleshooting](troubleshooting.md#status-says-notice-the-last-notification-failed)).

**Agent teams: a switch per role, off by default** ([#12](../../../issues/12))

- `agent_teams: true` under `sessions.claude` or on a role (the role's value wins) lets that seat use
  Claude Code's experimental agent teams, with its teammates inside the seat's own process
  (`teammateMode: in-process`), so the seat stays one pane. Its prompt gets one line on when a team
  fits, how to brief and end one, and the rules that hold for teammates.
- A seat left off gets `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=0` in its settings, which outrank yours
  (see When you upgrade, above).
- Every seat's prompt now says when a subagent fits and when the seat does the work itself
  ([Safety](safety.md)).

**A seat's background session is named** ([#928](../../../issues/928))

- `status` prints a `NOTICE` for each claude process at work in a seat's worktree that is not on the
  seat's pane, with its pid: a Claude Code background session (agent view: `/bg`, the detach key,
  `claude --bg`), or another claude session on a terminal of its own. `say` and `down` reach neither. `down` says, for each seat
  it stops or would stop, that it does not stop such a process. Both name Claude Code's own
  `claude agents` and `claude stop <id>`. Notices only: nothing is stopped, and agent view stays allowed
  ([Troubleshooting](troubleshooting.md), [Safety](safety.md)).

**The memory watcher** ([#423](../../../issues/423), parts 1 to 3; [#900](../../../issues/900))

- `up` starts a session `<prefix>-watch` on the team's server when a seat of the team runs and that
  session does not. It runs `lib/resources.rb watch`, which writes its start, each seat's limits in force
  and its stop to `<state>/resources.log`. Every seat is denied `Edit` on that log.
- Every `limits.watch.interval` it samples the processes under each seat's pane, by their physical
  footprint, and tells a seat once, through `say` labelled `[from fabrikito]`, when one of its jobs passes
  80% of the job limit or the seat passes 80% of its own limit. A notice names a job by its pid and its
  executable's name only. It stops nothing and signals no process: the limits `check` prints are not
  enforced yet. `say` takes the label `fabrikito` only from the watch session's pane
  ([The memory watcher](how-it-works.md#the-memory-watcher)).
- `status` prints `memory watcher: running, pid <n> (session <prefix>-watch; its log: ...)`, or, while a
  seat runs without it, `memory watcher: missing: ...` with the `up` command that starts it again.
  `down` stops it once no seat of the team runs.
- Each seat's launch script exports `FABRIKITO_SEAT=<state folder>:<role>`. The watcher does not read it:
  it counts what runs under a seat's pane.

**A seat gets only the tool servers and account tools the team file grants** ([#242](../../../issues/242), [#897](../../../issues/897))

- A seat loads no optional tool server (MCP) unless the team file grants it: not your own servers, a
  project's `.mcp.json`, your plugins' servers, your account's connectors or the browser tools. Define a
  server once under the new top-level `mcp_servers` and name it in the role's `mcp:` list; `browser` grants
  the browser tools, with an ask on them unless the role has `mcp_no_ask: [browser]`; `mcp: inherit`
  leaves the seat as a session of your own, and fails open. `up` writes each granted seat's servers to
  `<state>/mcp/<role id>.json`, and `check` shows each seat's grant on its `mcp  :` line.
- Claude Code's built-in account tools (`Artifact`, `ArtifactData`, `ArtifactComments`, `RemoteTrigger`,
  `SendToProject`, `SendToProjectContext`, `DesignSync`) are denied by name to every seat unless its
  role's `mcp:` list names them, and a role with `mcp: inherit` gets no deny on them; `check` shows them on a `tools:` line. The `Agent` tool's remote
  isolation is a known gap the deny does not reach.
- Unless every role says `mcp: inherit`, `check` and `up` refuse an `--agents` value in `args` that cannot
  be read as a JSON object, or whose agent defines a server inside its `mcpServers` ([#905](../../../issues/905)).
  `down`, `status`, `say`, `flush`, `attach`, `view`, `titles` and `notify`, which read no MCP data, print
  such a refusal of a running team's file as a `warning:` and go on, so the team can still be listed,
  messaged and stopped; `up`, `migrate`, `check` and `pause` still refuse it ([#933](../../../issues/933)).
- See [Tool servers a seat is granted](safety.md#tool-servers-a-seat-is-granted) and
  [Account tools a seat is granted](safety.md#account-tools-a-seat-is-granted), and When you upgrade, above.

**`status` shows each seat's turn, the seats without work, and the seats waiting on you** ([#315](../../../issues/315), [#316](../../../issues/316), [#317](../../../issues/317), [#232](../../../issues/232))

- A TURN column says whether each seat that is up is `working` (and since when, with its last event) or
  `idle`, from a hook (`lib/turn_state.sh`) that records each seat's turn in `<state>/turns/<role>`;
  `no event` after 15 minutes without one, `?` with no record. Seats are denied `Edit` on the records.
- A seat at a permission prompt reads `waiting <age>`, from Claude Code's `Notification` event of type
  `permission_prompt` ([#863](../../../issues/863)). On 2.1.316 that type also came for a question the
  seat asks with AskUserQuestion. No other notification type counts. Nothing fires when the prompt is
  answered: the seat's next prompt, or the end of its next tool call, ends the wait, so a prompt answered
  no reads `waiting` until the seat's next prompt, and one answered yes until the approved tool finishes. A seat that is `waiting` is never listed among the seats without work. `status` shows no
  usage: each seat's is read with `/usage` in that seat.
- A **Seats without work** section lists each seat that is up and idle and whose progress note does not
  say `Status: working`, with a reason from the note's first line; a seat whose note says working is
  listed once it has been idle longer than the new `display.idle_after` (default `30m`).
  `status --idle` prints only that section. `fabrikito:team-status` takes its list from it.
- `status` reads each running seat's screen and lists first, under `Seats not at their input box (may be
  waiting on you):`, every seat at a permission prompt, a dialog, a menu or copy mode, with the `attach`
  command for it ([Commands](commands.md#the-commands), [Troubleshooting](troubleshooting.md#status-lists-a-seat-under-seats-not-at-their-input-box-may-be-waiting-on-you)).
- A role with the new `idle_on_stop: true` (off by default; `teams/example.yaml` sets it on `em`) gets a
  `Stop` hook, `lib/idle_stop.sh`: when that seat ends a turn and the list of seats without work holds an
  entry it has not been shown, its stop is sent back once with the list, each seat's class and how long it
  has been idle, never the seat's own text ([#317](../../../issues/317)). A blocked seat is shown again after
  the new `display.idle_recheck` (default `60m`, at least one minute). It fails open, messages no seat and
  types into no pane; what it has shown is kept in `<state>/idle/<role>`, which seats are denied `Edit` on.
  `status --idle --tsv` prints the list it reads. A team file from 0.4.0 has it off: add
  `idle_on_stop: true` to the manager's role to turn it on
  ([The reminder on the manager's stop](workflow.md#the-reminder-on-the-managers-stop)).

## Changed

**Breaking: a team without `sessions.tmux_server` runs on its own tmux server** ([#323](../../../issues/323))

- The last step of [#305](../../../issues/305): a team file that leaves the key out now means `own`,
  where it meant `default` in 0.4.0. A stray tmux call, another team's `down` or the loss of the default
  server then ends none of the team's seats. What the boundary is and is not, and what two teams on one
  machine still share, is in [Safety](safety.md). Upgrade as [When you upgrade](#when-you-upgrade) says.
- The override of the throwaway-team rule is now `--real-team`, on the same commands (`up`, `down`,
  `pause`, `say`, `flush`, `attach`, `view`, `titles`). It says that a team file outside `teams/` is the
  real team's; the team's server comes from the key, so the old name, `--default-socket`, said the wrong
  thing on a team's own server. `--default-socket` still works in 0.5.0 and prints a notice naming
  `--real-team`; it goes in the next release.
- `check` prints the socket (`tmux      : its own server, socket <path> ...`), the path to reach the
  server by: `tmux -S <path> ls`.

**`check` and `up` refuse a prompt in `sessions.claude.args`** ([#154](../../../issues/154))

- A prompt in the args would reach every seat as its first turn, unlabelled, as if you had typed it.
  `check` and `up` now refuse a team file whose args hold one, naming the key and the value: `-p` or
  `--print`, a flag that fills the input box or makes a cloud session's task, a bare word that is no
  flag's value, anything after `--`, or a flag that needs a value as the last item. A bare word after a
  long flag that `claude --help` (Claude Code 2.1.316) does not list is refused too, with the hint to
  write `--flag=value`.
- An item of the args, or a `model` value, that holds a line break or another control character is
  refused: the launcher reads the args one per line, so such an item reached `claude` as several.

**A seat whose state folder path holds a space or shell syntax starts** ([#562](../../../issues/562), [#505](../../../issues/505))

- `up` typed the launch script's path into each seat's shell, which split it at a space, expanded
  `$HOME` and ran what followed a `;`. The path now goes in the session's environment, and the line `up`
  types is a constant. `status` shows such a seat's executable whole.
- `up` stores the state folder and the team file a second time as hex digits, since tmux 3.0 to 3.4
  print a stored `$` before a letter, `_` or `{` with a backslash added. `down`, `say`, `status` and
  `up` compare that copy, so they know such a seat as the team's own on every tmux. A session started
  before the upgrade has no hex copy: on tmux 3.0 to 3.4 with such a `$` in the path, the team's
  commands still refuse it as another team's, and the command the refusal prints sets the copy.

**The memory deny names the memory folder's real location** ([#498](../../../issues/498))

- When `projects/`, a project's folder or its `memory` folder under the Claude Code config folder is
  a link, each seat's settings also deny `Edit` on the folder it leads to. Claude Code before 2.1.268
  compares an `Edit` rule with that real location only. Without a link, the generated settings are
  unchanged.

**The `[from ...]` label check sees through look-alikes** ([#515](../../../issues/515))

- The check that keeps a `[from ...]` label out of the kickoff and `prompts.project` now also catches a
  label written with look-alike letters from other scripts, other square brackets, combining marks,
  control characters or blank-looking characters. Other scripts and other bracket shapes used plainly
  still pass.
- `say` refuses a message with a line that starts with a `[from ...]` label, the first line included,
  since in the seat's pane such a line reads as a separate message from that sender
  ([#514](../../../issues/514)). The refusal sends nothing and is logged as `NOT-DELIVERED`. A label
  inside a line, in backticks or after `> ` still goes out.
- `say` and the team file's check read a label by one shared rule, so a line one of them takes for a
  label the other does too; they differ only in where they look ([#663](../../../issues/663)). The rule
  also counts the Latin small capitals `ꜰ`, `ʀ` and `ᴍ`, the Cyrillic `м` and the digit `0` as the
  letters they look like. See [Messaging](messaging.md).

**Every prompt has a Testing section** ([#640](../../../issues/640))

- Every seat's prompt has a generated `## Testing` section, after the shared and project text, which
  states the pace once: before a task, cite the base's merge gate and run the quick checks; at each
  head, the author runs the checks with the suite narrowed to what the change touches, and the EM runs
  the whole gate once on the stacked pull requests. The gate skills point to it, and no skill names
  `E2E_AREAS`. A team whose shared prompt is its own file gets it too ([Gate](gate.md)).
- A new top-level key, `testing.pace`, picks the pace that section states: `thorough` (the author runs
  the whole suite at each head), `balanced` (the default: the areas the change touches) or `lean` (the
  quick checks, and the whole suite only for a change to the gate). Every pace keeps the red run, the
  merge gate's whole run and the base's cited gate. Without the key, the section reads as before.
  `check` prints a `testing` line with the pace, and refuses an unknown key under `testing` or a value
  outside its key's list ([#735](../../../issues/735), [Testing](team-file.md#testing)).
- Next to `pace`, the keys `author_run`, `red_run`, `merge_gate` and `pre_task` each override one key of
  the preset and change only its own sentence of the section, with one exception: under
  `author_run: quick`, `red_run: optional` also changes what reviewers and QA cite, which then names the
  red run only where the author ran one. `pre_task: run` has a seat run the whole
  gate on the base under `run-exclusive` before a task and report its result line in place of the
  citation (`fabrikito:start-task` step 4); `red_run: optional` makes the red run optional;
  `merge_gate` takes only `whole`. `check`'s `testing` line marks an override `(override)`, and a
  combination with no whole run before a merge, or nothing to cite, is refused naming its keys
  ([#736](../../../issues/736)).

**The tmux lines of `check`** ([#320](../../../issues/320))

- `check` prints a `tmux` line for every team: `the default server for this shell, socket <path>`, or
  `its own server, socket <path> (<n> bytes, at most <limit>)`.
- `check` prints `ATTENTION` when another team file in `teams/` resolves to the same state folder as
  this one: the two would share one team's records and, on a server of the team's own (the default since
  [#323](../../../issues/323)), one tmux server. It names the other file; give one of them another `team:` or `state:`.

**More of the main checkout's git files are denied to `Edit`** ([#599](../../../issues/599))

- Every seat's settings also deny `Edit` on each submodule's hooks and config under the main
  checkout's `.git/modules/`, at any depth, and on each linked worktree's `commondir` and `gitdir` under
  `.git/worktrees/`, beside 0.4.0's denies on `.git/hooks/` and `.git/config`
  ([#590](../../../issues/590)). Like those, it guards the `Edit` tool against accidents, not git
  ([Safety](safety.md)).
- When the main checkout's `.git` is a file (a clone made with `--separate-git-dir`, or a checkout that
  is itself a worktree or a submodule), `check` prints a `note:` naming the git folder it leads to: the
  denies name `<repo>/.git/` and do not cover that folder.

**Knowledge pages** ([#596](../../../issues/596))

- The iTerm Automation page (`/fabrikito:knowledge`) records the owner's run of its check line: iTerm
  3.7.9 on macOS 27.3, run once from an iTerm tab with iTerm running, printed `1`, exit 0, and showed no
  Automation prompt. 0.4.0's page said the line had not been run.
- A new page: a grep pattern that starts with a dash is read as options, and BSD and GNU grep then
  differ ([#665](../../../issues/665)).
- A new page: in Claude Code's Bash tool, `grep` can be a shell function that skips binary and
  git-ignored files ([#668](../../../issues/668)).
- [Knowledge pages](knowledge.md#the-pages-own-check) says what the pages' own check refuses and how
  to run it ([#603](../../../issues/603)).
- Two new pages: GitHub's hosted `macos-26` runner image has no `timeout` command, and
  `gh pr checks --json startedAt` gives a queued check the time it was created, which changes when its
  job starts ([#716](../../../issues/716)).
- A new page: bash 3.2 prints `echo: write error: Broken pipe` from a shell function in a pipeline whose
  reader exits first (`grep -q`) when an EXIT trap is set ([#776](../../../issues/776)).
- A new page: git's error for a branch under an existing branch differs with loose and packed refs, and
  a fetch can pack them ([#785](../../../issues/785)).
- A new page: bash 3.2's builtin `printf` writes a line longer than 1024 bytes to a file in pieces of up
  to 1024 bytes, so a long line appended to a file that another process appends to can be cut in two
  ([#804](../../../issues/804)). The newline counts: a line of up to 1024 bytes with its newline goes out
  in one write ([#839](../../../issues/839)).
- A new page: `git merge-tree --write-tree --quiet` can exit 0 on a merge that conflicts
  ([#819](../../../issues/819)).
- A new page: on tmux 3.4, a `history-limit` set on a session after `new-session` does not reach the
  session's first pane ([#836](../../../issues/836)).
- A new page: macOS tar adds a hidden `._` entry for each file with an extended attribute, and GNU tar
  extracts it ([#844](../../../issues/844)).
- A new page: `tmux new-session -e PATH=` does not reach the first pane, which gets the tmux command's own
  `PATH` ([#867](../../../issues/867)).
- A new page: Claude Code's agent view (background sessions), and how to turn it off with
  `disableAgentView` or `CLAUDE_CODE_DISABLE_AGENT_VIEW=1` ([#943](../../../issues/943),
  [#949](../../../issues/949)).
- A new page: Claude Code's `ListAgents` shows `shell` for a session whose turn ended with a background
  command running, and leaves out a session whose claude exited ([#927](../../../issues/927)).

**A worktree seat starts only in a worktree of its own** ([#411](../../../issues/411), [#710](../../../issues/710))

- `up` takes an existing folder at a worktree seat's path only when it is a worktree of `repo.path` of its
  own. A clone of its own, a folder inside another repository or inside the main checkout, or the main
  checkout itself is refused before anything runs there: the message names the folder, the repository
  and the reason, and gives the command that moves it aside. 0.4.0 started the seat in such a folder,
  with that tree's gate and start context.
- `check` and `up` refuse two roles that resolve to one working folder, compared as real paths, when
  either is a worktree seat, naming both roles; two `project` roles on one folder pass, with a note. They
  also refuse a link at a worktree seat's path, whatever it leads to. The commands that stop, list or
  message a running team do not refuse two roles on one folder, so such a team can still be stopped. See
  `workdir.name` in [The team file](team-file.md#its-parts).

**Every tmux target reaches its session, and leftovers are found by session id** ([#461](../../../issues/461))

- Every session target fabrikito uses is written `=<name>:`, so it reaches a session whose name holds a
  dot (one started from an older team file). The attach command that `view` and `attach` print has the
  colon too.
- Every command refuses a session name that holds a `.` or a `:`, or starts with `$` (above): tmux reads
  them as a pane, the end of the session's part and a session id, and some tmux builds turn a `.` into
  `_` when they make a session. The message names the key and the value.
- `status` lists a leftover session of the team, and `down --yes` stops it, by its tmux session id, not
  its name. `down --yes` reads the session's values again by that id just before it kills it, and kills
  only if the role and the team file are still the ones it listed. `say`'s check of another session's
  sender reads that session by its id too.
- Every command acts on a seat only through the session whose name is exactly the seat's, by that
  session's id ([#709](../../../issues/709)). Before, tmux took a seat name that is a terminal's
  (`ttys003`, `pts/3`) for the session of the client attached on that terminal when the seat was down,
  so `status` showed the seat up, `say` pasted into that session and `down --yes` killed it. The
  commands fabrikito prints for you to type keep `=<name>:`, which reaches the exact name first.
- Every command refuses a session name that holds a `#`, since tmux reads it as the start of a format
  when it makes the session, and the seat would run under another name ([#709](../../../issues/709)).

**A team file or state folder path with a control character is refused** ([#708](../../../issues/708), [#744](../../../issues/744))

- Every command that reads the team file (all but `run-exclusive`) stops on a path that holds a control
  character, before it looks for the file, with the path escaped in the message. It checks the path as
  given and the one it resolves to, so a relative path from a folder with such a name is refused too.
  See the upgrade step above and [Which team file](commands.md#which-team-file).
- Every command that fabrikito suggests prints each path in it quoted for a shell (the launcher, the team
  file, `test/live-env.sh`, `repo.path`), so a path with a space or a quote pastes as one word. A plain
  path prints as before ([#723](../../../issues/723)).
- The team file's path and the launcher's own folder resolve against the current folder only: an
  exported `CDPATH` no longer sends them to another folder, and a path that starts with a dash is no
  longer read as an option ([#723](../../../issues/723)).
- The state folder's path is held to the same rule, from `state:` or `TEAM_STATE_DIR`: every command
  that reads the team file stops before it reaches tmux or writes anything, naming the key or the
  variable with the value escaped. See the upgrade step above ([#744](../../../issues/744)).

**`-c` takes a team's name** ([#767](../../../issues/767))

- `fabrikito -c myteam attach qa` reads `teams/myteam.yaml` next to `fabrikito`, from any working
  folder; `-c myteam.yaml` and `-c myteam.yml` name the file there. A name that is also a different
  file in the working folder is refused, naming both (see the upgrade step above). A missing name fails,
  listing the teams in `teams/`, and never falls back to `teams/team.yaml` or `TEAM_CONFIG`. `.`, `..`,
  a link out of `teams/` and a name ending in `.host` are refused. A value with a `/` is a path, as
  before, and `TEAM_CONFIG` is always a path. See [Which team file](commands.md#which-team-file).

**`up` refuses a state folder from `TEAM_STATE_DIR` that another team file started** ([#694](../../../issues/694))

- When `TEAM_STATE_DIR` names a folder other than the team file's own, `up` refuses it if its record
  (`team-file`) names another team file, or if it holds anything and has no record, from any shell and
  for any team file. It refuses before it writes anything or makes a tmux call, and names the folder,
  the recorded team file and how to go on: unset the variable, name the team file you meant with `-c`,
  or pass `up --state-from-env` when the folder is meant. A missing or empty folder, or one whose record
  names this team file, is taken as before. See the upgrade step above and
  [The state folder from the environment](commands.md#the-state-folder-from-the-environment).

**Prompts show the launcher's path as one shell word** ([#728](../../../issues/728))

- A role prompt shows the launcher's path (`@@SCRIPT@@`) in single quotes when it holds anything but
  letters, digits, `_ - . , : + / @` and non-ASCII characters, so the commands it shows (`check`,
  `status`, `say`, `run-exclusive`) run as printed from a folder whose name holds a space. A plain path
  is shown as before. Write `@@SCRIPT@@` bare in your own prompts, never inside quotes of your own
  ([#731](../../../issues/731)).
- A permission rule you write for the launcher's commands names the quoted form a seat types.
  `permissions` in [The team file](team-file.md#its-parts) gives a rule that matches both forms,
  `Bash(*/fabrikito* down*)` ([#731](../../../issues/731)).

**A held-point marker is posted with an exact command** ([#697](../../../issues/697))

- A held-point marker counts only when the comment is exactly the one line `fabrikito:merge-train`
  matches. `fabrikito:review-pr`, `fabrikito:verify-behavior` and `fabrikito:security-triage` now give
  the command that posts it, with the line as a fixed string, say what text makes a comment no marker,
  and say to read it back before a verdict links it. A marker in the wrong form is never edited or
  deleted: the seat posts a correct one and sends both links to the EM and a triage holder. `sec`
  posts a correct one of its own itself, and posts its clearance, which names ids and a head, from a
  file (`--body-file`) ([#700](../../../issues/700)).
  `fabrikito:merge-train` stops on a comment that a clearance or a `held point:` line names but that was
  never exactly a marker line, and its report says so.
- `fabrikito:security-triage` has the triage holder post its marker on an open PR as soon as it finds a
  point about it, wherever it found the point and before rating it, unless a reporter's marker for the
  point is already there ([#170](../../../issues/170)). Before, it marked only a point found while
  reviewing that PR, after rating it medium or higher, so a train could merge a PR with a point found
  another way. Rated low or ruled out, the marker is cleared; medium or higher, it holds until the fix is
  reviewed ([Held security points](workflow.md#held-security-points)).
- `sec`'s own verdict on a PR it holds a point on gives its marker's URL on a line of its own,
  `held point: <marker URL>`, as the other reviewers' verdicts do, so `fabrikito:merge-train` still stops
  if the marker is later deleted or edited. A marker posted on the wrong PR is cleared only once the right
  PR has its own marker for the point, or the point is tracked where it belongs to no open PR; a point
  rated low or ruled out needs no wait ([#207](../../../issues/207)).

**A renamed file counts by its old path too** ([#556](../../../issues/556))

- `fabrikito:merge-train` and `fabrikito:review-pr` list a PR's files with each renamed file's old
  path as well as its new one (`gh api repos/<repo>/pulls/<n>/files`), not with
  `gh pr diff --name-only`, which gives only the new path. A rename therefore no longer moves a file
  out of a rule: the owner's instruction for docs-only PRs does not cover a code file renamed into
  `docs/`, `sec` is still required for a security-sensitive file renamed away, a test file renamed
  out of the gate counts as a change to the gate, and a knowledge page renamed away still needs its
  reviewers.

**The rules name every triage holder, not only `sec`** ([#554](../../../issues/554))

- A team with a second triage holder (`triage: true` on a second security seat) has every seat's rules
  send a possible security finding to the EM and to a holder, any of them (the rules read "`sec` or
  `sec2`"), and wait for a holder to rate it. Each holder signs its triage lines with its own role id, and
  `fabrikito:merge-train` counts a clearance only from a holder. A team without the key, or with no
  holder at all, still names `sec`. See the `triage` key in
  [The team file](team-file.md).
- The role prompts of the EM, QA and the engineers, and the shared push hold, name the holders the
  same way, and `fabrikito:merge-train` needs a passing verdict from a holder for a security-sensitive
  PR; a holder who wrote the PR cannot clear it with its own verdict ([#616](../../../issues/616)). With `sec` the only holder, the
  rendered prompts are as before.
- `check` warns when no role holds the triage record folder: the rules then still name `sec`, though
  no seat can write a triage record ([#616](../../../issues/616)).

**A seat that observes another team gets the rule for its log** ([#225](../../../issues/225))

- A role listed in an `other_teams` entry's `observers` gets one generated line in its prompt: the observed
  team's message log can carry private security reports sent to its EM, so the observer treats what it
  holds as a possible security finding not yet rated (the visibility rule), never quotes it, and sends
  the EM and one triage holder only a pointer (the team, the time of the log line, and its line number when
  several lines share that time). The line names the rule by what it says, not by its number, so it holds
  under a team's own `prompts.common` too, and names the EM first: "the EM and either `sec` or `sec2`"
  with two holders ([#862](../../../issues/862)). It names each team by its state folder's name, never
  its path. Every other role's prompt is unchanged.
- `check`'s line for an observer says the same, and so do `observers:` in
  [Running a team from a pinned release](pinned-release.md) and the `other_teams` comment in
  `teams/example.yaml`.

**The EM checks every seat at its start, and `fabrikito:team-status` writes nothing** ([#349](../../../issues/349))

- The EM's kickoff in `teams/example.yaml` now has it run `/fabrikito:team-status` and report to the owner
  before it waits, then write `no work for <role id>: <why>` in its note for each seat without work. It
  still assigns nothing and starts no other work until the owner gives it something.
- `fabrikito:team-status` writes no file, the EM's note included, and leaves the EM out of every list. A
  seat that is down is never a seat without work, whatever its note says: it goes on a line of its own,
  `Seats down: <role ids>` (or `none`). The short check always ends with `idle but owes: not checked`.
- [How work is tracked](workflow.md#the-status-line-and-the-check-for-seats-without-work) says the
  check holds only as far as the model follows the prompt: a smaller model was seen to skip it.

**A brief names what the work needs from the base** ([#314](../../../issues/314))

- Every brief has a `Needs:` line: each thing that must be on the base branch before the work can start,
  or "none", and what the work needs from each dependency, never only "after #A merges". A seat whose
  needs are not all on the base yet writes `Status: waiting:` with the needs still open. Nothing checks
  the line by machine: the manager reads it ([Workflow](workflow.md)).
- `fabrikito:start-task` treats the `Needs:` line as data, since a brief can carry text copied from an
  issue: only an issue or PR number of digits alone, or a commit id of 7 to 40 hex characters, goes from it
  into a command. Anything else it names is checked by reading the base, and a need named any other way
  goes to the EM as a question. `fabrikito:assign` names each need by its issue or PR number where it has
  one ([#917](../../../issues/917)).

**The shared prompt names `ListAgents`' states** ([#927](../../../issues/927))

- Every seat's prompt says what `ListAgents` shows: `busy`, `idle`, `waiting` (at a prompt), `offline`
  (Remote Control) or `shell` (a background command running), and that a seat whose claude exited is not
  listed. `fabrikito:team-status` treats `shell` as working, not down, and before the EM reports a seat
  down, exited or stuck it quotes that seat's row of `status` and any `NOTICE` naming it, never all of
  `status`'s output.

**`check` and `up` warn about a `fabrikito:` skill the plugin does not ship** ([#294](../../../issues/294))

- A role's `skills` entry `fabrikito:<name>` with no skill folder in the fabrikito plugin the team runs (a
  team on an older release naming a newer skill, say), and every `fabrikito:` entry when
  `sessions.claude.plugin` is off, gets a warning from `check`, and from `up` for each seat it starts. A
  warning does not stop a start. Other names are not checked ([The team file](team-file.md)).

**The EM balances the team's load** ([#834](../../../issues/834))

- The EM's prompt makes balancing the team's load one of its top responsibilities, rebalanced at each
  assignment, done report, verdict and merge, and at session start: a seat whose own kind of work ran out
  gets a small item in its own area, a shared kind of review is spread among the seats that do it, no two
  seats edit the same lines, and adding seats is the owner's call.
- `fabrikito:team-status` has a **Load** report: each seat's `working`, `waiting on ...` or `free` from its
  note, and a `reviewer load:` flag where one of two or more reviewers of a kind is named on more open
  PRs. A brief that gives a seat work outside its usual role says so on its `Boundaries:` line.

**The EM's messages end with what waits on you** ([#872](../../../issues/872))

- Every message from the EM to the owner ends with `Waiting on you:`, listing only the asks open now that
  a rule or skill reserves for the owner (a PR ready to merge, a step the owner runs, a decision), each
  checked at the PR's current head and written as the line the owner would type, such as
  `/fabrikito:merge-train 861 864`. With none, `Waiting on you: nothing.` (`roles/em.md`,
  `fabrikito:team-status`, "For the owner").

**Review is sized to the risk** ([#254](../../../issues/254))

- A PR gets one reviewer by default, a tech lead. `qa` or `sec` joins only when the change touches
  permissions, hooks or merge steps, a file on `fabrikito:merge-train`'s security-sensitive list, or a
  reviewer's `Requires:` line names it. A live check that starts seats in a throwaway team needs a named
  risk the test suite cannot reach, and uses the fewest seats that can show it
  ([A pull request in review](workflow.md#a-pull-request-in-review)). Prompt and skill text only.
- Where the roster has two or more tech leads, `fabrikito:assign`'s default reviewer is the one the EM
  prompt's rule on spreading a shared kind of review picks, not always `tl` ([#884](../../../issues/884)).

**`fabrikito:security-audit` makes no `confirmed` record on a team** ([#296](../../../issues/296))

- Nothing is run in an audit on a team, so a lead a verifier calls `confirmed` is recorded as
  `needs_validation`, and every `needs_validation` record goes to `fabrikito:security-triage`, which
  classifies and rates it in the triage record. A new section, "Limits of this process", says that the
  rule against running anything is held by the agents' briefs alone, not by a sandbox or their tools.
- A defect of the skill's own process may be filed, after the run and through the EM, when it holds no
  finding content: nothing that tells where a finding is, what it is, how many there are or how severe.
  An agent's reply that is exactly one fenced code block is read from inside the fence.

**A seat may clean its own temp folder** ([#244](../../../issues/244))

- Hard rule 6 now lets a seat with `roles.<id>.tmpdir` run `rm -rf` in that folder, on a path in it named
  in full, with no `..`, that is no link and goes through none; never the folder itself or its `claude`
  folder itself, and never by a pattern. A seat without the key keeps rule 6 as it was. Only the prompt
  text changes: no permission rule or hook does.

**A seat's temp folder ends in its team and its role** ([#251](../../../issues/251), [#337](../../../issues/337), [#827](../../../issues/827))

- A role's `tmpdir` must end in `/<team>/<role>` (see the upgrade step above). Two teams' folders then
  differ in that last pair, and two roles of one team in the last folder. Before, the two names only had to
  appear somewhere in the path, so team `ta`'s role `tb` and team `tb`'s role `ta` could name one folder.
- `check` and `up` walk the path from the volume down to `<tmpdir>/claude` and refuse a link, a dangling
  one included, or a name that is not a folder, at any step. Before, a link was refused only at the folder
  and at its `claude/`. Links at or above the volume itself stay yours. When a folder below the volume is a
  link, the generated settings give no allow for the spelling through it.
- A folder on that path that the shell running `check` cannot enter (by its mode, or on macOS for want of a
  privacy grant) is a `NOTICE` in `check`, naming the folder and the reason, not two shell errors; `up`
  proves the path again and refuses if it cannot enter it either ([#940](../../../issues/940)).
- `check` warns when another team file in `teams/` has this file's `team:`, naming both files and the
  roles whose temp folders are one folder, and when a team file of another name shares temp folders with
  this one. A file it cannot compare is named with the reason, never taken to hold no such team. It is a
  warning, not a refusal ([The team file](team-file.md#its-parts)).
- [Safety](safety.md) names the `Edit` allow on a seat's temp folder and what it covers, and says that the
  denies on other teams' folders cover state folders, not temp folders, and that nothing clears temp
  files. See [Temp files](team-file.md#temp-files).

**The message log escapes zero-width characters and bidi marks** ([#613](../../../issues/613))

- The message log, for `say` and for messages sent with `SendMessage` alike, writes a zero-width
  character or bidi mark (U+061C, U+200B to U+200F, U+FEFF) as its UTF-8 bytes in `\xHH` form, as it
  already did for control characters and bidi overrides. The team file checks escape them the same way
  in the paths, keys and file text their messages quote (a seat folder's `.git` file among them). A
  path holding one now shows the hidden character instead of reading like another folder. See [The message log](messaging.md#the-message-log).
- The same escape covers the remaining invisible characters: the soft hyphen, U+034F, the Hangul
  fillers, U+180B to U+180F, U+2060 to U+2064, U+206A to U+206F, U+FFF9 to U+FFFB and the tag
  characters U+E0000 to U+E007F ([#619](../../../issues/619)).
- It now escapes every character of Unicode's format category (Cf) by category, so format characters no
  list named, such as the Egyptian hieroglyph and musical format controls, are escaped too. Unicode's
  prepended concatenation marks (U+0600 to U+0605 and a few others) stay raw, since each draws a visible
  sign, and so do the variation selectors (U+FE00 to U+FE0F, U+E0100 to U+E01EF) ([#653](../../../issues/653)). The watcher's lines escape the
  same way.

**`say all` names every seat it does not reach** ([#289](../../../issues/289), [#803](../../../issues/803))

- `say all` tries every seat but the sender, a down one included, and names each it does not deliver
  to: `not delivered: <role> is down (<session>)` for a down seat. Any seat not delivered makes the exit
  status 1. 0.4.0 skipped a down seat without a word.
- The message log gets one line per seat, with the recipient `all:<role>`, and a `NOT-DELIVERED` line has
  a sixth field with the reason. A `say all` refused before any seat is tried still writes one `all` line.
- `say` writes each record in one write, so a long record is never cut by another process appending to
  the log at that moment, and its open no longer follows a link put at the log after its check
  ([#803](../../../issues/803), [The message log](messaging.md#the-message-log)).

**`say` from a pane of your own tmux sends as owner** ([#322](../../../issues/322))

- `say` run in a pane of a tmux server other than the team's, with `TEAM_ROLE` unset, now sends as
  `[from owner]` when that server hosts no team seat: the usual case for an owner who works in tmux and
  runs the team on a server of its own. 0.4.0 refused whenever another
  tmux server was among its ancestors. `say` only reads that server: its sessions, and the environment of
  each and its global one. It refuses, saying why, when a session there or the server's global
  environment sets `TEAM_ROLE`, when `TMUX` names no server that is its ancestor, when an environment
  cannot be read, or when more than one other server is above it ([`say`](messaging.md#say)). Labels stay
  an accident guard, not authenticated.

**`say` waits for a label that reaches the box late** ([#211](../../../issues/211))

- Under load the label could be drawn after `say`'s one look 0.5 s after pasting it: `say` refused, the
  label stayed in the box, and every later `say` to that seat was refused. `say` now looks again every
  0.5 s for up to 5 seconds while the box is still empty, and goes on once it holds the label. Still empty
  then, it refuses as before, clears nothing and keeps its paste record, so `flush` can submit a label that
  comes in later.
- A second `say` or `flush` to the same seat now waits up to 20 seconds for the seat's lock, up from 8
  ([`say` refuses to send](troubleshooting.md#say-refuses-to-send)).

**A `say` stopped by a signal still writes its log line** ([#147](../../../issues/147))

- A `say` stopped by HUP, INT or TERM once it starts delivering writes one record, with the status
  `INTERRUPTED` and a sixth field naming the signal (`stopped by SIGTERM`), puts a grown window back,
  releases the seat's lock, says the message may or may not have reached the seat, and exits with 128
  plus the signal's number. Before, a delivered message could leave no line. In a `say all`, the seats
  tried before keep their lines and the seats after are not tried. A signal while `say` writes its own
  record is held until the record is written ([The message log](messaging.md#the-message-log)).

**The SendMessage hook leaves a trace of a call it does not log** ([#303](../../../issues/303))

- When the hook does not write its line in `messages.log`, it appends one to `messages-trace.log` beside
  it: the time, the sender role, why (`not-regular-file`, `error`, `not-sendmessage`, `signal` or
  `ruby-failed`) and a short detail. The trace never holds a message, a recipient or a tool response.
  The hook still prints nothing and exits 0.
- `status` prints `NOTICE message log: <n> line(s) in the trace of the SendMessage hook, ...` with the
  time of the last line and the path. Every seat's settings deny `Edit` on the trace, as on the log
  ([The message log](messaging.md#the-message-log)).
- The hook's ruby ignores `RUBYOPT`, so no `-d` or `-r` there reaches the trace or loads code into the
  hook, and a backslash in a trace line is written as `\\`. A `signal` line can follow a line that was
  written: check the log at that time before counting a message as unlogged ([#808](../../../issues/808)).

**`check` names a project seat whose stops go ungated, or whose folder is another repository's** ([#408](../../../issues/408), [#893](../../../issues/893))

- A role with `gate_on_stop: true` and a project folder gets a `warning:` line when that folder cannot be
  entered or is not in a git work tree, since `lib/stop_gate.sh` then lets its stops through ungated
  ([How it behaves](gate.md#how-it-behaves)).
- A project seat whose folder is in a repository with no origin, or one whose URL does not contain
  `repo.github`, gets a `note:` line: most likely the team file names the wrong folder. When the
  repository's config cannot be read for sure, the note says `check` could not tell, and why, a `.git`
  file that changes while `check` reads it included. `check` reads the `.git` files and the config as
  files and runs nothing in the folder. Neither line is a refusal.

**The shipped writer leaves room for a project prompt** ([#347](../../../issues/347), [#352](../../../issues/352))

- `roles/writer.md` is 12 lines shorter with no rule lost, so a writer seat stays within the 199-line
  limit with a `prompts.project` of 15 lines ([Its parts](team-file.md#its-parts)).
- `fabrikito:start-task` and `fabrikito:ready-for-review` serve a writer who takes assigned
  documentation issues, as well as an engineer.

**`check` reads `crossSessionInbound` for each seat** ([#330](../../../issues/330), [#826](../../../issues/826))

- `check`'s warning about held messages decided from the seats' permission modes alone. It now reads
  `crossSessionInbound` for each seat in Claude Code's order: managed settings, the `--settings` file
  fabrikito writes, the user's `settings.json`, then the seat's project and local settings, which apply
  over that only when stricter. A seat with a value in force gets a line of its own in place of the
  warning: with `accept`, its messages are never held and every local session's messages reach it; with
  `hold` or `refuse`, they are held or refused whatever the modes. A value it does not know, or a file it
  cannot read, is named, never taken for the default.
- The mode-based warning now covers only the seats with no value in force, and a line names what `check`
  read. It does not read server-managed settings or a macOS configuration profile, and says so. It prints
  the value and the file it came from, never a file's text ([Which messages are held](messaging.md#which-messages-are-held)).

**The stop gate takes the host's run lock** ([#236](../../../issues/236))

- `fabrikito run-exclusive --try` runs its command only when the run lock is free, and otherwise exits 75
  at once, naming who holds it. The stop gate runs the gate through it. While another run holds the lock,
  the seat is sent back at once, with each holder's pid, role and since when, told that run is not its
  to stop, and pointed to `run-exclusive --holders`; that stop does not count toward the gate's tries.
  Before, the stop gate ran the gate without the lock
  ([One heavy run at a time](gate.md#one-heavy-run-at-a-time)).
- A gate command that could not start counts as a failing gate, never a pass.

**A file that cannot be read stops with one line** ([#825](../../../issues/825), [#209](../../../issues/209))

- A team file, host file or prompt file that is there but cannot be read gave a ruby backtrace from every
  command that loads the team file. Now each stops with one line, `<file> could not be read (<reason>)`,
  with the path escaped: `status` included, and `up` starts no seat ([Checked at load time](team-file.md#checked-at-load-time)).
- `up` and `check` read the setup mark, the record of a setup begun and the `.how` note beside a claude
  copy only when it is a regular file and not a link. A FIFO there held the command, and a link made it
  decide from another file; both are now taken as a missing file.

**8 GB of RAM is the smallest host** ([#667](../../../issues/667))

- [Requirements](commands.md#requirements) states memory: 8 GB is the minimum for fabrikito itself, its
  test suite and a team's sessions; a team needs that plus what its project's builds take, and `check`'s
  memory warnings say when the host falls short. fabrikito's own suite still runs below 8 GB, where a few
  cases accept the one memory warning such a host rightly gets ([Testing](testing.md)).

**`check`, `status` and `up` show paths escaped** ([#561](../../../issues/561))

- Where `check`, `status` and `up` print the state folder, a seat folder or the `claude` path, a tab, a
  control character or a bidi mark in it is shown escaped (`\t`, `\xE2\x80\xAE`), as the message log
  shows a field, so it no longer acts on the terminal. Every config error shows the team-file value it
  quotes the same way. A command they print for you to paste (`status`'s notice for another team's
  session, `up`'s bootstrap to run by hand) quotes the value in ASCII so that it still reads back as
  the path. Only the display changes: fabrikito stores and uses the path itself.
- Every message that names the state folder or a path in it (the message log, a seat's lock, the team's
  own socket, `pause`'s lines) shows a character that could act on a terminal, such as a bidi mark,
  escaped ([#744](../../../issues/744)). So do the messages that name the team file's path or the install
  folder, and `check`'s install line shows the tag escaped. At the sites #759 lists (up's state folder and
  its folders, the message log, a seat's lock, `pause`'s record), a tool's own error that would have
  printed such a path raw is discarded. `say`, `flush` and up's triage folder, which had no message of
  their own, now say which folder they could not make. Where `up` and `pause` said the permission change
  failed when the folder could not be made, they now say so ([#759](../../../issues/759),
  [#778](../../../issues/778)).
- When `up` cannot write into the state folder, it stops with a message of its own that names the step
  and the path, escaped, instead of the shell's or the tool's error: removing an old file, writing a seat's
  settings, prompt, kickoff or launch script (and making it read-only or runnable), the tmux server's pid
  file, and `.how` beside the team's copy of claude. Making the copy's folder and taking group and other
  permission off it each have their own message. When the pid file cannot be written, that seat still
  starts, then `up` stops with a non-zero status and starts no later seat ([#790](../../../issues/790)).
- That message now says to make the folder writable and run the same `up` command again, which starts the
  seats it did not reach and does the check for a startup dialog and the watcher it left undone. A prompt
  that fails is named as `could not render or write the prompt <path>`, since either can fail there
  ([#807](../../../issues/807)).

**The default server is found as tmux finds it** ([#605](../../../issues/605))

- On the default server, fabrikito works out the socket from `TMUX_TMPDIR` the way tmux does. A
  value with a colon is one folder, used whole when it is there; 0.4.0 took the server under `/tmp`
  instead. A `TMUX_TMPDIR` that is there but is no folder (a file; on macOS also a file spelt with a
  trailing slash) makes `check`, `up` and every command that reaches the server stop with a message
  naming it, since tmux itself fails every call then; 0.4.0 took `/tmp`. An empty value, or one that
  names nothing, still means `/tmp`. See `sessions` in `teams/example.yaml`.

**A state folder can be carried to another host** ([#704](../../../issues/704))

- The team's copy of claude is in a folder named by the version and the platform,
  `bin/claude-<version>-<os>-<machine>/` (for example `claude-2.1.316-macos-arm64`). A seat started by
  0.5.0 runs a new copy there; a seat already running keeps its copy in the old folder,
  `bin/claude-<version>/`, which `check` lists until you remove it once no seat runs it
  ([Updating Claude Code](updating-claude-code.md#old-copies)). Where `up` can clone the
  shared file (APFS, or a Linux file system with reflinks, on the same volume), the new copy takes no
  space while the shared file is unchanged.
- The watcher's records and the run lock's holder record hold the host's id beside each pid, and a record
  from another host is ignored: `status` and `up` give no notice of a server that ran there.
- [What the state folder holds](how-it-works.md#what-the-state-folder-holds) and
  [Moving a team to another host](how-it-works.md#moving-a-team-to-another-host) say what moves and what
  does not. Seats' conversations do not move: a seat resumes from its progress note.
- `fabrikito pause --yes` stops a team for a move: it refuses while a seat's work is not pushed or its note
  has no `Status:` line, or a run of the team's holds the run lock (unless `--force`), then runs `down`
  and writes a resume record per worktree seat ([Commands](commands.md#the-commands)). It reaches each
  seat's session by its id, as `down` does, and its summary counts the refusals `--force` does not skip
  ([#737](../../../issues/737)).
- [A rented Linux host](rented-linux-host.md) is a new page on running a team on a Linux machine rented
  for a period of work: what persists on a volume of its own, the credentials on a tmpfs only, attaching
  over ssh, starting and ending a period with `pause`, and hardening the host. It was not checked on a
  rented host ([#703](../../../issues/703)).
- On Linux with `/proc` mounted with `hidepid`, `pause --yes` still refuses when it cannot read its own
  parent chain, and now names the option as the cause and what to do: run it as a member of the group the
  `gid=` mount option names, or mount `/proc` without `hidepid`. A run outside the team that holds the run
  lock is refused as one that may be the team's only when its chain reaches another user's process, such
  as an `sshd` ([#726](../../../issues/726), [#766](../../../issues/766), [Linux](commands.md#linux)).
- `up` resumes a worktree seat from its resume record ([#769](../../../issues/769)): it fetches the
  recorded branch, checks that the recorded head is in it, makes the worktree on that branch at the
  remote's tip, says so (and how many commits the tip is past the head), and removes the record. A record
  it cannot use (a link, another role, a branch git reads as another ref, a remote other than the base's,
  a head not in the branch, a local branch of that name elsewhere) refuses that seat alone: the other
  seats start, the record is kept, and `up` exits 1 naming the refused seats. A record with no branch, or
  a worktree that is already there, changes nothing ([Commands](commands.md#the-commands)).
- `up`'s resume from a record is tighter ([#779](../../../issues/779), [#791](../../../issues/791)):
  - It takes a record's branch only when the base is a branch of `origin`, the one remote whose URL `up`
    checks against `repo.github`. With a base on another remote, it resumes no seat on a branch.
  - It refuses a record whose branch starts with `refs/` in any letter case, or differs from a local
    branch only in letter case (`Main` beside `main`), which a case-insensitive volume keeps as one ref.
  - Besides the upstream, it unsets the branch's own push remote (`branch.<name>.pushRemote`), and does
    both once the setup is done.
  - If `repo.copy` or `repo.bootstrap` then fails, it deletes the branch it made for the seat while that
    branch is still at the tip it made it at, and keeps the record. A local branch that was there before is
    left as it was.

  See [Commands](commands.md#the-commands).
- `up`'s check for a record's branch that a case-insensitive volume would keep as the same ref as another
  branch now folds names by Unicode normalization and letter case in any locale, an up-case step included,
  and leaves out the characters HFS+ ignores ([#793](../../../issues/793),
  [#823](../../../issues/823)). It compares with the local branches, the remote-tracking branches and,
  before the fetch, the remote's heads, and with the local and tracking branches again after the fetch
  ([#806](../../../issues/806)). It errs toward refusing, and a branch name that is not valid UTF-8 is
  refused. A refusal for a stale tracking branch names `git -C <repo> fetch --prune origin`.
- [Moving a team to another host](how-it-works.md#moving-a-team-to-another-host) gives the move as six
  steps, names every key a host file can set and where the state folder may go, and says that the notes and
  `messages.log` move as written ([#770](../../../issues/770), [#835](../../../issues/835)). An end-to-end
  case carries a paused team to a second stand-in host and starts it there.
- When a seat's worktree is registered at a path that is not on disk, as on a checkout copied from another
  host, `up` says `migrate` has nothing to move there and gives `git worktree prune -n -v`, then
  `git worktree prune`; it prunes nothing itself. A path it cannot look up is named, with the advice not to
  prune for it ([#822](../../../issues/822),
  [Troubleshooting](troubleshooting.md#up-stops-role-already-has-a-worktree-elsewhere)). `migrate` gives
  the same advice for such a path ([#851](../../../issues/851)).
- A new Troubleshooting entry,
  [A seat that could read its worktree now gets "Operation not permitted"](troubleshooting.md#a-seat-that-could-read-its-worktree-now-gets-operation-not-permitted),
  says how to confirm it from the seat, the recovery (handoff if the seat can still write its note, then
  `down --yes <role>` and `up <role>`), and why the seat should not go on working in a clone outside the
  team's worktrees ([#213](../../../issues/213)).
- `status` and `check` give a `NOTICE` for a running seat that could not read its working or temp folder,
  from a hook in each seat at each session start and turn's end, and for one whose folder they cannot
  enter, in which no hook of the seat can start ([`status`](commands.md#the-commands),
  [#213](../../../issues/213)).

**A host file sets this host's values** ([#768](../../../issues/768), [#782](../../../issues/782))

- A git-ignored file beside the team file, `<team>.host.yaml`, sets this host's values for a fixed list
  of keys, so one team file runs on more than one host: `repo.path`, `storage.volume`, `storage.root`,
  `state`, `sessions.claude.wrapper`, `other_teams`, `limits`, a role's `tmpdir`, and a project seat's
  `workdir.path`. Each value gets the team file's own checks, and `TEAM_STATE_DIR` still wins over its
  `state:`. `check` prints the host file and each value it sets. A seat may not edit it.
- Refused, naming the host file and the key: any other key, a role the team file does not have, a
  `workdir.path` for a seat that is not a project seat, a file that cannot be read or does not parse, and
  a `.host.yml`. A host file beside a link to a team file
  named neither `.yaml` nor `.yml` is refused, since it would not be read.
- A host file is never a team file: `-c` refuses one, and the lookups of other team files (`check`'s
  same-state-folder note, the throwaway rule) pass it over. For those lookups, a team whose host file
  cannot be read or gives a `state:` that is not `/...`, `~` or `~/...`, or that has a `.host.yml` beside
  it, is counted, and the messages say
  that its state folder on this host is not known, and why. See [The host file](team-file.md#the-host-file).

**The merge train's whole run can be a CI run** ([#733](../../../issues/733))

- Where a workflow file of the base runs the test suite on a push to a `stack/` branch,
  `fabrikito:merge-train` pushes the top commit of the stack it gates to a `stack/` branch of its own, and
  every such workflow's run on that commit is the whole run; the host does not run the suite. Only a run
  that meets step 6's conditions counts (its workflow and job, a push on that branch, its commit and tree,
  success, a first attempt, no narrowing). Without such a workflow, the host runs the suite as before.
- The train pushes only to `stack/` branches it names, each a new branch, never to the base or a pull
  request's branch, and a stack never holds a fork's pull request or a private-fix commit. At every end
  it deletes the `stack/` branches it pushed, and a `-base` branch it took as its own.
- The whole `.github/` folder is on the gate's list, so a pull request that changes anything under it is
  a change to the gate that the owner names at the merge.
- A failure on macOS only, with a host that is not a Mac, is bisected in CI one step at a time; the
  counts compared are a CI macOS run's against the base's CI macOS run. The merge gate comment gains a
  `CI whole runs:` line, and its base citation's counts are the CI macOS run's where the run was in CI.
  See [Before a merge](gate.md#before-a-merge) ([#748](../../../issues/748)).

**For contributors**

- In a guarded run (`TMUX_GUARD_DIR` with `TMUX_GUARD_ROOTS`, which `test/e2e.sh` and `test/live-env.sh run` export), `up` starts
  each seat's pane in a bash that reads no startup file, with the tmux guard first on its `PATH`, and puts
  the guard first again in the launch script and, through the session start hook, for the Bash tool, so a
  seat of a live test cannot reach the real tmux server by a login shell's `PATH`
  ([#353](../../../issues/353)). A team started normally is unchanged. The memory watcher's session is
  started the same way, with the guard first on its `PATH` ([#900](../../../issues/900)).
- `E2E_JOBS=<n>` runs the end-to-end suite, or the areas `E2E_AREAS` names, in n lanes at once under one
  run lock, each lane with its own scratch folder, tmux server and state folder, and one `RESULT` line that
  sums and names the lanes ([#146](../../../issues/146), [A run in lanes](testing.md#a-run-in-lanes)).
  Unset, the run is one shell as before. Both CI jobs run the whole suite in lanes, and that laned run is
  the whole run a merge gate cites ([#936](../../../issues/936), [The gate](gate.md)).
- `test/live-env.sh down` removes its folder again, up to 10 times, while something is left, since the
  memory watcher can write its stop line after the first removal ([#930](../../../issues/930)).
- The end-to-end test's plugin check requires a `tools` line in each agent's frontmatter, since an agent
  without one gets every tool, and passes only tools that read (`Read`, `Grep`, `Glob`) unless the check
  lists more for that agent's file. It also refuses a load-time shell form in an agent file, and anything
  in `.claude-plugin/` but `plugin.json` ([#601](../../../issues/601)).
- The end-to-end test's check of the knowledge pages reports more hidden text
  ([#569](../../../issues/569)): a control character other than tab, a variation selector, a line or
  paragraph separator, a Hangul filler or the Braille blank, and a line that starts a link-reference
  definition. It also refuses a protocol-relative link (`//host`) and `/users/` or `/volumes/` paths in
  any case, and finds code blocks inside block quotes and list items as CommonMark does. It opens a
  fence only where CommonMark does (at most three columns in, a tab to the next stop of four), and it
  and the older assertion in the same area read `file:` by one rule ([#643](../../../issues/643),
  [What it refuses](knowledge.md#what-it-refuses)). It refuses a line shaped as a link-reference
  definition on every line, code blocks included, and one whose label runs over lines, failing closed
  ([#660](../../../issues/660)).
- `test/live-env.sh run` clears what makes a shell a seat's (every `TEAM_*` and `CLAUDE*` variable,
  `TMUX`, `TMUX_PANE` and the run-exclusive marker among them) and passes on the sign-in (`CLAUDE_CODE_OAUTH_*`),
  `CLAUDE_CONFIG_DIR` and the provider (`CLAUDE_CODE_USE_*`), so a live test run from a seat gets what
  one run from a terminal gets ([#329](../../../issues/329), [Live tests](testing.md#live-tests)).
- The end-to-end test gives the same result on macOS and on Linux with no locale, with `LC_ALL=C` and
  under a UTF-8 locale: its own checks read files as UTF-8 whatever the locale
  ([#366](../../../issues/366), [#611](../../../issues/611), [On Linux](testing.md#on-linux)).
- The Linux CI job gives the end-to-end test a time limit of its own, and a run that stops before its
  `RESULT` line shows an error naming the limit or the exit status, the area and the count of `FAIL` lines
  ([#689](../../../issues/689), [On Linux](testing.md#on-linux)).
- A second CI job, `e2e-macos`, runs the syntax checks, `test/lint-portable.sh` and the whole end-to-end
  test on a GitHub-hosted macOS runner on every pull request. Its check is not required before a merge.
  A run takes about two hours, with limits of its own (240 minutes for the test, 250 for the job;
  the Linux job's are 205 and 215, [#787](../../../issues/787)), and
  its notices give the result line, each area's start and the wait for a runner
  ([#702](../../../issues/702), [#719](../../../issues/719),
  [On a hosted macOS runner](testing.md#on-a-hosted-macos-runner)).
- Two end-to-end runs at once share no folder: every folder a case makes outside the scratch folder is
  named by the run's name and its pid, and no case writes into the tree under test. A run fails if it
  made a `.state` in that tree ([#701](../../../issues/701),
  [More than one run at a time](testing.md#more-than-one-run-at-a-time)).
- Both CI jobs, `gate` and `e2e-macos`, also run on a push to a `stack/` branch, on the pushed commit
  itself, so that a whole run can be cited for the exact tree a stack merges; each such branch has a run
  of its own ([#732](../../../issues/732), [On a hosted macOS runner](testing.md#on-a-hosted-macos-runner)).
- `CLAUDE.md` names `E2E_AREAS` beside the gate: a run of some areas, posted by a PR's author at each
  head, does not replace the gate's whole run ([#675](../../../issues/675)).
- A run of some areas (`E2E_AREAS`) also scans `test/e2e.sh` and every area file, each as a case of its
  own, with two new scripts: `test/e2e-removes.sh` (no `rm`, `rmdir` or `git worktree remove` takes an
  expansion without quotes) and `test/e2e-pid-names.sh` (no folder or file is named by the pid alone
  without saying why). So such a line fails the author's narrowed run, not first CI or the merge gate.
  The pid-name scan fails when its `grep` fails, rather than passing on a scan that never ran
  ([#760](../../../issues/760), [#763](../../../issues/763),
  [A run of some areas](testing.md#a-run-of-some-areas)).
- The tmux guard makes tmux's own check of its folder `tmux-<uid>`, which `-S` skips, and refuses as tmux
  would ([#516](../../../issues/516), [The tmux guard](testing.md#the-tmux-guard)).
- The refusal of a hard link at the message log and at the gate hook's log and count, and of a team's
  `claude` copy that is a hard link to the shared `claude`, is checked with GNU `stat` first on `PATH`
  too ([#565](../../../issues/565), [#604](../../../issues/604)).
- The name scan in `CLAUDE.md` strips the repository's own URL before it greps again, so it prints
  nothing on `main`; it scans what is staged, names what goes in `<names>`, and covers binary files and
  the commit message ([#354](../../../issues/354)).
- `test/live-env.sh down` stops a team's own server at `<dir>/state/tmux/server`, by its socket, before
  it removes the folder ([#320](../../../issues/320), [Live tests](testing.md#live-tests)).
- A run of `test/e2e.sh` stopped inside the `live` area leaves none of that area's tmux servers or
  `test/live-env.sh` environments behind: the cleanup stops every server whose socket is under the scratch
  folder, and the exit trap brings down each environment the area listed when it made it
  ([#345](../../../issues/345), [Its own tmux server, and no other](testing.md#its-own-tmux-server-and-no-other)).
- `CLAUDE.md` says the merge gate's whole run may be the CI whole runs on a `stack/` branch, and names
  `test/e2e-removes.sh` and `test/e2e-pid-names.sh` in its layout ([#764](../../../issues/764)).
- `view` (and `up`'s view) no longer stops with an unbound variable when iTerm's bounds of the window or the
  screen's usable area is not four integers: it leaves the window at its size, prints one line naming that
  answer, and exits 0 ([#947](../../../issues/947), [The iTerm view](commands.md#the-iterm-view)). A number
  of more than six digits counts as such an answer, since bash's arithmetic would wrap one past 64 bits with
  no error ([#953](../../../issues/953)).

## Known limits

The standing list is [Known limits](facts.md#known-limits). These are the ones this release adds so far:

- **A server of its own does not stop every way to end it.** A `tmux kill-server` run from a pane of
  the team's own server reaches that server, since tmux sets `TMUX` in its panes, and so do
  `pkill tmux`, `killall tmux` and a kill of the server's pid. So the seats' deny rules on
  `tmux kill-server` and on `pkill` and `killall` of tmux stay ([#305](../../../issues/305),
  [Safety](safety.md)).
- **The account-tool denies are a fixed list.** An account tool a later Claude Code adds is not denied
  until fabrikito adds it, and the `Agent` tool's remote isolation, which starts a cloud agent through the
  account where an account offers it, is not blocked: the deny rules match tool names, not a tool's options
  ([#897](../../../issues/897), [Safety](safety.md#account-tools-a-seat-is-granted)).
- **On Linux, the own server has run with a stand-in `claude` only.** It was checked live on macOS; on
  Linux the end-to-end test runs it with a stand-in.
