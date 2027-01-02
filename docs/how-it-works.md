# How it works

fabrikito turns one YAML team file into a team of Claude Code sessions. There is no server
and no background service: `fabrikito` (bash) and `lib/team_config.rb` (the system ruby, no gems)
generate each seat's prompt, settings and launch script, and start each seat in a tmux session of its
own. After that, tmux keeps the seats running, Claude Code's own messaging carries their messages,
and three small hook scripts run inside the seats. Each command (`up`, `say`, `down` and the rest)
does its work and exits; `attach` returns when you detach.

This page shows how the parts fit together. Each section links to the page with the exact rules.

## The parts

| Part | What it is |
|---|---|
| `fabrikito` | The launcher. Every command (`check`, `up`, `view`, `titles`, `status`, `say`, `flush`, `attach`, `migrate`, `down`, `pause`, `notify`) is a function in it. `run-exclusive` hands over to `lib/run_exclusive.rb` before any team file is read. |
| `lib/run_exclusive.rb` | `fabrikito run-exclusive`: runs one heavy command at a time on the host, or as many at once as `run-exclusive.slots` allows. See [One heavy run at a time](gate.md#one-heavy-run-at-a-time). |
| `lib/team_config.rb` | Reads and validates the team file, and generates what each seat is started with: its prompt, kickoff, settings (permission rules and hooks) and claude flags. `fabrikito` calls it for every value. |
| `lib/from_label.rb` | Reads a `[from ...]` label as a reader sees it (look-alike letters, invisible and blank characters). The team file's check of a kickoff and `prompts.project` and `say`'s check of a message line share it. See [Messaging](messaging.md). |
| `lib/iterm_profile.rb` | The one writer of a team's iTerm2 profile, which bounds the scrollback of the view's panes ([#427](../../../issues/427)): it shows, writes and removes one file in the folder it is given. `view` and `down` run it, and `lib/team_config.rb` takes the file's name from it. See [Scrollback](commands.md#scrollback). |
| `lib/notify.rb` | The owner's notifier ([#830](../../../issues/830)): the team file's `notify` key, the record `up` keeps of it, and what `fabrikito notify` checks, sends and logs. Mixed into the team file's reader. |
| `lib/platform.sh` | The platform layer: sets `FAB_OS` (`macos` or `linux`) and `FAB_ARCH` (the machine, from `uname -m`) and holds a function for each operation whose form differs between macOS and Linux (`stat`, `date`, the SHA-256 tool, in-place `sed`, copies, a process's executable and working folder). `fabrikito` loads it first and refuses any other platform. |
| `lib/platform.rb` | The platform layer's Ruby half: the platform, the mount table, whether a path is mounted, the removable-volume roots, path folding, the run lock's folder and the host's id. |
| `lib/message_tag.sh`, `lib/message_tag.rb` | The message check's tag ([#333](../../../issues/333)), hooks a seat has when the team file's `message_check` is not `off`: a message to a teammate goes out with a tag line made with the team key, and each seat records its messaging address. See [Tagged messages](messaging.md#tagged-messages). |
| `lib/session_start.sh` | A `SessionStart` hook: shows a seat its progress note and the state of its working directory. |
| `lib/log_message.sh` | A `PostToolUse` and `PostToolUseFailure` hook on `SendMessage`: writes each message a seat sends to the message log. |
| `lib/stop_gate.sh` | A `Stop` hook: runs the repository's gate when a seat ends a turn with uncommitted work. |
| `lib/turn_state.sh`, `lib/turn_state.rb` | The turn-state recorder, a hook on the events of a turn: records whether a seat is in a turn, idle or waiting at a permission prompt, and since when, for `status`'s TURN column ([#315](../../../issues/315), [#863](../../../issues/863)). |
| `lib/access_check.sh`, `lib/access_check.rb` | The access check, a hook at each session start and each turn's end: records whether the seat could list its working and temp folders, for a notice in `status` and `check` ([#213](../../../issues/213)). |
| `lib/screen_bounds.js` | Finds the usable area of the screen, for sizing the iTerm window. |
| `roles/` | Generic prompts: `common.md`, shared by every seat, and one for each standard role (`em`, `tl`, `fs`, `qa`, `sec`). A project can use its own prompts instead. |
| `plugin/` | The fabrikito plugin: skills that every seat loads. |
| `teams/example.yaml` | The documented example team file. Your own team files sit beside it and are git-ignored. |
| `.state/<team>/` | Everything generated for a team (settings, launch scripts, prompts, the team's copy of claude), plus the message log, progress notes and the gate's state. Git-ignored. The team file's `state:` key moves it, and so does `TEAM_STATE_DIR`, which wins. |
| `test/e2e.sh`, `test/live-env.sh` | The end-to-end test's entry point (the shared setup, the count and the cleanup), and the helper that runs a live test on a private tmux server. |
| `test/e2e/` | The end-to-end cases, one file per area, which `test/e2e.sh` sources in the order of its `AREAS` list; `lib.sh` holds the helpers more than one area uses, and `fake-claude.c` is the stand-in for `claude`. |
| `test/guard/tmux` | The tmux guard: the `tmux` first on the `PATH` of an end-to-end run and of `test/live-env.sh run`, which passes a call on only to a socket inside the run's own folders ([The tmux guard](testing.md#the-tmux-guard)). |

## What `up` does

Every command first validates the whole team file: unknown keys, missing prompt files, duplicate
session names, unknown placeholders and invalid UTF-8 stop the command before anything starts. Then
`up`:

1. **Refuses a throwaway team where the real team runs.** A team file outside `teams/` looks like a
   test copy, and a copy shares the real team's session names. Unless `--real-team` is given,
   `up` stops before any tmux call. On the team's own server (the default), the test is a state folder
   of its own; with `sessions.tmux_server: default`, the server. See [Throwaway teams](commands.md#throwaway-teams).
2. **Makes the state folders**, the progress-note folder and, when a role holds it (`sec` by default,
   or a role the team file names with `triage: true`), the security-triage record folder.
3. **Makes the team's own copy of claude.** It finds `claude` on the `PATH`, reads its version and,
   if `.state/<team>/bin/claude-<version>-<os>-<machine>/claude` (for example
   `claude-2.1.316-macos-arm64`) is missing, clones or copies the executable there and checks the copy.
   The folder names the platform as well as the version, so a state folder carried from a host of another
   platform does not hold this host's copy ([#704](../../../issues/704)). Seats run this copy, so a Claude Code update in another session does not
   replace the file under them. A symlink at the copy's path is refused, naming it: the seats would
   run whatever it points at ([#194](../../../issues/194)). A copy already there must be the executable
   byte for byte, with one name, or `up` refuses it, without replacing it ([#208](../../../issues/208)).
   See [Updating Claude Code](updating-claude-code.md).
4. **Starts each role in turn,** in file order or in the order given on the command line, and stops
   at the first role it cannot start. A role whose tmux session already exists is skipped and left
   alone; if the claude file it runs was replaced under it, `up` prints an `ATTENTION` line saying
   to restart it. That holds for a role added to the team file while the team runs: `up` starts the
   new seat, but the seats already running keep the prompt they started with, whose roster does not
   list it. They do not learn of the new seat, and will not act on its messages (the shared prompt tells
   a seat to act only on a roster name), until each is restarted: `./fabrikito down --yes <role>`, then
   `./fabrikito up <role>` ([#231](../../../issues/231)). For each other role it:
   - **Makes the worktree,** for a `worktree` seat that has none. No worktree of the same name may be
     registered elsewhere (`migrate` moves an old one); the volume must be mounted and the folder must
     be on it; the main checkout's `origin` must name `repo.github`; `up` fetches the base
     and runs `git worktree add --detach` at `repo.base`, then copies `repo.copy` and runs
     `repo.bootstrap`. A worktree that exists is never reset or changed, because it may hold a seat's
     work. Only its setup is redone, if it was never marked done. See
     [New worktrees](team-file.md#new-worktrees).
   - **Writes the seat's settings** to `.state/<team>/settings/<role>.json`, read-only. They hold the
     merged permission rules, the hooks and a few environment settings. See [Safety](safety.md).
   - **Renders the seat's prompt:** `prompts.common`, then the role's prompt, then a Skills section
     when the role lists `skills`, with every `@@PLACEHOLDER@@` filled in for that seat (its title,
     session, working directory, the roster, the note's path and the rest). It also renders the
     kickoff, the seat's first message.
   - **Writes a launch script,** `.state/<team>/launch/<role>.sh`. It changes to the seat's folder,
     sets or clears the environment the seat needs (`CLAUDE_CONFIG_DIR`, `DISABLE_AUTOUPDATER`, the
     auto-memory switch), and runs the team's copy of claude, through the `wrapper` if one is set
     and present, with the role's flags, `--settings <file>`, `-n <session>`, the prompt as
     `--append-system-prompt` and the kickoff as the first message.

     The settings, the prompt, the kickoff and the launch script are each removed by their exact
     path before they are written, so a symlink a seat put at one is replaced, never written
     through ([#194](../../../issues/194)).
   - **Starts a tmux session** named for the seat, in the seat's folder, with `TEAM_ROLE`,
     `TEAM_CONFIG` and `TEAM_SCRIPT` set, and with the two values that say whose session it is
     (`TEAM_STATE_REAL` and `TEAM_GITHUB`: see `sessions` in [the team file](team-file.md)), gives
     it its title, and starts the launch script in it. The state folder and the team file are stored
     a second time as hex digits (`TEAM_STATE_HEX`, `TEAM_CONFIG_HEX`), and that copy is the one
     compared when a session has it: tmux 3.0 to 3.4 print a `$` in a value with a backslash before
     it, and hex digits as they are ([#505](../../../issues/505)). The script's path goes in the session's
     environment (`TEAM_LAUNCH`), and the line typed into the shell is a constant that holds none of
     it, so a space, a quote, a `$` or a `;` in the state folder's path is never split, expanded or
     run ([#562](../../../issues/562)).
   - **On the team's own server** (`sessions.tmux_server: own`, or no key), every tmux call names the
     team's socket, `<state>/tmux/server`, with `-S`, after checking its folder (made with mode 700, the user's, not a
     link). The first seat's session starts the server, with the variables that make a shell a seat's
     left out of its environment ([Safety](safety.md)). `up` then sets `exit-empty` on, so the server
     ends with its last session, and records its pid in `<state>/tmux/server.pid`. The message-log hook
     is given the socket, so it finds a sender's seat without the seat's `TMUX`
     ([#320](../../../issues/320)).
5. **Reports seats that need a human.** A seat started in a folder Claude Code has not seen stops at
   a trust dialog until someone answers it once; `up` prints an `ATTENTION` line for each seat whose
   screen is not its input box.
6. **Opens the iTerm view** on macOS, a tab with every running seat in a pane, when it started at
   least one seat, unless `--no-view` is given, `display.iterm` is `false` or `TEAM_VIEW=0` is set
   (the tests use it). See [The iTerm view](commands.md#the-iterm-view). On Linux, in the same case,
   it opens nothing and prints one line saying there is no view and how to attach
   ([Linux](commands.md#linux)).

A seat's tmux session is a shell that runs claude. Quitting claude leaves the shell and the session
alive, and `up` then skips that seat; run `down --yes <role>` first to start it fresh. `down` kills the
tmux session and keeps the worktree, and closing the iTerm tab only detaches from the seats.

## The watcher of the tmux server

When a team's tmux server stops, every seat stops with it. A watcher records when that happened, and
whether `down` did it ([#324](../../../issues/324)).

- **What it is.** One small process per state folder (`lib/server_watch.rb`). `up` starts it at the end,
  when at least one seat runs and no watcher does; two `up` runs at once leave one. An `up` right after
  `down` can find the last run's watcher still running for a second or so, before it sees what ends it. `up`
  waits up to 5 seconds for that one to end, then starts its own. If it has not ended by then, `up` warns that
  no watcher runs, and why ([#648](../../../issues/648)). Once a second the watcher checks that the server's
  pid is still there, and once a minute that the pid still belongs to the process that started as the server.
  That start time is read and written in UTC, so a reader with another `TZ` reads it the same; a start time
  written before #648, a local time with no zone, is read in the reader's own time zone, as it was then. A
  start time `ps` cannot read is not taken for a stop: it is read again a minute later. It makes no tmux call,
  so a stuck server cannot hold it.
- **On its own.** It runs as a daemon: in a session of its own, a child of no process of the team's, with
  `/` as its folder and only its lock file open. Stopping the server, closing the terminal that ran `up`,
  and a TERM to `up`'s process group all leave it running.
- **When it ends.** Once it has written the record of a stop. On the default server
  (`sessions.tmux_server: default`) the server also serves other sessions, so the watcher ends as well
  when `down` has stopped the team's seats, or else when the server ends. `status` says whether it runs
  (`watcher: running, pid <n>`).
- **Where the record is.** `<state>/watch/stops/<time>.txt`, owner-only, one file per stop: the time the
  watcher saw it, its check interval (how much earlier the stop may have come), the socket, the server's
  pid and start time, how long it ran, the team file, and the class. Every seat's settings deny editing
  `<state>/watch/`, and every seat but the EM reading `stops/`, since a snapshot holds other processes'
  command lines (the owner's decision on [#325](../../../issues/325)): a seat looking into a stop asks the EM for the lines.
- **The process snapshot** ([#325](../../../issues/325)). The record of an `unexpected` stop ends with a
  `processes:` line and one line per process: what was running a moment after the stop. It never says who
  made the call: tmux logs no `kill-server`, and the process that made it is usually gone by then. What is
  left is the script still running and the folder it runs in, which names the seat. The record of when is
  written first and again with the snapshot, so a listing that hangs or fails leaves it whole.
  - **Which processes:** the user's own whose command is `tmux`, `fabrikito` (or `factory.sh`), `test/e2e.sh`
    or `test/live-env.sh` (also when a shell or an interpreter runs it, as for a stand-in script), or whose
    first three arguments after that name the team's socket. The match is on the command and its first
    arguments, never the whole line: every seat's `claude` carries its prompt as one argument, and the
    prompt names tmux, so a match on the whole line would list every seat of every team. Words are split at
    spaces, so a command whose path holds a space is matched by its first word only. A command run through
    `env` is matched past its `NAME=value` words, and those words stay in the line the record gives. Under a
    shell or an interpreter, only words that start with `-` are skipped, so an option's value is taken for the
    command (`bash -o pipefail ./fabrikito` is matched as `pipefail`, and not listed).
  - **Each line:** the pid, the parent pid, the start time in UTC, the working folder (`?` when it cannot be
    read: `/proc/<pid>/cwd` on Linux, `lsof` on macOS), and the command line as `ps` gives it, cut to 300
    characters with `...` after a cut, every value escaped. Never the environment. At most 200 processes,
    then a line saying how many more matched. On macOS, `ps` and `lsof` run in the C locale and print a
    character outside ASCII in their own escaped forms (`é` as `M-CM-)` from `ps`, `\xc3\xa9` from `lsof`),
    so such a path shows in that form, and a socket path holding one is matched by name only.
  - **Its limit:** 5 seconds for the whole snapshot, the working folders included. A listing that takes longer
    is stopped (a KILL to its process group; the watcher does not wait for it to end), and the record says
    `processes: not listed: the process listing did not finish within 5 s`; one that cannot run or fails
    says `processes: not listed: ps could not run or failed`; any other error, `processes: not listed: the
    snapshot failed (<error>)`; with no match, `processes: none of the user's processes matched`. A working
    folder not read in time is `?`. An `expected` stop has no snapshot.
  - **While it is taken** (well under a second on a normal host, 5 seconds at most), the watcher still holds
    its lock, so a `status` or an `up` in that moment does not yet show the stop's notice; the next one does.
- **What each class means.**
  - `expected`: `down` stopped the last of the team's seats, and the server ended with them. The record
    names who ran `down`: a role (from `TEAM_ROLE`), or a shell with no `TEAM_ROLE` (your terminal, or a
    script). A `down` that leaves anything of the team running (a seat, or a leftover session) records
    nothing. `down` writes a mark in `<state>/watch` before its kills, and removes it if it stops part way
    with seats still running. A `down` that ends after its last kill (killed with the seat it runs in, say)
    keeps its mark.
    A mark counts only while the watcher that sees it was running, so an older one never decides a later
    stop.
  - `unexpected`: the server ended without `down`. That covers an orderly end (its last session closed, a
    `kill-server`, a TERM) as well as a kill or a crash. These cannot be told apart, because tmux leaves its
    socket file in each case (seen in tmux 3.4 and 3.8a).
  - The class is evidence, not proof. It rests on `down`'s mark, a file that any process of yours can write,
    a seat's included.
- **What `status` and `up` say.** After an unexpected stop, both print
  `NOTICE the team's tmux server stopped unexpectedly at <time>, without down (record: <path>)` until the
  team is started again. When the server is gone and there is no record, they say which of two causes
  applies: the machine restarted after the server started, or the watcher was not running. After a
  `down`, `status` prints the last stop on one line, without a notice, and `up` prints nothing of it. On the
  default server, which runs on after `down`, that line says so. If the default server ends later, the line
  says that it has since ended. There is no record of that end, since the watcher ended at `down` ([#648](../../../issues/648)).
  An `up` after that `down` that started no watcher (it warns so) makes that line go: the seats it started
  ran unwatched, so a later end of the server is not taken for the `down`'s, and the notice says that the
  watcher was not running.
  Paths are printed escaped, as on every line that names the state folder.
- **What it does not do.** It records and nothing else: it starts and stops nothing, and tells nobody at
  the moment of the stop. It does not say which process stopped the server.

## The memory watcher

The memory watcher is built in steps ([#423](../../../issues/423); the design is
[design-resources.md](design-resources.md), sections 4 and 5). It is not the watcher of the tmux server
above: its name, its session and its files are its own.

- **Where it runs.** In a tmux session of its own on the team's server, `<prefix>-watch`
  (`lib/resources.rb`). `up` starts it at the end, when at least one seat runs and its session does not, so
  it lives as long as the team does. It is not a seat: no `claude`, no prompt, no `TEAM_ROLE`. `say`,
  `view` and `attach` act on roles, so they never reach it, and `check` refuses a role that would take its
  session's name (the role id `watch`, or a `roles.<id>.session` of `<prefix>-watch`).
- **What `status` says.** `memory watcher: running, pid <n> (session <prefix>-watch; ...)`. While a seat of
  the team runs and the session does not, `status` says the memory watcher is missing, and the next `up`
  starts it again. When a `remain-on-exit` kept its session after the watcher ended, or another window opened
  there keeps the session after the watcher's own pane is gone, `status` says it stopped, and the next `up` ends
  that session (with any other window in it) and starts it again. `up` records the watcher's pane id in its
  session's environment (`TEAM_WATCH_PANE`), and that pane is the watcher's only while its process runs the
  watcher's own command: a pane respawned in place, or a record pointed at another pane, reads as stopped too, and
  so does a session whose environment holds the record twice. A session with no record (one started before the
  record) takes the one pane that runs the watcher's command. `down` stops it with the team's last seat; a
  `down` of some seats leaves it running.
- **Its record.** `<state>/resources.log`, outside `<state>/watch`. Each line holds the time, the seat, a
  process id, an executable's name, a size and the action, tab-separated, each field escaped as the message
  log's fields are. Seats' settings deny `Edit` on it, as on the message log.
- **What it does.** It logs its start, each seat's limits in force and the team's (worked out when `up`
  starts it, so they do not change under a running team) and its stop. Every `limits.watch.interval` it
  samples each seat's processes, and tells a seat once when one of its jobs passes 80% of the job limit, or
  the seat passes 80% of its own limit. A job past the job limit is stopped: `TERM`, then `KILL` at the first
  sample at least ten seconds later if it is still there. A seat past its limit, or the team past
  `limits.team.memory`, loses its largest job, one in each sample. A seat whose own processes (its `claude`
  and the chain that starts it) alone pass its limit has nothing stopped: the seat and the EM are told to
  hand off and restart it. In the same way, a team whose seats' own processes alone pass the team's limit
  has no job stopped for it, and the EM is told once. The seat and the EM (the role `em`, when the team has
  it) are told of each stop, with the job's process id, name and size; the same job back again (the same seat,
  the same name at its root and for its largest process, run after the one stopped before has ended) stopped
  within ten minutes gets no new notice, and the log counts it. Two jobs of one program at the same time are
  two jobs: each one's stop is told. A seat's private tmux server (one it started, found by the marker below)
  counts toward the seat, and the team, with everything under it, and is never signalled: when it puts the
  seat past its limit, the seat and the EM are told, once, to stop it with its own `down` or helper. It is
  memory no stop can free, as the seat's own processes are: a seat whose own processes and private servers
  together pass its limit has no job stopped, and the seat and the EM are told once, of both. At the team,
  when seats' private servers are what put it past its limit, or the seats' own processes and those servers
  together pass it, no job is stopped for it, and the EM is told once, of each such seat and its servers.
  Not yet: a job that has detached from its seat is not found.
- **How it signals.** Through one function, which checks each process id just before it signals it: it
  still has the start time it was sampled with (one that exited, or whose id was reused, is logged and
  left), it still belongs to the seat, it is not one of the seat's own processes, neither it nor anything
  under it is a tmux server, and it is this user's; then its start time once more. That last read narrows
  the time in which a process id could be reused and does not close it: a signal takes a process id, and
  macOS has no handle to signal a process through. A job whose process group holds only its own processes is
  signalled as a group, each member checked and the group listed again just before, and such a job any of
  whose members a check refuses is not signalled at all; any other job is signalled process by process, from
  the leaves up, each process that passes the checks signalled and each that fails them left. It signals process ids only, never a tmux session or pane: `down` stays the only way to stop a
  seat.
- **The kill guard, under test.** In a guarded run (`TMUX_GUARD_DIR` in its environment, as `test/e2e.sh`
  and `test/live-env.sh run` set it) the same function refuses any process outside the run: one that is
  neither under the tmux server the watcher runs on nor seen under it, with the same start time, earlier in
  the run, nor detached (its parent `launchd`, or on Linux init or the user's `systemd`) with a marker that
  names the run's state folder. A refusal is logged and written to `TMUX_GUARD_LOG`, which fails the e2e run; a server it cannot
  read refuses every signal. The watcher logs at its start whether the guard is on, and its root.
- **Which processes are a seat's.** Those under the seat's pane, the walk stopping at a tmux server; and a
  private tmux server the seat started, with everything under it, found by its marker once it has detached,
  as a tmux server does (none of it is a job). The chain from the pane's shell
  down to the seat's `claude` (the launch script and the wrapper between them) is the seat's own; each
  other child of one of those, with everything under it, is a job. A seat where no `claude` is found has no
  job. A process is sized by its physical footprint: on macOS what `footprint` reports (RAM, compressed
  memory and swap), read through `libproc`; on Linux its `Pss` plus `SwapPss` from `smaps_rollup`. One it
  cannot read is logged once as not sampled and counts for nothing. A process that is ending, or has ended
  and waits to be reaped, holds no memory and is not logged. On Linux that means every thread of it: a
  process whose main thread has ended while another runs is sized through that other thread.
- **What it reads of the team's server.** It finds the seats by reading the team's tmux server, and acts on
  no session: it runs tmux only as `list-panes` and `show-environment`, always with `-S` the server its
  session runs on, through the server's own executable. A session counts as a seat only when its
  environment is this team's (the state folder, the repository) and its `TEAM_ROLE` is one of the team's
  roles; a session whose environment cannot be read is no seat, and a role that two sessions claim is not
  sampled, and the log says so.
- **Its notices.** They go through `say`, labelled `[from fabrikito]`, and name a job by its process id and
  its executable's name only, escaped on one line and cut to 64 characters, never by its command line.
  `say` takes the label `fabrikito` only from a process on this team's watch session's pane, refusing it,
  with the reason, from anywhere else or when that session cannot be read; no seat can be sent to as
  `fabrikito`. Like every label, it is set by whoever runs `say` ([#29](../../../issues/29)): the check keeps a seat or a script
  from sending as `fabrikito` by mistake, and authenticates nothing. A notice `say` could not deliver is
  logged, and tried again ten minutes later (not at each interval: `say` logs each refused send in
  `messages.log`).
- **The seat marker.** Each seat's launch script exports `FABRIKITO_SEAT=<state folder>:<role>`, where the
  state folder is its real path (the design's section 4, rule 3). The memory watcher reads that one variable,
  and nothing else, of the environment of a process whose parent is `launchd` (or on Linux init or the user's
  `systemd`): to find a seat's private tmux servers, and, under test, for the kill guard. macOS shows another
  process's environment to the same user, but not for its own platform binaries, so a marker on one of those is
  not seen. `up` drops an inherited `FABRIKITO_SEAT` before it starts a server or a seat: it leaves it out of
  the environment of a server it starts, and removes it from the global environment of one that already
  runs. A team started from a seat's shell then carries its own seats' markers, not the starting seat's. A
  server that already ran keeps, in its process environment, the marker of the seat that started it: the
  global environment `up` changes is not that. So if a seat of one team started another team's server by
  hand, the first team's watcher counts that whole server toward the seat, which after the floors above gives
  notices only.

## What a seat is made of

- **A role.** Its prompt is appended to Claude Code's system prompt, so it survives a compaction. It
  holds the shared rules from `roles/common.md`, the role's own prompt and the roster: a table of
  every seat's role id, title and session name.
- **A working directory.** Either a git worktree of its own, `<storage.volume>/<storage.root>/team-<role>`
  by default (`workdir.name` changes the folder name), created detached at the base ref, or an
  existing folder (`workdir.type: project`). See [The team file](team-file.md).
- **A settings file,** passed with `--settings`. It holds the team's and the role's permission rules
  merged (a role can add or tighten a rule, never loosen one), the denies and allows `fabrikito` adds,
  and the hooks below. Its single values, such as `env`, win over the user, project and local
  settings files. Its permission rules do not replace theirs: Claude Code applies the rules of every
  settings file together, deny first, then ask, then allow, so an `allow` in the project's or the
  user's settings still approves a call this file neither denies nor asks on. Managed settings, and,
  depending on the account, installed mods apply above all of them.
  When a seat's permission mode is set and is not `bypassPermissions`, the file also sets
  `disableBypassPermissionsMode`, so the seat cannot be switched into bypass from inside the session.
- **The fabrikito plugin,** loaded with `--plugin-dir` unless `sessions.claude.plugin` is `false`. See
  [The fabrikito plugin](plugin.md).
- **A progress note,** `.state/<team>/notes/<role>.md`, outside the working directory, so it survives
  a restart and a recreated worktree. See [Progress notes](workflow.md#progress-notes).

## The hooks

Every hook is a script in `lib/`, written into the seat's generated settings with its arguments. No
hook is installed into your own settings.

| Hook | Script | When it runs | Which seats |
|---|---|---|---|
| `SessionStart` | `lib/session_start.sh` | At startup, on resume, after `/clear` and after a compaction (no matcher). | Every seat. |
| `PostToolUse` and `PostToolUseFailure`, matcher `SendMessage` | `lib/log_message.sh` | After each `SendMessage` the seat sends, whether it succeeded or failed. | Every seat. |
| `Stop` | `lib/stop_gate.sh` | Each time the seat ends a turn. | Only roles with `gate_on_stop: true`. |
| `SessionStart`, `UserPromptSubmit`, `PostToolUse` and `PostToolUseFailure` (no matcher), `Stop` and `StopFailure`, `Notification` (no matcher), each a group of its own | `lib/turn_state.sh` | At each of those events of the seat's main conversation: a tool call, failed or not, the end of a turn, on an API error too, and a notification, of which only a permission prompt counts. | Every seat. |
| `SessionStart` (no matcher) and `Stop`, each a group of its own | `lib/access_check.sh` | At each session start and each time the seat ends a turn. | Every seat. |
| `PreToolUse`, matcher `SendMessage`; `SessionStart` (no matcher) and `SessionEnd` | `lib/message_tag.sh` | Before each `SendMessage`, it adds the tag line to a message to a teammate, when it can make one, and in a seat the team file sets to auto mode it also allows that send, which auto mode then does not review: the one hook here that approves a call. At each session start it records the seat's messaging address, and at the session's end it removes that record if it is this session's. | Every seat, when `message_check` is not `off` ([Tagged messages](messaging.md#tagged-messages)). |

- **`session_start.sh`** prints the seat's progress note, its branch, its uncommitted files and its
  last 10 commits, and Claude Code adds that to the seat's context. So a seat that restarts, or loses
  detail to a compaction, sees its task and next step again. See
  [Progress notes](workflow.md#progress-notes).
- **`log_message.sh`** appends one line per message to `.state/<team>/messages.log`, in the same
  format `say` uses. It never blocks or changes the message, and it always exits 0. A call it does not
  log leaves a line, with why, in `messages-trace.log` beside the log, and `status` then prints a
  `NOTICE` ([#303](../../../issues/303)). See
  [The message log](messaging.md#the-message-log).
- **`stop_gate.sh`** runs `repo.gate` in the seat's working directory when the seat stops with
  uncommitted changes. If the gate fails, the seat is sent back to work with the failure. See
  [The gate](#the-gate) below.
- **`turn_state.sh`** records the seat's turn state in `.state/<team>/turns/<role>`: working, idle or
  waiting on a person at a permission prompt ([#863](../../../issues/863)), since when, and when the
  main conversation last fired an event. `status` shows it in its TURN column
  ([`status`](commands.md#the-commands)). It prints nothing, always exits 0, and ignores the events of
  subagents ([#315](../../../issues/315)).
- **`access_check.sh`** lists the seat's working folder, and its temp folder when it has one, as the
  seat's own process tree sees it (macOS privacy grants belong to that tree, so `status` cannot test
  this from its own shell), and records the result in `.state/<team>/access/<role>`. `status` and
  `check` print a `NOTICE` for a running seat that could not read one
  ([`status`](commands.md#status), [#213](../../../issues/213)). At a session start it also prints one
  line into the seat's context when a folder cannot be read; at a stop it prints nothing. It always
  exits 0.

Claude Code starts every hook in the seat's folder. When the seat cannot enter that folder (its mode,
or the folder removed), no hook starts, and a hook that cannot start logs nothing: the seat writes no
turn state or access record, and its `SendMessage` sends are not logged (seen on Claude Code 2.1.316;
the pane shows `Stop hook error` with `EACCES` and `posix_spawn`). `status` and `check` therefore also try
to enter each running seat's working and temp folders themselves, and give a notice for one they cannot
([`status`](commands.md#status)).

A user setting of `disableAllHooks: true` switches hooks off, with an exception for gated seats:
see [Progress notes](workflow.md#progress-notes) and [The gate](gate.md). A settings file in a
seat's own folder cannot: each seat's generated settings hold `disableAllHooks: false` unless yours
says otherwise.

## How seats talk

Seats message each other with Claude Code's
[cross-session messaging](https://code.claude.com/docs/en/cross-session-messaging). Because `up`
starts each seat with `-n <session>`, a seat's name is its session name in the roster, and the shared
prompt tells seats to send with `SendMessage` to that name and to check `ListAgents` for who is up.

- **Held messages.** Claude Code decides whether to deliver a message from the two sessions'
  permission modes. Seats in one class (all `bypassPermissions`, or all other modes) get each other's
  messages at once; across classes a message waits for a human to approve it in the receiver's pane.
  `check` warns when a team's seats fall into both classes. See
  [Which messages are held](messaging.md#which-messages-are-held).
- **`say`** is how the owner and scripts reach a seat, and the seats' fallback when `SendMessage`
  cannot reach one. It types the message into the seat's tmux pane, labelled `[from <role>]`, and it
  types only when it sees Claude Code's input box ready for input, so it does not type into a dialog
  or a shell it can see. A dialog that appears in the moment between its checks and its keys is not
  caught. See [`say`](messaging.md#say).
- **The kickoff** is each seat's first message, labelled `[from launcher]`, so it never reads as the
  owner typing. See [The kickoff](messaging.md#the-kickoff).
- **The message log,** `.state/<team>/messages.log`, records every `say` with whether it was
  delivered, and every `SendMessage` a seat sends (through the hook above). Every seat but `em` has a
  `Read` deny on it, an accident guard like the other rules (see [Safety](safety.md)). See
  [The message log](messaging.md#the-message-log).

Session names and `[from …]` labels are claims, not identities. The prompt tells seats to act only on
roster names, which guards against mistakes, not impersonation. See
[How seats talk](messaging.md#how-seats-talk).

## The gate

`repo.gate` is the repository's pass/fail command. A seat with `gate_on_stop: true` runs it through the
`Stop` hook each time it ends a turn with uncommitted changes, and is sent back to work while it
fails, up to a limit. Before new work, the shared prompt tells every seat to cite the base's last
whole gate, run when the base was merged, and to run the gate's quick checks there
(`fabrikito:start-task`), not a whole run of its own. The real check is on the pull request: its
review, and the whole gate the engineering manager runs once on the stack of pull requests it then
merges through `fabrikito:merge-train`
([A pull request in review](workflow.md#a-pull-request-in-review)). See [The gate](gate.md).

## Progress notes

Each seat keeps a short note of its current task, branch, state, next step and what it waits for, and
rewrites it when the task changes state. The `SessionStart` hook shows it back at every start and
after every compaction. A seat may edit only its own note: the generated settings allow its own note
and deny every other seat's. See [Progress notes](workflow.md#progress-notes).

## What the state folder holds

A team's state folder (`.state/<team>/`, or the team file's `state:` folder, or `TEAM_STATE_DIR`) holds
four kinds of file ([#704](../../../issues/704)). The kind says what happens to it when the folder is
carried to another host.

| Kind | Files | On another host |
|---|---|---|
| Written by the seats and the team | `notes/` (the progress notes), `messages.log`, `messages-trace.log` and `say-refusals.log`, `triage/` (the security-triage records), `resume/` (the records `pause` writes, one per worktree seat), and any plans or records the team keeps in the folder | Moves as it is. A seat finds its note there, as after a restart. |
| Made again by `up` | `launch/`, `prompts/`, `settings/` and `mcp/` (rewritten at every start; `mcp/` holds the tool-server file of each seat with a grant, [#242](../../../issues/242)), `started/` (for each seat, the digests of the team file and the prompt files it was started with, which `status` and `check` compare with the files there now, [#331](../../../issues/331)), `setup/` (the mark that a worktree's `repo.copy` and `repo.bootstrap` ran, which names that worktree's real path), `gate/` (the stop gate's count for each session) and `team-file` (the record of the team file that started the folder, [#646](../../../issues/646)) | Need not move. `up` writes them again. A worktree `up` makes is always set up; the mark counts only for a worktree that is already there, and a mark naming a path on the old host matches none here. A `team-file` record naming the team file's path on the old host is no obstacle in the folder that team file names itself (its `state:`, or the default): `check` and `status` do not read it, and `up` records the file's path on this host. In that folder only a `say` or `flush` labelled `live-test` reads it, and that one is refused there anyway. A run that `TEAM_STATE_DIR` points at the folder reads such a record as another team file's, and is refused there until `up` has run once with the team file. |
| About the old seats, left as they are | `say/box-<role>` and `say/paste-<role>` (`say`'s records of a seat's input box that held text, and of a paste not yet submitted) | Leave them out of the copy, or remove them by those names before the first `up`. `up` does not touch them: only a delivered `say` or a `flush` to that seat removes them. A record carried with the folder describes the old host's seat, so `status` can show a NOTICE of a full input box, with a hint to flush it, for the new seat that never held that text. The rest of `say/` is its locks, which need not move. |
| This host's only | `bin/claude-<version>-<os>-<machine>/` (the team's copy of claude), `watch/` (the watcher's records: the tmux server's pid, down's mark), `tmux/` (the socket of the team's own server, and `server.pid`), and the run lock's files when `FABRIKITO_RUN_LOCK` names one in this folder (`<lock>`, `<lock>.holder`, `<lock>.queue/`) | Need not move. A copy of claude from a host of another platform is ignored: each copy names the platform it is for, and `up` makes this host's own. A copy from another host of the same platform is at this host's own path, so `up` checks it as any copy there: it uses it if it is the shared file byte for byte, and otherwise stops with no seat started on it, until it is removed ([Updating Claude Code](updating-claude-code.md)). Leave `bin/` out of the copy. The watcher's and the run lock's records hold this host's id beside each pid, and a record from another host names no process here: `status` and `up` give no notice of another host's server, and a waiting run names no holder from another host. A socket or `server.pid` left in `tmux/` names no server here, as after a crash. |

The default run lock lives in the host's own lock folder, not in the state folder, and never moves. A
host's id is a digest of the machine's own id (macOS's hardware UUID, Linux's `/etc/machine-id`), never
the id itself. A host whose id cannot be read writes records with none, and reads every record as its
own, as before 0.5.0. The machine in a copy's folder name is what `uname -m` says, so a Mac with Apple
silicon that runs fabrikito under Rosetta says `x86_64` and keeps a second copy beside its `arm64` one.

On macOS the folder can also hold `iterm-profile` ([#427](../../../issues/427)): the path of the iTerm2
profile `view` wrote for the team, which a `down` of the whole team removes
([Scrollback](commands.md#scrollback)). It is this host's only, and names a path in this host's home
folder: leave it out of a copy. A `down` that finds a path there that is not this team's profile path
on its own host removes nothing and says so.

## Moving a team to another host

A team can stop on one host and start again on another, a Mac or a Linux host, with the same team file.
You carry the state folder yourself (a shared volume, `rsync`, a copy); fabrikito does not pack it.
Stop the team on the old host with `pause` ([Commands](commands.md#the-commands)) before you start it on the new one: on a shared volume a run lock
held by a process on the old host can still be seen from the new one, and two hosts must never run one
team at once.

The move, end to end:

1. **Handoff, on the old host.** Ask every seat to run the `fabrikito:handoff` skill, for example with
   `./fabrikito say all "..."`, and wait until each has. It commits and pushes the seat's work on its
   branch and rewrites its progress note. The worktrees do not move, so a seat's work reaches the new
   host only on its pushed branch, and its note is all the seat has of its task there.
2. **`pause`, on the old host.** Run it from your own terminal, outside the team's seats: the `down` it
   runs would stop a seat that runs it. `./fabrikito pause` is a dry run that names what is not ready.
   `./fabrikito pause --yes` checks that every seat's note is there and its work is pushed, and that no
   run of the team's holds the run lock, then runs `down` and writes a resume record for each worktree
   seat in `resume/`: its branch, head, base and remote ([Commands](commands.md#the-commands)).
3. **Carry the state folder** to the new host, without `bin/`, `say/box-*` and `say/paste-*`. If those
   two were carried anyway, remove them from your own terminal before the first `up`, not from a seat: every
   seat's settings deny editing `say/` ([#325](../../../issues/325)). With `rsync`, from the old host:

   ```sh
   rsync -a --exclude '/bin/' --exclude '/say/box-*' --exclude '/say/paste-*' \
     <state folder>/ <new host>:<state folder there>/
   ```

   The files the seats and the team wrote move as they are (the table above), and nothing rewrites them:
   the notes and `messages.log` may still name the old host's paths, such as a worktree or a temp folder
   that is not there on the new host. The other host-only files need not move, and `up` ignores them
   where they are.

   The folder holds the message log (`messages.log`, the seats' messages) and, for a team with a triage
   role, the security-triage records (`triage/`). So carry it only to a host the team's own account controls, and over ssh,
   as the `<new host>:` form of the `rsync` line above does. `up` makes it owner-only again on arrival,
   whatever modes it arrived with.
4. **Clone the repository** on the new host, at the path the host file will give as `repo.path`. Clone
   it fresh rather than copy the old checkout. A copied checkout carries its worktree registry
   (`.git/worktrees/`), which still lists the old host's worktrees: `up` stops at a seat that has one
   there (`already has a worktree elsewhere`), and `migrate` has nothing to move (`registered but
   missing`). If you copied the checkout, run `git worktree prune` in it before `up`; fabrikito never
   runs a prune itself.
5. **Write the host file** beside the team file on the new host, `teams/<team>.host.yaml`
   ([The host file](team-file.md#the-host-file)). The team file stays as it is, with the old host's
   paths in it, and the host file gives this host's value for each one that differs. Go through every
   key it may set:
   - `repo.path`, `storage.volume`, `storage.root` and `state`;
   - `sessions.claude.wrapper`;
   - `releases`, the folder of release checkouts on this host ([Pinned releases](pinned-release.md));
   - each seat's `roles.<id>.tmpdir`;
   - each `project` seat's `roles.<id>.workdir.path`: the team file's path is the old host's folder,
     which may be missing on the new host, or be another folder at the same path there;
   - `other_teams`, whose entries name other teams' state folders by their paths on the old host, and
     `limits`, whose sizes may be a share of the old host's memory. Each replaces the team file's whole
     value.

   `./fabrikito check` prints the host file and each value it set.
6. **`up`, on the new host.** `up` writes `launch/`, `settings/` and `prompts/` again with this host's
   paths, makes this host's copy of claude, and resumes each worktree seat from its record when it makes
   the seat's worktree: it fetches the record's branch from `origin`, the base's remote (a base on
   another remote resumes no seat on a branch, since `origin` is the remote whose URL `up` checks), checks
   that the recorded head is in it, and makes the worktree on that branch at the remote tip, with no
   upstream, saying so (and how far the tip is past the recorded head, when it is). Then it removes the
   record. A seat whose record cannot be used safely is not started, and the others are: `up` names the
   record, why, and what to do, and exits 1. A worktree that is already there is left as it is, with a
   notice.
   [Commands](commands.md) (`up`) gives the details. Each seat starts a new conversation and reads its
   progress note, as after `/clear`.

What that leaves where:

- **What moves:** the files the seats and the team write (the table above), and each seat's work, on
  its pushed branch.
- **What is made again:** everything `up` writes, and each seat's worktree, from the repository.
- **What cannot move:** each seat's Claude Code conversation. Claude Code keeps it in its own config
  folder (the project transcripts), not in the state folder, and it does not move: a seat on the new
  host starts a new conversation and resumes from its progress note, as after `/clear`. That note may
  name a path of the old host; the seat's worktree and temp folder on the new host are the ones its
  prompt and its environment give.
- **What to leave out:** `bin/` (each copy is about 310 MB, [Updating Claude Code](updating-claude-code.md),
  and a copy from a host of the same platform can stop a seat from starting, as the table says), and
  `say/box-*` and `say/paste-*` (they describe the old seats' input boxes).

A resume record left for a role the team file no longer has is harmless and can stay.

## The plugin skills

The skills under `plugin/skills/` are procedures for a role, such as assigning an issue
(`fabrikito:assign`), starting a task (`fabrikito:start-task`) or reviewing a pull request
(`fabrikito:review-pr`). A skill is loaded only when it is used, instead of sitting in every prompt.
The rules a skill applies, such as the brief's fields or the review bar, stay in the role prompt,
and the skill points to them. See [The fabrikito plugin](plugin.md). One skill, `fabrikito:knowledge`,
holds checked facts about the tools a team uses instead of a procedure: see [Knowledge pages](knowledge.md).

## What the rules are, and are not

The permission rules in each seat's settings, and the hard rules in the shared prompt, guard against
accidents. They are not a security boundary: every seat runs as the owner's OS user, with the owner's
GitHub credential, and a rule matches command text, so a command written another way gets past it.
The launcher does not turn on Claude Code's sandbox. See [Safety](safety.md).
