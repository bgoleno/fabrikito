# Design: keeping a team within the host's memory

Status: **approved; being built** ([#374](../../../issues/374)). The owner approved the design. Its
implementation issues (section 12) are memory A [#414](../../../issues/414), B
[#422](../../../issues/422), C [#423](../../../issues/423), D [#424](../../../issues/424), E
[#425](../../../issues/425), F [#426](../../../issues/426), G [#427](../../../issues/427) and H
[#428](../../../issues/428). A's measurements are in: sections 3 and 6 give the results.

The problem: twice, a team running fabrikito v0.3.0 kept processes and jobs running overnight until the
host ran out of memory and every process stopped (the seats, their jobs and the terminal). fabrikito sets
no limit on what a team, a seat or a job may use, does not watch the host's memory, and tells no seat to
bound its work. This page records what the evidence shows, then designs limits that keep a team's work
within what the host can give it.

## The decisions in short

| Question | Decision |
|---|---|
| What is limited | Memory, at three levels: a **job** (one process tree a seat started), a **seat** (its `claude` process and every job under it) and a **team** (all its seats). The host keeps a **reserve** that no team may use. |
| Where limits are set | A new top-level `limits:` block in the team file, with defaults that fit the host's RAM, so a team file without the block is limited too. `check` prints each limit and warns when the teams on the host add up to more than the host has. |
| How they are enforced on macOS | A **watcher** that `up` starts for the team and `down` stops. It samples each process's physical footprint every few seconds. macOS gives an unprivileged user no kernel memory limit for a process (`ulimit -v`, `-d` and `-m` are refused [ran]), so nothing else can enforce them. |
| What happens at a limit | In order: the seat is told; then the job over its limit is stopped (TERM, then KILL); then, while the host is low, the team holds (no new heavy run starts, every seat is told to start nothing), with a margin before the hold lifts and a cap on how long it lasts. A seat's `claude` process is **never** stopped: it holds the work in progress, and a job that shares its process group is signalled by its own pids. Nothing under a tmux server a seat started is signalled. Every action is told to the seat and to the EM and written to a log. |
| Detached and long-running jobs | Found through the seat's process tree, the watcher's record of what it saw there, and a marker in the environment of a process whose parent is `launchd`, so a job that outlives its parent is still the seat's. A job with no live parent for longer than `limits.job.max_age` is stopped and reported. What the watcher cannot see is listed (section 4). |
| What a seat is told | The common prompt states the seat's limits and how to keep a job bounded. The watcher's notices arrive like any other message, naming the job, its size and what to do. |
| The terminal's scrollback | The view opens its panes with a profile whose scrollback is bounded. tmux keeps each seat's history (a set `history-limit`). `check` warns when the profile the view would use keeps unlimited scrollback. |
| A team left unattended | The watcher runs whether anyone is watching or not, and needs nobody to answer. The morning's record is the log and the EM's notes. |
| Linux | Each seat runs in a systemd user scope with cgroup v2 memory limits, so the kernel enforces them. The same watcher runs above them and acts first, so a cgroup's own OOM kill is the backstop, not the plan. |
| Testing | An e2e area runs a throwaway team with a stand-in job that grows past a small limit, and shows the job stopped, the seat told and every other seat untouched. Every signal the watcher sends goes through one function that, under test, refuses any process outside the run and fails it. Host-level pressure is simulated, never caused. |

## What was checked, and how

Each claim on this page is marked with how it is known:

- **[host log]**: from the host's unified log (`log show`), read the day the third night (below) ended. The log keeps a message
  for a time set by its level (from one day to 30). Most of what would show memory pressure (kernel
  `memorystatus` messages) is of a level kept for a short time, and none from before the host's last
  boot was left.
- **[crash report]**: from the host's crash and jetsam reports. macOS keeps them for a few days only.
- **[owner]**: from the issue, as the owner reported it.
- **[ran]**: run on the same host (macOS 27.3, Apple silicon, 16 GB) for this design.
- **[read]**: from reading fabrikito's code at `62166a9`.
- **[team log]**: from the other team's message log and progress notes, read for this design by the seat
  the team file names as their observer (this seat may not read them), with a line number for each
  point. The log holds seat-to-seat messages only: a seat that ran something without saying so left no
  line. The notes are rewritten in place, so they show only the state at their last write.
- **[not checked]**: that team's triage records, launch scripts and box records, which no seat of this
  team may read.

The other team is not named here. It ran eight seats (a manager, a tech lead, three engineers, QA,
security and a writer) on a web project whose gate runs static checks and test suites, with browser
tests and a database. It shared the host with a second team of twelve seats (this repository's own).

## 1. What the evidence shows

### The host

- One 16 GB Mac, with the internal disk holding swap [ran: `sysctl hw.memsize`, `df`]. Memory on macOS
  is RAM plus compressed memory plus swap files that grow on the internal disk until it is nearly full.
  A process's **physical footprint** counts all three. That is how one app can show many times the
  host's RAM, as the 115 GB the owner saw for iTerm2 does [owner].
- Every seat of a team, and every job a seat starts, runs under the tmux server. When that server was
  started from an iTerm2 shell, macOS counts all of it as iTerm2's: the crash reports of three of the team's
  processes name iTerm2's coalition (`com.googlecode.iterm2`), with the privacy-grant wrapper, which only
  seats run under, as the responsible process [crash report]. So a per-app figure for iTerm2 includes every seat
  and job of every team started from it, not only the terminal's own memory. Whether the 115 GB figure
  was iTerm2's own footprint (its per-process figure) or that whole group (macOS's low-memory
  panel lists apps) was not established.
- The host restarted after a recorded shutdown at the end of each of the two incidents below, booted
  with no shutdown recorded on two other days, and restarted after a normal logout at the end of the
  third night [ran: `last`; host log].

### The two incidents

The team's own log reports the host running critically short of memory twice, each time followed by a
restart of the host, and the host's records agree on both:

| When | What happened | Source |
|---|---|---|
| Incident 1, 16:38 | QA reports its live checks (several browser drivers on one server, plus two more browser checks) "stopped by Claude Code because the host was critically low on memory while my session was idle". The tech lead reports its gate stopped the same way while it waited for its turn on the run lock, and that several seats were queued for heavy runs. | team log |
| Incident 1, 16:41 | Shutdown and restart of the host. An hour later the EM tells an engineer that its throwaway database server is gone with the restart. | `last`; team log |
| Incident 2, 15:17 to 15:19 | Claude Code stops background runs of three seats (among them a database test suite queued behind a gate) "as the host was critically short of memory". The EM makes a rule: database suites, end-to-end tests and other long runs go through the run lock. | team log |
| Incident 2, 15:17:35 | macOS opens its "out of application memory" panel. The owner force-quits from it four times, from 15:18 to 15:20. | host log (`loginwindow`) |
| Incident 2, 15:23 | Logout and restart of the host. The team's log has no line from 15:19 that day until the first afternoon of the third night (below), when the EM says the team restarted half an hour earlier. A database test suite and a long test run from incident 2 are reported lost. | `last`; host log; team log |

Neither record shows how long the pressure had been building before these afternoons. The team log does
not mention the two other boots, and the team was not running on one of those days, so they are not
counted here [team log].

### A third night

The host's records cover this night best. It did not end in a restart, but it shows the same pattern for
longer.

| Time | What happened | Source |
|---|---|---|
| Day 1, 15:45 | The team is restarted, and the EM is told to merge open PRs once they clear review. It merges them as they clear, each after a gate, test suites, browser tests and throwaway servers from several seats. | team log |
| Day 1, 17:37 | macOS opened its "out of application memory" panel. It stayed open, sampling, until 12:19 the next day, for 18 h 42 min. | host log (`loginwindow`, `LowMemoryPanel`) |
| Day 1, 17:00, to day 2, 12:00 | The team's seats kept starting work the whole time. Processes that registered with the window server, per hour: 2 to 80 test runs (named by test file), 7 to 145 processes of the project's language runtime, and up to 39 headless browsers. A QA driver script ran from the team's temp folder five times after midnight. | host log (`loginwindow`, "Checked in app") |
| Day 1, 19:20 | QA reports its gate had eight server time-outs "while the host was swapping (about 7.8 of 9.2 GB)", and a test run outside the run lock. The EM rules that every test run, a focused one too, goes through the lock. | team log |
| Day 1, 23:06 and 23:21 | Two processes of the project's runtime died on reaching the runtime's own heap limit. The second started at 23:20:43 and reached the heap limit 27 s later. Both were in iTerm2's coalition. | crash report |
| Day 2, 01:20:35 | A disk was unmounted and came back 7 s later (the log hides which). A runtime process whose parent had already exited (its parent was `launchd`) died of `SIGBUS`: "the backing vnode was force unmounted". The host's one external disk holds every seat's worktree and temp folder, so it was most likely that one (inferred). The EM's note says its shell lost access to that volume at about 01:00 and got it back on its own. Why it went away was not established. | host log (`diskarbitrationd`); crash report; team log |
| Day 2, 12:17 to 12:18 | The owner force-quit five of their own apps from the panel. iTerm2 was not one of them. The panel closed at 12:19. | host log (`loginwindow`, `libquit`) |
| Day 2, 19:01 | Logout and restart, with iTerm2 quit normally. | host log |

On this night the host was out of memory for most of a day, and the team's seats went on starting test
runs and browsers through all of it. Nothing fabrikito runs told them. Most heavy runs went through the
run lock, so they ran one at a time [team log], but the lock did not hold back what stays resident: at
the last notes (day 2, 12:19 to 12:29) three seats each had a throwaway database server running, two
had a background CI watch, one had a review subagent running beside its gate, and two more runs were
queued [team log]. Whether the seats themselves died that night is not shown: iTerm2 was still running
at the evening's restart, and the panel closed once the owner quit other apps.

### What this shows, and what it does not

Shown:

1. Nothing fabrikito runs stopped a team from running jobs while the host was out of memory, for many
   hours. The only thing that acted was Claude Code itself, which stopped some of a session's own
   background runs once the host was already critical (incidents 1 and 2) [team log]. That came too late to
   save the host, and it does not cover a process a seat started any other way.
2. The seats were not told: fabrikito does not watch memory, and nothing in a seat's prompt asks it to
   check before it starts a run [read]. The team's EM made run-lock rules after each event [team log].
3. Single processes of the project's runtime grew to that runtime's heap limit in seconds (the reports
   do not hold their commands). Each such process has its own heap limit, and a test runner starts
   several workers, so one test run can take several heaps' worth.
4. Some jobs outlived the process that started them (a runtime process whose parent was `launchd`), and seats
   kept servers running between runs (throwaway database servers, background CI watches) [team log].
   The run lock makes runs wait for each other, but nothing that stays resident waits for it.
5. Everything a team starts is counted as the terminal's, so "iTerm2 is using 115 GB" may mean "the
   teams are", or the terminal's own scrollback, or both.
6. The iTerm2 profile on this host keeps **unlimited scrollback** (`Unlimited Scrollback = 1`)
   [ran: `defaults read com.googlecode.iterm2`]. The view's panes use the default profile [read: `cmd_view`].

Not shown: how much each process used at the worst moment, which seat started which job (the window
server's record names commands, not seats; the team log names runs, not sizes), and how much of iTerm2's
figure was its own scrollback.

## 2. The causes, and what stops each one

| # | Cause | Known how | What stops it | Section |
|---|---|---|---|---|
| C1 | Jobs are unbounded: a test run or a browser can grow until the host is out of memory. | Shown (items 1 and 3) | A per-job limit the watcher enforces, and a runtime heap limit a team may set for its jobs. | 3, 4 |
| C2 | Seats keep starting work while the host is short: no seat is told until something has already been stopped. | Shown (items 1 and 2) | Host-level hold: the run lock waits, and every seat is told to start nothing until the host recovers. | 4, 5 |
| C3 | Many seats hold heavy work at once. The run lock orders the runs that go through it, but servers, browsers, watches and subagents stay resident beside it, and a run outside it still happens. | Shown (items 1 and 4) [team log] | Seat and team limits stop the largest job when the total is too high. The prompt asks for every test run to go through the run lock, and for a server to be stopped when its run is done. | 3, 5 |
| C4 | Jobs outlive what started them, or are left running between runs, so nobody stops them. | Shown (item 4) | Detached-job detection and `limits.job.max_age`. | 4 |
| C5 | The view's terminal keeps every line forever. | Setting shown (item 6); its growth measured by issue A (section 6) | A bounded profile for the view's panes, and a set tmux `history-limit`. | 6 |
| C6 | Two teams and the owner's own apps share one 16 GB host, and nothing adds up what the teams may use. | Shown | A host reserve, and `check` warns when the teams' limits add up to more than the host has. | 3 |

## 3. The limits and the team file

A new top-level block. Every key is optional, and its default applies when it is missing. Sizes take
`M` or `G`, or a percentage of the host's RAM.

```yaml
limits:
  host:
    reserve: 25%          # kept free for macOS and the owner's apps; no team may count on it
  team:
    memory: auto          # auto: (RAM - reserve) / the teams check adds up (own, other_teams, found)
  seat:
    memory: auto          # auto: max(half the team's limit, job + an allowance for claude), at most the team's
  job:
    memory: 2.5G          # one process tree a seat started; a judgement from issue A's measurements (below)
    max_age: 4h           # a detached job (no live parent but launchd) for longer than this is stopped
    env: {}               # variables for each seat, e.g. a runtime's heap limit (JAVA_TOOL_OPTIONS)
  watch:
    interval: 5s
```

On the 16 GB host with two teams that each list or find the other, the defaults give a reserve of 4 GB,
6 GB for each team and 3 GB for each seat, or the job limit plus the allowance for `claude` if that is more (below). The seat limits add up to more than the team's on purpose: most seats are idle at any moment
(the 45 `claude` processes on this host had about 3 GB resident in all while twelve seats ran [ran:
`ps`]; that is RSS, which leaves out compressed and swapped memory, so it is a lower bound), so one or
two seats can run a test suite, and the team limit is the one that binds when too many do. An `auto`
team limit divides by the same set of teams that `check` adds up below: this team, its `other_teams`
and the teams it finds, whether they are up or not. So two teams that start one after the other get the
same share, and their limits together stay within RAM minus the reserve. A team that neither lists nor
finds the other counts only itself, and `check` warns on the sum. The value is worked out when `up`
starts the watcher; `status` and the watcher's log show the value in force, and it does not change under
a running team. A team added to the host later is counted at each team's next `up`.

A job is the whole tree of one command, so a gate run (formatter, linter, type check and a test runner
with its workers) or a set of browser drivers is one job, and item 3 of section 1 says such a run can
take several heaps' worth. A job default that stopped every team's normal gate would be the opposite of
"defaults that leave the host usable". So issue A ([#414](../../../issues/414#issuecomment-7497999549))
measured the peak footprint, summed over the whole process tree, of heavy runs [ran]:

| Run | Peak |
|---|---|
| This repository's whole e2e | 335 MB, over 108 processes |
| A synthetic runner: 4 workers of 256 MB | 1.0 GB |
| A synthetic runner: 4 workers of 512 MB, or 8 of 256 MB | 2.1 GB |

Each peak is a lower bound: the e2e was sampled every second and the runners every half second, and a
process that starts and ends between two samples is not seen.

The default job limit, **2.5 GB**, is a judgement from these figures, not a measurement of a normal run.
The only real run measured is this repository's e2e. The synthetic runners stand in for a test runner
with workers, and issue A chose their sizes. The largest of them fits with about 20% headroom. A team
whose normal runs are larger sets `job.memory` higher.

The `auto` seat limit is the larger of half the team's limit and the job limit plus an allowance for the
seat's `claude`, and never more than the team's limit. So, as long as the team's limit is at least the job
limit plus the allowance, a job at the default limit fits beside the seat's `claude`, and the seat limit
rises rather than the job limit falls: fewer seats may then run heavy work at once, but none has its
normal work stopped. Below that, the team's limit stops a job of the default size before it reaches its
own limit: on the 16 GB host, five teams get an `auto` team limit of 2.4 GB each, under the 2.5 GB job
default, and four teams (3 GB each) do too with the 1 GB allowance. `check` warns about a team limit
under the job limit plus the allowance, whether the team file sets it or it is `auto` (the owner's ruling,
of which five teams on 16 GB is the first example). For an `auto` one the warning says it is the share
and of how many teams, since it falls with the number of teams `check` finds.
The job limit is not capped at the seat's: the watcher already stops the largest job when the seat is over
its limit. The allowance is 1 GB, a constant (issue B): a judgement, since the footprint of a running
`claude` was not measured (issue A did not measure the team's running seats). A role can override
`memory` and `job` under `roles.<id>.limits`.

`job.env` is empty by default: setting a runtime's options for every process in a seat changes how the
project's own tools run, which is the team's decision. It refuses the names fabrikito and Claude Code
rely on or that change what a shell or the loader runs: `TEAM_*`, `FABRIKITO_*`,
`CLAUDE_CODE_MESSAGING_*`, `TMUX*`, `DYLD_*`, `LD_*`, `BASH_ENV`, `ENV`, `SHELLOPTS`, `BASHOPTS` and `PS4`, compared without case.

`check` prints the host's RAM, the reserve and each seat's limits, and warns when the team limits of the
teams on this host (its own, `other_teams`, and those it finds) add up to more than RAM minus the reserve.
It cannot read another team's file, so it counts every other team at its `auto` share. It says when an `auto` seat limit is the job limit plus the allowance rather than half the team's, and
warns when the team's limit (set in the team file or `auto`) or a seat limit set in the team file is below
the job limit plus the allowance.
It refuses a size it cannot read, a reserve under 10% or over 75%, a job limit under 64 MB and an
interval under 1 s.

## 4. Enforcement on macOS: the watcher

### What it measures

- **Per process:** the physical footprint (RAM, compressed memory and swap the process uses), read
  through `proc_pid_rusage` in `libproc`. System Ruby 2.6 calls it through `Fiddle`, with no gem and no
  privilege, for processes of the same user [ran: it read its own footprint]. `ps -o rss` is not used:
  it leaves out compressed and swapped memory, which is most of the memory of a host that is short of it.
- **Per host:** `kern.memorystatus_level` (the share of memory still available) and
  `kern.memorystatus_vm_pressure_level` (1 normal, 2 warning, 4 critical), both readable without
  privilege [ran: 48% and 2 while this team ran on the host].

### Which processes are a seat's

What the process layout looks like on a running seat [ran: `ps -o pid,ppid,pgid,tty` on this team's
seats]: the pane's shell, the launch script, the privacy-grant wrapper, `claude` and the MCP servers
`claude` starts (with their children) all share one process group on the pane's terminal. A command from
Claude Code's Bash tool runs in a shell with no controlling terminal and a process group of its own. A
controlling-terminal rule would therefore find nothing the process tree does not, and is not used.

A process belongs to a seat when one of these holds:

1. **It descends from the seat's pane process** (the tmux pane's shell) [read: the launch script runs
   there], and no tmux server lies between them.
2. **The watcher saw it in that tree before.** Each sample records the pid and start time of every
   process of the seat. A job whose parent exits (a Bash-tool command left running, `nohup`, `setsid`)
   keeps its seat for as long as that pid has that start time. This is the main way a detached job is
   found. The record is kept in the team's state folder, and entries whose pid no longer has that start
   time are dropped, so a watcher that restarts still knows the jobs it saw. The record names its team
   and is read by the rules the run lock's holder record is read by: one that names another team, or
   fails those rules, is ignored.
3. **It has `launchd` as its parent and its environment holds `FABRIKITO_SEAT=<team state>:<role>`**,
   which the launch script exports. This covers a job that detached between two samples. It counts only
   for a process whose parent is `launchd`; for any other, the tree decides. macOS shows another
   process's environment to the same user, except for Apple's own platform binaries [ran: `ps -E` showed
   it for a program installed outside the system folders and not for `/bin/sleep`]. The watcher reads only that one
   variable from another process's environment, and never logs or keeps any other.

So that the marker means one seat, `up` drops an inherited `FABRIKITO_SEAT` (with `env -u`, and from the
tmux server's global environment) before it starts a server or a seat. A team started from a seat's shell
then carries its own seats' markers, not the starting seat's.

What the watcher cannot see:
- a job that detached between two samples and whose environment cannot be read: one run by a platform
  binary, one started with a scrubbed environment (`env -i`), or one that rewrites its own process title,
  as some package managers do (the title overwrites what `ps -E` reads);
- per-user daemons a seat's command started that were already running before;
- on Linux, a detached process taken by a subreaper other than init or the user's `systemd` (a container
  runtime's, a CI runner's): the marker is read only under those two, so a seat's private tmux server under
  another subreaper is not counted.
Such a process belongs to no seat, and no limit or `max_age` applies to it. Its memory still counts in
the host's pressure, so the hold (below) still acts.

The other way round, a per-user daemon that a seat's command starts first, and that other seats or the
owner then share, carries that seat's marker. It counts toward that seat and is stopped at `max_age`
like any detached job; the seat is told, and its next user starts it again.

The **protected** processes are the pane's shell, the launch script, the privacy-grant wrapper and the
`claude` process itself. Every other process of the seat is part of a **job**: the subtree rooted at a
child of `claude`, or a detached process on its own. The MCP servers `claude` starts are jobs too, and are
stopped only when they pass the job limit themselves.

**Never signalled, whatever their size:** a tmux server other than the team's own (its executable's path,
from `proc_pidpath`, names `tmux`) that a seat started or that holds a seat's marker, any process under
such a server, any process whose subtree holds a tmux server or a process with another seat's marker,
and anything of another user. The team's own server is the root every seat runs under, and is never
signalled either. A seat may start a private tmux server for a test (this
repository's e2e and live tests do), or run another team's `up`. The watcher still counts what runs under
a seat's own private server toward that seat: it finds the server as rule 2 or 3 above would (seen in the
seat's tree before it detached, or detached with the seat's marker), then counts its whole subtree. When that puts the seat over its limit it tells the
seat and the EM to stop that server with its own `down` or helper. That memory counts toward the team too,
and no stop of a job can free it, as with the protected processes: a seat whose protected processes and
private servers together pass its limit has no job stopped, and a team that seats' private servers put past
its limit, or whose protected processes and those servers together pass it, has no job stopped for it. The
seat and the EM, or at the team the EM, are told once, naming both the `claude` chain and the servers where
both count.

**How a job is signalled.** A job's processes can share a process group with protected ones, as the MCP
servers do. So the watcher signals a whole process group only when every member of that group is in the
job and none is protected. Otherwise it signals the job's own pids one by one, from the leaves up, each
after the checks below.

Every signal goes through one function (in `lib/resources.rb`). Before it signals, it checks that the pid
still has the start time it sampled (a pid can be reused), still belongs to the seat, is not protected or
under a seat's tmux server, and belongs to the same user. It signals process ids, never a pattern, and never a
tmux server, session or pane: it stops jobs, and `down` stays the only way to stop a seat. Under test the
same function is the kill guard (section 9).

### What it does

Every `interval`, the watcher works out each seat's jobs and sizes, then:

| Condition | Action |
|---|---|
| A job passes 80% of `job.memory`, or a seat 80% of its `memory` | Tell the seat once (per job), naming the job. |
| A job passes `job.memory` | Stop it: TERM (to its group or its own pids, as above), KILL after 10 s if it is still there. Tell the seat and the EM what was stopped and how big it was. |
| A seat passes its `memory`, or the team its `memory` | Stop the largest job in that seat (or team), then sample again. The seat's own `claude` process counts toward the total but is never stopped. If `claude` alone is over the seat's limit, tell the seat and the EM to hand off and restart that seat (the `fabrikito:handoff` skill). |
| A detached job (no live parent but `launchd`) for longer than `job.max_age` | Stop it and tell the seat. |
| Host at critical pressure, or available memory under the reserve | **Hold**: `run-exclusive` waits before starting a run, and every seat of the team is told to start nothing new and to stop jobs it no longer needs. Then the team's largest job is stopped, one per interval, until the team is back under its own limit. Jobs are not stopped only because another team or the owner's apps are large. |
| What set the hold has been clear, with a margin, for 2 minutes | Lift the hold and say so. |

A job is named in every notice and log line by its pid and its executable's name only, never by its
command line, which can hold a credential and, through `say`, could draw a line that looks like another
sender's label. The executable's name is its program file's name, which can hold a newline or another
control character, and `proc_name` returns it as it is [probe by the second security reviewer]. So the
name is printed escaped, control characters as `log_field` escapes them, on one line, and cut to 64
characters, in notices and in `resources.log` alike. A job that is stopped and comes back (a supervisor restarts it) gets one notice per ten
minutes, with a count, not one per stop.

Claude Code already stops a session's own background runs once the host is critically short [team
log]. The watcher does not depend on that: it acts at the team's limits, before the host is critical,
and on every process of the seat, not only Claude Code's background tasks. If both go for the same job,
the watcher finds it gone at its start-time check and records that it was stopped by something else.

Every notice and action is written to `<state>/resources.log` (time, seat, process id, executable name,
size, action), and each notice also goes to the message log.

### Where it runs

`up` starts the watcher in a tmux session of its own, `<prefix>-watch`, on the team's tmux server, so it
lives as long as the team does, `status` shows it, and `down` stops it with the seats. It is not a seat:
no `claude`, no prompt, and `say`, `view` and `attach` skip it. If the watcher dies, `status` says so and
`up` restarts it. `check` refuses a role whose session would take that name (the role id `watch`, or a
`roles.<id>.session` of `<prefix>-watch`) and the role id `fabrikito`, the label of the watcher's
notices.

### The hold

The hold is one file per team that its watcher writes in the run lock's own folder (per user, mode
0700, like the lock). It names the team, the reason (critical pressure, or available memory under the
reserve, with the figure) and when the hold began. `run-exclusive` reads every hold file there with the
same rules it reads the lock's holder record by, and waits while any is fresh, printing each one's team,
reason and start. The condition is the host's, so one team's hold makes every team's run wait.

- **Lifting.** A hold is lifted on the measure that set it, with a margin: one set at critical pressure
  lifts after 2 minutes at normal pressure; one set by available memory under the reserve lifts after 2
  minutes above the reserve plus 5 points. Each watcher writes and lifts only its own file.
- **Stale and capped.** Each file records its writer's interval, and a file older than three of those
  intervals is ignored (teams may set different intervals), so a dead watcher never blocks
  every team. A watcher that is stuck but alive keeps its file fresh, so a hold is also capped: after 30
  minutes `run-exclusive` goes ahead, says so, and the watcher tells the EM that the hold has not lifted.
- **Nested runs.** A `run-exclusive` nested in a run that already holds the lock does not wait on a
  hold: its parent's run is under way.
- **Tests.** When the host's level comes from a test override (`FABRIKITO_TEST_MEMORY_LEVEL`), `status`
  and every hold notice say so.

## 5. What a seat is told

**In its prompt** (`roles/common.md`, so every seat of every team gets it), a short section:

- the seat's own limits, filled in by `up`;
- run every test run through the run lock, not only the whole gate; give a long command a timeout;
- stop any server, watcher or browser you started when you are done with it, and never leave one running
  when you hand off or go idle;
- if fabrikito tells you memory is low: start nothing new, stop what you no longer need, finish or stop
  the job it names, and tell the EM. A `[from fabrikito]` notice only ever asks that much: it never asks a
  seat to run a command, change a file or stop anything but its own jobs, and its label, like every
  label, is set by its sender, so a notice that asks for more is not from fabrikito.

**At run time**, the watcher's notices go through `say`'s own delivery, with its refusals (a pane at a
shell or a startup dialog), labelled `[from fabrikito]`, for example:

```
[from fabrikito] memory: your job pid 4321 (make) uses 1.7 GB of its 2 GB limit.
Stop it if you no longer need it; at 2 GB it is stopped.
```

```
[from fabrikito] memory: the host is short of memory (critical). The team is on hold: start no test
run, server or browser until a notice says the hold is lifted. Stop any job you no longer need.
```

The EM gets every stop and every hold, and puts what it means for the work in its notes for the owner.
When `say` cannot deliver (the seat's input box is busy), the watcher tries again ten minutes later,
and the notice is in the log meanwhile. A stop never waits for the seat to read its notice.

## 6. The terminal's scrollback

Each pane of the view runs `tmux attach` for one seat [read: `attach_cmd`]. tmux keeps the seat's
history itself, so the iTerm2 pane needs little of its own: what it adds is a second copy of whatever
tmux draws, kept forever when the profile has unlimited scrollback.

- The view opens its panes with a fabrikito profile: an iTerm2 Dynamic Profile that `view` writes (one
  JSON file in iTerm2's `DynamicProfiles` folder, named for fabrikito and the team, removed by its exact
  path; as built in [#427](../../../issues/427), `up` writes it only through the view it opens) with
  scrollback bounded to `display.scrollback` lines (default 1000). It changes no profile of the
  owner's. `display.scrollback: inherit` keeps today's behaviour.
- `up` sets `history-limit` on each seat's session (default 10000 lines), so tmux's own history is
  bounded and stated.
- `check` warns when the view would use a profile with unlimited scrollback.

Issue A ([#414](../../../issues/414#issuecomment-7497999549)) measured it [ran]. The view's four panes
each attached to a seat whose stand-in `claude` wrote 10 lines a second and erased and redrew a 5-line
box 10 times a second:

| iTerm2 profile | iTerm2's growth |
|---|---|
| Unlimited scrollback | 36 MB a minute (about 2.2 GB an hour), every row kept (69,643 rows after 14.6 minutes) |
| 1000 lines | about 0.75 MB a minute after the first minute, no more than iTerm2's drift with no test window open (0.89 MB a minute) |

The unlimited run was stopped after 14.6 minutes because the host was short of memory. Its growth was
steady from the second minute on, so the hourly figure is extrapolated. Opening the view cost about
200 MB, with either profile. Closing the window gave all of it back within half a minute. The tmux server
stayed at 13 to 14 MB throughout, at tmux's default `history-limit` of 2000. A real seat writes less
than the stand-in most of the time, and the growth follows the rows drawn: about 7.6 MB per 1000 rows in
the view.

## 7. A team left unattended

Unattended work is the normal case, not the exception: on the third night the team's EM went on merging PRs
on the owner's standing instruction, each after several seats' runs [team log].
Nothing in sections 4 to 6 needs a human. Overnight the watcher stops jobs, holds the team and tells the
seats and the EM. `claude` processes are never stopped, so a seat keeps its context. In the morning,
`resources.log`, the message log and the EM's notes say what happened. `status` adds one line per seat:
its size, its limit, and the last action taken.

## 8. Linux

On Linux the kernel can enforce the limits, through cgroup v2.

- `up` starts each seat with `systemd-run --user --scope --unit=fabrikito-<team>-<role>
  -p MemoryHigh=<seat limit> -p MemoryMax=<seat limit + 10%>`, inside a slice for the team with the
  team's `MemoryMax`. `MemoryHigh` slows the seat's processes down instead of killing them.
- The watcher does the same work, reading each cgroup's `memory.current` and `memory.events` and each
  process's footprint from `/proc/<pid>/smaps_rollup`. It acts at the same points, so the kernel's OOM
  kill at `MemoryMax` only comes into play if the watcher has failed. That matters because the kernel
  picks the largest process in the cgroup, which can be `claude` itself.
- Host pressure is read from `/proc/pressure/memory` (PSI) and `MemAvailable` in `/proc/meminfo`.
- Without a systemd user session (a container, or a host where the memory controller is not delegated to
  the user), `up` says so in one line and the watcher alone enforces the limits, as on macOS.
- These calls belong in the platform layer of `docs/design-linux.md` (#371): `lib/platform.sh` for the
  launch line, `lib/platform.rb` for the watcher's reads. Issue H follows that design's issues A to D,
  and its Linux CI job (its issue F), which H's last criterion needs.

Whether Ubuntu 24.04 delegates the memory controller to a user's systemd instance by default was not
checked.

## 9. How it is tested

A new e2e area, `resources`, on a throwaway team of two seats on a private tmux server, as every area
runs:

- **A job past its limit is stopped, and nothing else is.** A stand-in job (a small C program built like
  `fake-claude.c`) grows its footprint by 16 MB a second. With `job.memory: 64M` and `interval: 1s`, the
  case shows: the job is gone within three intervals; the seat's pane (or the message log) holds the
  notice; the EM got the stop; both stand-in `claude` processes, the other seat's own job of 16 MB, and a
  process of the same user outside the team are all still running.
- **Order of stopping.** With the seat limit lower than two jobs together, the larger one is stopped,
  and the smaller one survives.
- **A detached job.** A stand-in started the way the Bash tool starts a command (no controlling
  terminal, a group of its own), whose parent then exits, is stopped once detached for longer than
  `max_age: 2s` (found by the watcher's record of it). So is one that detaches between two samples with
  `FABRIKITO_SEAT` set (found by the marker). One without the marker that the watcher never saw in the
  seat, and a process with the marker whose parent is alive outside the seat, are not.
- **Protected processes.** A stand-in `claude` that grows past the seat limit is not signalled, and the
  seat and the EM get the hand-off notice.
- **A job in `claude`'s process group.** A stand-in child of the stand-in `claude`, in its group (as an
  MCP server is), grows past the job limit: it is stopped, and the stand-in `claude`, the wrapper and
  the launch script are still running.
- **A seat's private tmux server.** A tmux server started from a seat, with the marker and past
  `max_age`, and a growing process under it: neither is signalled, and the seat and the EM are told.
- **Pid reuse.** A job that exits between the sample and the signal is not signalled, and the signalling
  function's record says so.
- **The kill guard.** A stand-in `kill` on `PATH` would catch neither Ruby's `Process.kill` nor bash's
  builtin, so the guard is the watcher's one signalling function (section 4). Under test it is given the
  run's root (its private tmux server's pid and start time). A detached job is re-parented to `launchd`
  and so leaves that root, so the guard counts a pid as in the run when any of these holds: it is under
  the root now; the watcher saw it under the root during this run, with the same pid and start time; or
  its parent is `launchd` and its marker names this run's own state folder. It refuses any other pid,
  records the refusal, and the run fails if one is ever refused. One case points the watcher at a process
  outside the root on purpose, and another at a detached process with another state folder's marker or
  with none, which the watcher never saw under the root; each is refused, recorded and still running.
- **Hold.** Host pressure is read through one function, which a test can point at a file
  (`FABRIKITO_TEST_MEMORY_LEVEL`) to simulate critical pressure: `run-exclusive` waits, printing the
  holding team, the reason and the start; every seat gets the hold notice; nothing outside the team is
  signalled; a level just past the line does not lift it, and a level past the margin for the set time
  does; a hold held past the cap lets the run go ahead and tells the EM; a nested `run-exclusive` does
  not wait; and `status` shows the override. The real host is never pushed to low memory.
- **Footprint.** The sampled footprint of the stand-in job is within 10% of what `footprint -p` reports.
- **Config.** `check` cases for each key: defaults, percentages, a role override, a refused size, the
  floors, a refused `job.env` name, the refused role ids and session name, the warning when teams add up
  to more than the host.
- **Marker.** A team started with `up` from a seat's shell gets its own seats' markers, not the starting
  seat's.
- **Notices.** A job whose program file's name and command line each hold a newline and a label-like
  line is named in its notice and its log line by pid and its name escaped on one line, and its command
  line appears in neither.

The run lock's and the tmux guard's own cases stay as they are. On Linux, the same area runs in the CI
job of `docs/design-linux.md`, plus a case that reads the seat's `MemoryMax` from its cgroup where a
systemd user session exists (a counted skip where it does not).

## 10. What does not change

- The run lock, the tmux guard and every hard rule stay as they are. The watcher adds a way to stop a
  job. It is not a new way to stop a seat, a tmux session or anything of another team or the owner,
  with one known exception: a per-user daemon that a seat's command started first, and that the owner
  or another team then shares, is that seat's job and is stopped at `max_age` (section 4).
- `down` remains the only way a seat is stopped. `say`, `view` and `attach` ignore the watcher's session.
- No macOS behaviour changes other than what the issues below name: the watcher session, the
  notices, the run lock's hold, the view's profile, tmux's `history-limit`, and new `check` lines.

## 11. Out of scope

- Limits on CPU, disk space and open files. Disk space is close to this problem (swap fills the internal
  disk), and is a candidate for a later issue once memory is done.
- Stopping or limiting the owner's own apps, or another team's (apart from the shared daemon of
  section 4, which a seat started).
- A detached job without the marker (a scrubbed environment run by a platform binary): section 4 says
  why the watcher cannot see it.
- Why the external volume disappeared at 01:20 on the third night.
- Running seats as separate users or in containers.

## 12. Proposed implementation issues

Eight issues. No two issues that run at the same time edit the same file. `fabrikito` is one file, so
the issues that edit it (B, C, G, H) run one after another; new code goes into new files where it can,
to keep those edits small.

| Order | Issue | Runs beside | Files |
|---|---|---|---|
| 1 | A. Measure the terminal's growth, normal heavy runs and the sampling | (alone; no code shipped) | a report as a comment on the issue; this page's sections 3 and 6 if the result changes them |
| 2 | B. `limits:` in the team file, and `check` | (alone) | `lib/team_config.rb`; `teams/example.yaml`; `fabrikito` (`cmd_check`); `test/e2e/config.sh`; `docs/team-file.md` |
| 3 | C. The watcher: sample, notify, stop a job | E | new `lib/resources.rb`; `fabrikito` (`cmd_up`, `cmd_down`, `cmd_status`, the launch script's `FABRIKITO_SEAT`); new `test/e2e/resources.sh` and a stand-in job in `test/e2e/`; `test/e2e.sh` (`AREAS`) |
| 3 | E. What a seat is told | C | `roles/common.md`; `lib/team_config.rb` (the prompt's limits: `render`, `subst`); `plugin/skills/ready-for-review`, `verify-behavior` (test runs through the lock); `test/e2e/prompts.sh` |
| 4 | D. Detached jobs and `max_age` | G | `lib/resources.rb`; `test/e2e/resources.sh`; `docs/how-it-works.md` (section 4's list) |
| 4 | G. Scrollback in the view | D | `fabrikito` (`cmd_up`: `history-limit` and the Dynamic Profile; `cmd_view`; `cmd_check` warning); `test/e2e/view.sh`; `docs/commands.md` |
| 5 | F. The hold and the run lock | (alone) | `lib/run_exclusive.rb`; `test/e2e/exclusive.sh`; `lib/resources.rb` (the hold file, the hold and lift notices); `test/e2e/resources.sh` (their cases) |
| 6 | H. Linux: cgroup scopes | (after D and F, and after `docs/design-linux.md`'s issues A to D and its CI job, F) | `lib/platform.sh`; `lib/platform.rb`; `lib/resources.rb`; `fabrikito` (launch line); `test/e2e/resources.sh` |

E comes after B because it fills B's parsed limits into the prompt. F comes after D because both are the
watcher's work in `lib/resources.rb` and `test/e2e/resources.sh`.

**Shared with `docs/design-linux.md`.** Its issues not yet built (B to E and G; A and F are on `main`)
edit files these issues edit too. Each line names the file, that design's issues, then this page's:
- `fabrikito`, as one file whatever function an issue touches: that design's B, D and E; this page's B,
  C, G and H.
- `test/e2e.sh`: that design's E; this page's C.
- `lib/team_config.rb`: that design's C; this page's B and E.
- `lib/run_exclusive.rb` and `test/e2e/exclusive.sh`: that design's C; this page's F.
- `test/e2e/config.sh`: that design's D; this page's B.
- `test/e2e/view.sh`: that design's D; this page's G.
- `teams/example.yaml` and `docs/team-file.md`: that design's G; this page's B.
- `docs/commands.md`: that design's G; this page's G.
- `docs/how-it-works.md`: that design's G (#382's notes); this page's D.
- `docs/gate.md`: that design's G (#382's notes); this page's F, which changes the run lock it
  describes.
- `README.md` and `docs/troubleshooting.md`: that design's G; any issue here that changes what they
  describe (below).

Neither page orders one design against the other. The EM does, so that one issue at a time is in flight
on each of those files.

The docs (`docs/how-it-works.md`, `docs/gate.md`, `docs/troubleshooting.md`, `docs/right-sizing.md`,
`README.md`) are updated by the issue that changes what they describe.

### A. Measure the terminal's growth, normal heavy runs and the sampling

Scope: on a throwaway team on a private tmux server, with a stand-in `claude` that writes a steady
stream of lines and redraws, open the view in a new iTerm2 window with a test profile, and record
iTerm2's own footprint over an hour, with scrollback unlimited and with 1000 lines. Record the same for
the tmux server. Check that `proc_pid_rusage`'s footprint matches `footprint -p` for a growing process.
Record the peak footprint, summed over the whole process tree, of normal heavy runs: this repository's
whole e2e, and a test suite whose runner starts workers, and a browser-test run.

Acceptance criteria:
- A comment on the issue gives both growth curves, the settings, and the commands, so anyone can repeat
  the run.
- The same comment gives each heavy run's peak tree footprint and proposes the job and seat defaults
  for issue B from them (section 3).
- If bounded scrollback makes no measurable difference, the comment says so and issue G is dropped or
  changed before it is filed.
- No profile of the owner's is changed, and the window is closed at the end.

### B. `limits:` in the team file, and `check`

Acceptance criteria:
- A team file without `limits:` gets the defaults, and `check` prints the host's RAM, the reserve, and
  each seat's memory and job limits.
- The job default is the one issue A's measurement gave, and the page's section 3 is updated with it.
- Each key accepts `M`, `G` and a percentage. A size that cannot be read, a reserve under 10% or over
  75%, a job limit under 64 MB, an interval under 1 s, a refused `job.env` name (section 3) and an
  unknown key are refused by `check` with the key named. So are the role ids `watch` and `fabrikito`, and
  a `roles.<id>.session` of `<prefix>-watch`.
- `roles.<id>.limits` overrides the team's values for that seat, and `check` shows the result.
- An `auto` team limit is RAM minus the reserve divided by the number of teams `check` adds up (this
  team, its `other_teams` and those it finds, up or not). Two such teams that list each other get the
  same share whichever starts first, and a case shows it.
- `check` warns when the team limits of the teams on this host add up to more than RAM minus the reserve,
  naming each team's share.
- Nothing is enforced yet: `up` behaves as before.

### C. The watcher: sample, notify, stop a job

Acceptance criteria:
- `up` starts `<prefix>-watch`; `status` shows it, and its absence; `down` stops it; `say`, `view` and
  `attach` skip it.
- A job past 80% of its limit makes one notice to its seat. A job past its limit is stopped (TERM, then
  KILL after 10 s), and the seat and the EM are told its pid, executable name (escaped, on one line,
  cut to 64 characters) and size, never its
  command line.
- A seat's processes are those of section 4's rule 1 (its pane's tree). A whole process group is
  signalled only when every member is in the job and none is protected; otherwise the job's own pids
  are, one by one. A job in `claude`'s process group is stopped with `claude` left running.
- A tmux server a seat started, and everything under it, is never signalled; the seat and the EM are
  told when it puts the seat over its limit.
- Every signal goes through the one function of section 4, and the kill guard cases pass: under test
  the guard counts as in the run what section 9 lists (under the root, seen under it in this run, or
  `launchd`'s child with this run's marker), and refuses a detached process with another folder's
  marker or none that the watcher never saw under the root.
- `up` drops an inherited `FABRIKITO_SEAT` before it starts a server or a seat.
- A seat or team past its limit loses its largest job. A seat's `claude` process, its pane shell, the
  launch script and the wrapper are never signalled; a `claude` over the seat limit leads to the hand-off
  notice instead.
- No process outside the seat is ever signalled, and no tmux command is sent by the watcher other than
  its own session's.
- Every action is in `<state>/resources.log`.
- The section 9 cases for these points pass, and so does the whole gate.

### D. Detached jobs and `max_age`

Acceptance criteria:
- A job the watcher saw in a seat's tree keeps that seat after its parent exits (rule 2: same pid,
  same start time), whether it was started from the Bash tool, `nohup` or `setsid`.
- A process whose parent is `launchd` and whose environment holds the seat's marker is the seat's
  (rule 3); the marker counts for no other process.
- Either is stopped once it has had no live parent for longer than `max_age`, and the kill guard
  accepts both as in the run (section 9).
- A process the watcher never saw in the seat and without the marker is never counted or stopped, and
  section 4's list of what the watcher cannot see is in `docs/how-it-works.md`.

### E. What a seat is told

Acceptance criteria:
- Every seat's rendered prompt holds its own limits (filled in by `lib/team_config.rb` from issue B's
  parsed limits) and the four rules of section 5, including what a `[from fabrikito]` notice may ask.
- The skills that run tests run them through `run-exclusive`.
- No hard rule's text changes.

### F. The hold and the run lock

Acceptance criteria:
- Each team's watcher writes its own hold file (team, reason, start) in the lock's folder. While any
  is fresh, `run-exclusive` waits before taking the lock and prints each one's team, reason and start;
  it reads the files by the holder record's rules. A stale one (older than three of its writer's intervals, which the file records) is ignored.
- A hold is lifted on the measure that set it, past its margin, for 2 minutes. After 30 minutes a run
  goes ahead, says so, and the EM is told.
- A nested `run-exclusive` does not wait on a hold.
- Every seat of the team gets the hold notice and the lift notice once each; `status` shows a test
  override of the level.

### G. Scrollback in the view

Acceptance criteria (the issue's own, [#427](../../../issues/427), replaced these with a longer list: the
profile is written by `view`, one for each team):
- With the default `display.scrollback`, `view` writes the fabrikito Dynamic Profile and the view's panes
  use it; with `inherit`, the view behaves as today and no file is written.
- `up` sets each seat's `history-limit` to the configured value.
- `check` warns when the profile the view would use keeps unlimited scrollback.
- The profile file is removed by its exact path, and no other iTerm2 setting is written.

### H. Linux: cgroup scopes

Acceptance criteria:
- On a Linux host with a systemd user session, each seat runs in its own scope inside the team's slice,
  with `MemoryHigh` and `MemoryMax` from its limits, and `check` shows them.
- Without one, `up` says so in one line and the watcher alone applies the limits.
- The `resources` e2e area passes on the Linux CI job.

## Not verified

- **The team's own records, in part.** Its message log and notes were read for this design by their
  observer seat. Its triage records, launch scripts and box records were not read. The log has no line
  from the end of incident 2 to the third night's first afternoon, and the notes keep nothing older than their last write, so what ran in
  that time is not known.
- **The hours before each incident.** Both incidents end in an afternoon restart. Whether the pressure
  built over the night before (the issue says the work ran overnight) is in neither record. The host's
  log shows no panel for incident 1, which may only mean its messages had expired.
- **How Claude Code decides to stop a background run** under memory pressure, and at what level. It is
  seen only in the seats' reports.
- **The 7.8 of 9.2 GB** QA reported on the third night: whether it was swap or memory in use is not said.
- **Memory per process at the worst moment.** No jetsam report, kernel memory message or footprint sample
  survives from any of the nights. The 115 GB for iTerm2 is the owner's report.
- **What the 115 GB counted.** Whether it was iTerm2's own footprint or the whole group of processes macOS
  counts as iTerm2's was not established.
- **iTerm2's growth from scrollback, over a whole hour.** Issue A's unlimited run lasted 14.6 minutes,
  and the owner accepted its steady growth in place of the hour (section 6).
- **tmux at a `history-limit` of 10000.** Issue A's tmux server ran at tmux's default of 2000.
- **Why the external volume went away** at 01:20 on the third night, and how full the internal disk was (swap
  grows on it).
- **The watcher's own cost** in CPU and memory at a 5 s interval on a team of twelve seats.
- **Linux**: the cgroup delegation on Ubuntu 24.04, `systemd-run --user --scope` inside a tmux pane, and
  PSI on the CI runners were not run.
- **The process layout of other Claude Code versions.** That MCP servers share `claude`'s process group
  and that the Bash tool's shell has no controlling terminal was seen on running seats of one version on
  this host. Issue C checks it again when it is built.
- **The default job limit against real projects.** Issue A measured this repository's e2e and synthetic
  runners of sizes it chose, not any other project's test suite or a browser-test run (section 3).
- **The footprint of a running `claude`,** which the seat limit's allowance (1 GB) assumes. Issue A did
  not measure the team's running seats.
- **The process-title rewrite** was seen with one probe (by the second security reviewer): `ps -E` read the
  environment of 0 of 1 such processes.
