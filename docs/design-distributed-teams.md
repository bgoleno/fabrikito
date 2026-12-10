# Design: one team on several hosts

Status: **proposed** ([#502](../../../issues/502)). Nothing here is built. Its implementation issues
(section 15) are filed as [#517](../../../issues/517) to [#547](../../../issues/547), and none has
started. The decisions behind this page, with the options each one had and which of them wait for the
owner, are in [the decision log](design-distributed-teams-decisions.md).

The goal: the seats of one team run on several hosts and still work as one team. An engineering manager
on one host assigns work to an engineer on another, a reviewer on a third answers, and the owner sees
every seat, every message and the team's usage in one place. The hosts are on one private network (a
LAN, a VPC, or a VPN such as Tailscale). No seat outside the team can message a seat, interfere with
one or read what the seats say to each other.

Today fabrikito runs a team on one host and has no transport of its own: seats talk through Claude
Code's cross-session messaging, which on one machine is a Unix socket per session and between machines
exists only through Anthropic's servers [docs]. This page adds the transport, the identity that goes
with it, a directory, status, a central log and central usage figures.

## The decisions in short

| Question | Decision |
|---|---|
| Protocol between hosts | **A2A 1.0**, as [#502](../../../issues/502) assumes: the JSON-RPC binding over HTTPS, with an endpoint for each seat. A seat is a message-only agent: `SendMessage` is answered at once with a short `Message`, and a reply is a new `SendMessage`. No tasks, no streaming, no push notifications. What A2A has no field or operation for (who sent it, when, fetching what waits, status) is one extension of fabrikito's own. |
| Topology | **A star.** One host is the **hub**. Every message between hosts passes through it, and it is the only host that listens. Every other host only makes outgoing connections to the hub: it posts what its seats send and fetches what waits for them. |
| What runs on each host | One new process for each team on each host, the **relay**, started by `up` and stopped by `down`. It sends what its seats address to other hosts, puts what arrives in front of the right seat, and reports its host's state. The hub runs one more process, the **listener**. |
| The listener | The one piece that takes connections from the network runs under an OS user of its own on the hub, with its own key. It and the hub's relay pass requests and answers through two folders, each written by one of them only. A flaw in it reaches that account, not the owner's. |
| Runtime | The relay and the listener need a Ruby and a TLS library that the host's package manager still updates (Ruby 3.2 or newer with OpenSSL 3 or newer). They refuse the macOS system Ruby. They use the standard library only. The launcher keeps running on the system Ruby. |
| Security between hosts | **Mutual TLS 1.3 with pinned keys.** Each host makes its own key pair, and the team file lists every host's public key. A peer without a pinned key is refused during the handshake, before any request is read. |
| Identity in the team file | A new `hosts:` block names each host and its public key, and each role names its host. The unit that is authenticated is the **host**: it may speak only for the roles the team file places on it. A key for each seat would prove nothing more while every seat of a host runs as one OS user ([#29](../../../issues/29)). |
| What a host acts on | Only what is **signed by the host that made it**: a message by its sender's host, the news of its delivery by the receiver's host, the directory and the log's checkpoints by the hub's relay. The receiver checks each against its own team file. So the listener and the hub carry everything and can change nothing without it showing. |
| Changes of trust | Taking a host, a key or a role's place out of the team file takes effect as soon as a relay sees the file change. Adding one takes effect only at `up` or `fabrikito host reload`, which a person runs. |
| What crosses the network | Text for a seat, and bookkeeping for the hub. Nothing else: no command, no file, no start or stop of a seat. `up` and `down` stay commands that someone runs on each host. |
| Messages on one host | Unchanged: Claude Code's own `SendMessage`. Only a message for a seat on another host goes through the relay, and a seat sends one with `say`. |
| How a message enters a seat | The relay on the seat's host delivers it through `say`'s existing delivery, labelled `[from <role>@<host>]`. That is the one way in that has been measured on this project, and it works with every model provider. A plugin interface of Claude Code that may replace the paste is measured in a separate issue. |
| The owner's voice | Does not cross hosts. A message that claims to be the owner, the launcher or a test driver is refused everywhere on the wire. To speak to a seat on another host, the owner runs `say` on that host, for example over SSH, which is the owner's voice as it works today. |
| Directory | The team file says where each seat is meant to run. The hub adds what is true now, from what every relay reports: which hosts answer, which seats are up, and each seat's state. Every seat is reached through the hub. |
| Status | `status` on any host shows every seat of the team: its own seats as now, the others from the directory with the age of the reading. |
| Central message log | The hub records every message between hosts before it queues it. Every host also ships its own message log to the hub as it grows. Records are numbered for each host, hash-chained and signed by the host they come from, and the hub signs checkpoints that every host keeps and checks. A record that is missing, changed or out of order shows. Bodies that are kept out of the log today stay out. |
| Usage | Each seat exports Claude Code's own usage metrics (tokens and estimated cost) to the relay on its host, tagged with its role. The hub adds them up for each seat, host and team. The account's limit windows are read from the data Claude Code hands a status line command. fabrikito never touches the account's credentials. |
| A team on one host | Nothing changes. A team file without `hosts:` gives the same `check` output, settings, launch scripts and prompts, byte for byte, and starts no relay. One exception: the role id `relay` becomes reserved, as `watch` did. |
| Windows, other providers, other harnesses | Not built here. The design keeps them possible: what crosses the network is HTTPS and JSON with no bash, tmux or Unix socket in it, a host that is not the hub needs no open port, the relay reaches a seat through one small set of operations that another harness can implement, and usage is collected with OpenTelemetry, which Claude Code exports on every provider. |

## The issue's requirements, and where each is met

| [#502](../../../issues/502) asks for | Where | What is not met |
|---|---|---|
| Hosts on one network, VPC or VPN | Sections 2 and 6: one address, the hub's, and outgoing connections from every other host. | A hub on a public address is out of scope. |
| macOS and Linux now, Windows assumed later | Sections 2 and 12. | Windows is kept possible, not built. |
| Secure, authenticated communication: no agent outside the team contacts a seat, interferes or reads | Section 6. | Inside a host, seats and every other process of the user are one OS user ([#29](../../../issues/29)). |
| Agent identity control in the team file | Section 3: `hosts:`, each host's key, each role's host. | The unit is the host, not the seat, until #29. |
| A directory of where each seat runs and how to contact it | Section 7. | None. Every seat is contacted through the hub. |
| Claude Code agents first; other providers, then other harnesses, later | Section 12. | Later, by design. |
| The status of every seat tracked and visible | Section 7: `status` on any host. | `working` or `idle` needs [#315](../../../issues/315), which is not built yet. |
| One Claude account; usage monitored centrally | Section 9. | The account's limit windows are documented for Pro, Max and Ultra plans only. Nothing of section 9 was run. |
| Message history logged centrally and preserved securely for auditing | Section 8. | Bodies are not encrypted at rest. The hub holds the one central copy: backing it up is the owner's step. |
| A2A as the protocol | Section 4. | A message is handed over with A2A's `SendMessage`. Fetching what waits, and reporting, are two methods of fabrikito's extension, because A2A has none for them. |
| "The same engineering manager, or group of engineering managers" | Sections 5 and 8. | One role, `em`, reads the log and gets the warnings today [read]. A team with several managers gives those to one of them. |

## What was checked, and how

Each claim on this page is marked with how it is known:

- **[read]**: from reading fabrikito's code and docs at `73fe488`.
- **[spec]**: from the A2A specification, version 1.0.1 (2026-05-28), and its protobuf file, which the
  specification names as the normative definition. **[guide]**: from the A2A project's own topic
  guides, which explain the specification and are not normative.
- **[docs]**: from Claude Code's documentation. It describes version 2.1.341. fabrikito is tested on
  2.1.316, and a feature that needs a newer version is named as such.
- **[measured]**: observed with real Claude Code 2.1.316 sessions for
  [#326](../../../issues/326), the measurement posted on [#311](../../../issues/311).
- **[ran]**: run for this design on one macOS host (macOS 27.3), on the loopback interface only, with
  a Ruby from the package manager (Ruby 4.0.10 with OpenSSL 4.1.1) and no gem. Section 6 says what.
- **[not checked]**: not run or read. The list at the end of the page collects these.

Nothing on this page was run on Linux, between two hosts, or with a real Claude Code session.

## 1. What assumes one host today

fabrikito has no notion of where a seat runs [read]. The parts that matter most:

| What | Today | Why it breaks across hosts |
|---|---|---|
| Messages between seats | Claude Code's `SendMessage` to a session name, and `ListAgents` to see who is up. On one machine that is a Unix socket for each session, limited to the OS user [docs]. | A seat cannot name, see or reach a seat on another host. Between machines, Claude Code delivers only through Anthropic's servers, with Remote Control on at both ends and a claude.ai login (below). |
| `say` | Types into a tmux pane on this host, after reading its screen. | It can deliver only where the receiver's pane is. |
| `up`, `down`, `status` | Act on every role of the file, on the tmux server this command reaches. | `up` on one host would start every seat there. A seat elsewhere always reads `down`. |
| The team file | Every command checks the whole file against the local disk: the checkout, each project folder, the mount, the host's RAM. One `repo.path`, one `storage`, one `state`. | A file that describes another host's seats fails `check` here. |
| The message log | One local file. The sender writes a line with a local time and no zone, no message id and no host. Nothing is logged on arrival. | Lines from two hosts cannot be ordered or joined, and no line shows that a message arrived. |
| Who a sender is | A session name or a `[from <role>]` label, both the sender's own claim. Every seat runs as one OS user. | The network adds senders that are not that user. A name is no longer enough. |
| Progress notes, triage records | Local files. The engineering manager reads other seats' notes and the security seat's records by path. | The path is on another host. |
| Usage | Not collected. `/usage` in a seat reads that machine's session history. | There is nothing to add up. |
| Processes | No fabrikito process outlives a command. | Taking a message from the network needs something that keeps running. |

Much is already independent of the host. The durable record of the work is on GitHub (issues,
assignment comments, pull requests, verdicts), and the skills that decide a merge count only that,
never a message. The run lock, the stop gate and the platform layer are per host by design, and stay
that way.

**Why not Claude Code's own messaging between machines.** Claude Code can message a session on another
of the owner's machines, but only "through Anthropic servers, arriving over that machine's Remote Control
connection" [docs]. That needs a claude.ai login at both ends, so it does not work with an API key or
on another provider, and a session started with a long-lived token cannot join. While Remote Control is
connected, the session's transcript is stored on Anthropic's servers. No delivery receipt is documented
for such a message, and long reply chains can be cut until a person types a prompt. None of that fits
an unattended team whose messages must stay on its own network, be logged in one place, and later reach
seats on other providers and harnesses. So this design does not use it, and section 6 says how a team
keeps its seats off it.

## 2. The parts

```
      host "build1"                    host "mini" (the hub)                   host "build2"
  +---------------------+     +----------------------------------+      +---------------------+
  | seats: fs1, fs2     |     | seats: em, tl, sec               |      | seats: qa           |
  |   |  say qa "..."   |     |                                  |      |   ^ [from fs1@build1]
  |   v                 |     |  listener        relay           |      |   | (say's delivery)|
  | relay  ---- post ---------> (own OS user) -> checks again,   |      |                     |
  |        <--- fetch ---------  TLS, parser     records, queues <--------- fetch ---- relay  |
  +---------------------+     |      a folder between them       |      +---------------------+
     no open port             |  directory, central log, usage   |         no open port
                              +----------------------------------+
           every connection: outgoing to the hub, TLS 1.3, both ends' keys pinned
```

- A **host** is a machine that runs some of the team's seats. It has an id in the team file, like a
  role id. Each host has its own checkout, worktrees, state folder, tmux server, run lock, Claude Code
  login and GitHub login. Hosts share nothing on disk: all they share is the git remote and the team
  file's text.
- The **relay** is one process for each team on each host. It has three jobs:
  1. send to the hub what this host's seats address to seats on other hosts, signed with the host's
     key;
  2. fetch from the hub what waits for this host's seats, check it, and deliver it to the right seat,
     in order;
  3. tell the hub what is true on this host: its seats' states, what was delivered, its new log
     records, its usage figures.
- The **hub** is one of the hosts, marked in the team file. Its relay does the three jobs for its own
  seats, and also keeps what the team has one copy of: the queue of messages on their way, the
  directory, the central message log and the usage totals.
- The **listener** runs on the hub only. It is the team's one open port. It takes connections from the
  other hosts' relays, checks what arrives, and hands it to the hub's relay. It holds no secret but
  its own TLS key, and runs under an OS user of its own (below).

  The hub is where the engineering manager's seat should run, since that seat reads the log, and
  where every triage role must run (section 8). It is the host to trust most (section 6).

**Why a star.** The other shape is every relay listening and relays talking to each other directly.
A star was chosen for four reasons:

- **One listener instead of one for each host.** A process that listens on a network is the riskiest
  new code here. In a star it runs on one host, and the others need no open port at all, so they also
  work behind a firewall or address translation.
- **One door.** Whether a host is in the team is decided where the hub's relay keeps the trust in
  force. A host taken out there is out at once.
- **A complete record.** The hub records a message before it queues it, so no message crosses between
  hosts without a record. With direct connections the record is whatever each end reports.
- **One order.** Messages for a seat from several hosts get one sequence.

The cost is real and stated here: while the hub is down, no message crosses between hosts. Seats on
one host keep talking to each other, and `say` to another host waits or fails with a clear reason
(section 11). The hub also sees every message that crosses, but it cannot forge or change one, because
the receiving host checks the sending host's own signature (section 6).

**The listener has a user of its own.** The star puts the one network parser on the host the team
trusts most: the hub, with the manager's seat, the security seat and the log. So that parser must not
run as the owner:

- The hub has an OS user that exists only for the listener. Creating it is a step of setting up the
  hub host, done once by the owner or an administrator, and the docs give it for macOS and Linux.
  `check` verifies it: the user exists, is not the owner's, owns the listener's key folder, and can be
  started as the docs describe. Without it the hub does not listen, and `up` says why.
- The listener does the TLS, reads and checks each request (section 6), and passes it on. It never
  opens the team file, the state folder, a worktree or a pane.
- **The spool is two folders, each with one writer.** Its place is in the team file (`hub.spool`),
  outside the state folder.
  - `in/`: the listener writes each request it accepts there. The relay only reads and removes. It
    opens nothing through a link, takes only a plain file that the listener's user owns and that has
    one name, and looks at a file's size before it reads it.
  - `out/`: the relay writes there, and the listener can only read: each answer, what the listener
    needs to know (which keys are in force, which role is on which host, the limits), and the
    listener's own code, copied there at `up`.

  The relay never opens for writing a name in a folder that the listener can write to. Otherwise a
  listener that was taken over could put a link where the relay is about to write, and have the owner's
  relay overwrite one of the owner's files. That is the very step the second user is there to prevent.
- The relay treats what comes out of `in/` as it treats the network: it makes the checks again, the
  signature first (section 6).
- So a flaw in the TLS library or the parser gives an attacker the listener's account. From there they
  can read the messages that pass and stop them. They cannot write one, change one, reach the owner's
  files or login, or type into a pane.
- The relay's session starts the listener as that user, through one `sudo` rule. The rule names the
  listener's command by its full path with fixed arguments and no wildcard, resets the environment and
  lets none be passed in, so that no seat can use it to run something else as that user. `check`
  verifies the rule's form, the two folders' owners and modes, and that neither the command, nor the
  Ruby, nor the code in `out/` can be written by the listener's user. Through the same rule it asks
  the listener to check its own key folder and to say which public key it holds.
- Under test, where no second user can be made, a switch that `check` and `up` refuse outside a test
  run starts the listener as the same user.

**The runtime.** The relay and the listener speak TLS on a network and hold keys, so they must run on
software that still gets security fixes. The macOS system Ruby (2.6.10) reached its end of life in
2022, its TLS library changes only with macOS, and Apple's release notes have said since macOS 10.15
that future versions will not include scripting runtimes. So:

- They run on a Ruby that the host's package manager updates: the `ruby` package on Ubuntu 24.04,
  which fabrikito already requires there, and Homebrew's `ruby` on macOS (`brew install ruby`).
  Updates come the way the host's other updates come (`apt`, `brew upgrade`), with no fabrikito
  release.
- They refuse to start on a Ruby older than 3.2, on a TLS library that is not OpenSSL 3 or newer, and
  on one without TLS 1.3. The message names what was found and the package to install.
- `hosts.<id>.ruby` names the Ruby to use when the first `ruby` on the `PATH` is not one they accept,
  as on macOS, where that one is the system's. The variable `FABRIKITO_RELAY_RUBY` names it for a
  command that runs before the team file can (`host init`), and for the tests. `check` prints that Ruby
  and its TLS library with the oldest versions tested, like the tools on its `host` line, and warns
  when the TLS library's own date is more than a year old.
- They use Ruby's standard library only (`socket`, `openssl`, `json`), so the package is all they
  need. The launcher is not changed by this: it keeps running on the system Ruby, on macOS too. If
  Apple removes that Ruby, the launcher will need the same package, and the relay will already be
  using it.

**Where the relay runs.** `up` starts it in a tmux session of its own, `<prefix>-relay`, on the team's
tmux server, as the memory watcher is to be started in `<prefix>-watch`
([design](design-resources.md#where-it-runs)). This does not wait for that watcher: whichever is
built first adds the helper that starts such a session, and the second uses it.

- The relay and the listener run no tmux command of their own. What the relay needs from tmux (a
  seat's state for its report, the look at its box, the typing) it gets by running `fabrikito`. So
  the rule of [#319](../../../issues/319), every tmux call through one function that names the
  server's socket, holds for the relay too.
- It lives as long as the team does on that host. `status` shows it and says when it is missing, `up`
  starts it again, and a whole-team `down` stops it with the seats.
- The session starts the relay again if it stops by itself, at most 5 times in 10 minutes. When it
  gives up, it tells each seat of that host once, with a `[from fabrikito]` notice, that messages to
  other hosts are not being sent.
- From its first start a relay keeps a journal of what it did, in `<state>/relay/`. That journal is
  what section 8's chain is made of.
- `up` also starts a relay again when the checkout is newer than the relay that is running, and
  `status` says when that is so.
- It is not a seat: it runs no `claude`, has no prompt, and `say`, `view` and `attach` skip it. `check`
  refuses the role id `relay` and a `roles.<id>.session` of `<prefix>-relay`.

**How the relay talks to the commands on its host.** Through files in `<state>/relay/`, never through a
socket: `say` puts an outgoing message there, the relay puts each result and the latest copy of the
directory there, and `status` and `usage` read them. A folder works the same on every platform and
keeps a message across a restart of either side. Every file is owner-only and is never written through
a link ([#194](../../../issues/194)). Every seat of the team has a `Read` and an `Edit` deny on the
folder. So has every seat of another team on the host, once the folder is there, as for the other parts
of a state folder ([Safety](safety.md)). These are accident guards like the other path rules.

## 3. The team file: hosts and identity

One team file describes the whole team, and every host has a copy of the same file. A new top-level
block lists the hosts, and each role names the host it runs on:

```yaml
hosts:
  mini:
    key: p256:MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...   # this host's public key (`fabrikito host key`)
    hub:                                # this host is the hub
      address: mini.example.net:7421    #   where the other hosts reach its listener
      key: p256:MFkwEwYHKoZIzj0CAQYI...  #   the listener's own public key
      user: fabrikito-hub               #   the OS user the listener runs as
      spool: /var/fabrikito/example     #   the two folders between the listener and the relay
    ruby: /opt/homebrew/opt/ruby/bin/ruby   # the Ruby for the relay and the listener (section 2)
  build1:
    key: p256:MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...
    repo: { path: /srv/work/checkout }                      # this host's own values, where they
    storage: { volume: /mnt/data, root: example-worktrees } # differ from the top-level ones
    state: /mnt/data/fabrikito-state/example

relay:                                # optional: the numbers of sections 5, 7 and 9
  heartbeat: 15s
  notice_after: 5m
  give_up_after: 1h
  usage_warn: 80

roles:
  em:  { host: mini, ... }
  fs1: { host: build1, ... }
```

- **`hosts.<id>`**: an id in the form of a role id.
- **`key`**: the host's public key, an ECDSA P-256 key, as text. It is not a secret. It may be a list
  of two during a rotation (below). The whole key is in the file, not a hash of it, so that any host
  can check another host's signature from its own team file and from nothing else. **`retired`**
  (optional) lists keys that a host no longer uses. A retired key opens no connection and signs
  nothing that is accepted. It only checks, in the central log, signatures it made in the past
  (section 8). A host that has left the team keeps an entry with its retired keys and nothing else, for
  the same reason.
- **`hub`** on exactly one host. `address` is a name or an IP address with a port. There is no default
  port, so two teams on one host never share one by accident. `key` is the listener's own public key,
  `user` the OS user it runs as, and `spool` the place of its two folders (section 2), which may not
  be in the state folder, the repository or a seat's folder. Each team has a listener user of its
  own. `listen` (optional) is the address the listener binds
  when it is not the one the others dial. It binds one address, and `check` warns about a wildcard
  address (`0.0.0.0`, `::`). No other host has an address in the file, because no other host is
  dialled.
- **`ruby`**: section 2. **`usage_port`**: section 9.
- **Per-host values.** `repo.path`, `storage`, `state`, `sessions.claude.wrapper`, `other_teams` and
  `limits` may be set under a host, because each host has its own disks, its own RAM, its own
  neighbours and, on macOS only, its own wrapper. A value not set there is the top-level one.
- **`roles.<id>.host`** is required for every role once the file has a `hosts:` block. There is no
  default host: a seat that started on the wrong machine because a key was left out is the kind of
  mistake the team file refuses everywhere else.
- **`relay:`** is a block of its own, not part of `hosts:`, where every key is a host's id.
  `give_up_after` is at most 24 hours, and `usage_warn` may be `off`.
- A file with `hosts:` and one host is valid, and needs no listener: `hub` then holds nothing. It
  starts a relay that only keeps the usage figures (section 9) and the log's chain (section 8) for
  that host. This is a way to try the feature on one machine. It does not make that host's log safe
  from that host's own user.

`limits:` ([#422](../../../issues/422)) is the model for how the blocks are added: every key is
optional or refused with its name, `check` shows the result before anything acts on it, and the ids
later code needs are reserved in the same step [read].

**Which host am I.** A host is the entry whose `key` matches the key pair on this machine. `fabrikito
host init <id>` makes the pair once and prints the `key:` line to paste into the team file. `fabrikito
host key` prints it again. On the hub, `fabrikito host init-listener`, run as the listener's user,
makes the listener's pair in that user's own folder and prints the line for `hub.key`. Neither needs
its entry to be in the team file yet, and every command refuses an entry that has no key.

- A private key never leaves its host. It is never in the team file, an environment variable, a
  command line, a prompt, a log line or the output of any command.
- The host's key is kept outside the state folder and the repository, in a folder of the user's that
  only fabrikito uses, beside the run lock's folder (`~/Library/Application Support/fabrikito/` on
  macOS, `~/.local/state/fabrikito/` on Linux). The state folder is the wrong place for it: its path
  is one of the per-host values, it can be on a removable volume, and another team's observer may read
  parts of it.
- Each team has a key folder of its own, so one team's relay can never speak for another team.
- The folder gets the checks the run lock's folder gets ([#405](../../../issues/405)): the user's own,
  no write for group or others, no ACL that gives one, never a link. The key file is created
  owner-only from the start, never created open and closed afterwards.
- The folder records which team it belongs to: the team's name and the real path of the team file it
  was made for. A relay started from any other team file refuses to use it, so a test copy of the
  file cannot speak as the host. After the owner moves the team file, `fabrikito host bind`, run at a
  terminal, records the new path.
- A backup of the home folder is a copy of the key. On macOS `host init` marks the folder as excluded
  from Time Machine, and the docs say what that does not cover.
- Every seat has a `Read` and an `Edit` deny on the folder, an accident guard.

With a `hosts:` block and no matching key on this machine, fabrikito cannot tell which seats are this
host's. `check` says so and names `host init`. Every command that acts on seats (`up`, `down`,
`status`, `say` and the others) refuses with the same line.

**Checked here, and not checked here.** Every command still validates the whole file's text: keys,
ids, placeholders, prompts. What it checks against the disk (the checkout, a project folder, the
mount, a temp folder, the RAM that `limits:` divides) it checks only for this host's values and this
host's roles. `check` prints the host of every role, and for a role of another host it prints the
values with "not checked on this host". What a "real team" is (a file in `teams/`, on the team's own
tmux server) is decided on each host for itself, as today.

**The trust in force.** A relay does not read the team file each time it has to decide whom to trust.
It keeps the parts that matter (every host's keys, the hub's address and listener key, every role's
host) in a file of its own in `<state>/relay/`, the trust in force.

- Only `up` and `fabrikito host reload` add to that file.
- The relay itself takes entries out of it, and writes that down at once, so a removal outlasts a
  restart.
- A relay that is started loads the file, then compares it with the team file before it connects to
  anything: what the team file no longer holds goes out, and a team file that does not validate keeps
  the relay closed (below). So a restart never brings back a host that was taken out, and never adds
  one.
- The hub's relay gives the listener a copy of the public parts, in `out/`.

**When a change of the team file takes effect.** A relay sees that its team file changed. What it
does then depends on the direction of the change:

| The change | Takes effect |
|---|---|
| **Less trust**: a host or a key taken out, or a role no longer placed on a host | As soon as the relay sees the file change, within one heartbeat. It takes the entry out of the trust in force, closes that host's connections and refuses new ones. The hub's relay also drops the messages of that host that still wait in its queues, and every relay checks a sender's place again just before it types a message (section 5). |
| **More trust**: a new host, a new key, a role placed on a host it was not on, another hub | Only at `up` or at `fabrikito host reload` on that host. Until then the relay keeps the trust it had, and `status` says the file holds additions that are not in force. |
| **A file that does not validate** | The relay stops talking to other hosts until the file validates again. It does not fall back to the older file: a host that the owner took out in a hurry, with a typing mistake elsewhere in the file, must not stay trusted because of the mistake. `status` says so on that host, and the others see it as unreachable. |

In the third row, "validate" means the checks of the file's text, which are the same on every host. A
check against this host's disk that fails (a volume that is not mounted, a checkout that is not
there) stops `up` on that host, as today, and does not close its relay.

Today a change of the team file acts only at `up` [read]. The second row keeps it so for everything
that widens whom a host trusts: an edit of the file, by a seat or a stray process, cannot add a key
and have it accepted a moment later. `host reload` refuses to run without a terminal, and `up` is the
command that already puts a changed team file in force today. Both are accident guards and no more:
until [#29](../../../issues/29), a process of the owner's user that sets out to edit the file and to
run a command can do both. Every change a relay takes is a record in the log (section 8).

**That every host has the same file.** Nothing ships the team file: the owner copies it to each host,
as they install fabrikito on each. So each relay reports two digests. One is of the parts the team
must agree on, written as sorted lines of fixed form: the team's name, every host's id and keys, the
hub's address and listener key, and every role's id and host. Each message a host signs carries this
one too. The other is of the whole team file, without the prompt files it names. A host
whose first digest differs from the hub's is named in `status` on every host, with a `NOTICE` that
says which file to compare. A host whose second digest alone differs gets a quieter line: its rules or
prompts may be older. A difference does not stop messages by itself. What stops one is the checks of
section 6, which each relay makes against the trust it has in force. This extends
[#331](../../../issues/331), which records the same kind of digest for each seat.

**Enrolling, rotating and removing a host.**

- *Enrol:* run `fabrikito host init <id>` on the new host, add its entry with the printed key to the
  team file, and copy the file to every host. Then run `fabrikito host reload` on the hub, which lets
  the new host connect, and on each other host, which lets it take that host's messages (or wait for
  each host's next `up`). Until a host has reloaded, a message from the new host to one of its seats is
  not delivered there, and the sender is told why. Running seats keep the roster they started with
  until they restart, as today ([How it works](how-it-works.md#what-up-does), step 4).
- *Rotate:* `fabrikito host rotate` makes a second key pair and prints its line. The entry lists both
  keys while the file goes round and each host reloads. The host goes on using the old key until
  `fabrikito host rotate --finish`, which first checks that the hub accepts the new one, then switches
  to it and removes the old private key. Then the owner moves the old key to `retired`. A message
  signed with the old key that still waits when the key leaves the trust in force is not delivered,
  and its sender is told, so rotate when nothing waits: `status` shows what does. The listener's key
  is rotated the same way, by the same two steps run as its user.
- *Remove, or revoke after a host is lost:* take the entry out, or its key, on the hub first. The hub's
  relay drops the host as soon as it sees the change, and since every message passes the hub, the
  host is cut off from the team at that moment. Then copy the file to the other hosts, so that each
  also refuses that host's signature.
- *A hub that is lost:* section 8.

## 4. The protocol between hosts: A2A 1.0

A2A (Agent2Agent) 1.0 defines an agent's public description (the Agent Card), a `SendMessage` operation
that answers with a `Message` or a `Task`, task operations, streaming and push notifications, over three
bindings [spec]. fabrikito uses the smallest part that carries what seats say to each other.

| A2A | Here |
|---|---|
| Agent | A seat. The hub is the A2A server for every seat of the team, whichever host the seat runs on. The relay of the sending seat's host is the A2A client. |
| Binding | JSON-RPC 2.0 over HTTPS, the only standard binding the Ruby standard library can serve (gRPC needs HTTP/2 and protobuf). No binding is mandatory in 1.0 [spec]. |
| Endpoint | `https://<hub address>/seats/<role>`, one HTTP `POST` route for each seat. |
| Agent Card | `GET https://<hub address>/seats/<role>/.well-known/agent-card.json`. Its fields come from the hub's own team file: the name `<team>/<role>`, the role's title, one skill ("takes a short text message for this seat"), `text/plain` and `application/json` in, `text/plain` out, the JSON-RPC interface at version `1.0`, the mutual TLS scheme as its one security requirement, and fabrikito's extension as required, with the hub's own endpoint among its parameters. |
| `SendMessage` | How a message is handed to the hub. It has exactly one part, a `messageId` the sending relay makes, and the role `ROLE_USER`, which in A2A means "from the client", not "from a person". The part is text for a seat's message, and data for a notice (section 5). |
| The answer | A `Message` at once, never a `Task`: "accepted", sent only after the hub has recorded the message and stored it for the receiver's host. The specification allows a direct `Message` [spec], and the A2A project's guide calls agents that always answer so "message-only agents" [guide]. |
| A reply | A new `SendMessage` from the other seat's relay, for the first seat. A2A has no reply-to field. |
| `contextId` | One conversation for each pair of seats: `<team>/<a>+<b>`, with the two role ids in alphabetical order. The specification lets an agent accept a client's id [spec]. The hub refuses one that is not the id of the two roles named. |
| Task operations, streaming, push notifications, extended card | Answered with the fixed errors the specification gives for an agent without them: `GetTask` and `CancelTask` with `TaskNotFoundError`, `ListTasks` with an empty list, streaming and subscribing and the extended card with `UnsupportedOperationError`, push configuration with `PushNotificationNotSupportedError` [spec]. |
| Version | Every request carries `A2A-Version: 1.0`. A request with another version, or none (which means 0.3), gets `VersionNotSupportedError` [spec]. |

**Why messages and not tasks.** A task in A2A is a unit of work whose result comes back on the task. A
seat's message is not that: an assignment is answered hours later by a separate message, or by a pull
request. A `Task` answer would also make a calling client wait: `SendMessage` blocks until the task
ends unless the caller asks otherwise, and the server cannot change that [spec]. A `Message` answer is
correct whatever the caller asked for, and needs no task store. A seat can add tasks later for callers
that expect them (section 12), without changing what the team's own relays send.

**The extension.** A2A 1.0 messages carry no sender and no time, identity is "handled at the protocol
layer, not within A2A semantics", and the protocol has no way to hold a message for a receiver that is
away [spec]. So one extension, named by a URI of fabrikito's own (`urn:fabrikito:team-message:1`),
carries what is missing. Each card declares it as required, and each request lists it in the
`A2A-Extensions` header. It has two parts: signed data on each message, and two methods.

### One signed form

Everything a host acts on is a **signed object**, and they all have one form:

```json
{"signed": "<base64 of some bytes>", "sig": "<base64 of a signature over those bytes>"}
```

- The bytes are a small JSON text. The signer makes them once, and nothing after that ever puts them
  into a canonical form, which is where signatures over JSON usually go wrong.
- The signature is ECDSA with SHA-256, by a host's key, over a fixed first line that says what kind of
  object this is, then the bytes. So a signature on one kind can never pass for another kind.
- Every object names the host that signed it and which of that host's keys it used, by the first
  characters of the key's SHA-256.
- A reader takes three steps, in this order. It finds in the bytes which host and key claim to have
  signed. It verifies the signature over the bytes as they are, with that key from its own trust in
  force. Only then does it use anything else in them, after it has checked that every field has the
  form it should have: a role id, a host id, a UUID, a UTC time, a hash of 64 hex digits, a number in
  its range.

| Object | Signed by | Holds |
|---|---|---|
| **Message** | The sending host | The team, the kind (`message` or `notice`), the message's id (a UUID), the sending role and host, the receiving role, when it was sent and when it expires, the `contextId`, a count for this pair of seats, and either the SHA-256 of the text or the notice's code and fields. A notice's sender is `fabrikito`, its `contextId` is `<team>/fabrikito+<receiver>`, and its count is for that host and receiver. Also: whether its body is kept out of logs (section 8), the newest log checkpoint the host holds (its number and hash, or number 0 before the first), and the host's first team-file digest (section 3). |
| **Outcome** | The receiving host, or the hub's relay for a message no host fetched | A message's id and sending host, what became of it (`stored`, `waiting`, `delivered`, `not-delivered`), a reason from the list of section 5, and the time. |
| **Report** | Each host | That host's news (section 7), the end of its log chain (section 8) and its usage figures (section 9). |
| **Directory** | The hub's relay | Every host's latest report in short, the usage totals, and the time. |
| **Checkpoint** | The hub's relay | Section 8. |

On a `SendMessage`, the signed message object is the extension's data, in the message's `metadata`
under the extension's URI, where the specification puts extension data [spec]:

```json
{"jsonrpc": "2.0", "id": "1", "method": "SendMessage", "params": {"message": {
  "messageId": "6dbc13b5-bd57-4c2b-b503-24e381b6c8d6",
  "role": "ROLE_USER",
  "contextId": "example/fs1+qa",
  "parts": [{"text": "PR 12 is ready for you at 4059845."}],
  "extensions": ["urn:fabrikito:team-message:1"],
  "metadata": {"urn:fabrikito:team-message:1": {"signed": "eyJ0ZWFtIjoi...", "sig": "MEUCIQ..."}}}}}
```

The `messageId`, the `contextId` and the part are there for A2A. A reader compares each with what the
signed object says (the id, the context, and the hash of the text or, for a notice, the code and fields
in its data part) and refuses the message when one differs. A message passes from the hub to the
receiving host, inside a `FabrikitoFetch` answer, as this same object, unchanged. The exact names of
the fields are fixed with the first issue that writes them, on a page of their own
(`docs/hosts-wire.md`). The answer is a `Message` with the role `ROLE_AGENT`, the same `contextId` and
the text `accepted`. A new URI is made for a breaking change to the extension, as the specification
requires [spec], and the hub then answers the new and the previous one for one release, so that hosts
can be upgraded one at a time.

### Two methods

The A2A project's guide on extensions says an extension may add methods [guide]. A relay calls these
two on the hub's own endpoint, `https://<hub address>/hub`, which each card names in the extension's
parameters:

| Method | A relay sends | The hub answers |
|---|---|---|
| `FabrikitoFetch` | Its place: the last message and the last checkpoint it has. | What waits for that host: messages for its seats, outcomes of the messages its seats sent, the newest directory, and every checkpoint after the one it named. With nothing waiting, the hub holds the request for up to 25 seconds, so a message that arrives is passed on at once. |
| `FabrikitoReport` | A signed report, the outcomes it has signed since the last one, and its new log records. Sent when there is news, and at least every `relay.heartbeat`. | How far the hub holds this host's log records. |

So everything between two hosts is JSON-RPC on one listener, and every connection is opened by the
host that is not the hub. A relay keeps one connection open for fetching and one for the rest, and
sends several requests on each.

### Refusals

A request the hub refuses gets a JSON-RPC error, and every refusal has a reason from the fixed list
of section 6:

- `version` and `extension` are answered with A2A's own errors, `VersionNotSupportedError` and
  `ExtensionSupportRequiredError` [spec];
- bytes that are not JSON, and JSON that is not a request, are answered with JSON-RPC's own errors for
  those (`-32700` and `-32600`), and their reason is `malformed`;
- every other refusal is one error of fabrikito's, with the code `-32000`, which JSON-RPC leaves to a
  server and A2A does not use. Its data is one object that holds the reason and whether to try again,
  in the form the specification gives for an error's data [spec].

Whether to try again depends on the reason:

- **try again later**: `rate`, `full`, `storage`. The relay keeps the message and tries again until
  the message expires.
- **final**: every other reason. The relay drops the message, and `say` or a notice tells the seat.

### What is not used, and why

- *Signed Agent Cards.* Optional in 1.0, and two official SDKs produce different bytes for the same
  card, so a signature made by one does not verify with the other [spec]. Here a card is served only
  inside a connection whose two ends have proved their pinned keys, and its text comes from the hub's
  own team file. No model reads a card: published attacks on A2A put instructions into a card's
  description, and a relay only compares fields.
- *Bearer tokens, API keys, OAuth.* Each is a shared or issued secret to hand out and renew. A key
  pair for each host, with the public key in the team file, needs no issuer and no secret in the file.
- *The 0.3 wire format.* One tool that speaks A2A by itself today, Gemini CLI, most likely speaks 0.3.
  Answering 0.3 as well is small (other method names and enum spellings), and belongs to the release
  that adds another harness (section 12).

## 5. The life of a message

`fs1` runs on `build1`, `qa` on `build2`, and `mini` is the hub.

**1. The seat sends.** The roster in each seat's prompt gains a host column, and the prompt says that a
seat on another host is reached with `say`, not `SendMessage`:

```
./fabrikito say qa "PR 12 is ready for you at 4059845."
```

`say` works out its sender as it does today (`TEAM_ROLE`, or the seat it runs inside) and refuses what
it refuses today. The receiver runs on another host, so it types into no pane. It hands the message to
the relay through the outbox folder and waits up to ten seconds for the relay's result:

| `say` prints | Meaning | Line in this host's `messages.log` |
|---|---|---|
| `accepted for qa (on build2)` | The hub has recorded the message and holds it for `build2`. | `relayed` |
| `queued for qa:` and why (the hub does not answer, or is busy), and until when the relay keeps trying | The message is in the outbox, and the relay sends it when it can. If it cannot before the message expires, the seat is told (step 6). | `queued` |
| `NOT-RELAYED:` and a reason | The message was not taken, and nothing is queued: no relay runs on this host, the text is too large or holds a character `say` would remove, this seat sends too fast, or the hub refused it for good (section 6). | `NOT-RELAYED` |

`accepted` means what `sent` means for `SendMessage` today: the message is on its way, and the seat
has not seen it yet. `say` exits with status 0 for the first two and with 1 for the third.

**2. The relay on `build1` signs it and posts it to the hub.** It makes the signed message object of
section 4. The message expires `relay.give_up_after` (default 1 hour) after it was sent, and that
time is inside what the host signs. It posts the message as an A2A `SendMessage` for `qa`, over a
connection on which each side has proved its pinned key (section 6).

**3. The hub accepts it.** The listener checks it and hands it to the hub's relay, which checks it
again (section 6), writes the record to the central log, stores the message for `build2`, and only
then answers `accepted`. Recording comes before storing, so no message is passed on without a record. A
message the hub already has from that host gets the same answer again and is not stored twice, so a
relay that lost the answer can send again safely. The specification leaves that to the agent [spec].

**4. The relay on `build2` fetches it.** Its `FabrikitoFetch` returns at once with the message. The
relay makes the checks again against its own trust in force: above all, that the signature is
`build1`'s and that `fs1` is placed on `build1` (section 6). It stores the message in its inbox folder
for `qa` and signs an outcome, `stored`. When the hub's relay has that, it removes its copy of the text
and keeps the record.

**5. The relay on `build2` delivers it.** It hands the message to `say`'s own delivery on that host.
The label names the sender and the host that vouches for it:

```
[from fs1@build1] PR 12 is ready for you at 4059845.
| Its gate comment is on the PR.
```

- **Every check `say` makes before it types holds for this message too:** the seat is up, runs
  `claude`, shows its input box, the box is empty, nobody is scrolling.
- **Only the first line can carry a label.** The relay starts every further line of the text with
  `| `, and the prompt tells seats so. So no line of a message's own text can stand where a label
  would, whatever characters it is written with. This does not rest on recognising a label: a check
  that tries to list every spelling of one can be got round.
- **The text is typed as it was signed.** The hub and both relays refuse a text that `say` would
  change before typing it, such as one with a control character in it, and one that holds a line or
  paragraph separator (U+2028, U+2029), which a reader may take for a line's end (section 6). So what
  the seat sees is what the sending host signed, and a line of it is what `say` types as a line.
- **A label with a host in it is not made by accident.** A role id holds no `@`, so no `say` run by a
  seat or by a person makes one. It is not proof against a process on that host that sets out to
  write one: inside a host nothing changes (section 6).
- The relay looks at the seat's box before it calls `say`, and tries only when the box is ready. So a
  seat that cannot take a message does not fill the log with refusals, and the rule that stops the same
  text being sent again and again ([#212](../../../issues/212)) does not count the relay's tries. It
  tries again after 5 seconds, then at growing intervals up to a minute, and signs `waiting` with the
  reason.
- One line is written to `build2`'s log for the message: `delivered`, by `say`, or `NOT-DELIVERED`,
  by the relay, when the message expires. Messages for one seat are delivered in the order the hub
  accepted them, one at a time.
- A relay that has no room for a message it fetched (its inbox holds 200 messages or 4 MiB for that
  seat, or its disk is full) does not take it. The message stays at the hub, and the relay says why.
- Just before it types, the relay checks once more that the sender's host is still in its trust in
  force, and that the message has not expired.
- When `say` has delivered, the relay signs `delivered`. When the message expires first, it signs
  `not-delivered` with the last reason, removes its copy of the text, and never types it. The hub's
  relay does the same for a message that no host fetched in time, with "its host has not fetched it".
- The reason in an outcome is one of a fixed list of its own: the seat is down, is at a dialog, has
  text in its box or is being scrolled; the receiver's host has no room, or has not fetched the
  message; the message expired; or a check of section 6 failed, with that check's reason.

**6. The sender learns what happened**, from its own relay. Outcomes travel back through the hub
unchanged, and the relay on `build1` accepts one only when it is signed by the host its own team file
places `qa` on. From the hub's relay it takes one thing only: a `not-delivered` whose reason is that
the receiver's host has not fetched the message. So the hub cannot tell a sender that a message
arrived when it did not, nor give it a reason that only the receiving host can know. The relay tells
the seat only when something is wrong:

- no `delivered` after `relay.notice_after` (default 5 minutes): one notice,
  `[from fabrikito] your message to qa (6dbc13b5) is not delivered yet: qa is at a dialog. It is
  tried until 10:14.`;
- `not-delivered`, or no `delivered` by the time the message expires: one notice that says so. A
  message the hub never accepted is then taken out of the outbox too;
- a `delivered` that comes after such a notice: one more, which says the message arrived after all.

The notice is typed by `build1`'s own `say`, and `build1`'s relay writes its words from a fixed
template: the first eight characters of the message's id, the receiver, a reason from a fixed list and
a time, in that host's local time. It never repeats the message's text, and it asks for nothing: what
a `[from fabrikito]` notice may ask is already bounded in the memory design
([what a seat is told](design-resources.md#5-what-a-seat-is-told)). A notice that cannot be typed yet
waits like any message and shows in `status`. No notice is ever sent about a notice.

**7. The seat replies** with `say fs1 "..."`, which takes the same path the other way. It cannot reply
"to the address the message came from": that is a property of a native message, and the prompt says so.

**A message that may arrive twice.** When the relay cannot know whether a text went in (it stopped
while `say` was typing, or `say` pasted the text and could not press Enter), it marks the message. Its
next try is preceded by a notice of its own, `[from fabrikito] the next message, from fs1@build1
(6dbc13b5), may be a repeat.` The mark is never part of the message, where a sender could write it too.
So a message is delivered at least once, and a possible second time is announced.

**Notices between hosts carry no text.** A line labelled `[from fabrikito]` is one a seat takes as
coming from the launcher, so a host must not be able to put its own words under that label on another
host. A notice crosses as a code and the fields that code allows, in a data part, inside what its
host signs, and the receiving relay writes the line from its own template. A table that the hub and
the receiving relay both follow says, for each code, which host may send it and which role may get
it. The first code is the usage warning of section 9: from the hub's relay only, to `em` only. A field
that names something is letters, digits, `.`, `_` and `-`, 32 at most. Text from the sender
`fabrikito` is refused.

**`say all`** types into every seat of this host as today, and hands the relay one message, with an
id of its own, for each seat elsewhere. For a team with hosts its outcome names every role it did not
reach and why.

**Limits.** A message's text is at most 64 KiB of UTF-8. A relay sends at most 30 messages a minute
for one sender. Past that, `say` gets `NOT-RELAYED`, so a seat that loops is stopped on its own host.
The times, sizes and rates on this page are judgements, not measurements.

**Messages on one host** do not change: `SendMessage` to the session name, with everything Claude Code
gives it (delivery between tool calls, the idle notice). `ListAgents` shows this host's sessions only,
and the prompt says that `status` is where the others are seen. A relay's delivery is typed, so Claude
Code never holds it for approval, as it never holds a `say`
([Which messages are held](messaging.md#which-messages-are-held)).

**With the message check on.** [#332](../../../issues/332) gives a team a key in its state folder, and
[#333](../../../issues/333) and [#334](../../../issues/334) have a hook add a tag to each native
message and another hook check it, so that code, not a model, says "verified". Those hooks say nothing
for a `say` paste. The state folder is per host, so each host has its own key, and a tag made on one
host never verifies on another. That is right: the relay is what vouches for a message from another
host. So when the mode is not `off`, the relay has `say` end its delivery with a tag made with this
host's key, naming the sending role and host, and the checking hook also verifies a prompt that starts
with a `[from <role>@<host>]` label and ends with a tag. The seat's rule stays the one #334 writes: a
message counts as a teammate's only with the verified line. This needs #332 to #334 on `main`, and it
is the part of [#311](../../../issues/311)'s deferred step for `say` that only adds a line. Blocking a
paste in `enforce` stays with #311: a blocked paste goes back into the input box and stops the next
`say` [measured].

**What is told to a seat.** Only when the team file has two hosts or more, the shared prompt gains a few
lines: the roster's host column; that a seat on another host is not in `ListAgents` and is reached with
`say <role id>`; that its messages arrive as `[from <role id>@<host>]`, typed by this host's relay,
with every further line starting with `| `; that a `SendMessage` from a session on another machine is
never a teammate's; and that `status` shows every seat. With one host or no `hosts:` block, the prompt
is byte for byte what it is today. The lines have to fit the prompt's two budgets
([#117](../../../issues/117)): 199 lines for every seat, and 180 for the engineering manager's, which
renders at exactly 180 today [ran]. So that prompt loses as many lines as it gains, by moving
procedure out of it. The skills that tell a seat to message another (`assign`,
`ready-for-review`, `review-pr`, `security-triage`, `verify-behavior`, `retro`) already leave the
choice between `SendMessage` and `say` to the role prompt. They are read against the new lines, and
changed where one would still send a seat on another host through `SendMessage`.

## 6. Security

### What is protected, and from whom

A message is an instruction to an agent that holds the owner's GitHub login and can run commands. So
the first thing to protect is who can put text in front of a seat. Then what the seats say, which can
include a security finding before it is rated. Then the record of it.

| Who | Can reach | What this design does |
|---|---|---|
| **An outsider on the network**: any machine on the LAN, VPC or VPN that is not a team host, another team's host, or other software that speaks A2A. | The listener's port. No other host has one. | Refused during the TLS handshake: it has no key the team file pins. It reads no card, no directory and no message, and nothing it sends is parsed. It can see that hosts talk to the hub, when and how much. It can slow down hosts that are trying to connect (below). |
| **A stray session**: a copy of the team file started on another machine, a seat of another team, a session that carries a teammate's name. An accident, not an attack. | Claude Code's own messaging on its host, and between the account's machines when Remote Control is on. | It has no host key, so it cannot use the relay. A native message from another machine carries no tag this host's key made, so with the message check on it is "not verified". The prompt says such a message is never a teammate's. |
| **A team host that is taken over**: a process running as the owner's user on one host, for example after a poisoned install script. | That host's key, its seats, its relay's folders. | It can do what that host's seats could: send text to the other hosts' seats as the roles placed on it. It cannot speak for a role placed elsewhere, cannot put words of its own under the `fabrikito` label, cannot speak as the owner, cannot run a command or change a file on another host, and reads only what is addressed to its own seats. Taking its key out of the hub's team file cuts it off. |
| **A seat that was talked round**: it read hostile text and now sends hostile messages. | Its teammates, with its real identity. | Nothing in a transport stops this. The hard rules do: a message never counts as the owner's approval, whoever sent it. |
| **The listener, taken over**: a flaw in the TLS library or the parser. | The listener's OS user: its TLS key, the spool folder, every message as it passes. | It reads every message between hosts and can hold any of them back. It cannot write or change a message, an outcome, the directory or a checkpoint, since each is signed by a key it does not have and checked by the reader. It cannot reach the owner's files, login, seats or log. |
| **The hub's relay, taken over**: the owner's user on the hub. | All of the above, the queue, the central log, the usage totals, and the hub's own seats. | It can do what any host that is taken over can do, as the hub's own roles, and the manager's is likely one of them. It can hold a message back, and show a false directory. It still cannot write a message for a role on another host, or tell a sender that a message arrived when it did not. If it rewrites the log, the checkpoints the other hosts keep will show it (section 8). |

Not in scope: the owner, the model provider, someone with root on a host, and someone with the
machine in their hands.

### The connection

Every connection is TLS 1.3 with a certificate on both sides: a relay shows its host's key, and the
listener shows its own. TLS 1.3 leaves no cipher list to get wrong, and it sends the client's
certificate, which is the host's identity, encrypted. A relay or a listener whose TLS library lacks it
does not start.

- Each side accepts the other only when the public key of the certificate that the peer proved it
  holds, the first one of its chain, is a key its own trust in force holds. A known certificate
  further up a peer's chain counts for nothing. The key is checked during the handshake and once more
  on the finished connection, before any request is read.
- The certificates are self-signed and carry no name or date that matters: the key is the identity, so
  there is no certificate authority to run and no host name to verify.
- Sessions are not resumed and no session tickets are given, so a key that was taken out cannot come
  back on an old session.

Run on one macOS host, with a Ruby from the package manager and no gem [ran]: a listener set up this
way served a client with a pinned key over TLS 1.3; refused a client with another key during the
handshake; refused a client that sent an unpinned certificate with a pinned one behind it in its
chain; a client refused a server with another key; a peer that connected and sent nothing did not
keep a second client from being served; and the listener parsed exactly the two requests of the two
pinned clients.

### The checks on a message

A message is checked three times: by the listener, by the hub's relay when it takes the message from
the spool, and by the receiving relay when it fetches it. Each makes all the checks it can, against
the trust it has in force, and trusts none of the others. The first check that fails ends the request
with the refusal of section 4 and a reason from one fixed list, and is recorded (the time, the peer
host, the reason, never the text).

| # | The check | Reason | Made by |
|---|---|---|---|
| 1 | The key the peer proved names a host of the team. | (the handshake fails) | the listener |
| 2 | The request is A2A 1.0 and carries the extension. It is valid JSON and UTF-8, within the size limits: 64 KiB for the text, 512 KiB for the whole request, which leaves room for a text that grows when it is written as JSON. It has exactly one part. | `version`, `extension`, `malformed`, `too-large` | all three |
| 3 | The signed object's signature verifies with a key in force for the host it names as the sender's, and every field in it has its form (section 4). At the hub, that host is the peer. | `signature`, `malformed` | all three |
| 4 | The id, the `contextId` and the part are what the signed object says (the hash of the text, or a notice's code and fields), and the `contextId` is the one for these two roles. | `malformed` | all three |
| 5 | The team is mine. The message has not expired, and does not expire later than 24 hours and 5 minutes from now. | `team`, `expired`, `time` | all three |
| 6 | A message the reader already has from that host, by its id, is answered or skipped as before, and is not stored or typed again. | (no refusal) | the hub's relay, the receiving relay |
| 7 | For a seat's message: the sender is a role that my trust in force places on the sending host. For a notice: the code is of the table, the sending host may send it, the receiver may get it, and each field has its form. Never `owner`, `launcher`, `live-test`, or an id that is not in my file. | `sender` | all three |
| 8 | The receiver is the role in the URL and a role of the team. At the receiving relay: it is a seat of this host. | `receiver` | all three |
| 9 | The text is one that may be typed: it holds no character that `say` removes, no line or paragraph separator (U+2028, U+2029), and not the closing tag of Claude Code's wrapper for pasted text. And no line of it starts with a `[from ...]` label. | `text` | all three, and `say` on the sending host |
| 10 | The sending host is within its rate (120 messages a minute), and the queues are within their limits: at most 200 messages and 4 MiB waiting for one seat, and 1000 messages and 16 MiB waiting for all the seats of one host. A full queue refuses. It never drops what it holds. | `rate`, `full`, `storage` | the hub's relay, and the receiving relay for its own inbox |

Check 6 comes before check 10 on purpose: a relay that sends an accepted message again, because the
answer was lost, gets the first answer back even when the queue has filled since.

Check 9 has one definition of "may be typed", in one file that `say` and the relay both load, so the
two cannot drift apart. Its last half, the label at a line's start, is a guard against accidents. What
keeps a message's own text from standing where a label would is the `| ` that the relay puts before
every further line (section 5), and that needs no list of spellings. The closing tag is refused
because a long text is handed to the seat inside that wrapper, and what Claude Code does with a text
that closes it early was not measured (issue W).

Check 1 is not a request that is refused: the connection fails. A relay tells a hub that refused its
key apart from a hub that does not answer (section 7).

A receiving relay also keeps the ids it has stored until a day after each message expired, and
notices when the count for a pair of seats skips a number or goes backwards. It still delivers, and
says so in `status` and in the log: a missing number means a message was lost or held back on the way.

`FabrikitoFetch` and `FabrikitoReport` are checked the same way: a pinned peer, a host that fetches and
reports only for itself, and a report that is signed by that host. What a host reports about its seats
is that host's own claim.

**Strings from the network never become file names.** A file or folder that the listener or a relay
makes for a message is named from the peer's host id (which came from the proved key), a role id from
its own team file, and an id of its own making. A message's id, a `contextId`, a host named inside a
record and the role in a URL are compared, never used as a path.

**Message text is never in a command line.** A process's arguments can be read by every user of the
host. The relay, the listener and the delivery pass a text on standard input or in a file that only
its owner can read.

### What crosses, and what does not

The hub accepts text for a seat, the few notices of the table, and each host's own reports, log
records and usage figures. It has no route that starts or stops a seat, runs a command, reads or
writes a file, or changes a setting. So the most a host can do to another is what a teammate's message
can do, and the prompt's hard rules bound that as they do today.

**The owner's voice does not cross.** A seat takes unlabelled input in its pane as the owner, and a
`[from owner]` label as the owner's `say`. Neither can come from another host: a relay types only
text with a host in its label, and the listener and every relay refuse `owner` as a sender.

To speak to a seat on another host, the owner runs `say` on that host, for example
`ssh build1 ./fabrikito say fs1 "..."`. That is the owner's voice exactly as it works today, with
today's rules and today's limits, and it needs nothing new. A first draft of this design let one
"console" host send as the owner through the hub. It was dropped: the hub and the receiver could have
checked only which host sent it, so one seat on that host, talked round, would have spoken as the owner
on every host.

### What this does not protect

- **Inside a host nothing changes.** Every seat of a host, the relay and every other process of the
  user are one OS user. Any of them can read the host's key, write into the relay's outbox or type
  into a pane. The denies on those paths are an accident guard, as [Safety](safety.md) says of every
  path rule. So the design proves which **host** a message came from, and no more: the label
  `[from fs1@build1]` means "something on `build1` said it was `fs1`". [#29](../../../issues/29)
  makes the boundary real inside a host, and with it a key for each seat becomes worth having.
- **The hub is the host that matters most.** Whoever controls its owner's user can stop every message
  between hosts, speaks as the roles placed there, and reads the log. Put the hub on the host you
  trust most. The listener's own user is what keeps a flaw in the network code from being that.
- **A copied key.** A host's private key in another machine's hands is that host, until the key is
  taken out of the team file. A backup of the home folder holds a copy.
- **The team file is the root of trust, and it is copied by hand.** Whoever can edit a host's copy can
  take trust away at once, and add it at the next `up` or reload on that host. The digest shows a
  difference, after the fact.
- **A message is text for a model.** A teammate's message can be wrong or hostile and still be
  authentic.
- **Connecting can be slowed from outside.** A machine on the network that opens connections and
  never finishes a handshake uses up the listener's room for new peers. Hosts that are connected stay
  connected, since a relay keeps its connections open. Letting only the team's hosts reach the hub's
  port is the network's job, with a firewall rule or the VPN's own access rules, and the docs say so.
- **Flooding by a team host** is slowed by the rates and stopped by the queue limits, and shown in
  `status`. It is not prevented.
- **Messages are readable on the hub.** The listener's user sees each message as it passes, and the
  hub's user can read the queue and the log. Nothing is encrypted beyond the connection. A body that
  is kept out of the log still passes through the hub (section 8).

### Keeping seats off Claude Code's messaging between machines

Claude Code's own messaging between machines needs Remote Control on at both ends [docs]. The
generated settings of a team with two hosts or more turn off connecting to it at startup
(`remoteControlAtStartup`), so that a setting of the owner's own does not put seats on it. As a second
guard they set `isolatePeerMachines`, which makes Claude Code ask before a message leaves the machine,
in every permission mode [docs]. A seat that tries stops at a prompt, which is the wanted result for
something that must not happen. Neither setting was run in a seat.

### The listener

The listener is new code that takes connections from a network. What keeps that small:

- **It is not the owner.** It runs under a user of its own, with one key and one folder (section 2).
- **The handshake comes first, and off the accepting thread.** The listener accepts the TCP connection
  and hands it to a thread of its own, which does the TLS handshake under a deadline of a few seconds.
  A peer that stalls holds one thread until its deadline, and nothing else.
- **Peers that have not proved a key have their own small allowance:** at most 16 at once and 2 from
  one address, each with 5 seconds to finish its handshake. A host that has proved its key may hold 3
  connections, and keeps them open for many requests, so a connected host does not need that allowance
  again. What unproved peers are refused for is recorded as one line for each address and minute, not
  one for each attempt.
- **The parser is strict.** `Content-Length` is required. A request with `Transfer-Encoding`, a header
  given twice or a folded header is refused. The request line and headers are at most 8 KiB. The
  target is compared, as sent, with the fixed routes: a seat's card and its endpoint, for a role of
  the team, and the hub's endpoint. Nothing is decoded or normalised first, and anything else is `404`.
  Every read has a time limit, and a request must be complete within 30 seconds.
- **Text from the network is data.** It is parsed as JSON by the plain parser, never as YAML, never as
  code, never by a parser that can build objects.
- **A relay holds the hub to the same limits.** An answer must give its length, is refused past 4
  MiB, and has a deadline as a whole. A relay dials only the hub's address from its own trust
  in force and follows no redirect.
- **What is shown is escaped.** Whatever came from another host and is printed by `status`, `log` or a
  notice (a `Status:` line, a reason, a name) goes through the escaping that `run-exclusive` already
  uses when it prints a lock holder's record, which it did not write [read]. What is written to a log
  is escaped by the one definition the message log uses (section 8).

## 7. The directory and status

**The directory has two halves.** The team file is the half that is decided: which host each seat is
meant to run on, and each host's key. The hub keeps the half that is observed: which hosts are in
touch now, and what each says about its seats. How to contact a seat is the same for every seat: its
endpoint on the hub.

A2A defines no registry, and names direct configuration as one of its three ways to find an agent
[spec]. It has no operation and no published extension for presence, usage or audit records either
[spec], which is why the hub's bookkeeping is the two methods of section 4.

**What a host reports.** A signed report, at least every `relay.heartbeat` (default 15 seconds): its
id, its time in UTC, the versions of fabrikito, Claude Code and the relay's Ruby and TLS library, its
platform, its two team-file digests and whether its file holds additions that are not in force
(section 3), and for each seat the team file places on it:

- whether it is up, and whether its `claude` executable was replaced under it, as `status` works them
  out on that host today;
- whether it is at its input box, as `up` already works out for its `ATTENTION` lines, so that a seat
  that waits for a person on a host with nobody at it is seen from the hub;
- the first line of its progress note (the `Status:` line), cut to 200 characters;
- how many messages from other hosts wait for it, since when, and why;
- any seat running there that the team file now places on another host.

Every ten minutes the relay also asks Claude Code on its host whether it is signed in
(`claude auth status`, which says so with its exit status [docs]), and reports the answer.

The hub's relay keeps the latest report of each host, and signs the directory it makes of them. A host
it has not heard from for three intervals is `unreachable`, with the time of its last report. Every
`FabrikitoFetch` answer carries the newest directory, and each relay checks its signature and keeps
that copy in `<state>/relay/`, with the time it got it.

**`status` shows every seat.** It reads that file and makes no network call. Seats of this host are
shown as today. A seat of another host shows its host, its state and the age of the reading, and `?`
when the reading is older than three intervals:

```
ROLE  SEAT                  HOST    SESSION      STATE           WORKDIR            EXE
em    Engineering Manager   mini    example-em   up              /path/to/checkout  /path/to/claude
fs1   Software Engineer     build1  example-fs1  up, 12 s ago    (on build1)        (on build1)
qa    QA Engineer           build2  example-qa   down, 9 s ago   (on build2)        -
relay: up. hub: this host, listener up. build1: heard 12 s ago. build2: heard 9 s ago.
log: checkpoint 412 (c41d7e02), 40 s ago.
NOTICE fs1: 2 messages from other hosts wait since 09:14 (its input box holds text).
NOTICE build1: its team file differs from the hub's. Compare the hosts: block and each role's host.
```

`status` also names, each in words of its own, so that the usual troubles of a first day can be told
apart:

- a relay that is not running, or that was started again after it stopped, or that runs an older
  version than the checkout;
- on the hub, a listener that is not running, and why (no user for it, no key, a port in use);
- a hub that does not answer; a hub that refused this host's key (the host is not in force there yet:
  run `host reload` on the hub); a hub whose key this host does not accept (reload here);
- a team file with additions that are not in force, and one that does not validate;
- a host whose team file differs from the hub's in the parts the team must agree on, and, in a quieter
  line, one whose file differs elsewhere (section 3);
- a host that is being held to its rate, or whose queue at the hub is full;
- a host whose clock differs from the hub's by more than 30 seconds;
- hosts that run different versions of fabrikito or Claude Code;
- a host where Claude Code is not signed in;
- a seat that is not at its input box, and a seat that runs on a host the team file no longer places
  it on;
- a count between two seats that skipped a number (section 6), and a log chain or checkpoint that does
  not match (section 8).

What another host said about itself is that host's claim, and is shown as such. Times are shown in the
local time of the host that prints them.

`status --hosts` prints the directory itself: each host's id, the short form of its key, whether it is
the hub, when it was last heard, its versions and its seats. The directory also carries the usage
totals and the account's windows (section 9), so that `usage` works on every host.

**Moving a seat** to another host: push its branch (the `fabrikito:handoff` skill commits work in
progress), stop it with `down <role>` where it runs, change `roles.<id>.host`, copy the file to every
host, reload, and run `up <role>` on the new host. Messages that still waited for the seat on its old
host are not delivered there, and their senders are told. Seats that were running keep the roster they
started with, old host included, until they restart, as for any change of the team file today.

`up` refuses to start a seat that the directory shows running on another host. A wrong directory must
not be able to block a start for good, so `up --here <role>` starts it all the same, and that is
recorded in the log.

**With the turn state.** Once [#315](../../../issues/315) records `working` and `idle` and
[#316](../../../issues/316) lists the seats without work, a host's report carries both, the list
covers every host, and the `fabrikito:team-status` skill reads it from `status` for seats of other
hosts. That is an issue of its own, which waits for those two.

## 8. The central message log

**What is in it.**

- **Every message between hosts, recorded by the hub's relay** when it accepts it and before it stores
  it for the receiver: the time, the two roles and their hosts, the message's id, the text, and the
  signed object the sending host made. Then each signed outcome as it passes: stored by the receiver's
  host, waiting and why, delivered, or not delivered and why. So for a message between hosts the log
  shows what today's log cannot show for any message: that it arrived, and when it was put in front of
  the seat, each in the words of the host that knows.
- **Everything each host's `messages.log` holds today,** from every host: every line that `say`,
  `flush` and the `SendMessage` hook write there, as written. This is what covers messages between
  seats of one host, which never pass the hub.
- **What each relay did:** a change of trust it took, a refusal, a restart, a message it would not
  deliver, a start forced with `up --here`.

**Each host keeps a chain of records.** `messages.log` stays what it is on each host: the same five
fields, the same writers. The relay reads it as it grows, and makes one record of each new line and of
each of its own events:

```json
{"host": "build1", "seq": 4182, "time": "2026-12-10T09:14:04.031Z", "kind": "line",
 "data": "2026-12-10T09:14:03\tfs1\tfs2\tsent\tCan you look at the failing case? ...",
 "prev": "sha256:5d0c..."}
```

- `seq` counts a host's records from 1 with no gap. `prev` is the SHA-256 of the bytes of that host's
  previous record.
- `time` is the relay's clock in UTC when it read the line. The line keeps its own local time inside
  it, as written.
- A record is at most 384 KiB as it is sent. A line too long for that is recorded cut, with its full
  length and its SHA-256. The host's own log keeps the whole line.
- The relay keeps every record it has made, in a file of its own. So the hub's copy can be made again
  from the hosts.
- The records travel in the host's reports, and each signed report names the `seq` and hash of the
  host's last record. So a host's records can be checked against that host's key, and the hub cannot
  make up a record for another host.

**What the hub's relay stores.** Each host's records, as received, in a file of that host under
`<state>/hub/log/`. And a chain of its own, numbered and linked the same way and signed with the hub's
host key: one record for each message between hosts and each outcome (the first bullet above), and one
for each batch of records it took from a host, with that host's last `seq` and hash and the hub's
time. So the order in which things reached the hub is itself inside a chain, and not a field that could
be edited afterwards.

- A report must continue where the hub's copy of that host ends. One that does not is refused, with
  where the hub is, and the relay sends from there. If a host sends a different record for a `seq` the
  hub already holds, the hub keeps both and `status` says the chain is broken.
- While the hub does not answer, a relay goes on making records and sends them later. A hub that is
  down for a day loses nothing.

**A chain starts when the relay reads a line, not when the line was written.** Until then a line is
an ordinary file on that host, and anything running there can change it. So the relay reads the log
as it grows, not on a timer, and records as an event of its own a log that was replaced, that shrank,
or whose already-read part no longer has the same hash.

**Checkpoints.** Every ten minutes in which records arrived, the hub's relay writes a checkpoint: its
number, the time, the hash of the checkpoint before it, and for each chain, its own included, the
`seq` and hash it ends with. A checkpoint is a signed object (section 4), signed with the hub's host
key.

- A relay names the last checkpoint it holds when it fetches, and gets every later one. For each it
  checks three things: the signature, with the hub's key from its own trust in force; that it
  continues the chain of the ones it holds; and that its own entry is a record it really sent. Then it
  appends the checkpoint to a file of its own, and writes into its own chain which checkpoint it now
  holds. A mismatch shows in `status` on that host.
- Each message a host sends carries the number and hash of the newest checkpoint that host holds,
  inside what it signs (section 4). A receiving relay that holds a checkpoint of that number compares
  the hashes. So a hub that shows one history to one host and another to the next is found out by the
  first message between them.
- `status` on every host prints the number and the short hash of the newest checkpoint it holds, so
  two people can compare two hosts by eye.

What this gives, and what it does not: the hub cannot change, drop or reorder what it has let any
host see in a checkpoint without that host's copy disagreeing. It can still cut its whole copy back to
an earlier state that is consistent in itself. Only a comparison with another host shows that, so
`log verify` says plainly when it was run without one.

**Reading and checking.**

- `fabrikito log`, on the hub, prints the records of all chains in the order the hub's own chain gives
  them, with options to select a time span, a role or a host. What it prints is escaped, since the
  hub stores each record as it came.
- `fabrikito log verify`, on the hub, checks every chain and every signed end against the keys the
  team file lists, in force or retired; the hub's own chain; every checkpoint's signature and place
  in its chain; every checkpoint against the chains; and what each host wrote about the checkpoints it
  held. It names the chain and the `seq` where something does not match, and ends by saying that it
  was not compared with another host's copy.
- `fabrikito log verify --witness <file>` also checks the hub's log against a checkpoint file, or a
  chain file, copied from another host.
- `fabrikito log verify --dir <folder>` does the same for a copy of the log folder, on any machine
  that has the team file. It checks each chain from its first record, so a copy that lacks the start
  of a chain fails. The log folder is plain files: copying it away regularly is how the owner keeps
  more than one copy, and the docs say so.

**Old keys.** A signature made with a key that was rotated out must still be checkable years later.
The team file lists such a key under the host's `retired` keys (section 3). `log verify` is the only
thing that uses a retired key.

**A hub that is lost.** When the hub's disk is gone, its copy of the log and its own chain are gone
with it, and its key should be treated as lost too. The owner sets up a hub again (the same machine
or another), with new keys, moves the old ones to `retired`, and reloads every host. Each relay then
sees a hub with a new key. It records that, starts a new chain of checkpoints, and sends its own
records again from the first, which it kept. The hosts' chains therefore survive whole, and the
checkpoints each host kept from the old hub still match them. What is lost for good is what was only
on that disk: the old hub's own chain, with its records of the messages between hosts, and the records
of the hub host's own seats, if its state folder was there too. The two ends' records of each message
between hosts, and the sender's line with the text, are in the chains of the hosts that are left.

**One definition of escaping.** A message's text is escaped before it is written to a log, so that a
record stays on one line and holds nothing that acts on a terminal
([The message log](messaging.md#the-message-log)). Three programs write that field today, and the
relay is a fourth. The integrity of the central log does not rest on how a line displays: it is in the
chains, the signatures and the checkpoints. But one definition, in one place, is what every writer
uses, and a test feeds the same texts through every writer and compares the bytes with each other and
with what the writers produce today.

**What is kept out.** The body of a message to or from the security seat is not logged today
([#227](../../../issues/227)), and [#492](../../../issues/492) widens that to every triage role: every
role that holds the triage folder, of which a team file may name more than one after
[#343](../../../issues/343). The same rule, in one function that every writer uses, holds here, and
one thing is added to it:

- the sending host decides, by that rule, and says so inside what it signs. The hub and the receiving
  host keep a body out when the signed object says so, as well as when their own team file does. So a
  host with an older file cannot log what the sender kept out;
- no record on any host, and none of the hub's, then holds the body, nor a hash of it, nor the signed
  object that holds its hash: for a short text, either would confirm a guess. The record says only
  that the signature held;
- `say`'s own records of a paste (what it keeps to recover from a box that held text) are kept free
  of such a body on the receiving host too;
- the text itself has to travel. It is in the sender's outbox until the hub has it, in the hub's queue
  until the receiver's host has stored it, and in the receiver's inbox until `say` has delivered it.
  Each copy is removed at that moment, or when the message expires. No folder keeps a message that
  failed;
- every triage role runs on the hub, however many the team file names. `check` refuses a team file
  that places one elsewhere. So such a body is never on the disk of a host that is neither its
  sender's nor its receiver's.

**Who can read it.** The hub's log folder is the hub user's alone (mode 700, files 600), and a case
holds it to that. Every seat
of the team has a `Read` deny on it except the role `em`, as for the message log today, and that seat
must run on the hub to read it: `check` warns when it does not. Seats of other teams on the hub get a
`Read` deny on it and on the relay's folder, once those folders are there, as they have today on this
team's log, notes and triage records ([Safety](safety.md)). An observer of this team, a role of
another team that may read this team's log and notes, does not get the hub's log: it reads this
host's `messages.log`, as now. All of these are the accident guards they are today, with more in the
file. The listener's user can read none of it. Nothing deletes a record. A chain is continued in a new
file each month.

**What the log still does not hold.** As today: a kickoff, what the owner types into a pane, Claude
Code's own notices, and a native message from a session outside the team. For a message between seats
of one host it holds what the sender's hook wrote, if that seat's hooks ran. And one new limit: a line
that a host wrote but lost before its relay read it (a lost disk) is in no chain, so nothing shows
that it is missing.

## 9. Usage

**For each seat.** Claude Code exports its own usage as OpenTelemetry metrics, on every provider
[docs]. When the team file has a `hosts:` block, each seat is started with the variables for it. They
are set in two places, the seat's generated settings and its launch script, and each is set to an
explicit value, so that a value in the owner's own settings or shell cannot send a seat's figures
somewhere else:

- metrics only: the metrics exporter on, the log and trace exporters set to `none`, and the switches
  that would put prompts, tool details or request bodies into telemetry set off. So no prompt,
  response or tool content is exported;
- to the relay on the same host, over the loopback interface, as JSON. The endpoint and the protocol
  are set with the variables for metrics alone, which win over the general ones [docs], and the
  protocol is named because 2.1.316 does not default to it [docs];
- as the change since the last export, not as running totals, which is also set explicitly, because
  the relay adds the figures up;
- tagged with the seat (`OTEL_RESOURCE_ATTRIBUTES` holding the team, the role and the host), because
  a session's own id changes at every `/clear`.

Which of the two places wins when both are set was not checked, which is why both carry the same
values.

The relay takes the metrics on `127.0.0.1` only, on a port of its own (`hosts.<id>.usage_port`, or one
that `up` picks and records). This is the one place where the relay listens, and only to its own
host. It takes only requests that carry a token `up` made for this team on this host, of at most 1
MiB, complete within 10 seconds, and 4 at a time. The token is the one secret that a host's seats
share. It is kept in a file of its own in `<state>/relay/`, owner-only, and in each seat's generated
settings and launch script, inside the state folder, which is the owner's alone. `check` reports a
token file that group or others can read. From each export the relay keeps two metrics:
`claude_code.token.usage` (input, output, cache read and cache creation tokens, for each model) and
`claude_code.cost.usage`. It drops every other attribute, the account's id and e-mail address among
them. It adds the figures up for each seat and hour and sends them to the hub in its reports.

The hub's relay puts the totals, and the account's windows (below), into the directory it signs
(section 7), so every host has them.
`fabrikito usage`, on any host, prints the totals for each seat, host and the team, for the last 5
hours, 24 hours and 7 days, with the age of the figures. The cost is Claude Code's own estimate at
list prices [docs]. For a subscription it is a measure of how much each seat used, not a bill.

**For the account.** All seats share one Claude account at first, so the figure that stops the team is
the account's: how much of its 5-hour and 7-day windows is used, and when each resets. Claude Code
hands those figures to a status line command, for Pro, Max and Ultra plans [docs]. A plugin script and
`/usage` show the same figures [docs], and no API of Anthropic's reports them for such an account
[docs]. So each seat's generated settings name a status line command of fabrikito's. It saves the two
windows, with the time, into the state folder. Then it runs the owner's own status line command, if
their user settings have one, on the same input, so that a pane looks as it did. It prints nothing of
its own. `say` already allows for status lines below the input box [read].

The limits are the account's, so one seat's reading is every seat's. The hub's relay takes the
reading it received last, not the one that claims the latest time, and `fabrikito usage` prints it
with its age and the seat it came from.

When a window passes `relay.usage_warn` (default 80 percent), the hub's relay tells the engineering
manager, with a notice of the kind section 5 describes: a code and three fields (the window, the
percentage, the reset time), and no text of anyone's. It sends at most one such notice in 5 hours for
the 5-hour window and one in 7 days for the 7-day window, by its own clock, whatever the readings
say. A reading whose reset time is further away than its window is long is not believed.

fabrikito never reads or uses the account's stored login. Claude Code's documentation names a program
that uses the saved login, "such as a tool that shows your usage", as a cause of being logged out
[docs]. Asking Claude Code itself whether it is signed in (section 7) is Claude Code using its own
login. Whether doing that every ten minutes has any effect was not checked.

None of this section was run. [#13](../../../issues/13) plans a notice for a waiting seat and
documentation of `/usage`; this collects the figures that page can only tell the owner how to read by
hand.

## 10. The commands, and what stays per host

| Command | On a team with a `hosts:` block |
|---|---|
| `check` | Validates the whole file's text, and the disk for this host only (section 3). Prints the hosts (id, the key's short form, the hub, and which one this machine is), each role's host, and the Ruby and TLS library the relay would run on. On the hub it verifies the listener's user and key (section 2). Refuses a triage role placed off the hub. Warns about: no host key on this machine; a runtime the relay would refuse; a wildcard listen address; the role `em` placed off the hub. |
| `host init <id>`, `host key`, `host bind` | New: make and print this host's key pair, and record a moved team file (section 3). `host init-listener`, as the listener's user, does the same for the listener's key. |
| `host rotate`, `host rotate --finish` | New: make a second key pair, and switch to it (section 3). |
| `host reload` | New: put the team file's additions in force on this host (section 3). |
| `up` | Starts this host's roles and its relay, on the hub the listener too, and puts the team file in force. A role of another host named on the command line is refused, naming its host. With no role, one line lists the roles that run elsewhere. `up --here <role>` starts a seat that the directory shows running on another host (section 7). |
| `down` | Stops this host's roles. A whole-team `down` also stops this host's relay and listener. It says that seats on other hosts are not touched. `down --yes <role>` still stops a seat that runs here though the team file now places it on another host. |
| `status`, `status --hosts` | Every seat of the team, and the directory (section 7). |
| `say` | Local seats as today, seats elsewhere through the relay (section 5). It refuses a sender that the team file places on another host: such a role cannot speak here. |
| `flush` | A seat of this host only, since the box is on its host. For another host's seat it names the host. |
| `attach`, `view`, `titles`, `migrate` | This host's seats. `view` opens panes for them and prints, for each seat elsewhere, its host and the `attach` command to run there, as `view` already prints `attach` commands on Linux. |
| `log`, `log verify`, `usage` | New (sections 8 and 9). Like the `host` commands, they run on the relay's Ruby and refuse without one. |
| `run-exclusive` | Unchanged: one heavy run at a time on each host. |

A session that `up` starts also gets the host's id in its environment (`TEAM_HOST`), beside the
variables it has today.

What stays per host, on purpose:

- **Disks.** Each host has its own checkout, worktrees, state folder and temp folders. They are never
  shared between hosts: a network share mounted on two hosts would pass each host's mount check and
  then be written by both. The docs say so, and `check` cannot see it.
- **Logins.** The owner signs in to Claude Code and to GitHub on each host, and sets the git identity
  there. Claude Code's documentation says each machine signs in itself and a login file copied from
  another machine is not supported [docs]. Activating a credential is the owner's step, as the hard
  rules already say. Whether one account may be used on a given set of machines is for the owner to
  read in the account's terms: this design only assumes one person's account on that person's hosts.
- **What a new host needs before `up`.** Its own checkout with the files that `repo.copy` copies, the
  tools the bootstrap runs, and someone to answer Claude Code's trust dialog once for each new folder,
  as on any host today.
- **The gate and the merge train.** They run on the engineering manager's host, which therefore needs
  every tool the gate needs.
- **Memory limits.** The watcher of the [memory design](design-resources.md) counts the seats placed
  on its host, an `auto` team limit divides that host's RAM among the teams on that host, and a hold
  and its notices go to that host's seats. Its notices for an engineering manager on another host can
  cross only as codes (section 5). Those codes come with the watcher's own work, which is not built
  yet. Until then such a notice stays on its host.
- **Progress notes and triage records.** A note stays on its seat's host, and its first line travels in
  the host's report (section 7). Triage records stay where the triage roles run, which is the hub.
- **Other teams and observers** ([Safety](safety.md)) are found and read on each host as today.

A team file without `hosts:` is a one-host team, and nothing of this page applies to it: `check`'s
output and each seat's settings, launch script and prompt are byte for byte what they are today, no
key is made, no relay starts and no second Ruby is needed. Two things are not covered by "byte for
byte", and each is named where it happens: the role id `relay` is reserved in every team file, and a
team whose neighbour on the host has a relay gets denies for that neighbour's new folders, as it gets
denies for a neighbour's other folders today.

## 11. When something fails

| What fails | What happens |
|---|---|
| A relay stops | Its session starts it again, a few times. Its host's seats keep working and keep messaging each other. While no relay runs, `say` to another host fails with `NOT-RELAYED` and queues nothing. When the session gives up, each seat of that host is told once. `status` says the relay is not running, and `up` starts it. The hub sees the host as unreachable and keeps what it holds for it. |
| The hub's relay or its listener is down | No message crosses between hosts until it is back. `say` says `queued` and why, and each relay keeps what its seats send until it expires. The seats of one host keep messaging each other. `status` says since when the hub has not answered and shows the directory's age. Senders are told after `notice_after`, and again when a message expires. Log records and usage figures wait on each host. |
| A host is down or cut off from the hub | The hub holds what waits for it. Each sender is told after `notice_after`, and when the message expires, with "its host has not fetched it". |
| The receiving seat is in a turn | `say` types into its input box as today, and Claude Code takes typed text during a turn [measured]. |
| The receiving seat is down, at a dialog, or its box holds text | The message waits in order, the relay tries again and reports why, the sender is told, and when the message expires it is recorded as not delivered (section 5). |
| An answer is lost on the way back | The relay sends the same message again and gets the same answer. The hub stores it once and the seat gets it once. |
| A host stops after it fetched a message | The message is on its disk. It is delivered when the host is back, if it has not expired. After that it is dropped there, and the sender has already been told. |
| A relay cannot know whether a text went in | It stopped while `say` was typing, or `say` pasted and could not press Enter. The next try is announced as a possible repeat (section 5). |
| A message is delivered just as it expires | The receiver's clock and the sender's differ a little, so the sender can be told "not delivered" for a message that then arrives. The receiver's signed `delivered` follows, and the sender is told that too. |
| A disk is full, or a queue is at its limit | The hub refuses with "try again later", and the sender's relay keeps the message until it expires. A relay that has no room for what it fetched does not take it, so the hub keeps it, and the sender is told why it waits. |
| Clocks differ | A message is refused for its time only when it has expired, or claims to expire more than a day ahead. `status` warns past 30 seconds. The central log orders by the hub's own chain. |
| Team files differ | The listener and each relay follow the trust they have in force. A message from a role that the reader's file places elsewhere, or signed by a key it does not hold, is not delivered, the sender is told why, and `status` names the host whose file differs (section 3). |
| A host runs an older fabrikito | `status` names it. The hub answers the extension's current version and the one before it, for one release (section 4), so the hub is upgraded first and the other hosts after it. |
| The hub is lost for good | Section 8: a new hub, new keys, and every host sends its records again. |
| A copy of the team file is started on a team host (a test copy) | A host's key folder records the team file it was made for, and a relay started from any other team file refuses to use it. So a throwaway copy cannot speak as the host. Its own state folder and tmux server are what keep it apart today, and that does not change. |

## 12. Later: Windows, other providers, other harnesses

Not built by this design's issues. What the design does so that each stays possible:

- **Windows hosts.** What crosses the network is HTTPS and JSON, a host that is not the hub needs no
  open port, the relay and the commands talk through files, and the relay uses threads and Ruby's own
  TLS, with nothing that needs `fork`, a Unix socket or tmux. A Windows port still has to bring what
  fabrikito as a whole needs there: Ruby and a shell, a platform layer as the
  [Linux design](design-linux.md) added, and a way to hold a seat without tmux and to put text into
  it. Claude Code runs natively on Windows and documents background sessions as its way to run several
  sessions with no terminal multiplexer, as a research preview [docs]. Seats under WSL 2 are Linux
  seats.
- **Other model providers.** A provider is a set of environment variables for a seat [docs], so a
  per-role provider is a launch-script matter. What this design uses works on every provider:
  same-machine messaging, hooks and the usage metrics [docs]. One thing does not: the account's limit
  windows exist only for some subscription plans, so a seat on another provider adds to the totals and
  to no window.
- **Other harnesses.** The relay needs four things from whatever runs a seat: start it, put a text in
  front of it, say what state it is in, and report its usage. The first set is Claude Code in tmux.
  Another harness brings its own set on its host, and nothing on the wire changes.
- **An agent that is not fabrikito's.** A harness that speaks A2A itself, or is wrapped by one of the
  A2A project's own bridges, could send to a seat's endpoint on the hub. That needs additions, all
  later: a key for it in the team file and a way for it to sign, or a rule for what an unsigned
  message from such an agent may be; a way for the hub to call out to that agent's own endpoint; the
  0.3 wire format; and tasks for callers that expect an answer on a task. Whether such a client can
  present a client certificate at all was not checked.
- **A cleaner way into a seat.** Claude Code's plugin scripts can submit a prompt to their own session
  when it is idle, and are given each message the session sends or receives [docs]. That is documented
  for every provider and was never run here. If it holds unattended, the relay could hand a message to
  a seat without typing, and a seat could use `SendMessage` with the name of a seat on another host.
  One issue measures it. Nothing else depends on the result.
- **A key for each seat**, once [#29](../../../issues/29) gives seats their own OS users.
- **The owner's voice across hosts**, with a key of its own whose passphrase the owner types for each
  message, so that no process on any host can use it (section 6 says why the simpler form was
  dropped).
- **Hiding a message from the hub.** Encrypting each text for the receiving host's key, so that the
  listener and the hub carry what they cannot read. The hub records the text today, so this needs a
  decision on what the central log then holds.
- **A faster way to revoke.** A signed notice from the hub that makes every relay refuse a key at
  once, before its own team file is updated. It can only take trust away. It is left out of the first
  release because it would also let a hub that was taken over cut hosts off.

## 13. How it is tested

A new e2e area, `hosts`, runs three "hosts" on one machine. Each has what a host has of its own: a
state folder, a tmux server, a run lock, a clone of the run's bare repository, a copy of the team
file and a key folder. The listener binds `127.0.0.1` on a port the kernel picks, and runs as the same
user through the test switch of section 2. The seats run the stand-in `claude`. The tmux guard keeps
each host's commands on its own server, so a case that passes shows that nothing reached across by
tmux. The area needs the relay's Ruby and prints a counted skip on a host that has none.

- **A message crosses.** `say` on host A: the stand-in's key log on host B holds exactly the label
  with A's host in it and the text, with `| ` before each further line; A's log says `relayed` and
  B's `delivered`; the central log holds the hub's record and B's signed outcomes under one id.
- **An outsider.** A client with a key that is not pinned is refused in the handshake, a client that
  puts a pinned certificate behind its own is refused, and the listener's count of parsed requests
  does not move. A peer that connects and sends nothing does not delay a pinned client.
- **Each check of section 6**, one case for each reason, at each place that can meet it, none stored
  and each recorded. Among them: a role the peer does not host; a signature that does not
  verify; an A2A field that differs from the signed object; `owner`, `launcher` and `live-test` as
  senders; text under the `fabrikito` label; a notice code from a host that may not send it, and to a
  role that may not get it; a text with a control character; an expired message; one that expires too
  far ahead; a full queue.
- **The hub cannot change anything.** A stand-in hub changes, one at a time, a message's text, its
  sender, its receiver, its checkpoint hash, a notice's field and an outcome, and replays an old
  message. The receiving relay delivers none of them and the sending relay accepts no false outcome.
  A hub that drops a message and says nothing leaves the sender with its notice after `notice_after`.
- **The listener cannot change anything either.** The same cases, with the changes made in the spool
  folder: the hub's relay catches each.
- **The parser.** A request with `Transfer-Encoding`, with a header twice, with no `Content-Length`,
  with a target that only matches after decoding, and one that sends a byte at a time past the
  request's deadline: each refused.
- **Names from the network.** A message id, a role in a URL or a host in a record that holds `/` or
  `..` makes no file outside the folders it belongs in.
- **A label in the text.** A text whose second line starts with a label, in plain form and in the
  spellings that got past the kickoff's check, is either refused or typed with `| ` before it. No case
  puts a bare label at the start of a line in the stand-in's key log. Each class of character that may
  not be typed is fed through `say` and through the relay, and both refuse it.
- **Once only.** The same message sent twice is stored once and delivered once, also when the queue
  filled in between.
- **A seat that cannot take it.** A box that holds text: no line is written for the tries, the message
  is delivered when the box is cleared, the sender gets one notice after `notice_after`, and with the
  box never cleared the message expires, the sender gets one more notice, and the text is in no outbox,
  queue or inbox on any host afterwards. A text that was pasted and not sent is announced as a possible
  repeat at the next try.
- **A host that is away, and a hub that is away.** The message waits and is passed on when the relay
  is back. With the hub stopped, `say` says `queued`, and the message is delivered after the hub
  returns, or the sender is told when it expires first. With no relay on the sending host, `say`
  fails and queues nothing.
- **The owner.** No message crosses as the owner, whatever the sending host puts into it.
- **Trust changes.** A key taken out of the hub's file is refused within a heartbeat with no command
  run, and that host's waiting messages are dropped. A key added is refused until `host reload`, and
  accepted after it. A relay started again keeps the trust it had. A team file with a mistake in it
  closes the relay to other hosts.
- **Status.** A seat of another host with its age, `?` after three intervals, and one case for each
  line section 7 lists.
- **The log.** Every chain and signed end verifies. A changed byte, a removed record and two records
  swapped each fail `log verify`, which names the chain and the `seq`. A hub log cut short fails
  against another host's checkpoint file. A checkpoint whose entry for a host differs from what that
  host sent shows in that host's `status`, and so does a hub that serves two histories. After a hub is
  set up anew, the hosts' records arrive again and verify.
- **Escaping.** The same texts through `say`, the hook and the relay give the same bytes.
- **Bodies kept out.** A message to the security seat from another host is delivered, and neither its
  text nor a hash of it is in any log, record or folder on any host afterwards. A team file that
  places a triage role off the hub is refused.
- **Usage.** A usage export posted with a seat's tag and token shows in the hub's totals and in
  `usage` on another host. One without the token is refused. No attribute beyond the kept ones is
  stored. A reading that claims a later time does not replace one that arrived later.
- **One host, no block.** Without `hosts:`, the output of `check` and each seat's settings, launch
  script and prompt are byte for byte the base's, and no relay and no key exist.
- **The stop guard.** The relay and the listener are stopped and started through one function that,
  under test, refuses a process outside the run, as the memory watcher's signals are.

What one machine cannot show: two process tables, two platforms, a real network, a second OS user for
the listener, and real Claude Code, since the stand-in has no messaging, no status line and no
metrics. So one issue measures the transport and the listener's own user between a macOS host and an
Ubuntu host before either is built, one measures Claude Code's side with real sessions, and the last
is a live check with real sessions on both hosts. The last two need the owner's word, because they use
the account. The live check also runs the A2A project's own test kit and command-line client against
the hub. The Linux CI job runs the `hosts` area with Ubuntu's own Ruby, so every pull request has one
run that did not skip it. A pull request of these issues is not reviewed on a run that skipped the
area.

## 14. Out of scope

- Starting, stopping or changing a seat on another host over the network.
- The owner's voice across hosts (section 6).
- A hub on a public address. The hosts are on one private network.
- Worktrees, state or temp folders shared between hosts.
- Moving a seat's progress note with the seat, and triage roles off the hub.
- More than one hub, and a hub that fails over. More than one role that may read the log or get the
  warnings: `em` is a fixed id today [read], and a team with several managers gives those to one.
- Encrypting the log's bodies at rest, and hiding a message's text from the hub on its way.
- A key for each seat ([#29](../../../issues/29) first).
- Stopping seats when usage reaches a budget. This design collects, shows and warns once.
- The memory watcher's notices to a manager on another host. They come with that watcher
  ([#423](../../../issues/423)).
- Windows hosts, other providers, other harnesses, agents that are not fabrikito's, A2A tasks,
  streaming, push notifications and the 0.3 wire format (section 12).

## 15. Implementation issues

Thirty-one issues, in milestone v0.6.0, filed as [#517](../../../issues/517) to
[#547](../../../issues/547). Each is meant for one seat and one pull request. Where an
earlier plan had one issue that was too large, it is now two or three with one letter (F1 and F2).

They start as two lines of work:

- **The launcher's line:** B, C, D, E. They edit `fabrikito` and `lib/team_config.rb`, each of which
  is one file, so they run one after another.
- **The relay's line:** F1, F2, G, H, I. Their code is new, under `lib/relay/` and in one more new
  file, and their tests start the processes directly, so they edit neither of those two files. They
  run one after another too, since they share `lib/relay/` and one e2e area. The line starts when C
  is done, because it uses C's keys.

J joins the two lines. From J on, the issues run one after another: J, K1, K2, L, M, N1, N2, N3, O,
P1, P2, Q, R, S, T, U, and V and Z when what they wait for is on `main`. Nearly every one edits
`fabrikito` or `lib/team_config.rb`, and all of them share `lib/relay/` and the `hosts` e2e area.

| Order | Issue | Runs beside | Files |
|---|---|---|---|
| 1 | A ([#517](../../../issues/517)). Measure the transport and the listener's user on two real hosts | B (no code shipped) | a report as a comment on the issue; this page where the result changes it |
| 1 | B ([#518](../../../issues/518)). `hosts:` and `relay:` in the team file, and `check` | A | `lib/team_config.rb`; `fabrikito` (`cmd_check`); `lib/host.sh`; `teams/example.yaml`; `test/e2e/config.sh`, `test/e2e/lib.sh`; `docs/team-file.md`; the release notes |
| 2 | C ([#519](../../../issues/519)). The host key | (alone) | new `lib/host_key.rb`; `lib/platform.rb`; `fabrikito` (the `host` command, the refusals without a key); `lib/team_config.rb` (the denies); `test/e2e/config.sh`, `settings.sh`; `docs/commands.md` |
| 3 | D ([#520](../../../issues/520)). Per-host values, and checks against this host's disk | F1 | `lib/team_config.rb`; `fabrikito` (`cmd_up`, the session's environment); `test/e2e/config.sh`, `launch.sh`, `settings.sh`; `docs/team-file.md` |
| 4 | E ([#521](../../../issues/521)). The commands act on this host's seats | F2 | `fabrikito` (`cmd_up`, `cmd_down`, `cmd_status`, `cmd_say`, `cmd_view` and the others); `lib/team_config.rb`; `test/e2e/launch.sh`, `say.sh`, `view.sh`; `docs/commands.md`, `docs/how-it-works.md` |
| 3 | F1 ([#522](../../../issues/522)). The listener: the runtime, the gate, the test area and pinned TLS | D | new `lib/relay/`; new `test/e2e/hosts.sh`; `test/e2e.sh` (`AREAS`); `CLAUDE.md`, `README.md`, `docs/gate.md`, the PR template and `.github/workflows/linux.yml` (the gate line); `docs/testing.md` |
| 4 | F2 ([#523](../../../issues/523)). The listener: the limits, the parser and the two folders | E | `lib/relay/`; `test/e2e/hosts.sh`; new `docs/hosts-wire.md` |
| 5 | G ([#524](../../../issues/524)). The signed form, the card and the A2A answers | (alone) | `lib/relay/`; new `lib/typed_text.rb`; `test/e2e/hosts.sh`; `docs/hosts-wire.md` |
| 6 | H ([#525](../../../issues/525)). The hub's queue: record, store, fetch, report | (alone) | `lib/relay/`; `test/e2e/hosts.sh`; `docs/hosts-wire.md` |
| 7 | I ([#526](../../../issues/526)). The relay's loop: post, fetch, check, store | (alone) | `lib/relay/`; `test/e2e/hosts.sh`; `docs/hosts-wire.md` |
| 8 | J ([#527](../../../issues/527)). The relay in a team: `up`, `down`, `status` | (alone) | `fabrikito` (`cmd_up`, `cmd_down`, `cmd_status`, `cmd_check`, the skips); `lib/team_config.rb` (the reserved session, the denies); `lib/relay/`; `test/e2e/hosts.sh`, `settings.sh`; new `docs/hosts.md`; `docs/how-it-works.md`, `docs/commands.md` |
| 9 | K1 ([#528](../../../issues/528)). Changes of trust: what is in force, and reload | (alone) | `fabrikito` (`host reload`, `cmd_up`, `cmd_status`); `lib/relay/`; `lib/team_config.rb`; `test/e2e/hosts.sh`; `docs/commands.md`, `docs/safety.md` |
| 10 | K2 ([#529](../../../issues/529)). Rotating a key | (alone) | `fabrikito` (`host rotate`); `lib/host_key.rb`; `lib/relay/`; `test/e2e/hosts.sh`; `docs/commands.md`, `docs/hosts.md` |
| 11 | L ([#530](../../../issues/530)). `say` across hosts: the sending side | (alone) | `fabrikito` (`cmd_say`, the sender rules); `lib/typed_text.rb`; `lib/relay/`; `test/e2e/hosts.sh`, `say.sh`; `docs/messaging.md` |
| 12 | M ([#531](../../../issues/531)). Typing a message into a seat | (alone) | `fabrikito` (`say`'s delivery, `cmd_status`); `lib/relay/`; `test/e2e/hosts.sh`, `say.sh`; `docs/messaging.md`, `docs/safety.md` |
| 13 | N1 ([#532](../../../issues/532)). Outcomes, and what a sender is told | (alone) | `lib/relay/`; `fabrikito` (`cmd_status`); `test/e2e/hosts.sh`; `docs/messaging.md`, `docs/hosts-wire.md` |
| 14 | N2 ([#533](../../../issues/533)). Notices between hosts | (alone) | `lib/relay/`; `test/e2e/hosts.sh`; `docs/messaging.md`, `docs/hosts-wire.md` |
| 15 | N3 ([#534](../../../issues/534)). Bodies that are kept out of the log | (alone) | `fabrikito` (`say`'s records); `lib/log_message.sh`; `lib/relay/`; `test/e2e/hosts.sh`, `say.sh`, `hooks.sh`; `docs/messaging.md` |
| 16 | O ([#535](../../../issues/535)). What a seat is told: the prompt, the skills, the settings | (alone) | `roles/common.md`; `lib/team_config.rb`; `plugin/skills/` (six skills); `test/e2e/prompts.sh`, `skills.sh`, `settings.sh` |
| 17 | P1 ([#536](../../../issues/536)). The directory, and `status` for every seat | (alone) | `lib/relay/`; `lib/team_config.rb` (the digests); `fabrikito` (`cmd_status`); `test/e2e/hosts.sh`; `docs/commands.md`, `docs/hosts-wire.md` |
| 18 | P2 ([#537](../../../issues/537)). What `status` says when something is wrong | (alone) | `lib/relay/`; `fabrikito` (`cmd_status`, `cmd_up`); `test/e2e/hosts.sh`, `test/e2e/fake-claude.c`; `docs/commands.md`, `docs/troubleshooting.md` |
| 19 | Q ([#538](../../../issues/538)). Each host's chain of records, and the hub's copy | (alone) | `lib/relay/`; `fabrikito` (`cmd_status`); `test/e2e/hosts.sh`; `docs/messaging.md`, `docs/hosts-wire.md` |
| 20 | R ([#539](../../../issues/539)). Reading and checking the log | (alone) | `fabrikito` (`log`, `log verify`, the escaping); new `lib/log_field.rb`; `lib/log_message.sh`; `lib/team_config.rb`; `lib/relay/`; `test/e2e/hosts.sh`, `hooks.sh`, `say.sh`; `docs/messaging.md` |
| 21 | S ([#540](../../../issues/540)). Checkpoints, and a hub that is lost | (alone) | `lib/relay/`; `fabrikito` (`log verify`, `cmd_status`); `test/e2e/hosts.sh`; `docs/messaging.md`, `docs/hosts-wire.md` |
| 22 | T ([#541](../../../issues/541)). Usage for each seat | (alone) | `fabrikito` (the launch script, `usage`); `lib/team_config.rb`; `lib/relay/`; `test/e2e/hosts.sh`, `settings.sh`, `launch.sh`; `docs/commands.md` |
| 23 | U ([#542](../../../issues/542)). The account's limit windows, and the warning | (alone) | new `lib/usage_line.sh`; `lib/team_config.rb`; `lib/relay/`; `fabrikito` (`usage`); `test/e2e/hosts.sh`, `settings.sh`, `hooks.sh`; `docs/commands.md` |
| after M | V ([#543](../../../issues/543)). The verified line for a message from another host | (when #332 to #334 are on `main`) | `lib/relay/`; the checking hook of #334; `fabrikito` (`say`'s delivery); `lib/team_config.rb`; `test/e2e/hooks.sh`, `hosts.sh` |
| any time | W ([#544](../../../issues/544)). Measure Claude Code's side with real sessions | anything (no code shipped) | a report as a comment on the issue |
| after U | X ([#545](../../../issues/545)). The hosts page, and the docs together | Y | `docs/hosts.md`; the other docs; `teams/example.yaml`; the release notes |
| after U | Y ([#546](../../../issues/546)). A live check on two real hosts | X | a report as a comment on the issue; this page |
| after P1 | Z ([#547](../../../issues/547)). The turn state and the seats without work, for every host | (when #315 and #316 are on `main`) | `lib/relay/`; `fabrikito` (`cmd_status`); `plugin/skills/team-status/SKILL.md`; `test/e2e/hosts.sh`, `skills.sh` |

A comes first because F1 and J rest on what it finds on macOS. On the launcher's line, C reads B's
parsed hosts, D needs to know which host this is, and E acts on D's values. The relay's line starts
after C, whose key pair and key folder it uses. F2 fixes the form of what the listener is told, G the
form of a relay's trust file, H stores what G accepts, and I talks to H. K1 to U each build on the one
before. W needs the owner's word before it starts. Nothing waits for it, but its result can change L,
M, O, P2, T and U, so it is best run before L.

**What needs a person, or more than one machine.** A and Y need a second host that the seat can
reach, someone at the Mac's screen to answer what macOS asks, and an administrator to create the
listener's user. W and Y run real sessions, which uses the account. The engineering manager asks the
owner for each before the issue starts. No other issue needs any of that: where the design has a
second OS user (F2, J), the issue holds the form with stand-ins, and Y checks the real thing. One
more thing is the owner's step: from F1 on, every host that runs the gate needs the relay's Ruby
installed (next paragraph).

**The gate.** From F1 on, the gate checks the relay's files with the relay's Ruby and runs the `hosts`
e2e area on it. So every host that runs the gate needs Ruby 3.2 or newer with OpenSSL 3 or newer,
from its package manager, beside the system Ruby that the launcher runs on, and `check` names a
missing one. That is the decision log's E9, which is in the owner's review. On a host without that
Ruby the gate says so and prints a counted skip, so the rest of it still runs there. The Linux CI job
always has one. A pull request of these issues is not reviewed on a run that skipped the area.

**Shared with other work in flight.** These issues edit files that open issues of other designs edit
too: `fabrikito`, `lib/team_config.rb` and the e2e areas for settings, prompts and hooks. They are
the memory design's issues ([#423](../../../issues/423) to [#428](../../../issues/428)), the message
check ([#332](../../../issues/332) to [#334](../../../issues/334)), the turn state
([#315](../../../issues/315), [#316](../../../issues/316)), the tmux server for each team
([#319](../../../issues/319), [#320](../../../issues/320), [#323](../../../issues/323)), more than
one role that holds the triage folder ([#343](../../../issues/343)) and the log rule for triage roles
([#492](../../../issues/492)). This page does not order one design against another.
The engineering manager does, so that one issue at a time is in flight on each of those files. Their
records (the turn state, the message check's key and failures, the watcher's log) are kept in a state
folder, so they are per host with no change. What ties in:

- the relay's session and the memory watcher's are started by one helper, which whichever lands
  second takes from the first;
- "a triage role" here is every role that holds the triage folder. That is the role `sec` until #343
  lets a team file name more. A second holder placed off the hub is then refused too, and its
  messages are kept out of the log as #492 says;
- the relay runs no tmux command of its own, so the rule of #319 holds for it;
- V needs the message check, and Z the turn state;
- the watcher's notices to a manager on another host need codes that come with the watcher.

Each issue updates the docs for what it changes. X checks them together.

### A. Measure the transport and the listener's user on two real hosts

No product code. It needs a macOS host and an Ubuntu 24.04 host on one network, a person at the Mac's
screen, and an administrator on the hub host. It runs no Claude Code session, so it uses nothing of
the account.

Acceptance criteria:
- A comment on the issue gives the commands and what each printed, so that anyone can repeat the run.
  Each row below is "observed" or "could not be checked", with why.
- A listener and a client set up as section 6 says (TLS 1.3, the peer's own key pinned, the standard
  library only) talk in both directions between Homebrew's Ruby on macOS and Ubuntu 24.04's own Ruby:
  served when pinned, refused in the handshake when not. The comment names each side's Ruby, TLS
  library and the cipher agreed.
- On macOS, a listener started from a tmux session with no terminal attached, as a second OS user
  through `sudo`, takes a connection from the other host. A client started from tmux as the owner
  reaches the other host. Both with the application firewall on and off, and with and without the
  team's `wrapper`. The comment records every dialog macOS shows and what answers it.
- How the owner's session stops that listener and starts it again, on each platform, since one user
  cannot signal another's process.
- The `sudo` rule in the form section 2 gives, compared with the system's own way to run a process as
  another user (a launchd daemon on macOS, a systemd unit on Linux): what each needs set up, and which
  the design should use on each platform.
- The two folders of the spool, on macOS and on Linux: which owner, group and modes give each folder
  one writer and let the other side only read (or, for `in/`, read and remove), and how `check` can
  verify that.
- The same over a VPN address, where the hosts have one.
- The cost: the time of one handshake, and the idle CPU and memory of a listener that holds three
  requests open.
- The comment says which sentences of this page the result changes. If a listener or a relay under
  tmux cannot do its work on macOS, it proposes what starts it instead, before F1 and J begin.

### B. `hosts:` and `relay:` in the team file, and `check`

Acceptance criteria:
- Without `hosts:`, the output of `check` and each seat's generated settings, launch script and
  rendered prompt are byte for byte the base's. No command looks for a key or for a second Ruby.
- `hosts:` takes, for each host (an id in the form of a role id): `key` (a P-256 public key as text,
  or a list of two), `retired` (a list of such keys), `hub` on exactly one host (`address`, `key`,
  `user`, `spool`, and optionally `listen`), `ruby`, `usage_port`, and the per-host `repo.path`,
  `storage`, `state`, `sessions.claude.wrapper`, `other_teams` and `limits`. `roles.<id>.host` names a
  host and is required for every role when the block is there. `relay:` takes `heartbeat`,
  `notice_after` and `give_up_after` (durations, the last at most 24 hours) and `usage_warn` (a
  percentage, or `off`), with section 3's defaults. This issue reads and shows the per-host values. D
  acts on them.
- A file with one host needs no `hub`. An entry with `retired` keys and nothing else is a host that
  has left: no role may name it.
- Every command refuses, naming the key: an unknown key; a role without `host` or with an unknown
  one; a host without `key`; no hub or two when there are two hosts or more; a key or an address that
  is not well formed; one key on two hosts; a duration or a percentage it cannot read; a role that
  holds the triage folder placed off the hub; and a `hub.spool` that is, holds or sits inside the
  state folder, the repository or a seat's folder.
- The role id `relay` and a `roles.<id>.session` of `<prefix>-relay` are refused in every team file,
  and the release notes' upgrade steps say so.
- `check` prints the hosts (id, the key's short form, the hub and its address) and each role's host.
  It warns when `em` is not on the hub, and for a wildcard `listen`.
- One rule finds the relay's Ruby: the variable `FABRIKITO_RELAY_RUBY`, else the first `ruby` on the
  `PATH`. C adds this host's `hosts.<id>.ruby` in front of both. `check` prints the Ruby and the TLS
  library found, with the oldest versions tested, says when the relay would refuse them and what to
  install, and warns when the TLS library's date is more than a year old. A helper in
  `test/e2e/lib.sh` uses the same rule, so that a case which needs that Ruby can print a counted skip
  without it.
- Until E lands, `up` refuses a team file with more than one host, and says so. `check` says of the
  block exactly what this version does with it, and each later issue updates that sentence.

### C. The host key

Acceptance criteria:
- `host init <id>` makes an ECDSA P-256 key pair and a self-signed certificate in this team's own key
  folder (the folder mode 700, the key file created owner-only, never created open and closed
  afterwards), records the team's name and the team file's real path, prints the `key:` line, and
  refuses to overwrite. It needs no entry for that host in the team file yet. It runs on the relay's
  Ruby, found by B's rule, and refuses without one, naming the variable. `host key` prints the line
  again. `host bind`, run at a terminal, records a team file that was moved.
- `host init-listener`, run as the listener's user, makes the listener's pair in that user's own
  folder and prints the line for `hub.key`.
- A variable places the key folder for a test, as `FABRIKITO_RUN_LOCK` does for the run lock, so that
  several "hosts" on one machine each have their own.
- No command prints or logs a private key: a case searches every output and log of the run for it.
- A key folder that is a link, is not the user's own, or that group or others can write to, by mode or
  by ACL, is refused. On macOS `host init` marks the folder as excluded from Time Machine.
- A key folder made for another team file is refused: the case of a test copy.
- "This host" is the entry whose key matches. `check` marks it, and from now on reads the relay's
  Ruby from this host's `ruby` first. With a block and no matching key, `check` says so and names
  `host init`, and `up`, `down`, `status`, `say`, `flush`, `attach`, `view`, `titles` and `migrate`
  each refuse with one line that says the same.
- Every seat's settings carry a `Read` and an `Edit` deny on the key folder, in both spellings, only
  when the block is there.

### D. Per-host values, and checks against this host's disk

Acceptance criteria:
- A seat's settings, prompt and launch script are generated from this host's values (`repo.path`,
  `storage`, `state`, the wrapper, `other_teams`, `limits`). A value not set for the host is the
  top-level one.
- The figures of `limits:` (the `auto` team limit, the RAM) count this host's roles only.
- The checks against the disk cover this host's values and roles only. `check` prints "not checked on
  this host" for a role of another host. A case: a file whose other host's `repo.path` does not exist
  here passes, and this host's missing path still fails.
- A session that `up` starts has `TEAM_HOST` in its environment.
- Without a `hosts:` block, everything is byte for byte the base's.

### E. The commands act on this host's seats

Acceptance criteria:
- `up` with no role starts this host's roles in file order, and prints one line with the roles that
  run on each other host. `up <role>` for a role of another host is refused, names its host, and
  starts nothing. The refusal B gave `up` for a file with more than one host is gone.
- `down`, `attach`, `titles`, `migrate` and `flush` act on this host's seats. Named with another
  host's role, each refuses and names the host. A whole-team `down` says that seats on other hosts are
  not touched. `down --yes <role>` still stops a session of that role that runs here though the file
  places it elsewhere, and `status` names such a session.
- `view` opens panes for this host's seats and prints, for each seat elsewhere, its host and the
  `attach` command to run there.
- `status` has a `HOST` column. For a seat of another host it shows the host and makes no tmux,
  process or folder test. The live state comes with P1.
- `say <role>` for a seat of another host refuses, and says that messages between hosts come with L.
  `say all` reaches this host's seats and names the roles it did not reach.
- `say` refuses a sender (`TEAM_ROLE`) that the team file places on another host.
- All of this only with a `hosts:` block. Without one, the output of `status` and of `say all` is the
  base's too.

### F1. The listener: the runtime, the gate, the test area and pinned TLS

Needs C, and A's result on macOS. The tests start the listener directly: this issue does not edit
`fabrikito`.

Acceptance criteria:
- The code is under `lib/relay/`. It runs on Ruby 3.2 or newer with OpenSSL 3 or newer, with no gem,
  and refuses anything else with section 2's message.
- The gate checks these files with the relay's Ruby, found by B's rule, and where none is found it
  says so and counts them as skipped. The gate's line is changed everywhere it is written: `CLAUDE.md`,
  `README.md`, `docs/gate.md`, the PR template and the Linux CI job.
- From this issue on, every host that runs the gate needs that Ruby (3.2 or newer with OpenSSL 3 or
  newer, from the package manager) beside the system Ruby that the launcher runs on: the decision
  log's E9. Installing it is the owner's step. `docs/gate.md` says so, and `check` names a missing
  one.
- The listener binds one address. It takes TLS 1.3 only, with a client certificate whose own key is
  in the trust it was given, checked in the handshake and again on the finished connection. No session
  is resumed and no ticket is given. Cases: a pinned client is served; an unpinned one is refused in
  the handshake and no request of it is parsed; an unpinned certificate with a pinned one behind it is
  refused.
- TCP is accepted first, and each handshake runs in a thread of its own with 5 seconds to finish. A
  peer that sends nothing does not delay another client.
- The new `hosts` e2e area starts the listener on `127.0.0.1` with a port the kernel picks, and stops
  it through one function that, under test, refuses a process outside the run. Later issues stop the
  relay through the same function.
- The area has a helper that makes a "host" for later issues: a state folder, a tmux server with its
  own guard root, a run lock, a clone, a copy of the team file and a key folder. A case shows that a
  tmux call from one "host" to another's server is refused by the guard.
- The area passes on macOS and in the Linux CI job, and prints a counted skip where no accepted Ruby
  is found. The PR states how long the area takes, and the CI job's time limit still holds with it,
  raised if that is needed.
- The PR states the listener's idle CPU and memory.

Get a second opinion from a fresh reviewer: this code listens on a network.

### F2. The listener: the limits, the parser and the two folders

Acceptance criteria:
- At most 16 peers that have not proved a key at once, and 2 from one address. A host that has proved
  its key may hold 3 connections and send many requests on each. What unproved peers are refused for
  is one record for each address and minute.
- The parser, one case for each point: `Content-Length` required; `Transfer-Encoding`, a header given
  twice and a folded header refused; a request line and headers of at most 8 KiB; a body of at most
  512 KiB; a time limit on every read, and 30 seconds for a whole request; the target compared as
  sent with the fixed routes, and anything else `404`; JSON read by the plain parser, which builds no
  objects.
- The two folders of section 2. The listener writes each request it takes into `in/`, as one file
  under a name of its own making, and what it refused as a record of the same kind. It reads its
  answer, the trust and the limits from `out/`. It runs from the code in `out/` and opens no other
  file of the team: a case runs it with a home folder and a state folder it cannot read.
- The form of what the listener is told in `out/` (the keys in force, each role's host and title, the
  limits) is fixed here, on a new page, `docs/hosts-wire.md`.
- The code that reads `in/` for the relay opens nothing through a link, takes only a plain file that
  the listener's user owns and that has one name, and looks at a file's size first. Cases: a symbolic
  link in `in/`, a second name for a file of the owner's, and a file over the limit are each left
  unread and recorded.
- A second OS user cannot be made in a test. So under a test switch the listener runs as the same
  user, and the cases above use files made by that user. That the listener's real user cannot write
  to `out/` is a row of Y.

Get a second opinion from a fresh reviewer: this code listens on a network.

### G. The signed form, the card and the A2A answers

Acceptance criteria:
- One piece of code makes and checks signed objects as section 4 says: the bytes as they are, a fixed
  first line for each kind, the signing host and key named in the bytes, ECDSA P-256 with SHA-256. A
  reader takes section 4's three steps in order. Cases: a signature made for one kind does not verify
  as another; an object signed by a key that is not in force for the host it names is refused; each
  field with a wrong form is refused.
- One file, `lib/typed_text.rb`, defines the text that may be typed: no character that `say` removes,
  no U+2028 or U+2029, and not the closing tag of Claude Code's wrapper for pasted text. It runs on
  the system Ruby too, since `say` will load it (L). A case shows that it refuses exactly what `say`'s
  own cleaning changes today, and those three more.
- The checks of section 6 on a message, as one piece of code that the listener runs with the peer's
  proved key and that a relay will run with its trust in force (H and I add those cases): one case for
  each reason, at the listener. Among them: a message whose id, `contextId` or part differs from its
  signed object; a `contextId` that is not the one for the two roles; a notice whose code the sending
  host may not send, or whose receiver may not get it, or with a field of a wrong form.
- Each refusal is recorded: the time, the peer host, the reason, never the text.
- A refusal is the error of section 4: A2A's own for `version` and `extension`, JSON-RPC's own for
  bytes that are not JSON or not a request, and `-32000` with the reason and whether to try again for
  the rest. The other ten A2A operations answer as section 4 says.
- The card of section 4 is served for each role of the team. A case checks every field the 1.0
  protobuf requires, and that the card names the hub's endpoint.
- No file or folder name comes from a string the peer chose (cases with `/` and `..` in a message id,
  a role and a host), and no message text is in any command line.
- `docs/hosts-wire.md` gains each signed object's fields and first line, the form of a relay's trust
  file, the refusal reasons, the reasons of an outcome, and the table of notices.

Get a second opinion from a fresh reviewer: this code decides what is accepted from the network.

### H. The hub's queue: record, store, fetch, report

Acceptance criteria:
- The hub's relay takes each request from `in/` and makes every check of section 6 again, in order,
  with its own trust in force. A case changes a request in `in/`, as a listener that was taken over
  could: the relay refuses it.
- An accepted message is first recorded (a numbered, chained record in the hub's own log, with the
  text unless it is kept out), then stored for the receiver's host under `<state>/hub/`, then
  answered through `out/`. The same message from the same host again gets the same answer, one record
  and one stored copy, also when the queue has filled in between.
- Section 6's rate and queue limits hold: a host past its rate and a full queue each answer "try again
  later", and nothing that was stored is dropped.
- `FabrikitoFetch` returns what is stored for the calling host, each message as it was posted, and
  holds for up to 25 seconds when nothing is. `FabrikitoReport` takes a signed report and the outcomes
  with it. Both refuse a host that names another. On `stored`, the hub removes its copy of the text.
- A message that no host has fetched when it expires is recorded as not delivered, with an outcome the
  hub's relay signs, and its text is removed from the queue.
- The hub's relay keeps a body out of its record when the signed object says so, or when its own team
  file does.
- `<state>/hub/` is mode 700 and its files 600: a case holds them to that.

### I. The relay's loop: post, fetch, check, store

Acceptance criteria:
- A message file in the relay's outbox becomes a signed message and is posted to the hub over a
  pinned TLS 1.3 connection. The signed object holds what section 4 lists, among it the expiry, the
  count for the pair of seats, whether the body is kept out (by the rule of section 8, on the sending
  host), and the host's team-file digest. The result is written where `say` will read it.
- On "try again later", and when the hub does not answer, the message stays and is tried again until
  it expires. A final refusal ends it. On the hub's own host the same path is taken with no network
  connection.
- The relay makes the checks of section 6 on each fetched message, against its own trust in force. It
  stores a good one in its inbox and signs `stored`. One that fails is not stored, and the relay signs
  `not-delivered` with the reason. Cases, with a stand-in hub: a text, a sender and a receiver changed
  on the way, and an old message sent again.
- A relay that has no room for a message (its inbox for that seat is at 200 messages or 4 MiB, or it
  cannot write) does not take it, says so in its report, and the hub keeps it.
- The relay holds the hub to limits: an answer must give its length, is refused past 4 MiB, and has a
  deadline as a whole. Cases: an answer that never ends, and one sent a byte at a time.
- The relay dials only the hub address of its trust in force, accepts only the listener's pinned key,
  and follows no redirect. It tells apart a hub that does not answer, a hub that refused its key, and a
  hub whose key it does not accept.
- A count for a pair of seats that skips a number or goes backwards is recorded. The message is still
  stored.
- From its first start the relay keeps a journal of what it did, in `<state>/relay/`, which holds no
  message text. It is stopped, under test, through the function of F1.

### J. The relay in a team: `up`, `down`, `status`

Acceptance criteria:
- `up` writes the trust in force from the team file, and on the hub the listener's copy and code into
  `out/`. It starts `<prefix>-relay` on the team's tmux server when the file has a `hosts:` block,
  this machine has its key and the runtime is accepted. On the hub it also starts the listener, as the
  listener's user. When one of them cannot start, `up` says why and starts the seats all the same.
- With one host in the block there is no hub: the relay dials nothing, and `status` says so.
- On the hub, `check` verifies what section 2 lists: the listener's user exists and is not the
  owner's; the `sudo` rule has the form given there; the two folders have the owners and modes that
  give each one writer; neither the command, nor the Ruby, nor the code in `out/` can be written by
  the listener's user; and the listener, asked through the rule, holds the key that `hub.key` names.
  It says what is missing. A second user cannot be made in a test, so the cases hold the form: a
  stand-in `sudo` that records how it was called, a stand-in for looking a user up, and one case for
  each thing that can be missing. That `check` passes on a real hub is a row of Y.
- A new page, `docs/hosts.md`, starts with the steps that set up the hub's listener, and `check`
  names it.
- `check` and `up` refuse the test switch of F2 for a team file in `teams/`.
- `status` shows the relay, and on the hub the listener: running, missing and why (no user for it, no
  key, an address in use), how often started again, and older than the checkout. `up` starts a missing
  or older one again. A whole-team `down` stops both, and `down <role>` does not. `say`, `view` and
  `attach` skip the session.
- The session starts the relay again when it stops by itself, at most 5 times in 10 minutes, and then
  stops trying.
- The relay and the listener run no tmux command of their own: what the relay needs from tmux it
  gets by running `fabrikito`. A scan of `lib/relay/` holds that, as the scan of #319 does for the
  launcher.
- The session is started by one helper, and the memory watcher's session (#423) uses the same one:
  whichever of the two lands second takes it from the first.
- Every file under `<state>/relay/` is owner-only and is not written through a link. Seats of this
  team have a `Read` and an `Edit` deny on it. Every seat but `em` has a `Read` deny on
  `<state>/hub/`, and every seat an `Edit` deny. Seats of other teams on the host get these denies
  once the folders are there. An observer role gets no allow on either.
- The relay's pane shows one line for each event, and never a message's text. Without the block there
  is no session, and everything is byte for byte the base's.

### K1. Changes of trust: what is in force, and reload

Acceptance criteria:
- Only `up` and `fabrikito host reload` add to the trust in force. A case adds a key to the team file
  and stops the relay: after the session has started it again, the key is still refused.
- A host, a key or a role's place taken out of the team file is out of the trust in force within one
  heartbeat, with no command run, and the relay writes that down. Cases: the hub drops that host's
  open connection and the messages of that host that waited in its queues; after a restart of the
  relay the host is still out.
- At its start a relay compares the trust in force with the team file before it connects to anything.
- A host, a key or a place added is not in force until `up` or `host reload`: a case shows it refused
  before and accepted after. `host reload` refuses to run without a terminal.
- A team file that does not validate closes the relay to other hosts until it validates again, also
  when the relay starts with such a file: a case takes a host out, leaves a mistake elsewhere in the
  file, and shows that host refused. "Validate" is the check of the file's text. A check against this
  host's disk that fails does not close the relay: a case uses a `repo.path` that is not there.
- `status` says when the file holds additions that are not in force, and when it does not validate.
  Each change a relay takes is in its journal. On the hub, the listener's copy of the trust follows
  each change.

### K2. Rotating a key

Acceptance criteria:
- `host rotate` makes a second key pair and prints the new line. With both keys in force, the host
  goes on using the old one.
- `host rotate --finish` checks that the hub accepts the new key, switches to it and removes the old
  private key. It refuses, and changes nothing, when the hub does not accept the new key yet.
- A key under `retired` opens no connection, and nothing it signs is accepted.
- The listener's key is rotated by the same two steps, run as its user. Under test they run as the
  same user.
- `docs/hosts.md` gives the steps, with the advice to rotate when nothing waits.

### L. `say` across hosts: the sending side

Acceptance criteria:
- `say <role>` for a seat of another host hands the message to the relay through the outbox, with the
  text in a file and never in a command line. Within 10 seconds it prints
  `accepted for <role> (on <host>)`, `queued for <role>:` with why and until when the relay keeps
  trying, or `NOT-RELAYED:` with a reason. It writes one line to `messages.log` (`relayed`, `queued`
  or `NOT-RELAYED`), and exits with status 0 for the first two and 1 for the third.
- Refused on the sending host, with nothing queued: no relay is running; the text is over 64 KiB; the
  text may not be typed, by the one definition of `lib/typed_text.rb`, which `say` now loads; a line
  of it starts with a `[from ...]` label; the sender has sent more than 30 messages in the last
  minute.
- `say all` types into this host's seats as today, hands the relay one message with an id of its own
  for each seat elsewhere, and its outcome names every role not reached and why.
- Nothing crosses as the owner: `say` to a seat of another host from a terminal that is no seat's
  refuses, and names the way that works (running `say` on that host). The same for `launcher` and
  `live-test`.
- A message the hub never accepted leaves the outbox when it expires.

### M. Typing a message into a seat

Acceptance criteria:
- The relay delivers through `say`'s delivery: the stand-in's key log holds exactly
  `[from <role>@<host>]`, the text, and `| ` before each further line, and the receiving host's
  `messages.log` has one `delivered` line. A `say` run by a seat or by a person does not produce a
  label with a host in it.
- The text reaches `say` on standard input, and nothing on the way to the pane or to the log puts it
  into a command line.
- A text whose second line starts with a label, in plain form and in the spellings that get past
  today's check for a kickoff, never appears at the start of a line in the key log.
- Messages for one seat are delivered in the order the hub accepted them.
- The relay looks at the seat's box before each try. A try that does not go ahead writes no log line
  and does not count for the repeat rule of #212. It tries again after 5 seconds, then at growing
  intervals up to a minute, and signs `waiting` with the reason.
- Just before it types, the relay checks that the sender's host is still in its trust in force, that
  the receiver is still a seat of this host, and that the message has not expired. A case: a message
  stored from a host that has since been taken out is not typed.
- A message that expires is signed `not-delivered`, the relay writes its `NOT-DELIVERED` line, and it
  is never typed afterwards. A case then finds its text in no outbox, queue or inbox on any host.
- When the relay cannot know whether a text went in (it stopped while `say` was typing, or `say`
  pasted and could not press Enter), its next try is preceded by a `[from fabrikito]` notice that the
  message may be a repeat. The entry of `say` that the relay uses for a message and for such a notice
  cannot be used from inside a seat: it is refused there.
- `status` shows a `NOTICE` for a seat with messages from other hosts waiting, with their number and
  since when.

Get a second opinion from a fresh reviewer: this code types into a session.

### N1. Outcomes, and what a sender is told

Acceptance criteria:
- The hub records each signed outcome and passes it on unchanged. The sender's relay accepts one only
  when it is signed by the host its own team file places the receiver on. From the hub's relay it
  takes only a `not-delivered` whose reason is that the receiver's host has not fetched the message.
  Cases with a stand-in hub: it reports `delivered` for a message it dropped, and the sender still
  gets its notice; it signs `not-delivered` with a reason of the receiving host's, and that is not
  taken.
- The sender's relay tells its seat with a `[from fabrikito]` notice, from its own template: once
  when no `delivered` came after `notice_after`; once when the message is not delivered or has
  expired, also one the hub never accepted; and once more if `delivered` comes after that.
- A notice names the message by the first eight characters of its id, the receiver, a reason from the
  list of section 5 and a time, in this host's local time. Never the message's text. No notice follows
  a notice.
- A notice that cannot be typed yet waits, is tried again, and shows in `status`.
- When a relay's session has given up starting it again (J), each seat of that host gets one notice
  that messages to other hosts are not being sent.

### N2. Notices between hosts

Acceptance criteria:
- A notice crosses only as a code and its fields, in a data part, signed by the sending host. The
  receiving relay writes its line from its own template.
- The table of section 5 is followed by the listener, the hub's relay and the receiving relay: each
  code names the host that may send it and the role that may get it. It holds one code, the usage
  warning, from the hub's relay to `em`. U sends it.
- Cases with a stand-in sender: text under the `fabrikito` label is refused; the code from a host that
  is not the hub is refused; one for a role that is not `em` is refused; a field with a wrong form is
  refused; a stand-in hub that changes a field makes the signature fail.

### N3. Bodies that are kept out of the log

Acceptance criteria:
- One function decides whether a message's body is kept out of logs. `say`, the `SendMessage` hook and
  the relay all call it, and their own copies of the rule are gone.
- A message to a triage role from another host is delivered. Afterwards no log, record or folder on
  any host holds its text, a hash of it or its signed object, `say`'s own records of a paste
  included.
- A host whose own team file would log the body keeps it out when the signed object says so: a case
  gives the receiving host a team file that names no triage role.
- For a message between seats of one host, what is logged is byte for byte what the base logs.

### O. What a seat is told: the prompt, the skills, the settings

Acceptance criteria:
- With two hosts or more, the rendered prompt has section 5's lines and stays within the budgets of
  #117 for the example team: 199 lines for every seat, and 180 for the engineering manager's. That
  prompt renders at exactly 180 today, so this issue takes as many lines out of it as it adds, by
  moving procedure out. With one host or no block, the prompt is byte for byte the base's.
- The line about the message log says that it is this host's, and that the hub holds the team's.
- The skills `assign`, `ready-for-review`, `review-pr`, `security-triage`, `verify-behavior` and
  `retro` are read against those lines, and changed where one would send a seat on another host
  through `SendMessage`. A case of the skills area holds the wording.
- With two hosts or more, the generated settings turn off connecting to Remote Control at startup and
  set `isolatePeerMachines`. The PR says what a live check of each showed, or that none was run.

### P1. The directory, and `status` for every seat

Acceptance criteria:
- Each relay sends a signed report with what section 7 lists, at least every `relay.heartbeat`, the
  two team-file digests among it. The hub takes a report only from the host it is about.
- The hub's relay signs the directory, and every `FabrikitoFetch` answer carries the newest. Each
  relay checks the signature and stores it. `status` reads the stored copy and makes no network call:
  a case runs it with the hub stopped.
- `status` on any host shows every seat with its host. A seat of another host shows its state and the
  age of the reading, and `?` after three intervals. It shows the relay and hub line.
- Everything in `status` that came from another host is escaped as `run-exclusive` escapes a lock
  holder's record: a case with control characters and a label-like line in a `Status:` line. Times
  are in the local time of the host that prints them.
- `status --hosts` prints the directory.

### P2. What `status` says when something is wrong

Acceptance criteria:
- `status` has one line for each of these, in words of its own, one case each: a hub that does not
  answer; a hub that refused this host's key; a hub whose key this host does not accept; a team file
  that differs from the hub's in the parts the team must agree on, and one that differs elsewhere;
  clocks more than 30 seconds apart; different versions of fabrikito or Claude Code; a seat that is
  not at its input box; a seat running where the file does not place it; a host held to its rate or
  with a full queue; a count between two seats that skipped a number.
- `up` refuses to start a seat that the directory shows running on another host. `up --here <role>`
  starts it, and that is in the journal.
- Every ten minutes the relay asks Claude Code whether it is signed in, and reports it. `status` names
  a host where it is not. The stand-in `claude` learns to answer that question, and a case has it say
  no.
- `docs/troubleshooting.md` has each line with what to do about it.

### Q. Each host's chain of records, and the hub's copy

Acceptance criteria:
- Each relay makes a record of every new line of its host's `messages.log`, and of each event in its
  journal, numbered from 1 with no gap, each with the hash of the one before. It reads the log as it
  grows, keeps every record it made, and each signed report names its last `seq` and hash.
- The hub's relay stores each host's records as received, and writes one record into its own chain for
  each batch. A report that does not continue the hub's copy is refused, with where the hub is. A
  different record for a `seq` the hub holds: both are kept, and `status` says the chain is broken.
- With the hub stopped, a relay goes on and sends when the hub is back: nothing is lost and nothing
  arrives twice. With one host and no hub, the relay keeps its chain and sends nothing.
- A `messages.log` that was replaced, that shrank, or whose read part changed is an event of its own,
  and the work goes on.
- A record is at most 384 KiB as it is sent. A line too long for that is recorded cut, with its
  length and hash: a case uses a line of a million characters.
- Nothing deletes a record. A chain is continued in a new file each month: a case crosses a month's
  end with a test clock.

### R. Reading and checking the log

Acceptance criteria:
- `log`, on the hub, prints all chains' records in the order of the hub's own chain, with options for
  a time span, a role and a host, and escapes what it prints. For one message between hosts it shows
  the hub's record and the receiver's outcomes under one id. On another host it refuses and names the
  hub.
- `log verify` passes on an untouched log. It checks each chain from its first record. It fails,
  naming the chain and the `seq`, for a changed byte, a removed record, two records swapped, and a
  signed end that does not verify with that host's key, in force or retired. It ends by saying that it
  was not compared with another host's copy.
- `log verify --dir <folder>` does the same on a copy of the log folder, and fails for one that lacks
  the start of a chain.
- One file, `lib/log_field.rb`, holds the escaping of a logged text, and `say`, the hook, the team-file
  code and the relay all call it. The definition is `say`'s of today. A case feeds the same texts
  (control characters, U+2028, U+2029, bidi marks, invalid UTF-8) through each writer: the bytes are
  the same for all, and they are what `say` writes on the base.
- The commands run on the relay's Ruby and refuse without one.

### S. Checkpoints, and a hub that is lost

Acceptance criteria:
- Every ten minutes in which records arrived (a shorter time under test), the hub's relay writes a
  checkpoint as a signed object: its number, the time, the hash of the checkpoint before it, and each
  chain's last `seq` and hash.
- A relay names the last checkpoint it holds when it fetches, and gets every later one. It checks each
  one's signature, that it continues the ones it holds, and that its own entry is a record it sent.
  Then it appends it to a file of its own and writes into its own chain which one it now holds. Each
  kind of mismatch shows in that host's `status`, one case each.
- Each message carries the number and hash of the newest checkpoint its sender holds, inside its
  signed object. A receiving relay that holds another hash for that number says so in `status`: a case
  runs a hub that serves two histories. A hub that changes that hash in a message makes the message's
  signature fail.
- `status` prints the number and the short hash of the newest checkpoint the host holds.
- `log verify` checks each checkpoint's signature, its place in the chain, its entries against the
  logs, and what each host wrote about the checkpoints it held. `log verify --witness <file>` fails
  for a hub log cut short after a checkpoint that another host holds.
- A checkpoint signed with a key now under `retired` still verifies.
- A hub set up anew: with the new hub's keys in force after a reload, each relay records the change,
  starts a new chain of checkpoints, and sends its own records again from the first. On the new hub,
  `log verify` passes for the hosts' chains, and they match the checkpoints the hosts kept from the
  old hub.

### T. Usage for each seat

Acceptance criteria:
- With a `hosts:` block, each seat's generated settings and its launch script both set section 9's
  variables to explicit values: the metrics exporter on; the log and trace exporters `none`; the
  switches for prompts, tool details and request bodies off; the endpoint and the protocol by the
  variables for metrics alone; changes, not running totals; the resource attributes for the team, the
  role and the host; the token. Without the block, settings and launch scripts are byte for byte the
  base's.
- The relay takes metrics on `127.0.0.1` only, on `hosts.<id>.usage_port` or on a port that `up`
  picked and recorded: requests of at most 1 MiB, complete within 10 seconds, 4 at a time. A request
  without the token is refused. The token is in a file of its own under `<state>/relay/`, mode 600,
  and in the seats' generated settings and launch scripts, inside the owner-only state folder.
  `check` reports a token file that group or others can read.
- From an export the relay keeps token counts by type and model, and the cost. A case posts an export
  that carries an e-mail address and an account id, and shows that neither is stored or sent on.
- Totals for each seat and hour go to the hub in the relay's reports, and the hub's relay puts the
  totals into the directory it signs. `fabrikito usage`, on any host, prints seat, host and team for 5
  hours, 24 hours and 7 days, with the age of the figures. With the hub away, and with one host and no
  hub, it prints this host's own figures and says so. It runs on the relay's Ruby and refuses without
  one.
- The PR names what is left for a live check: the form of a real export on the Claude Code version in
  use, and which wins when the settings and the launch script differ.

### U. The account's limit windows, and the warning

Acceptance criteria:
- With a `hosts:` block, a seat's settings name fabrikito's status line command. Given the input that
  Claude Code's documentation describes, on standard input, it saves the 5-hour and 7-day windows
  (the percentage used and the reset time) with the time into the state folder, prints nothing of its
  own, then runs the owner's status line command on the same input and prints its output unchanged.
  It takes that command from the owner's user settings only, never from a file in a project or a
  worktree. With none configured, it prints nothing. The cases run the command directly, as the hook
  cases do. What a real seat hands it is a row of W.
- The hub's relay keeps the reading it received last, puts it into the directory, and `usage` prints
  it on any host with its age and its seat. With no reading, `usage` says so. A reading whose reset
  time is further away than its window is long is not taken, and one that claims a later time does not
  replace one that arrived later.
- When a window passes `relay.usage_warn`, `em` gets a notice, as a code and three fields, from the
  hub's relay: at most one in 5 hours for the 5-hour window and one in 7 days for the 7-day window, by
  the hub's clock. `off` sends none.
- The command opens no credential file.

### V. The verified line for a message from another host

Needs M, and [#332](../../../issues/332), [#333](../../../issues/333) and
[#334](../../../issues/334) on `main`.

Acceptance criteria:
- With the message-check mode not `off`, the relay has `say` end its delivery with a tag made with
  this host's team key, naming the sending role and host. `messages.log` records the text without the
  tag.
- For a prompt that starts with a `[from <role>@<host>]` label and ends with a valid tag, the checking
  hook adds the verified line. This holds for a short message and for one long enough that Claude Code
  hands it to the hook as pasted content. A label with a host in it and no valid tag gets "not
  verified". The hook never blocks.
- A tag made with another host's key does not verify: a case uses two state folders.
- The prompt's rule from #334 covers it with at most one added clause.
- With the mode `off` or absent, everything is byte for byte what M produces.

### W. Measure Claude Code's side with real sessions

No product code. Not to be started until the owner approves running real sessions: it uses the
account, as [#326](../../../issues/326) did.

Acceptance criteria, on a throwaway team on a private tmux server, each row "observed" or "could not
be checked" with the Claude Code version:
- A plugin script that submits a prompt to its own session: whether it starts a turn in an idle seat;
  what happens during a turn; what the model is told about who sent it; what happens after an
  interrupt; in each permission mode a team uses; loaded from the fabrikito plugin.
- Whether a plugin script is given a `SendMessage` whose receiver is no session on this machine before
  the tool fails, and can take it over.
- A long message typed by `say`: what Claude Code does when the text holds the closing tag of its
  pasted-content wrapper, an `@` followed by a path, or the path of an image.
- The status line data in a seat that nobody is attached to: whether the command runs, and whether it
  carries the limit windows on the account's plan.
- The usage metrics as JSON: the form of a real export, and which wins when the settings and the
  process environment differ.
- `isolatePeerMachines` and the Remote Control setting in a seat: whether anything changes, and what
  happens when the seat tries a message to another machine.
- Asking Claude Code whether it is signed in, every ten minutes: whether it has any effect on the
  sessions that are running.
- A recommendation: keep the paste or replace it, and for which paths, and what L, M, O, P2, T and U
  must change.

### X. The hosts page, and the docs together

Acceptance criteria:
- `docs/hosts.md`, which J began, is complete:
  - setting up a host: fabrikito at the same version, the relay's Ruby, `host init`, the team file,
    the logins, the checkout with its ignored files, the trust dialog;
  - setting up the hub: a listener user for each team, how it is started, the two folders,
    `host init-listener`, the address, and a firewall rule that lets only the team's hosts reach the
    port;
  - enrol, reload, rotate and remove a host; move a seat; upgrade (the hub first); set up a lost hub
    again;
  - what hosts must never share: a worktree, a state folder or a temp folder on a network share;
  - copies: copying the log folder away, and what keeping the key folder out of a backup does and does
    not cover;
  - reading `status`, `log` and `usage`;
  - what is and is not protected, in the words of section 6.
- `docs/how-it-works.md`, `messaging.md`, `safety.md`, `team-file.md`, `commands.md`,
  `troubleshooting.md`, `facts.md`, `README.md` and `teams/example.yaml` agree with what was built, and
  the release notes have the upgrade steps.

### Y. A live check on two real hosts

No product code. It needs the owner's word, because it uses the account, and the people A needs.

Acceptance criteria:
- With real sessions on a macOS host and an Ubuntu host, each row "observed" or "could not be
  checked", with what was run and seen: a message each way, and a reply; a long message; a receiving
  seat at a dialog; a host unplugged; the hub's relay stopped and started; `status` on both;
  `log verify`, alone and against the other host's checkpoints; the usage totals and the limit
  windows.
- The listener's own user, on a hub set up by following `docs/hosts.md`: `check` passes; the listener
  runs as that user; that user cannot write to `out/`, and cannot read the state folder, the log or
  the owner's key; `down` stops the listener and `up` starts it again.
- The A2A project's test kit and command-line client against the hub: what passes, what does not,
  whether they can present a client certificate and name the extension. The issue is done when each of
  their checks is listed with its result. It does not need them all to pass.
- This page's status line and its "Not verified" list are updated with the results.

### Z. The turn state and the seats without work, for every host

Needs P1, and [#315](../../../issues/315) and [#316](../../../issues/316) on `main`.

Acceptance criteria:
- A host's report carries `working` or `idle` with its age for each seat, and `status` on any host
  shows it for every seat.
- The list of seats without work covers every host.
- The `fabrikito:team-status` skill reads `status` for seats of other hosts, and treats a `Status:`
  line from another host as that seat's own claim.

## Not verified

- **Linux, and two hosts.** Nothing on this page ran on Linux or between two machines. Ubuntu's Ruby
  3.2 with OpenSSL 3, and a macOS relay talking to a Linux hub, were not run. Issue A does.
- **macOS and a process that listens.** Whether the application firewall or macOS's local network
  privacy stops a listener or a client that was started from a tmux session, as macOS's privacy rules
  stop a seat's file access today without the `wrapper`, was not checked. Issue A does.
- **The listener's own user.** Starting a process as a second user from a tmux session, stopping it
  again, and two folders that each have one writer between two users, were not run on either
  platform. Issue A does, and issue Y checks the real set-up at the end.
- **Real sessions.** Every claim about Claude Code is from its documentation, or from the measurement
  for #326 on one machine. A relay handing a message to `say` for a real session was not run.
- **A2A.** The card and the exchange in section 4 are built from the specification's text and protobuf.
  They were not run against the A2A project's test kit, its command-line client or another
  implementation. Whether those tools can present a client certificate or name a required extension
  was not checked. That an extension may add methods is from the project's guide, not from the
  specification's normative text.
- **Usage.** The metrics' exact form as JSON on 2.1.316, which of a seat's settings and its process
  environment wins, the status line's limit fields on the owner's plan and in a seat nobody is attached
  to, and running the owner's own status line command after fabrikito's were not run.
- **The two settings** that keep a seat off Claude Code's messaging between machines.
- **Asking Claude Code whether it is signed in,** every ten minutes, and whether that has any effect.
- **Typed text during a turn.** #326 saw Claude Code take it at once, for one prompt. A queue of
  deliveries into a seat that is in a long turn was not run. Nor was a long message whose text holds
  the closing tag of Claude Code's pasted-content wrapper, which is why such a text is refused.
- **The plugin-script way into a seat** (section 12): documentation only.
- **Costs.** The relay's and the listener's own CPU and memory, a request held open by each host, a
  report every 15 seconds, and the time the new e2e area adds to a gate run were not measured.
- **The numbers** are judgements: the times (5 and 10 seconds, 25 and 30 seconds, 5 seconds growing to
  a minute between tries, 5 minutes, 1 hour, 24 hours, 15 seconds, 10 minutes, 5 restarts in 10
  minutes) and the limits (8 KiB, 64 KiB, 384 KiB, 512 KiB, 1 MiB, 4 MiB, 30 and 120 messages a
  minute, 200 and 1000 messages, 4 and 16 MiB, 16 and 3 connections, 4 for the usage listener).
- **The oldest Ruby and OpenSSL the relay accepts.** The probe ran on Ruby 4.0 with OpenSSL 4.1. Ruby
  3.2 with OpenSSL 3.0, the versions Ubuntu 24.04 ships, were not run.
- **The account's terms** for one account on several machines are the owner's to read.
