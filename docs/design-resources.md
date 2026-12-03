# Design: keeping a team within the host's memory

Status: **proposed** ([#374](../../../issues/374)). Nothing on this page is built yet. The owner approves
the design, and the implementation issues at the end are filed only after that.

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
| What happens at a limit | In order: the seat is told; then the job over its limit is stopped (TERM, then KILL); then, while the host is low, the team holds (no new heavy run starts, every seat is told to start nothing). A seat's `claude` process is **never** stopped: it holds the work in progress. Every action is told to the seat and to the EM and written to a log. |
| Detached and long-running jobs | Found through the seat's process tree, its terminal and a marker in the environment, so a job that outlives its parent is still the seat's. A job with no live parent that is older than `limits.job.max_age` is stopped and reported. |
| What a seat is told | The common prompt states the seat's limits and how to keep a job bounded. The watcher's notices arrive like any other message, naming the job, its size and what to do. |
| The terminal's scrollback | The view opens its panes with a profile whose scrollback is bounded. tmux keeps each seat's history (a set `history-limit`). `check` warns when the profile the view would use keeps unlimited scrollback. |
| A team left unattended | The watcher runs whether anyone is watching or not, and needs nobody to answer. The morning's record is the log and the EM's notes. |
| Linux | Each seat runs in a systemd user scope with cgroup v2 memory limits, so the kernel enforces them. The same watcher runs above them and acts first, so a cgroup's own OOM kill is the backstop, not the plan. |
| Testing | An e2e area runs a throwaway team with a stand-in job that grows past a small limit, and shows the job stopped, the seat told and every other seat untouched. The watcher's `kill` goes through a guard, as tmux does, that refuses any process outside the run. Host-level pressure is simulated, never caused. |

## What was checked, and how

Each claim on this page is marked with how it is known:

- **[host log]**: from the host's unified log (`log show`), read on 2026-12-02. The log keeps a message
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
security and a writer) on a Node.js project whose gate runs a formatter, a linter, a type check and a
vitest suite. It shared the host with a second team of twelve seats (this repository's own).

## 1. What the evidence shows

### The host

- One 16 GB Mac, with the internal disk holding swap [ran: `sysctl hw.memsize`, `df`]. Memory on macOS
  is RAM plus compressed memory plus swap files that grow on the internal disk until it is nearly full.
  A process's **physical footprint** counts all three. That is how one app can show many times the
  host's RAM, as the 115 GB the owner saw for iTerm2 does [owner].
- Every seat of a team, and every job a seat starts, runs under the tmux server. When that server was
  started from an iTerm2 shell, macOS counts all of it as iTerm2's: the crash reports of three `node`
  processes name iTerm2's coalition (`com.googlecode.iterm2`), with the privacy-grant wrapper, which only
  seats run under, as the responsible process [crash report]. So a per-app figure for iTerm2 includes every seat
  and job of every team started from it, not only the terminal's own memory. Whether the 115 GB figure
  was iTerm2's own footprint (Activity Monitor's process row) or that whole group (macOS's low-memory
  panel lists apps) was not established.
- The host restarted after a recorded shutdown on 2026-11-23 at 16:41 and 2026-11-25 at 15:23, booted
  with no shutdown recorded on 2026-11-16 and 2026-11-30, and restarted after a normal logout on
  2026-12-02 at 19:05 [ran: `last`; host log].

### The two incidents

The team's own log reports the host running critically short of memory twice, each time followed by a
restart of the host, and the host's records agree on both:

| When | What happened | Source |
|---|---|---|
| 11-23, 16:38 | QA reports its live checks (six Chromium drivers on one server, plus two browser walks) "stopped by Claude Code because the host was critically low on memory while my session was idle". The tech lead reports its gate stopped the same way while it waited for its turn on the run lock, and that several seats were queued for heavy runs. | team log |
| 11-23, 16:41 | Shutdown and restart of the host. An hour later the EM tells an engineer that its throwaway Postgres server is gone with the restart. | `last`; team log |
| 11-25, 15:17 to 15:19 | Claude Code stops background runs of three seats (among them a Postgres suite queued behind a gate) "as the host was critically short of memory". The EM makes a rule: Postgres suites, e2e and long mutation runs go through the run lock. | team log |
| 11-25, 15:17:35 | macOS opens its "out of application memory" panel. The owner force-quits from it four times, from 15:18 to 15:20. | host log (`loginwindow`) |
| 11-25, 15:23 | Logout and restart of the host. The team's log has no line from 15:19 on 11-25 until 16:15 on 12-01, when the EM says the team restarted half an hour earlier. A Postgres suite and a mutation run from 11-25 are reported lost. | `last`; host log; team log |

Neither record shows how long the pressure had been building before these afternoons. The team log does
not mention 11-16 or 11-30, and the team was not running on 11-30, so those two boots are not this
team's [team log].

### A third night: 2026-12-01 to 2026-12-02

The host's records cover this night best. It did not end in a restart, but it shows the same pattern for
longer.

| Time | What happened | Source |
|---|---|---|
| 12-01 15:45 | The team is restarted, and the EM is told to merge open PRs once they clear review. About 17 PRs are merged by the next noon, each after a gate, test suites on two database engines, browser tests, mutation runs and throwaway servers, from several seats. | team log |
| 12-01 17:37 | macOS opened its "out of application memory" panel. It stayed open, sampling, until 12-02 12:19, for 18 h 42 min. | host log (`loginwindow`, `LowMemoryPanel`) |
| 12-01 17:00 to 12-02 12:00 | The team's seats kept starting work the whole time. Processes that registered with the window server, per hour: 2 to 80 test runs (`npm exec vitest run <files>`, named by test file), 7 to 145 `node` processes, and up to 39 headless browsers (Playwright's `chrome-headless-shell`). A QA driver script ran from the team's temp folder five times after midnight. | host log (`loginwindow`, "Checked in app") |
| 12-01 19:20 | QA reports its gate had eight server time-outs "while the host was swapping (about 7.8 of 9.2 GB)", and a test run outside the run lock. The EM rules that every test run, a focused one too, goes through the lock. | team log |
| 12-01 23:06 and 23:21 | Two `node` processes died with V8's "heap out of memory" (`FatalProcessOutOfMemory`). The second started at 23:20:43 and reached the heap limit 27 s later. Both were in iTerm2's coalition. | crash report |
| 12-02 01:20:35 | A disk was unmounted and came back 7 s later (the log hides which). A `node` process whose parent had already exited (its parent was `launchd`) died of `SIGBUS`: "the backing vnode was force unmounted". The host's one external disk holds every seat's worktree and temp folder, so it was most likely that one (inferred). The EM's note says its shell lost access to that volume at about 01:00 and got it back on its own. Why it went away was not established. | host log (`diskarbitrationd`); crash report; team log |
| 12-02 12:17 to 12:18 | The owner force-quit five apps from the panel: Google Chrome (twice), Activity Monitor, 1Password and ChatGPT. iTerm2 was not one of them. The panel closed at 12:19. | host log (`loginwindow`, `libquit`) |
| 12-02 19:01 | Logout and restart, with iTerm2 quit normally. | host log |

On this night the host was out of memory for most of a day, and the team's seats went on starting test
runs and browsers through all of it. Nothing fabrikito runs told them. Most heavy runs went through the
run lock, so they ran one at a time [team log], but the lock did not hold back what stays resident: at
the last notes (12-02, 12:19 to 12:29) three seats each had a throwaway Postgres server running, two
had a background CI watch, one had a review subagent running beside its gate, and two more runs were
queued [team log]. Whether the seats themselves died that night is not shown: iTerm2 was still running
at the evening's restart, and the panel closed once the owner quit other apps.

### What this shows, and what it does not

Shown:

1. Nothing fabrikito runs stopped a team from running jobs while the host was out of memory, for many
   hours. The only thing that acted was Claude Code itself, which stopped some of a session's own
   background runs once the host was already critical (11-23, 11-25) [team log]. That came too late to
   save the host, and it does not cover a process a seat started any other way.
2. The seats were not told: fabrikito does not watch memory, and nothing in a seat's prompt asks it to
   check before it starts a run [read]. The team's EM made run-lock rules after each event [team log].
3. Single `node` processes grew to V8's heap limit in seconds (the reports do not hold their commands).
   Each Node.js process has its own heap limit, and a test runner starts several workers, so one test
   run can take several heaps' worth.
4. Some jobs outlived the process that started them (a `node` whose parent was `launchd`), and seats
   kept servers running between runs (throwaway Postgres servers, background CI watches) [team log].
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
| C1 | Jobs are unbounded: a test run or a browser can grow until the host is out of memory. | Shown (items 1 and 3) | A per-job limit the watcher enforces, and a Node.js heap limit a team may set for its jobs. | 3, 4 |
| C2 | Seats keep starting work while the host is short: no seat is told until something has already been stopped. | Shown (items 1 and 2) | Host-level hold: the run lock waits, and every seat is told to start nothing until the host recovers. | 4, 5 |
| C3 | Many seats hold heavy work at once. The run lock orders the runs that go through it, but servers, browsers, watches and subagents stay resident beside it, and a run outside it still happens. | Shown (items 1 and 4) [team log] | Seat and team limits stop the largest job when the total is too high. The prompt asks for every test run to go through the run lock, and for a server to be stopped when its run is done. | 3, 5 |
| C4 | Jobs outlive what started them, or are left running between runs, so nobody stops them. | Shown (item 4) | Detached-job detection and `limits.job.max_age`. | 4 |
| C5 | The view's terminal keeps every line forever. | Setting shown (item 6); its growth not measured | A bounded profile for the view's panes, a set tmux `history-limit`, and a measurement first (issue A). | 6 |
| C6 | Two teams and the owner's own apps share one 16 GB host, and nothing adds up what the teams may use. | Shown | A host reserve, and `check` warns when the teams' limits add up to more than the host has. | 3 |

## 3. The limits and the team file

A new top-level block. Every key is optional, and its default applies when it is missing. Sizes take
`M` or `G`, or a percentage of the host's RAM.

```yaml
limits:
  host:
    reserve: 25%          # kept free for macOS and the owner's apps; no team may count on it
  team:
    memory: auto          # auto: (RAM - reserve) / the number of teams up on this host
  seat:
    memory: auto          # auto: half the team's limit
  job:
    memory: 2G            # one process tree a seat started
    max_age: 4h           # a detached job (no live parent) older than this is stopped
    node_heap: off        # e.g. 2048: exported as NODE_OPTIONS=--max-old-space-size=2048 in each seat
  watch:
    interval: 5s
```

On the 16 GB host with two teams, the defaults give a reserve of 4 GB, 6 GB for each team and 3 GB for
each seat. The seat limits add up to more than the team's on purpose: most seats are idle at any moment
(the 45 `claude` processes on this host used about 3 GB in all while twelve seats ran [ran: `ps`]), so
one or two seats can run a test suite, and the team limit is the one that binds when too many do. The
job limit (2 GB) leaves room in a seat's 3 GB for its `claude` process and a smaller job. A role can
override `memory` and `job` under `roles.<id>.limits`.

`node_heap` is off by default: setting `NODE_OPTIONS` for every process in a seat changes how the
project's own tools run, which is the team's decision.

`check` prints the host's RAM, the reserve and each seat's limits, and warns when the team limits of the
teams on this host (its own, `other_teams`, and those it finds) add up to more than RAM minus the reserve.
It refuses a size it cannot read and a reserve under 10% or over 75%.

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

A process belongs to a seat when any of these holds:

1. It descends from the seat's pane process (the tmux pane's shell) [read: the launch script runs there].
2. Its controlling terminal is the seat's pane. This holds for a job a seat sent to the background or
   started with `nohup`, after its parent exits.
3. Its environment holds `FABRIKITO_SEAT=<team state>:<role>`, which the launch script exports. This
   holds for a job that also left the terminal (`setsid`, a daemon). macOS shows another process's
   environment to the same user, except for Apple's own platform binaries [ran: `ps -E` showed it for
   Homebrew's `node` and not for `/bin/sleep`]. The big jobs (Node.js, browsers, databases) are not
   platform binaries.

The **protected** processes are the pane's shell, the launch script, the privacy-grant wrapper and the
`claude` process itself. Every other process of the seat is part of a **job**: the subtree rooted at a
child of `claude`, or a detached process on its own. The MCP servers `claude` starts are jobs too, and are
stopped only when they pass the job limit themselves.

### What it does

Every `interval`, the watcher works out each seat's jobs and sizes, then:

| Condition | Action |
|---|---|
| A job passes 80% of `job.memory`, or a seat 80% of its `memory` | Tell the seat once (per job), naming the job. |
| A job passes `job.memory` | Stop it: TERM to the job's process group, KILL after 10 s if it is still there. Tell the seat and the EM what was stopped and how big it was. |
| A seat passes its `memory`, or the team its `memory` | Stop the largest job in that seat (or team), then sample again. The seat's own `claude` process counts toward the total but is never stopped. If `claude` alone is over the seat's limit, tell the seat and the EM to hand off and restart that seat (the `fabrikito:handoff` skill). |
| A detached job (no live parent but `launchd`) older than `job.max_age` | Stop it and tell the seat. |
| Host at critical pressure, or available memory under the reserve | **Hold**: `run-exclusive` waits before starting a run, and every seat of the team is told to start nothing new and to stop jobs it no longer needs. Then the team's largest job is stopped, one per interval, until the team is back under its own limit. Jobs are not stopped only because another team or the owner's apps are large. |
| The host is back to normal pressure for 2 minutes | Lift the hold and say so. |

Before a signal, the watcher checks that the process still has the start time it sampled (a pid can be
reused), still belongs to the seat, is not protected, and belongs to the same user. It signals process
ids, never a pattern, and never a tmux server, session or pane: it stops jobs, and `down` stays the only
way to stop a seat.

Claude Code already stops a session's own background runs once the host is critically short [team
log]. The watcher does not depend on that: it acts at the team's limits, before the host is critical,
and on every process of the seat, not only Claude Code's background tasks. If both go for the same job,
the watcher finds it gone at its start-time check and records that it was stopped by something else.

Every notice and action is written to `<state>/resources.log` (time, seat, process id, command, size,
action), and each notice also goes to the message log.

### Where it runs

`up` starts the watcher in a tmux session of its own, `<prefix>-watch`, on the team's tmux server, so it
lives as long as the team does, `status` shows it, and `down` stops it with the seats. It is not a seat:
no `claude`, no prompt, and `say`, `view` and `attach` skip it. If the watcher dies, `status` says so and
`up` restarts it.

The run lock's hold is a file the watcher writes in the lock's own folder (a host-wide place, like the
lock). `run-exclusive` reads it before it takes the lock, waits while it is fresh, says why, and ignores a
stale one (older than three intervals), so a dead watcher never blocks every team.

## 5. What a seat is told

**In its prompt** (`roles/common.md`, so every seat of every team gets it), a short section:

- the seat's own limits, filled in by `up`;
- run every test run through the run lock, not only the whole gate; give a long command a timeout;
- stop any server, watcher or browser you started when you are done with it, and never leave one running
  when you hand off or go idle;
- if fabrikito tells you memory is low: start nothing new, stop what you no longer need, finish or stop
  the job it names, and tell the EM.

**At run time**, the watcher's notices go through `say`'s own delivery, with its refusals (a pane at a
shell or a startup dialog), labelled `[from fabrikito]`, for example:

```
[from fabrikito] memory: your job pid 4321 (npm exec vitest run test/a.test.ts) uses 1.7 GB of its 2 GB
limit. Stop it if you no longer need it; at 2 GB it is stopped.
```

```
[from fabrikito] memory: the host is short of memory (critical). The team is on hold: start no test
run, server or browser until a notice says the hold is lifted. Stop any job you no longer need.
```

The EM gets every stop and every hold, and puts what it means for the work in its notes for the owner.
When `say` cannot deliver (the seat's input box is busy), the watcher tries again at the next interval,
and the notice is in the log meanwhile. A stop never waits for the seat to read its notice.

## 6. The terminal's scrollback

Each pane of the view runs `tmux attach` for one seat [read: `attach_cmd`]. tmux keeps the seat's
history itself, so the iTerm2 pane needs little of its own: what it adds is a second copy of whatever
tmux draws, kept forever when the profile has unlimited scrollback.

- The view opens its panes with a fabrikito profile: an iTerm2 Dynamic Profile that `up` writes (one
  JSON file in iTerm2's `DynamicProfiles` folder, named for fabrikito, removed by its exact path) with
  scrollback bounded to `display.scrollback` lines (default 1000). It changes no profile of the
  owner's. `display.scrollback: inherit` keeps today's behaviour.
- `up` sets `history-limit` on each seat's session (default 10000 lines), so tmux's own history is
  bounded and stated.
- `check` warns when the view would use a profile with unlimited scrollback.

How much the unlimited setting actually grew iTerm2 is not measured. Issue A measures it before the rest
is built.

## 7. A team left unattended

Unattended work is the normal case, not the exception: on 12-01 the team's EM merged about 17 PRs
through the night on the owner's standing instruction, each after several seats' runs [team log].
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
- **A detached job.** A stand-in that leaves the terminal (`setsid`) with `FABRIKITO_SEAT` set, older
  than `max_age: 2s`, is stopped. One without the marker, outside the team, is not.
- **Protected processes.** A stand-in `claude` that grows past the seat limit is not signalled, and the
  seat and the EM get the hand-off notice.
- **Pid reuse.** A job that exits between the sample and the signal is not signalled, and the record says
  so (a stand-in `kill` that logs every call).
- **The kill guard.** Like the tmux guard (#307), a stand-in `kill` first on the watcher's `PATH`, or a
  check in the watcher's own code under test, refuses any process id that is not in the run's own
  process tree, and the run fails if one is ever refused.
- **Hold.** Host pressure is read through one function, which a test can point at a file
  (`FABRIKITO_TEST_MEMORY_LEVEL`) to simulate critical pressure: `run-exclusive` waits, with a message
  that says why; every seat gets the hold notice; nothing outside the team is signalled; and lowering the
  level lifts the hold. The real host is never pushed to low memory.
- **Footprint.** The sampled footprint of the stand-in job is within 10% of what `footprint -p` reports.
- **Config.** `check` cases for each key: defaults, percentages, a role override, a refused size, the
  warning when teams add up to more than the host.

The run lock's and the tmux guard's own cases stay as they are. On Linux, the same area runs in the CI
job of `docs/design-linux.md`, plus a case that reads the seat's `MemoryMax` from its cgroup where a
systemd user session exists (a counted skip where it does not).

## 10. What does not change

- The run lock, the tmux guard and every hard rule stay as they are. The watcher adds a way to stop a
  job. It is not a new way to stop a seat, a tmux session or anything of another team or the owner.
- `down` remains the only way a seat is stopped. `say`, `view` and `attach` ignore the watcher's session.
- No macOS behaviour changes other than what the issues below name: the watcher session, the
  notices, the run lock's hold, the view's profile, tmux's `history-limit`, and new `check` lines.

## 11. Out of scope

- Limits on CPU, disk space and open files. Disk space is close to this problem (swap fills the internal
  disk), and is a candidate for a later issue once memory is done.
- Stopping or limiting the owner's own apps, or another team's.
- Why the external volume disappeared on 2026-12-02 at 01:20.
- Running seats as separate users or in containers.

## 12. Proposed implementation issues

Eight issues. `fabrikito` is one file, so the issues that edit it run one after another (B, C, D, F,
G); new code goes into new files where it can, to keep those edits small.

| Order | Issue | Runs beside | Files |
|---|---|---|---|
| 1 | A. Measure the terminal's growth and the sampling | (alone; no code shipped) | a report as a comment on the issue; this page's section 6 if the result changes it |
| 2 | B. `limits:` in the team file, and `check` | E | `lib/team_config.rb`; `teams/example.yaml`; `fabrikito` (`cmd_check`); `test/e2e/config.sh`; `docs/team-file.md` |
| 2 | E. What a seat is told | B | `roles/common.md`; `plugin/skills/ready-for-review`, `verify-behavior` (test runs through the lock); `test/e2e/prompts.sh` |
| 3 | C. The watcher: sample, notify, stop a job | (alone on `fabrikito`) | new `lib/resources.rb`; `fabrikito` (`cmd_up`, `cmd_down`, `cmd_status`, the launch script's `FABRIKITO_SEAT`); new `test/e2e/resources.sh` and a stand-in job in `test/e2e/`; `test/e2e.sh` (`AREAS`) |
| 4 | D. Detached jobs and `max_age` | F | `lib/resources.rb`; `test/e2e/resources.sh` |
| 4 | F. The hold and the run lock | D | `lib/run_exclusive.rb`; `test/e2e/exclusive.sh`; `lib/resources.rb` (writes the hold file: after D, or D and F agree on the one function) |
| 5 | G. Scrollback in the view | (alone on `fabrikito`) | `fabrikito` (`cmd_up`: `history-limit` and the Dynamic Profile; `cmd_view`; `cmd_check` warning); `test/e2e/view.sh`; `docs/commands.md` |
| 6 | H. Linux: cgroup scopes | (after `docs/design-linux.md`'s issues A to D, and its CI job, F) | `lib/platform.sh`; `lib/platform.rb`; `lib/resources.rb`; `fabrikito` (launch line); `test/e2e/resources.sh` |

D and F both touch `lib/resources.rb`. If they run at the same time, F only adds a function to it, and
D's engineer reviews that diff, or they run one after the other. The docs (`docs/how-it-works.md`,
`docs/troubleshooting.md`, `docs/right-sizing.md`, `README.md`) are updated by the issue that changes
what they describe.

### A. Measure the terminal's growth and the sampling

Scope: on a throwaway team on a private tmux server, with a stand-in `claude` that writes a steady
stream of lines and redraws, open the view in a new iTerm2 window with a test profile, and record
iTerm2's own footprint over an hour, with scrollback unlimited and with 1000 lines. Record the same for
the tmux server. Check that `proc_pid_rusage`'s footprint matches `footprint -p` for a growing process.

Acceptance criteria:
- A comment on the issue gives both growth curves, the settings, and the commands, so anyone can repeat
  the run.
- If bounded scrollback makes no measurable difference, the comment says so and issue G is dropped or
  changed before it is filed.
- No profile of the owner's is changed, and the window is closed at the end.

### B. `limits:` in the team file, and `check`

Acceptance criteria:
- A team file without `limits:` gets the defaults, and `check` prints the host's RAM, the reserve, and
  each seat's memory and job limits.
- Each key accepts `M`, `G` and a percentage. A size that cannot be read, a reserve under 10% or over
  75%, and an unknown key are refused by `check` with the key named.
- `roles.<id>.limits` overrides the team's values for that seat, and `check` shows the result.
- `check` warns when the team limits of the teams on this host add up to more than RAM minus the reserve,
  naming each team's share.
- Nothing is enforced yet: `up` behaves as before.

### C. The watcher: sample, notify, stop a job

Acceptance criteria:
- `up` starts `<prefix>-watch`; `status` shows it, and its absence; `down` stops it; `say`, `view` and
  `attach` skip it.
- A job past 80% of its limit makes one notice to its seat. A job past its limit is stopped (TERM, then
  KILL after 10 s), and the seat and the EM are told its pid, command and size.
- A seat or team past its limit loses its largest job. A seat's `claude` process, its pane shell, the
  launch script and the wrapper are never signalled; a `claude` over the seat limit leads to the hand-off
  notice instead.
- No process outside the seat's tree, terminal or marker is ever signalled, and no tmux command is
  sent by the watcher other than its own session's.
- Every action is in `<state>/resources.log`.
- The section 9 cases for these points pass, and so does the whole gate.

### D. Detached jobs and `max_age`

Acceptance criteria:
- A job of the seat that left the terminal and has the marker is counted as the seat's, and is stopped
  once it has had no live parent for longer than `max_age`.
- A process without the marker, outside the seat's tree and terminal, is never counted or stopped.

### E. What a seat is told

Acceptance criteria:
- Every seat's rendered prompt holds its own limits and the four rules of section 5.
- The skills that run tests run them through `run-exclusive`.
- No hard rule's text changes.

### F. The hold and the run lock

Acceptance criteria:
- While the hold file is fresh, `run-exclusive` waits before taking the lock and says why. A stale one
  (older than three intervals) is ignored, and a run never waits on it.
- Every seat of the team gets the hold notice and the lift notice once each.
- With the simulated level back to normal for the set time, the hold is lifted.

### G. Scrollback in the view

Acceptance criteria:
- With the default `display.scrollback`, `up` writes the fabrikito Dynamic Profile and the view's panes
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
  from 11-25 15:19 to 12-01 16:15, and the notes keep nothing older than their last write, so what ran in
  that time is not known.
- **The hours before each incident.** Both incidents end in an afternoon restart. Whether the pressure
  built over the night before (the issue says the work ran overnight) is in neither record. The host's
  log shows no panel on 11-23, which may only mean its messages had expired.
- **How Claude Code decides to stop a background run** under memory pressure, and at what level. It is
  seen only in the seats' reports.
- **The 7.8 of 9.2 GB** QA reported on 12-01: whether it was swap or memory in use is not said.
- **Memory per process at the worst moment.** No jetsam report, kernel memory message or footprint sample
  survives from any of the nights. The 115 GB for iTerm2 is the owner's report.
- **What the 115 GB counted.** Whether it was iTerm2's own footprint or the whole group of processes macOS
  counts as iTerm2's was not established.
- **iTerm2's growth from scrollback.** The setting is unlimited. The growth it causes under `tmux
  attach` was not measured (issue A).
- **Why the external volume went away** at 01:20 on 2026-12-02, and how full the internal disk was (swap
  grows on it).
- **The watcher's own cost** in CPU and memory at a 5 s interval on a team of twelve seats.
- **Linux**: the cgroup delegation on Ubuntu 24.04, `systemd-run --user --scope` inside a tmux pane, and
  PSI on the CI runners were not run.
