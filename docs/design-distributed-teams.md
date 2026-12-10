# Design: one team on several hosts

Status: **draft, not reviewed** ([#502](../../../issues/502)). Nothing here is built. The decisions behind
this page, with the options each one had, are in
[the decision log](design-distributed-teams-decisions.md).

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
| What runs on each host | One new process for each team on each host, the **relay**, started by `up` and stopped by `down`. It sends what its seats address to other hosts, puts what arrives in front of the right seat, and reports its host's state. On the hub it also runs the listener. |
| Runtime | The relay needs a Ruby and a TLS library that the host's package manager still updates (Ruby 3.2 or newer with OpenSSL 3 or newer). It refuses the macOS system Ruby. It uses the standard library only. The launcher keeps running on the system Ruby. |
| Security between hosts | **Mutual TLS 1.3 with pinned keys.** Each host makes its own key pair, and the team file lists every host's public key. The hub talks only to a host whose key is pinned, and a host talks only to the hub whose key is pinned. A peer without a pinned key is refused during the handshake, before any request is read. |
| Identity in the team file | A new `hosts:` block names each host and its public key, and each role names its host. The unit that is authenticated is the **host**: it may speak only for the roles the team file places on it. Every message carries the sending host's signature, which the receiving host checks against its own team file, so the hub cannot forge a message. A key for each seat would prove nothing more while every seat of a host runs as one OS user ([#29](../../../issues/29)). |
| Changes of trust | Taking a host, a key or a role's place out of the team file takes effect as soon as a relay sees the file change. Adding one takes effect only at `up` or `fabrikito host reload`, which a person runs. |
| What crosses the network | Text for a seat, and bookkeeping for the hub. Nothing else: no command, no file, no start or stop of a seat. `up` and `down` stay commands that someone runs on each host. |
| Messages on one host | Unchanged: Claude Code's own `SendMessage`. Only a message for a seat on another host goes through the relay, and a seat sends one with `say`. |
| How a message enters a seat | The relay on the seat's host delivers it through `say`'s existing delivery, labelled `[from <role>@<host>]`. That is the one way in that has been measured on this project, and it works with every model provider. A plugin interface of Claude Code that may replace the paste is measured in a separate issue. |
| The owner's voice | Stays local. A message from another host that claims to be the owner, the launcher or a test driver is refused. The team file may name one host as the owner's console. Only from a terminal there, with an explicit flag, may the owner's `say` cross to another host. |
| Directory | The team file says where each seat is meant to run. The hub adds what is true now, from what every relay reports: which hosts answer, which seats are up, and each seat's state. Every seat is reached through the hub. |
| Status | `status` on any host shows every seat of the team: its own seats as now, the others from the directory with the age of the reading. |
| Central message log | The hub records every message between hosts before it queues it. Every host also ships its own message log to the hub as it grows. Records are numbered for each host, hash-chained and signed by the host they come from, and the hub signs checkpoints that every host keeps and checks. A record that is missing, changed or out of order shows. Bodies that are kept out of the log today stay out. |
| Usage | Each seat exports Claude Code's own usage metrics (tokens and estimated cost) to the relay on its host, tagged with its role. The hub adds them up for each seat, host and team. The account's limit windows are read from the one place Claude Code gives them to a script, the status line data. fabrikito never touches the account's credentials. |
| A team on one host | Nothing changes. A team file without `hosts:` gives the same `check` output, settings, launch scripts and prompts, byte for byte, and starts no relay. |
| Windows, other providers, other harnesses | Not built here. The design keeps them possible: what crosses the network is HTTPS and JSON with no bash, tmux or Unix socket in it, a host that is not the hub needs no open port, the relay reaches a seat through one small set of operations that another harness can implement, and usage is collected with OpenTelemetry, which Claude Code exports on every provider. |

## What was checked, and how

Each claim on this page is marked with how it is known:

- **[read]**: from reading fabrikito's code and docs at `73fe488`.
- **[spec]**: from the A2A specification, version 1.0.1 (2026-05-28), and its protobuf file, which the
  specification names as the normative definition.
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
  +---------------------+        +-----------------------------+        +---------------------+
  | seats: fs1, fs2     |        | seats: em, tl, sec          |        | seats: qa           |
  |   |  say qa "..."   |        |                             |        |   ^ [from fs1@build1]
  |   v                 |        |  relay + the listener       |        |   | (say's delivery)|
  | relay  ---- post ------------> checks, logs, then queues   |        |                     |
  |        <--- fetch -----------  for each host               <---------- fetch ---- relay   |
  +---------------------+        |  directory, central log,    |        +---------------------+
     no open port                |  usage totals               |           no open port
                                 +-----------------------------+
           every connection: outgoing to the hub, TLS 1.3, both ends' keys pinned
```

- A **host** is a machine that runs some of the team's seats. It has an id in the team file, like a
  role id. Each host has its own checkout, worktrees, state folder, tmux server, run lock, Claude Code
  login and GitHub login. Hosts share nothing on disk: all they share is the git remote and the team
  file's text.
- The **relay** is one process for each team on each host. It has three jobs:
  1. send to the hub what this host's seats address to seats on other hosts;
  2. fetch from the hub what waits for this host's seats, check it, and deliver it to the right seat,
     in order;
  3. tell the hub what is true on this host: its seats' states, what was delivered, its new log
     records, its usage figures.
- The **hub** is one of the hosts, marked in the team file. Its relay does the three jobs for its own
  seats, and also:
  - runs the team's one **listener**, which takes a message from a pinned host, checks it, records it
    and queues it for the receiver's host;
  - keeps the three things the team has one copy of: the directory, the central message log and the
    usage totals.

  The hub is where the engineering manager's seat should run, since that seat reads the log. It is
  also the host to trust most (section 6).

**Why a star.** The other shape is every relay listening and relays talking to each other directly.
A star was chosen for four reasons:

- **One listener instead of one for each host.** A process that listens on a network is the riskiest
  new code here. In a star it runs on one host, and the others need no open port at all, so they also
  work behind a firewall or address translation.
- **One door.** Whether a host is in the team is decided where the hub's relay reads its team file.
  A host taken out there is out at once.
- **A complete record.** The hub records a message before it queues it, so no message crosses between
  hosts without a record. With direct connections the record is whatever each end reports.
- **One order.** Messages for a seat from several hosts get one sequence.

The cost is real and stated here: while the hub is down, no message crosses between hosts. Each
relay keeps what its seats send and passes it on when the hub is back, and seats on one host keep
talking to each other. The hub also sees every message that crosses, but it cannot forge one, because
the receiving host checks the sending host's own signature (section 6).

**The relay's runtime.** The relay speaks TLS on a network and holds the host's key, so it must run on
software that still gets security fixes. The macOS system Ruby (2.6.10) reached its end of life in
2022, its TLS library changes only with macOS, and Apple's release notes have said since macOS 10.15
that future versions will not include scripting runtimes. So:

- The relay runs on a Ruby that the host's package manager updates: the `ruby` package on Ubuntu
  24.04, which fabrikito already requires there, and Homebrew's `ruby` on macOS (`brew install ruby`).
  Updates come the way the host's other updates come (`apt`, `brew upgrade`), with no fabrikito
  release.
- A relay refuses to start on a Ruby older than 3.2, on a TLS library that is not OpenSSL 3 or newer,
  and on one without TLS 1.3. The message names what it found and the package to install.
- `hosts.<id>.ruby` names the Ruby to use when the first `ruby` on the `PATH` is not one the relay
  accepts, as on macOS, where that one is the system's. `check` prints the relay's Ruby and TLS
  library with the oldest versions tested, like the tools on its `host` line, and warns when the TLS
  library's own date is more than a year old.
- The relay uses Ruby's standard library only (`socket`, `openssl`, `json`), so the package is all it
  needs. The launcher is not changed by this: it keeps running on the system Ruby, on macOS too. If
  Apple removes that Ruby, the launcher will need the same package, and the relay will already be
  using it.

**Where the relay runs.** `up` starts it in a tmux session of its own, `<prefix>-relay`, on the team's
tmux server, as the memory watcher is started in `<prefix>-watch`
([design](design-resources.md#where-it-runs)). So it lives as long as the team does on that host,
`status` shows it and says when it is missing, `up` starts it again, and a whole-team `down` stops it
with the seats. The session starts the relay again if it stops by itself, a few times and no more,
and `status` says how often. It is not a seat: it runs no `claude`, has no prompt, and `say`, `view`
and `attach` skip it. `check` refuses the role id `relay` and a `roles.<id>.session` of
`<prefix>-relay`. A relay that is down loses nothing: what its seats send waits in a folder until it
is back (section 5), and the hub keeps what it holds for that host.

**How the relay talks to the commands on its host.** Through files in `<state>/relay/`, never through a
socket: `say` puts an outgoing message there, the relay puts each result and the latest copy of the
directory there, and `status` reads them. A folder works the same on every platform, needs no port and
no second secret, and keeps a message across a restart of either side. Every file is owner-only and is
never written through a link ([#194](../../../issues/194)). Every seat of the team has a `Read` and an
`Edit` deny on the folder, and so has every seat of another team on the host, as for the other parts of
a state folder ([Safety](safety.md)). These are accident guards like the other path rules.

## 3. The team file: hosts and identity

One team file describes the whole team, and every host has a copy of the same file. A new top-level
block lists the hosts, and each role names the host it runs on:

```yaml
hosts:
  mini:
    hub: mini.example.net:7421        # this host is the hub: where the other hosts reach it
    key: sha256:6f1c...e02a           # this host's public key, as `fabrikito host key` prints it
    console: true                     # optional, at most one: the owner's `say` may cross from here
    ruby: /opt/homebrew/opt/ruby/bin/ruby   # the Ruby that runs this host's relay (section 2)
  build1:
    key: sha256:91ab...77c0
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
- **`hub`** on exactly one host: a name or an IP address with a port. There is no default port, so two
  teams on one host never share one by accident. `listen` (optional) is the address the listener binds
  when it is not the one the others dial. The listener binds one address, and `check` warns about a
  wildcard address (`0.0.0.0`, `::`). No other host has an address in the file, because no other host
  is dialled.
- **`key`**: the SHA-256 of the host's public key (the DER form of its SubjectPublicKeyInfo), in hex.
  It may be a list of two during a rotation (below). It is not a secret. The key is an ECDSA P-256
  key in a self-signed certificate. The certificate's dates are not what makes it trusted, and they
  are not checked: a key ends when it is taken out of the team file. **`retired`** (optional) lists
  keys that a host no longer uses. A retired key opens no connection. It only checks signatures it
  made in the past, in the central log (section 8).
- **`console`** on at most one host (section 6). **`ruby`**: section 2.
- **Per-host values.** `repo.path`, `storage`, `state` and `sessions.claude.wrapper` may be set under a
  host, because each host has its own disks and, on macOS only, its own wrapper. A value not set there
  is the top-level one.
- **`roles.<id>.host`** is required for every role once the file has a `hosts:` block. There is no
  default host: a seat that started on the wrong machine because a key was left out is the kind of
  mistake the team file refuses everywhere else.
- **`relay:`** is a block of its own, not part of `hosts:`, where every key is a host's id.
- A file with `hosts:` and one host is valid. It gives a one-host team the relay's other work: the
  log's integrity (section 8) and the usage figures (section 9).

`limits:` ([#422](../../../issues/422)) is the model for how the blocks are added: every key is
optional or refused with its name, `check` shows the result before anything acts on it, and the ids
later code needs are reserved in the same step [read].

**Which host am I.** A host is the entry whose `key` matches the key pair on this machine. `fabrikito
host init <id>` makes the pair once and prints the `key:` line to paste into the team file. `fabrikito
host key` prints it again.

- The private key never leaves the host. It is never in the team file, an environment variable, a
  command line, a prompt, a log line or the output of any command.
- It is kept outside the state folder and the repository, in a folder of the user's that only
  fabrikito uses, beside the run lock's folder (`~/Library/Application Support/fabrikito/` on macOS,
  `~/.local/state/fabrikito/` on Linux). The state folder is the wrong place for it: its path is one
  of the per-host values, it can be on a removable volume, and another team's observer may read parts
  of it.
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

With a `hosts:` block and no matching key on this machine, `check` says so and names the command, and
`up` refuses.

**Checked here, and not checked here.** Every command still validates the whole file's text: keys,
ids, placeholders, prompts. What it checks against the disk (the checkout, a project folder, the
mount, a temp folder, the RAM that `limits:` divides) it checks only for this host's values and this
host's roles. `check` prints the host of every role, and for a role of another host it prints the
values with "not checked on this host".

**That every host has the same file.** Nothing ships the team file: the owner copies it to each host,
as they install fabrikito on each. So each relay sends the hub a digest of the parts of the file that
the team must agree on: the team's name, every host's id and keys, the hub's address, the console, and
every role's id and host. A host whose digest differs from the hub's is named in `status` on every
host, with a `NOTICE` that says which file to compare. A difference does not stop messages by itself.
What stops one is the checks of section 6, which each relay makes against the file it has in force.
This extends [#331](../../../issues/331), which records the same kind of digest for each seat.

**When a change of the team file takes effect.** A relay sees that its team file changed. What it
does then depends on the direction of the change:

| The change | Takes effect |
|---|---|
| **Less trust**: a host, a key, `console` or `hub` taken out, or a role no longer placed on a host | As soon as the relay sees the file change, within one heartbeat. It closes that host's connections and refuses new ones. Failing this way is safe. |
| **More trust**: a new host, a new key, a role placed on a host it was not on, `console` or `hub` set | Only at `up` or at `fabrikito host reload`, which a person runs on that host. Until then the relay keeps the trust it had, and `status` says the file holds additions that are not in force. |

Today a change of the team file acts only at `up` [read]. The second row keeps it so for everything
that widens whom a host trusts: an edit by a seat or a stray process cannot add a key and have it
accepted a moment later. A file that does not validate is never taken, and `status` says the relay
still runs on the older one. Every change a relay takes is a record in the log (section 8).

**Enrolling, rotating and removing a host.**

- *Enrol:* run `fabrikito host init <id>` on the new host, add its entry to the team file, and copy the
  file to every host. Then run `fabrikito host reload` on the hub, which lets the new host connect,
  and on each other host, which lets it take that host's messages (or wait for each host's next `up`).
  Running seats keep the roster they started with until they restart, as today
  ([How it works](how-it-works.md#what-up-does), step 4).
- *Rotate:* `fabrikito host rotate` makes a second key pair. The entry lists both keys while the file
  goes round and each host reloads, then the new one alone, with the old one under `retired`.
- *Remove, or revoke after a host is lost:* take the entry out, or its key, on the hub first. The hub
  drops the host as soon as its relay sees the change, and since every message passes the hub, the
  host is cut off from the team at that moment. Then copy the file to the other hosts, so that each
  also refuses that host's signature.

## 4. The protocol between hosts: A2A 1.0

A2A (Agent2Agent) 1.0 defines an agent's public description (the Agent Card), a `SendMessage` operation
that answers with a `Message` or a `Task`, task operations, streaming and push notifications, over three
bindings [spec]. fabrikito uses the smallest part that carries what seats say to each other.

| A2A | Here |
|---|---|
| Agent | A seat. The hub is the A2A server for every seat of the team, whichever host the seat runs on. The relay of the sending seat's host is the A2A client. |
| Binding | JSON-RPC 2.0 over HTTPS, the only standard binding the Ruby standard library can serve (gRPC needs HTTP/2 and protobuf). No binding is mandatory in 1.0 [spec]. |
| Endpoint | `https://<hub address>/seats/<role>`, one HTTP `POST` route for each seat. |
| Agent Card | `GET https://<hub address>/seats/<role>/.well-known/agent-card.json`. Its fields come from the hub's own team file: the name `<team>/<role>`, the role's title, one skill ("takes a short text message for this seat"), `text/plain` in and out, the JSON-RPC interface at version `1.0`, the mutual TLS scheme as its one security requirement, and fabrikito's extension as required. |
| `SendMessage` | How a message is handed to the hub. It has one text part, a `messageId` the sending relay makes, and the role `ROLE_USER`, which in A2A means "from the client", not "from a person". |
| The answer | A `Message` at once, never a `Task`: "accepted", sent only after the hub has recorded the message and stored it for the receiver's host. The specification allows a direct `Message`, and calls agents that always answer so "message-only agents" [spec]. |
| A reply | A new `SendMessage` from the other seat's relay, for the first seat. A2A has no reply-to field. |
| `contextId` | One conversation for each pair of seats: a fixed id made from the team's name and the two role ids. The specification lets an agent accept a client's id [spec]. |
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
`A2A-Extensions` header. It has two parts.

*Data on each message*, in the message's `metadata` under that URI, where the specification puts
extension data:

```json
{"jsonrpc": "2.0", "id": "1", "method": "SendMessage", "params": {"message": {
  "messageId": "6dbc13b5-bd57-4c2b-b503-24e381b6c8d6",
  "role": "ROLE_USER",
  "contextId": "example/em+fs1",
  "parts": [{"text": "Take issue 123. The brief is in its first comment."}],
  "extensions": ["urn:fabrikito:team-message:1"],
  "metadata": {"urn:fabrikito:team-message:1": {
    "kind": "message", "team": "example", "from": "em", "fromHost": "mini", "to": "fs1",
    "sentAt": "2026-12-10T09:14:03.120Z", "teamFile": "sha256:1b7e...", "fabrikito": "0.6.0",
    "checkpoint": "sha256:c41d...", "key": "sha256:6f1c...", "sig": "MEUCIQ..."}}}}}
```

- `kind` is `message`, the text of a seat, or `notice`, which holds no text at all: a code from a
  fixed list and a few fields (section 5).
- `sig` is the sending host's signature, made with the host key that `key` names, over fixed lines: a
  fixed first line that says what is signed, then the team, the kind, the `messageId`, `from`,
  `fromHost`, `to`, `sentAt`, the `contextId` and the SHA-256 of the text. The lines are fixed text,
  so no JSON has to be put in a canonical form to check it. The hub passes the whole message on
  unchanged, and the receiving relay checks the signature itself.
- `checkpoint` is the newest log checkpoint the sending host has seen (section 8).
- The answer is a `Message` with the role `ROLE_AGENT`, the same `contextId`, the text `accepted`, and
  under the same URI the time the hub recorded the message.
- Nothing in `metadata` is trusted because it is there: section 6 says what each field is checked
  against. A new URI is made for a breaking change to the extension, as the specification requires
  [spec].

*Two methods of its own*, which the specification lets an extension add [spec]. A relay calls them on
the hub at `https://<hub address>/hub`:

| Method | A relay sends | The hub answers |
|---|---|---|
| `FabrikitoFetch` | Nothing but its place: the last thing it got. | What waits for that host: messages for its seats, what happened to the messages its seats sent, the directory (section 7) and the newest log checkpoint (section 8). With nothing waiting, the hub holds the request for up to 25 seconds, so a message that arrives is passed on at once. |
| `FabrikitoReport` | The host's news: which fetched messages it has stored, which it delivered or could not deliver and why, the state of its seats, its new log records, its usage figures. Sent when there is news, and at least every `relay.heartbeat`. | How far the hub holds this host's log records. |

So everything between two hosts is JSON-RPC on one listener, and every connection is opened by the
host that is not the hub.

**What is not used, and why.**

- *Signed Agent Cards.* Optional in 1.0, and two official SDKs produce different bytes for the same
  card, so a signature made by one does not verify with the other [spec]. Here a card is served only
  inside a connection whose two ends have proved their pinned keys, and its text comes from the hub's
  own team file. No model reads a card: published attacks on A2A put instructions into a card's
  description, and a relay only compares fields.
- *Bearer tokens, API keys, OAuth.* Each is a shared or issued secret to hand out and renew. A key
  pair for each host, pinned in the team file, needs no issuer and no secret in the file.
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
it refuses today. The receiver runs on another host, so it types into no pane. It writes the message
into the relay's outbox folder and waits up to ten seconds for the relay's result:

| `say` prints | Meaning | Line in this host's `messages.log` |
|---|---|---|
| `accepted for qa (on build2)` | The hub has recorded the message and holds it for `build2`. | `relayed` |
| `queued for qa:` and why (the hub does not answer, or no relay runs on this host) | Nothing is lost. The message is in the outbox, and the relay sends it when it can. | `queued` |
| `NOT-RELAYED:` and a reason | The message was not taken: the text is too large, a line of it starts with a `[from ...]` label, this seat sends too fast, or the hub refused it (section 6). | `NOT-RELAYED` |

`accepted` means what `sent` means for `SendMessage` today: the message is on its way, and the seat
has not seen it yet.

**2. The relay on `build1` posts it to the hub** as an A2A `SendMessage` for `qa`, signed with
`build1`'s key, over a connection on which each side has proved its pinned key (sections 4 and 6).

**3. The hub accepts it.** It makes the checks of section 6, writes the record to the central log,
stores the message for `build2`, and only then answers `accepted`. Recording comes before storing, so
no message is passed on without a record. A `messageId` the hub already has from that host gets the
same answer again and is not stored twice, so a relay that lost the answer can send again safely. The
specification leaves that to the agent [spec].

**4. The relay on `build2` fetches it.** Its `FabrikitoFetch` returns at once with the message. The
relay checks it again against its own team file (section 6), stores it in its inbox folder for `qa`,
and reports that it has it. The hub then removes its copy of the text and keeps the record.

**5. The relay on `build2` delivers it.** It hands the message to `say`'s own delivery on that host.
The label names the sender and the host that vouches for it:

```
[from fs1@build1] PR 12 is ready for you at 4059845.
```

So every check `say` makes before it types (the seat is up, runs `claude`, shows its input box, the box
is empty, nobody is scrolling) holds for a message from another host too, and `say` writes its
`delivered` or `NOT-DELIVERED` line to `build2`'s log as for any `say`. Messages for one seat are
delivered in the order the hub accepted them, one at a time. `say` run by a seat or by a person cannot
make a label with a host in it: a role id holds no `@`. Only the relay's delivery can.

- When `say` delivers, the relay reports `delivered`, and the hub records it.
- When `say` refuses (the seat is down, at a dialog, or its box holds text), the relay tries again:
  after 5 seconds, then at growing intervals up to a minute, and reports why it waits.
- The hub keeps the clock. A message not delivered `relay.give_up_after` (default 1 hour) after the
  hub accepted it is recorded as `NOT-DELIVERED`, with the last reason, or with "its host has not
  fetched it". The hub tells `build2` to drop it, and `build2` never delivers a message past that
  time, by its own clock either. The relay removes its copy of the text. The sender's host still has
  the text, in its own log.

**6. The sender learns what happened**, from its own relay. The relay on `build1` gets the outcome of
each message with its next fetch and records it. It tells the seat only when something is wrong:

- no `delivered` after `relay.notice_after` (default 5 minutes): one notice,
  `[from fabrikito] your message to qa (6dbc13b5) is not delivered yet: qa is at a dialog. It is
  tried until 10:14.`;
- `NOT-DELIVERED`, or no word from the hub by the give-up time: one notice that says so.

The notice is typed by `build1`'s own `say`, and `build1`'s relay writes its words from a fixed
template: the first eight characters of the message's id, the receiver, a reason from a fixed list and
a time. It never repeats the message's text, and it asks for nothing: what a `[from fabrikito]` notice
may ask is already bounded in the memory design
([what a seat is told](design-resources.md#5-what-a-seat-is-told)). No notice is ever sent about a
notice.

**7. The seat replies** with `say fs1 "..."`, which takes the same path the other way. It cannot reply
"to the address the message came from": that is a property of a native message, and the prompt says so.

**Notices between hosts carry no text.** A line labelled `[from fabrikito]` is one a seat takes as
coming from the launcher, so a host must not be able to put its own words under that label on another
host. What crosses is `kind: notice` with a code from a fixed list and the fields that code allows
(a role id, a number, a time, a short name that is escaped), and the receiving relay writes the line
from its own template. The first codes are the usage warning of section 9 and the memory watcher's
notices to an engineering manager on another host ([memory design](design-resources.md)). A message
of `kind: message` from the sender `fabrikito` is refused.

**`say all`** types into every seat of this host as today, and hands the relay one copy for each seat
elsewhere. Its outcome names every role it did not reach and why. Today it skips a seat that is not
up without a word [read].

**Limits.** A message's text is at most 64 KiB of UTF-8. A relay sends at most 30 messages a minute
for one sender. Past that, `say` gets `NOT-RELAYED`, so a seat that loops is stopped on its own host.
The times, sizes and rates on this page are judgements, not measurements.

**Messages on one host** do not change: `SendMessage` to the session name, with everything Claude Code
gives it (delivery between tool calls, the idle notice). `ListAgents` shows this host's sessions only,
and the prompt says that `status` is where the others are seen.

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
`say <role id>`; that its messages arrive as `[from <role id>@<host>]`, typed by this host's relay;
that a `SendMessage` from a session on another machine is never a teammate's; and that `status` shows
every seat. With one host or no `hosts:` block, the prompt is byte for byte what it is today. The lines
have to fit the prompt's 199-line budget ([#117](../../../issues/117)).

## 6. Security

### What is protected, and from whom

A message is an instruction to an agent that holds the owner's GitHub login and can run commands. So
the first thing to protect is who can put text in front of a seat. Then what the seats say, which can
include a security finding before it is rated. Then the record of it.

| Who | Can reach | What this design does |
|---|---|---|
| **An outsider on the network**: any machine on the LAN, VPC or VPN that is not a team host, another team's host, or other software that speaks A2A. | The hub's port. No other host has one. | Refused during the TLS handshake: it has no key the team file pins. It reads no card, no directory and no message, and nothing it sends is parsed. It can see that hosts talk to the hub, when and how much. It can open connections until the limits for peers that have not proved a key stop it. |
| **A stray session**: a copy of the team file started on another machine, a seat of another team, a session that carries a teammate's name. An accident, not an attack. | Claude Code's own messaging on its host, and between the account's machines when Remote Control is on. | It has no host key, so it cannot use the relay. A native message from another machine carries no tag this host's key made, so with the message check on it is "not verified". The prompt says such a message is never a teammate's. |
| **A team host that is taken over**: a process running as the owner's user on one host, for example after a poisoned install script. | That host's key, its seats, its relay's folders. | It can do what that host's seats could: send text to the other hosts' seats as the roles placed on it. It cannot speak for a role placed elsewhere, cannot put words of its own under the `fabrikito` label, cannot claim to be the owner (below), cannot run a command or change a file on another host, and reads only what is addressed to its own seats. Taking its key out of the hub's team file cuts it off. |
| **A seat that was talked round**: it read hostile text and now sends hostile messages. | Its teammates, with its real identity. | Nothing in a transport stops this. The hard rules do: a message never counts as the owner's approval, whoever sent it. |
| **The hub, taken over.** | Every message that crosses, the directory, the central log, the usage totals. | It reads every message between hosts. It can hold a message back, pass it on late or twice, and show a false directory. It cannot forge a message: a receiving relay checks the sending host's signature and place against its own team file. A message it replays is not delivered twice (below). It can rewrite its copy of the log, which the checkpoints the other hosts keep and check will show (section 8). |

Not in scope: the owner, the model provider, someone with root on a host, and someone with the
machine in their hands.

### The connection

Every connection is TLS 1.3 with a certificate on both sides. TLS 1.3 leaves no cipher list to get
wrong, and it sends the client's certificate, which is the host's identity, encrypted. A relay whose
TLS library lacks it does not start.

- Each side accepts the other only when the SHA-256 of the public key of the certificate that the
  peer proved it holds, the first one of its chain, is a key its own team file has in force. A pinned
  certificate further up a peer's chain counts for nothing. The key is checked during the handshake and
  once more on the finished connection, before any request is read.
- The certificates are self-signed and carry no name that matters: the key is the identity, so there
  is no certificate authority to run and no host name to verify.
- Sessions are not resumed and no session tickets are given, so a key that was taken out cannot come
  back on an old session.

Run on one macOS host, with a Ruby from the package manager and no gem [ran]: a listener set up this
way served a client with a pinned key over TLS 1.3; refused a client with another key during the
handshake; refused a client that sent an unpinned certificate with a pinned one behind it in its
chain; a client refused a server with another key; a peer that connected and sent nothing did not
keep a second client from being served; and the listener parsed exactly the two requests of the two
pinned clients.

### What the hub checks, and what the receiving relay checks again

For every `SendMessage`, the hub makes these checks in this order. The first that fails ends the
request with an A2A error and a reason from a fixed list, and is recorded (the time, the peer host,
the reason, never the text):

1. The pinned key names the peer host, from my team file.
2. The request is A2A 1.0, carries the extension, is valid JSON and UTF-8, and is within the size
   limits: 64 KiB for the text, 512 KiB for the whole request, which leaves room for a text that
   grows when it is written as JSON.
3. `team` is my team's name. `messageId` is a UUID.
4. `fromHost` is the peer host, and `sig` verifies with a key my team file has in force for it.
5. `kind` is `message` and `from` is a role that my team file places on the peer host. Or `kind` is
   `notice`, `from` is `fabrikito`, and the code and its fields are of the fixed list. Or the message
   is the owner's, under the three conditions below. Nothing else: never `launcher`, never
   `live-test`, never an id that is not in my file.
6. `to` is the role in the URL, and my team file places it on a host.
7. No line of the text starts with a `[from ...]` label, so a message cannot carry a second label
   below its own. The lines are compared on a normalised copy, as the check that keeps a label out of
   a kickoff and a project prompt does [read], so another spelling of the bracket or an invisible
   character does not get past it.
8. The peer is within its rate (60 messages a minute for a host), and the queues are within their
   limits: at most 200 messages and 4 MiB waiting for one seat, and 1000 messages and 16 MiB for one
   host. A full queue refuses. It never drops what it holds.
9. A `messageId` the hub already has from that host is answered as before and not stored again.

The reasons are one fixed list: `version`, `extension`, `malformed`, `too-large`, `team`,
`peer-host`, `signature`, `sender`, `receiver`, `label`, `rate`, `full`, and `storage` for a hub that
cannot write.

The receiving relay trusts the hub to carry a message, not to say who sent it. When it fetches a
message, it makes checks 2 to 7 itself, against its own team file: the signature with the sending
host's key, the sender's place on that host, and that `to` is a seat of its own. It keeps the ids it
has delivered for 30 days and delivers none of them twice, and it refuses a message whose `sentAt` is
older than that. A message that fails is not delivered, and the relay reports the reason, so the
sender is told.

`FabrikitoFetch` and `FabrikitoReport` are checked the same way: a pinned peer, and a host fetches and
reports only for itself. What a host reports about its seats is that host's own claim.

**Strings from the network never become file names.** A file or folder the hub or a relay makes for a
message is named from the peer's host id (which came from the pinned key), a role id from its own team
file, and an id of its own making. A `messageId`, a `contextId`, a host named inside a record and the
role in a URL are compared, never used as a path.

### What crosses, and what does not

The hub accepts text for a seat, and each host's own reports, log records and usage figures. It has no
route that starts or stops a seat, runs a command, reads or writes a file, or changes a setting. So the
most a host can do to another is what a teammate's message can do, and the prompt's hard rules bound
that as they do today.

**The owner's voice.** A seat takes unlabelled input in its pane as the owner, and a `[from owner]`
label as the owner's `say`. Neither may arrive from another host by default: a relay types only
labelled text, and the hub and every relay refuse `owner` as a sender.

The team file may mark one host as the console. A message as the owner crosses to another host only
when all three hold:

1. it comes from the console host;
2. it was sent with `say --as-owner`, a flag that means nothing else;
3. that `say` ran at a terminal, with its input and its output on one, and under no tmux server.

A plain `say` on the console host does not cross as the owner. `say` labels a message `[from owner]`
whenever it finds no seat among its ancestors, and [Messaging](messaging.md#say) lists the ways a
seat's command can end up there: a background job that outlives its command, a command started in a
new tmux session. The second and third conditions keep those accidents on their own host. Each
crossing is a record of a kind of its own in the central log. The console changes nothing about what
an owner's message may authorise: a merge or an approval still happens only where the owner acts on
GitHub or types into a pane.

A team that sets no console reaches a seat on another host by attaching to it there, over SSH.

### What this does not protect

- **Inside a host nothing changes.** Every seat of a host, the relay and every other process of the
  user are one OS user. Any of them can read the host's key, write into the relay's outbox or type
  into a pane. The denies on those paths are an accident guard, as [Safety](safety.md) says of every
  path rule. So the design proves which **host** a message came from, and no more: the label
  `[from fs1@build1]` means "something on `build1` said it was `fs1`". [#29](../../../issues/29)
  makes the boundary real inside a host, and with it a key for each seat becomes worth having.
- **The hub is the host that matters most.** Whoever controls it reads every message between hosts
  and can stop them. It is also where the engineering manager's seat belongs, and whoever controls
  that seat's host speaks as the manager to every seat. Put the hub on the host you trust most.
- **A copied key.** A host's private key in another machine's hands is that host, until the key is
  taken out of the team file. A backup of the home folder holds a copy.
- **The team file is the root of trust, and it is copied by hand.** Whoever can edit a host's copy can
  take trust away at once, and add it at the next `up` or reload on that host. The digest shows a
  difference, after the fact.
- **A message is text for a model.** A teammate's message can be wrong or hostile and still be
  authentic.
- **Flooding by a team host** is slowed by the rates and stopped by the queue limits, and shown in
  `status`. It is not prevented.
- **The central log's bodies are readable on the hub** by its user. They are not encrypted at rest.
  A body that is kept out of the log still passes through the hub's disk on its way (section 8).

### Keeping seats off Claude Code's messaging between machines

Seats are not started with Remote Control, so sessions on other machines do not list them. As a second
guard, the generated settings of a team with two hosts or more set `isolatePeerMachines`, which makes
Claude Code ask before a message leaves the machine, in every permission mode [docs]. A seat that tries
stops at a prompt, which is the wanted result for something that must not happen. How that setting
behaves in a seat without Remote Control was not checked.

### The listener

The hub's listener is new code that listens on a network, and it runs as the owner's user. What keeps
that small:

- **The handshake comes first, and off the accepting thread.** The listener accepts the TCP connection
  and hands it to a thread of its own, which does the TLS handshake under a deadline of a few seconds.
  A peer that stalls holds one thread until its deadline, and nothing else.
- **Peers that have not proved a key have their own small allowance:** at most 8 at once and 2 from
  one address, apart from the 16 connections that pinned hosts may hold. So a machine on the network
  cannot lock the team's hosts out by opening connections. What such peers are refused for is recorded
  as one line for each address and minute, not one for each attempt.
- **The parser is strict.** One request for each connection. `Content-Length` is required. A request
  with `Transfer-Encoding`, a header given twice or a folded header is refused. The request line and
  headers are at most 8 KiB. The target is compared, as sent, with the fixed routes: a seat's card and
  its endpoint, for a role of the team, and the hub's endpoint. Nothing is decoded or normalised first,
  and anything else is `404`. Every read has a time limit.
- **Text from the network is data.** It is parsed as JSON by the plain parser, never as YAML, never as
  code, never by a parser that can build objects. It reaches `say` as one argument, never through a
  shell string, and `say` then strips control characters as it does for any message.
- **A relay dials only the hub's address from its own team file** and follows no redirect.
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

**What a host reports.** With `FabrikitoReport`, at least every `relay.heartbeat` (default 15
seconds): its id, its time in UTC, the versions of fabrikito, Claude Code and the relay's Ruby and TLS
library, its platform, its team-file digest and whether it holds additions that are not in force
(section 3), whether Claude Code on that host says it is signed in, and for each seat the team file
places on it:

- whether it is up, and whether its `claude` executable was replaced under it, as `status` works them
  out on that host today;
- `working` or `idle` with its age, once [#315](../../../issues/315) records it;
- the first line of its progress note (the `Status:` line), cut to 200 characters;
- how many messages from other hosts wait for it, since when, and why;
- any seat running there that the team file now places on another host.

The hub keeps the latest report of each host. A host it has not heard from for three intervals is
`unreachable`, with the time of its last report. Every `FabrikitoFetch` answer carries the directory,
and each relay keeps that copy in `<state>/relay/`, with the time it got it.

**`status` shows every seat.** It reads that file and makes no network call. Seats of this host are
shown as today. A seat of another host shows its host, its state and the age of the reading, and `?`
when the reading is older than three intervals:

```
ROLE  SEAT                  HOST    SESSION      STATE           WORKDIR            EXE
em    Engineering Manager   mini    example-em   up              /path/to/checkout  /path/to/claude
fs1   Software Engineer     build1  example-fs1  up, 12 s ago    (on build1)        (on build1)
qa    QA Engineer           build2  example-qa   down, 9 s ago   (on build2)        -
relay: up. hub: this host. build1: heard 12 s ago. build2: heard 9 s ago.
NOTICE fs1: 2 messages from other hosts wait since 09:14 (its input box holds text).
NOTICE build1: its team file differs from the hub's. Compare the hosts: block and each role's host.
```

`status` also names: a relay that is not running, or that was started again after it stopped; a hub
that does not answer, and since when; a team file with additions that are not in force; a host whose
clock differs from the hub's by more than 30 seconds; hosts that run different versions of fabrikito
or Claude Code; a host where Claude Code is not signed in; a seat that runs on a host the team file no
longer places it on; and a log chain or checkpoint that does not match (section 8). What another host
said about itself is that host's claim, and is shown as such.

With [#316](../../../issues/316), the list of seats without work covers every host, from the reports'
`Status:` lines. The `fabrikito:team-status` skill reads it there instead of from `ListAgents` and the
other seats' note files, which it cannot reach on another host, and treats a `Status:` line from
another host as that seat's own claim.

`status --hosts` prints the directory itself: each host's id, the short form of its key, whether it is
the hub or the console, when it was last heard, its versions and its seats.

**Moving a seat** to another host: push its branch (the `fabrikito:handoff` skill commits work in
progress), stop it with `down <role>` where it runs, change `roles.<id>.host`, copy the file to every
host, reload, and run `up <role>` on the new host. `up` refuses to start a seat that the directory
shows running on another host. A wrong directory must not be able to block a start for good, so
`up --here <role>` starts it all the same, and that is recorded in the log.

## 8. The central message log

**What is in it.**

- **Every message between hosts, recorded by the hub** when it accepts it and before it stores it for
  the receiver: the time, the two roles and their hosts, the message's id, the text, and the sending
  host's signature. Then each thing that happens to it: fetched by the receiver's host, delivered, or
  not delivered and why. So for a message between hosts the log shows what today's log cannot show for
  any message: that it arrived, and when it was put in front of the seat.
- **Everything each host's `messages.log` holds today,** from every host: every line that `say`,
  `flush` and the `SendMessage` hook write there, as written. This is what covers messages between
  seats of one host, which never pass the hub.
- **What each relay did:** a team-file change it took, a refusal, a restart, a message it would not
  deliver.

**How a host's records get there.** `messages.log` stays what it is on each host: the same five
fields, the same writers. The relay reads it as it grows and sends each new line to the hub, with its
own events, in its next report:

```json
{"host": "build1", "seq": 4182, "time": "2026-12-10T09:14:04.031Z", "kind": "line",
 "data": "2026-12-10T10:14:03\tfs1\tfs2\tsent\tCan you look at the failing case? ...",
 "prev": "sha256:5d0c..."}
```

- `seq` counts a host's records from 1 with no gap. `prev` is the SHA-256 of the bytes of that host's
  previous record, exactly as the host sent them.
- Each report ends with the host's signature over the `seq` and hash of its last record. So a host's
  records can be checked against that host's key, and the hub cannot make up a record for another
  host.
- `time` is the relay's clock in UTC when it read the line. The line keeps its own local time inside
  it, as written.
- The hub stores each host's records in a file of that host, `<state>/hub/log/<host>.jsonl`, one line
  for each: `{"r": "<the record's bytes as received>", "received": "<the hub's clock>"}`. The hashes
  and signatures are over the bytes in `r`, which the hub never changes, so `received` can be added
  without breaking them. The hub's own records, those of the first bullet above, are one more such
  file, numbered, chained and signed by the hub's key in the same way.
- A report must continue where the hub's copy ends. One that does not is refused, with where the hub
  is, and the relay sends from there. If a host sends a different record for a `seq` the hub already
  holds, the hub keeps both and `status` says the chain is broken.
- While the hub does not answer, a relay remembers how far it got. Each host's own log is the buffer,
  so a hub that is down for a day loses nothing.

**A chain starts when the relay reads a line, not when the line was written.** Until then a line is
an ordinary file on that host, and anything running there can change it. So the relay reads the log
as it grows, not on a timer, and records as an event of its own a log that was replaced, that shrank,
or whose already-sent part no longer has the same hash.

**Checkpoints.** Every ten minutes in which records arrived, the hub writes a checkpoint: for each
host, the `seq` and hash its copy ends with, the time, and the hash of the checkpoint before it. So
the checkpoints are a chain too. The hub signs the checkpoint's exact bytes, after a fixed first line
that says what is signed, so that the signature can never pass for a signature on anything else. Each
checkpoint names the key that signed it.

- Every `FabrikitoFetch` answer carries the newest checkpoint. Each relay checks three things: the
  signature, with the hub's key from its own team file; that the checkpoint continues the chain of
  the ones it holds; and that its own entry matches what it sent. Then it appends the checkpoint to a
  file of its own. A mismatch shows in `status` on that host.
- Each message a relay sends carries the hash of the newest checkpoint it holds (section 4), inside
  what its host signed. The receiving relay compares it with its own. So a hub that shows one history
  to one host and another to the next is found out by the first message between them.
- The hub therefore cannot quietly shorten or rewrite the log after the fact, or keep two versions of
  it: a checkpoint on some other host would no longer match.

**Old keys.** A signature made with a key that was rotated out must still be checkable years later.
The team file lists such a key under the host's `retired` keys, which open no connection (section 3).
The hub keeps the public certificate of every key it has seen beside the log, named by its hash, and a
certificate is used only when its hash is a key the team file lists, in force or retired.

**Reading and checking.**

- `fabrikito log`, on the hub, prints the records of all hosts in the order the hub received them,
  with options to select a time span, a role or a host.
- `fabrikito log verify`, on the hub, checks every host's chain and signed ends, every checkpoint's
  signature and place in its chain, and every checkpoint against the chains. It names the host and
  `seq` where something does not match.
- `fabrikito log verify --witness <file>` checks the hub's log against a checkpoint file copied from
  another host.

**One definition of escaping.** A message's text is escaped before it is written to a log, so that a
record stays on one line and holds nothing that acts on a terminal
([The message log](messaging.md#the-message-log)). Three programs write that field today, and the
relay is a fourth. The integrity of the central log does not rest on how a line displays: it is in the
chains, the signatures and the checkpoints. But one definition, in one place, is what every writer
uses, and a test feeds the same texts through every writer and compares the bytes.

**What is kept out.** The body of a message to or from the security seat is not logged today
([#227](../../../issues/227)), and [#492](../../../issues/492) widens that to every triage role. The
same rule, in one function that every writer uses, holds here:

- no record on any host, and none of the hub's, holds such a body;
- nor a hash of it, nor the signature that covers its hash: for a short text, either would confirm a
  guess. The hub and the receiving relay check the signature and record only that it held;
- the text itself has to travel. It is in the sender's outbox until the hub has it, on the hub until
  the receiver's host has it, and in the receiver's inbox until `say` has delivered it. Each copy is
  removed at that moment, or when the message is given up. No folder keeps a message that failed.

**Who can read it.** The hub's log folder is the hub user's alone (mode 700, files 600). Every seat
of the team has a `Read` deny on it except the role `em`, as for the message log today, and that seat
must run on the hub to read it: `check` warns when it does not. Seats of other teams on the hub get a
`Read` deny on it and on the relay's folder, as they have today on this team's log, notes and triage
records ([Safety](safety.md)). An observer of this team, a role of another team that may read this
team's log and notes, does not get the hub's log: it reads this host's `messages.log`, as now. All of
these are the accident guards they are today, with more in the file. Nothing deletes a record. A
host's file is continued in a new file each month, and the chain runs on across files.

**What the log still does not hold.** As today: a kickoff, what the owner types into a pane, Claude
Code's own notices, and a native message from a session outside the team. For a message between seats
of one host it holds what the sender's hook wrote, and that the seat's hooks ran. And one new limit: a
line that a host wrote but lost before its relay sent it (a lost disk) is in no chain, so nothing
shows that it is missing.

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
- tagged with the seat (`OTEL_RESOURCE_ATTRIBUTES` holding the team, the role and the host), because
  a session's own id changes at every `/clear`.

Which of the two places wins when both are set was not checked, which is why both carry the same
values.

The relay listens for the metrics on `127.0.0.1` only, on a port of its own (`hosts.<id>.usage_port`,
or one that `up` picks and records), and takes only requests that carry a token `up` made for this
team on this host. From each export it keeps two metrics: `claude_code.token.usage` (input, output,
cache read and cache creation tokens, for each model) and `claude_code.cost.usage`. It drops every
other attribute, the account's id and e-mail address among them. It adds the figures up for each seat
and hour and sends them to the hub in its reports.

`fabrikito usage`, on any host, prints the totals for each seat, host and the team, for the last 5
hours, 24 hours and 7 days. The cost is Claude Code's own estimate at list prices [docs]. For a
subscription it is a measure of how much each seat used, not a bill.

**For the account.** All seats share one Claude account at first, so the figure that stops the team is
the account's: how much of its 5-hour and 7-day windows is used, and when each resets. Claude Code gives
those two figures to a script in one documented place, the data it hands to a status line command, and
only for subscription plans [docs]. No API of Anthropic's reports them for such an account [docs]. So
each seat's generated settings name a status line command of fabrikito's. It saves the two windows,
with the time, into the state folder, and then runs the owner's own status line command, if their
settings have one, on the same input, so that a pane looks as it did. `say` already allows for status
lines below the input box [read]. The limits are the account's, so the newest reading from any seat
is the reading. `fabrikito usage` prints it with its age and the seat it came from.

When a window passes `relay.usage_warn` (default 80 percent), the hub tells the engineering manager
once for that window, with a notice of the kind section 5 describes: a code and three fields (the
window, the percentage, the reset time), and no text of anyone's.

fabrikito never reads or uses the account's stored login. Claude Code's documentation names a program
that uses the saved login, "such as a tool that shows your usage", as a cause of being logged out
[docs].

None of this section was run. [#13](../../../issues/13) plans a notice for a waiting seat and
documentation of `/usage`; this collects the figures that page can only tell the owner how to read by
hand.

## 10. The commands, and what stays per host

| Command | On a team with a `hosts:` block |
|---|---|
| `check` | Validates the whole file's text, and the disk for this host only (section 3). Prints the hosts (id, the key's short form, hub, console, and which one this machine is), each role's host, and the relay's Ruby and TLS library. Warns about: no host key on this machine; a relay runtime it would refuse; a wildcard listen address; the role `em` placed off the hub; a triage role and `em` on different hosts (below). |
| `host init <id>`, `host key`, `host rotate`, `host bind` | New: make, print and replace this host's key pair, and record a moved team file (section 3). |
| `host reload` | New: put the team file's additions in force on this host (section 3). |
| `up` | Starts this host's roles and its relay, and puts the team file in force. A role of another host named on the command line is refused, naming its host. With no role, one line lists the roles that run elsewhere. |
| `down` | Stops this host's roles. A whole-team `down` also stops this host's relay. It says that seats on other hosts are not touched. |
| `status` | Every seat of the team (section 7). |
| `say` | Local seats as today, seats elsewhere through the relay (section 5). `say --as-owner` on the console host (section 6). |
| `flush` | A seat of this host only, since the box is on its host. For another host's seat it names the host. |
| `attach`, `view`, `titles`, `migrate` | This host's seats. `view` opens panes for them and prints, for each seat elsewhere, its host and the `attach` command to run there, as `view` already prints `attach` commands on Linux. |
| `log`, `log verify`, `usage` | New (sections 8 and 9). |
| `run-exclusive` | Unchanged: one heavy run at a time on each host. |

What stays per host, on purpose:

- **Disks.** Each host has its own checkout, worktrees, state folder and temp folders. They are never
  shared between hosts: a network share mounted on two hosts would pass each host's mount check and
  then be written by both. The docs say so, and `check` cannot see it.
- **Logins.** The owner signs in to Claude Code and to GitHub on each host, and sets the git identity
  there. Claude Code's documentation says each machine signs in itself and a login file copied from
  another machine is not supported [docs]. Activating a credential is the owner's step, as the hard
  rules already say. Whether one account may be used on a given set of machines is for the owner to
  read in the account's terms: this design only assumes one person's account on that person's hosts.
- **The gate and the merge train.** They run on the engineering manager's host, which therefore needs
  every tool the gate needs.
- **Memory limits.** The watcher of the [memory design](design-resources.md) counts the seats placed
  on its host, an `auto` team limit divides that host's RAM among the teams on that host, and a hold
  and its notices go to that host's seats. A notice for an engineering manager on another host crosses
  as a code, not as text (section 5).
- **Progress notes and triage records.** A note stays on its seat's host, and its first line travels in
  the host's report (section 7). Triage records stay on the security seat's host. The manager reads
  them by path today, so for the first release the triage role and `em` belong on one host, and
  `check` warns when they are not.
- **Other teams and observers** ([Safety](safety.md)) are found and read on each host as today.

A team file without `hosts:` is a one-host team, and nothing of this page applies to it: `check`'s
output and each seat's settings, launch script and prompt are byte for byte what they are today, no
key is made, no relay starts and no second Ruby is needed.

## 11. When something fails

| What fails | What happens |
|---|---|
| A relay stops | Its session starts it again, a few times. Its host's seats keep working and keep messaging each other. `say` to another host still writes to the outbox and says `queued`, naming the missing relay. `status` says the relay is not running, and `up` starts it. The hub sees the host as unreachable and keeps what it holds for it. |
| The hub is down | No message crosses between hosts until it is back. Each relay keeps what its seats send, and `say` says `queued` and why. The seats of one host keep messaging each other. `status` says since when the hub has not answered and shows the directory's age. Senders are told after `notice_after`, and again when a message is given up. Log records and usage figures wait on each host. |
| A host is down or cut off from the hub | The hub holds what waits for it. Each sender is told after `notice_after`, and the message is given up after `give_up_after`, with "its host has not fetched it". |
| The receiving seat is in a turn | `say` types into its input box as today, and Claude Code takes typed text during a turn [measured]. |
| The receiving seat is down, at a dialog, or its box holds text | The message waits in order, the relay tries again and reports why, the sender is told, and after `give_up_after` it is recorded as not delivered (section 5). |
| An answer is lost on the way back | The relay sends the same `messageId` again and gets the same answer. The hub stores it once and the seat gets it once. |
| A host stops after it fetched a message | The message is on its disk. It is delivered when the host is back, if that is before the give-up time. After that time it is dropped there, and the sender has already been told. |
| A relay stops while `say` was typing | It cannot know whether the text went in. After a restart it delivers the message again, with one line before it that says it may be a repeat. A message is delivered at least once, and a possible second time is marked. |
| A disk is full, or a queue is at its limit | The hub refuses a message it cannot store, and the sender's relay keeps it. A relay that cannot store what it fetched does not report it as taken, so the hub keeps it. |
| Clocks differ | A message is refused for its time only when it is older than 30 days. `status` warns past 30 seconds. The central log orders by the hub's own receipt time and by each host's numbering. A receiver whose clock runs ahead may drop a message a little before the hub gives it up: the sender is told either way. |
| Team files differ | The hub and each relay follow the file they have in force. A message from a role that the receiver's file places elsewhere, or signed by a key it does not have, is not delivered, the reason is reported, and `status` names the host whose file differs (section 3). |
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
  windows exist only for subscription plans, so a seat on another provider adds to the totals and to no
  window.
- **Other harnesses.** The relay needs four things from whatever runs a seat: start it, put a text in
  front of it, say what state it is in, and report its usage. The first set is Claude Code in tmux.
  Another harness brings its own set on its host, and nothing on the wire changes.
- **An agent that is not fabrikito's.** A harness that speaks A2A itself, or is wrapped by one of the
  A2A project's own bridges, could send to a seat's endpoint on the hub with its own pinned key. That
  needs four additions, all later: taking the sender from the pinned key when the extension is
  absent, a way for the hub to call out to such an agent's own endpoint, the 0.3 wire format, and
  tasks for callers that expect an answer on a task. Whether such a client can present a client
  certificate at all was not checked.
- **A cleaner way into a seat.** Claude Code's plugin scripts can submit a prompt to their own session
  when it is idle, and are given each message the session sends or receives [docs]. That is documented
  for every provider and was never run here. If it holds unattended, the relay could hand a message to
  a seat without typing, and a seat could use `SendMessage` with the name of a seat on another host.
  One issue measures it. Nothing else depends on the result.
- **A key for each seat**, once [#29](../../../issues/29) gives seats their own OS users.
- **A faster way to revoke.** A signed notice from the hub that makes every relay refuse a key at
  once, before its own team file is updated. It can only take trust away. It is left out of the first
  release because it would also let a hub that was taken over cut hosts off.

## 13. How it is tested

A new e2e area, `hosts`, runs three "hosts" on one machine. Each has what a host has of its own: a
state folder, a tmux server, a run lock, a clone of the run's bare repository, a copy of the team
file and a key folder. The hub's listener binds `127.0.0.1` on a port the kernel picks. The seats run
the stand-in `claude`. The tmux guard keeps each host's commands on its own server, so a case that
passes shows that nothing reached across by tmux. The area needs the relay's Ruby and prints a counted
skip on a host that has none.

- **A message crosses.** `say` on host A: the stand-in's key log on host B holds exactly the label
  with A's host in it and the text; A's log says `relayed` and B's `delivered`; the central log holds
  the hub's record, the fetch and the delivery under one id.
- **An outsider.** A client with a key that is not pinned is refused in the handshake, a client that
  puts a pinned certificate behind its own is refused, and the listener's count of parsed requests
  does not move. A peer that connects and sends nothing does not delay a pinned client.
- **Each check of section 6**, one case each, none stored and each recorded: a role the peer does not
  host, a wrong signature, `owner`, `launcher` and `live-test` as senders, text under the `fabrikito`
  label, a receiver that is not in the team, another team's name, a wrong version, a missing extension,
  a `messageId` that is not a UUID, a line that starts with a label, text over the limit, a full queue,
  JSON that does not parse, bytes that are not UTF-8.
- **The receiving relay checks again.** A message the hub passes on with a changed text, a changed
  sender or an old `messageId` is not delivered, and the reason is reported. This is the case of a hub
  that was taken over.
- **The parser.** A request with `Transfer-Encoding`, with a header twice, with no `Content-Length`,
  with a target that only matches after decoding: each refused.
- **Names from the network.** A `messageId`, a role in a URL or a host in a record that holds `/` or
  `..` makes no file outside the folders it belongs in.
- **Once only.** The same `messageId` sent twice is stored once and delivered once.
- **A seat that cannot take it.** A box that holds text: the message waits, is delivered when the box
  is cleared, the sender gets one notice after `notice_after`, and with the box never cleared the
  message is recorded as not delivered, the sender gets one more notice, and the text is in no folder
  on any host afterwards.
- **A host that is away, and a hub that is away.** The message is queued and passed on when the relay
  is back. With the hub's relay stopped, `say` says `queued`, and the message is delivered after the
  hub returns.
- **The owner.** `say --as-owner` from the console host at a terminal arrives as the owner's. Without
  the flag, from another host, with no terminal, or under a tmux server, nothing crosses as the owner.
- **Trust changes.** A key taken out of the hub's file is refused within a heartbeat with no command
  run. A key added is refused until `host reload`, and accepted after it.
- **Status.** A seat of another host with its age, `?` after three intervals, the notices for a team
  file that differs, additions not in force, and a seat on the wrong host.
- **The log.** The chains and the signed ends verify. A changed byte, a removed record and two records
  swapped each fail `log verify`, which names the host and the `seq`. A hub log cut short fails against
  another host's checkpoint file. A checkpoint whose entry for a host differs from what that host sent
  shows in that host's `status`.
- **Escaping.** The same texts through `say`, the hook and the relay give the same bytes.
- **Bodies kept out.** A message to the security seat on another host is delivered, and neither its
  text nor a hash of it is in any log or record on any host.
- **Usage.** A usage export posted with a seat's tag and token shows in the hub's totals. One without
  the token is refused. No attribute beyond the kept ones is stored.
- **One host, no block.** Without `hosts:`, the output of `check` and each seat's settings, launch
  script and prompt are byte for byte the base's, and no relay and no key exist.
- **The stop guard.** The relay is stopped and started through one function that, under test, refuses
  a process outside the run, as the memory watcher's signals are.

What one machine cannot show: two process tables, two platforms, a real network, and real Claude Code,
since the stand-in has no messaging, no status line and no metrics. So one issue measures the transport
between a macOS host and an Ubuntu host before the relay is built, and the last issue is a live check
with real sessions on both, which needs the owner's word because it uses the account. That check also
runs the A2A project's own test kit and command-line client against the hub. The Linux CI job runs the
`hosts` area with Ubuntu's own Ruby.

## 14. Out of scope

- Starting, stopping or changing a seat on another host over the network.
- A hub on a public address. The hosts are on one private network.
- Worktrees, state or temp folders shared between hosts.
- Moving a seat's progress note with the seat, and reading triage records from another host.
- More than one hub, and a hub that fails over. More than one role that may read the log: `em` is a
  fixed id today [read], and a team with several managers gives the log to one.
- Encrypting the log's bodies at rest, and hiding a message's text from the hub on its way.
- A key for each seat ([#29](../../../issues/29) first).
- Stopping seats when usage reaches a budget. This design collects, shows and warns once.
- Windows hosts, other providers, other harnesses, agents that are not fabrikito's, A2A tasks,
  streaming, push notifications and the 0.3 wire format (section 12).

## 15. Implementation issues

Fourteen issues, in milestone v0.6.0. `fabrikito` is one file, so the issues that edit it (B, C, E, F,
G, H, J, K) run one after another. The relay's code goes into new files under `lib/relay/`, which
keeps those edits small and lets D run beside C.

| Order | Issue | Runs beside | Files |
|---|---|---|---|
| 1 | A. Measure the transport between two real hosts | B (no code shipped) | a report as a comment on the issue; this page where the result changes it |
| 1 | B. `hosts:` and `relay:` in the team file, the host key, and `check` | A | `lib/team_config.rb`; `lib/platform.rb`; new `lib/host_key.rb`; `fabrikito` (`cmd_check`, the `host` command); `lib/host.sh`; `teams/example.yaml`; `test/e2e/config.sh`; `docs/team-file.md`, `docs/commands.md` |
| 2 | C. The commands act on this host's seats | D | `fabrikito` (`cmd_up`, `cmd_down`, `cmd_status`, `cmd_say`, `cmd_view` and the others); `lib/team_config.rb`; `test/e2e/launch.sh`, `say.sh`, `prompts.sh`, `config.sh`; `docs/commands.md`, `docs/how-it-works.md` |
| 2 | D. The hub's listener: pinned TLS, A2A `SendMessage`, and the queue | C | new `lib/relay/`; new `test/e2e/hosts.sh`; `test/e2e/lib.sh`; `test/e2e.sh` (`AREAS`); `CLAUDE.md`, `docs/gate.md` and the PR template (the gate line); `docs/testing.md` |
| 3 | E. The relay on every host | (alone) | `fabrikito` (`cmd_up`, `cmd_down`, `cmd_status`, `host reload`, `host rotate`); `lib/relay/`; `lib/team_config.rb`; `test/e2e/hosts.sh`, `settings.sh`; `docs/how-it-works.md`, `docs/commands.md`, `docs/safety.md` |
| 4 | F. Delivery into a seat, and `say` across hosts | (alone) | `fabrikito` (`cmd_say`, `send_one`, the sender rules); `lib/relay/`; `roles/common.md`; `lib/team_config.rb`; `test/e2e/hosts.sh`, `say.sh`, `prompts.sh`; `docs/messaging.md`, `docs/safety.md` |
| 5 | G. The directory, and `status` for every seat | (alone) | `lib/relay/`; `fabrikito` (`cmd_status`, `cmd_up`); `plugin/skills/team-status/SKILL.md`; `test/e2e/hosts.sh`, `skills.sh`; `docs/commands.md` |
| 6 | H. The central message log | (alone) | `lib/relay/`; `fabrikito` (`log`); `lib/log_message.sh`; `lib/team_config.rb`; `test/e2e/hosts.sh`, `hooks.sh`, `settings.sh`; `docs/messaging.md`, `docs/safety.md` |
| 7 | I. Checkpoints | (alone) | `lib/relay/`; `fabrikito` (`log verify`); `test/e2e/hosts.sh`; `docs/messaging.md` |
| 8 | J. Usage for each seat | (alone) | `fabrikito` (the launch script, `usage`); `lib/team_config.rb`; `lib/relay/`; `test/e2e/hosts.sh`, `settings.sh`, `launch.sh`; `docs/commands.md` |
| 9 | K. The account's limit windows, and the warning | (alone) | new `lib/usage_line.sh`; `lib/team_config.rb`; `lib/relay/`; `fabrikito` (`usage`); `test/e2e/hosts.sh`, `settings.sh` |
| after F | L. The verified line for a message from another host | (when #332 to #334 are on `main`) | `lib/relay/`; the checking hook of #334; `fabrikito` (`say`'s delivery); `lib/team_config.rb`; `test/e2e/hooks.sh`, `hosts.sh` |
| any time | M. Measure Claude Code's side with real sessions | anything (no code shipped) | a report as a comment on the issue |
| last | N. Docs, and a live check on two real hosts | (alone) | new `docs/hosts.md`; the other docs; `teams/example.yaml`; this page |

A comes first because D and E rest on what it finds on macOS. C comes after B because it reads B's
parsed hosts. E needs C's commands and D's listener. F to K each build on the one before. M needs the
owner's word before it starts, and nothing waits for it.

**Shared with other work in flight.** These issues edit files that open issues of other designs edit
too: `fabrikito`, `lib/team_config.rb` and the e2e areas for settings, prompts and hooks. They are
the memory design's issues ([#423](../../../issues/423) to [#428](../../../issues/428)), the message
check ([#332](../../../issues/332) to [#334](../../../issues/334)), the turn state
([#315](../../../issues/315), [#316](../../../issues/316)) and the tmux server for each team
([#319](../../../issues/319), [#320](../../../issues/320), [#323](../../../issues/323)). This page
does not order one design against another. The engineering manager does, so that one issue at a time
is in flight on each of those files. Three of them are also built on here: the relay's session follows
the memory watcher's, L needs the message check, and G uses the turn state when it is there.

Each issue updates the docs for what it changes. N checks them together.

### A. Measure the transport between two real hosts

No product code. It needs a macOS host and an Ubuntu 24.04 host on one network, and no Claude Code
session, so it uses nothing of the account.

Acceptance criteria:
- A comment on the issue gives the commands and what each printed, so that anyone can repeat the run.
  Each row below is "observed" or "could not be checked", with why.
- A listener and a client set up as section 6 says (TLS 1.3, the peer's own key pinned, the standard
  library only) talk in both directions between Homebrew's Ruby on macOS and Ubuntu 24.04's own Ruby:
  served when pinned, refused in the handshake when not. The comment names each side's Ruby, TLS
  library and the cipher agreed.
- On macOS, a listener started from a tmux session with no terminal attached takes a connection from
  the other host, and a client started the same way reaches the other host. Both with the application
  firewall on and off, and with and without the team's `wrapper`. The comment records every dialog
  macOS shows and what answers it.
- The same over a VPN address, where the hosts have one.
- The cost: the time of one handshake, and the idle CPU and memory of a listener that holds three
  requests open.
- The comment says which sentences of this page the result changes. If a relay under tmux cannot
  listen or connect on macOS, it proposes what starts the relay instead, before D and E begin.

### B. `hosts:` and `relay:` in the team file, the host key, and `check`

Acceptance criteria:
- Without `hosts:`, the output of `check` and each seat's generated settings, launch script and
  rendered prompt are byte for byte the base's. No key folder is made, and no command looks for one or
  for a second Ruby.
- `hosts:` takes, for each host (an id in the form of a role id): `key` (`sha256:` and 64 hex digits,
  or a list of two), `retired` (a list of such keys), `hub` (a name or an IP address with a port) on
  exactly one host, `listen`, `console` on at most one, `ruby`, `usage_port`, and the per-host
  `repo.path`, `storage`, `state` and `sessions.claude.wrapper`. `roles.<id>.host` names a host and is
  required for every role when the block is there. `relay:` takes `heartbeat`, `notice_after` and
  `give_up_after` (durations) and `usage_warn` (a percentage, or `off`), with section 3's defaults.
- Every command refuses, naming the key: an unknown key, a role without `host` or with an unknown
  one, no hub or two, two consoles, a malformed key or address, one key on two hosts, and a duration
  or a percentage it cannot read.
- The role id `relay` and a `roles.<id>.session` of `<prefix>-relay` are refused in every team file,
  and the release notes' upgrade steps say so.
- `host init <id>` makes an ECDSA P-256 key pair and a self-signed certificate in this team's own key
  folder (the folder mode 700, the key file created owner-only, never created open and closed
  afterwards), records the team's name and the team file's real path, prints the `key:` line, and
  refuses to overwrite. `host key` prints the line again. `host bind`, run at a terminal, records a
  team file that was moved. No command prints or logs the private key.
- A key folder that is a link, is not the user's own, or that group or others can write to, by mode or
  by ACL, is refused. On macOS `host init` marks the folder as excluded from Time Machine.
- "This host" is the entry whose key matches. `check` prints the hosts and marks this one. With a
  block and no matching key it says so and names `host init`.
- The checks against the disk cover this host's values and roles only. `check` prints each role's
  host, and "not checked on this host" for a role of another host. A case: a file whose other host's
  `repo.path` does not exist here passes, and this host's missing path still fails.
- `check` prints the Ruby and the TLS library the relay would run on (`hosts.<id>.ruby`, else the
  `PATH`), with the oldest versions tested, and says when the relay would refuse them and what to
  install. It warns when the TLS library's date is more than a year old, when `em` is not on the hub,
  when a triage role and `em` are on different hosts, and for a wildcard `listen`.
- Every seat's settings carry a `Read` and an `Edit` deny on the key folder, in both spellings, only
  when the block is there.
- Until C lands, `up` refuses a team file with more than one host, and says so. `check` says of the
  block exactly what this version does with it, and each later issue updates that sentence.

### C. The commands act on this host's seats

Acceptance criteria:
- `up` with no role starts this host's roles in file order, and prints one line with the roles that
  run on each other host. `up <role>` for a role of another host is refused, names its host, and
  starts nothing.
- `down`, `attach`, `view`, `titles`, `migrate` and `flush` act on this host's seats. Named with
  another host's role, each refuses and names the host. A whole-team `down` says that seats on other
  hosts are not touched. `down --yes <role>` still stops a session of that role that runs here though
  the file places it elsewhere, and `status` names such a session.
- `status` has a `HOST` column. For a seat of another host it shows the host and makes no tmux,
  process or folder test. The live state comes with G.
- `say <role>` for a seat of another host refuses, and says that messages between hosts come with F.
  `say all` reaches this host's seats and names the roles it did not reach.
- A seat's settings, prompt and launch script are generated from this host's values.
- The roster in a rendered prompt has a host column only when the file has two hosts or more. With one
  host or no block, the prompt is byte for byte the base's.
- The figures of `limits:` (the `auto` team limit, the RAM) count this host's roles only.

### D. The hub's listener: pinned TLS, A2A `SendMessage`, and the queue

Acceptance criteria:
- The relay's code is under `lib/relay/` and is started directly by the tests: this issue does not
  edit `fabrikito`. It runs on Ruby 3.2 or newer with OpenSSL 3 or newer, with no gem, and refuses
  anything else with section 2's message. The gate checks these files with the relay's Ruby, and
  `CLAUDE.md`, `docs/gate.md` and the PR template say so.
- The listener binds the hub's `listen` or `hub` address only. It takes TLS 1.3 only, with a client
  certificate whose own key is in force in the team file, checked in the handshake and again on the
  finished connection. No session is resumed and no ticket is given. Cases: a pinned client is served;
  an unpinned one is refused in the handshake and no request of it is parsed; an unpinned certificate
  with a pinned one behind it is refused.
- TCP is accepted first, and each handshake runs in a thread of its own under a deadline. A peer that
  sends nothing does not delay another client. At most 8 peers that have not proved a key at once, and
  2 from one address, apart from 16 for pinned hosts. What unproved peers are refused for is one
  record for each address and minute.
- The parser, one case for each point: one request for each connection; `Content-Length` required;
  `Transfer-Encoding`, a header given twice and a folded header refused; a request line and headers of
  at most 8 KiB; a body of at most 512 KiB; a time limit on every read; the target compared as sent
  with the fixed routes, and anything else `404`; JSON read by the plain parser, which builds no
  objects.
- `GET /seats/<role>/.well-known/agent-card.json` serves section 4's card for each role of the team.
  A case checks every field the 1.0 protobuf requires.
- `SendMessage` on `/seats/<role>` makes section 6's nine checks in order, one case each. A refusal
  answers with an A2A error and its reason from the fixed list, stores nothing, and writes one record:
  the time, the peer host, the reason, never the text.
- An accepted message is first recorded (a numbered, chained record in the hub's own log file, with
  the text unless the body rule keeps it out), then stored for the receiver's host, then answered with
  a `Message`: `ROLE_AGENT`, the request's `contextId`, `accepted`, the time. The same `messageId`
  from the same host again gets the same answer, one record and one stored copy.
- `FabrikitoFetch` returns what is stored for the calling host, and holds for up to 25 seconds when
  nothing is. `FabrikitoReport` takes "stored" for a message, after which the hub removes its copy of
  the text. Both refuse a host that names another.
- The other ten A2A operations answer as section 4 says, and a request without `A2A-Version: 1.0` gets
  `VersionNotSupportedError`.
- No file or folder name comes from a string the peer chose: cases with `/` and `..` in a
  `messageId`, a role and a host.
- Section 6's queue limits hold: a full queue refuses with `full` and drops nothing.
- The new `hosts` e2e area starts the listener on `127.0.0.1` with a port the kernel picks, and stops
  it through one function that, under test, refuses a process outside the run. It passes on macOS and
  in the Linux CI job, and prints a counted skip where no accepted Ruby is found.
- The PR states the listener's idle CPU and memory.

Get a second opinion from a fresh reviewer: this code listens on a network.

### E. The relay on every host

Acceptance criteria:
- `up` starts `<prefix>-relay` on the team's tmux server when the file has a `hosts:` block, this
  machine has its key and the runtime is accepted. Otherwise it says why, and starts the seats without
  it. `status` shows the relay, says when it is missing and how often it was started again. `up`
  starts it again. A whole-team `down` stops it, and `down <role>` does not. `say`, `view` and
  `attach` skip the session. Without the block there is no session.
- The session starts the relay again when it stops by itself, at most 5 times in 10 minutes.
- A message file in `<state>/relay/outbox/` is signed with the host key and posted to the hub, and its
  result is written where `say` reads it. When the hub does not answer, the message stays and is tried
  again. A refusal is final. On the hub's own host the same path is taken with no network connection.
- The relay fetches, makes checks 2 to 7 of section 6 against its own team file, stores the message in
  `<state>/relay/inbox/<role>/`, and reports it stored. A message that fails is not stored, and the
  reason is reported. Cases: a text, a sender and a signature changed between the hub and the relay; a
  `messageId` seen before; a `sentAt` older than 30 days.
- The relay dials only the hub address of its own team file, pins the hub's key as the hub pins a
  host's, and follows no redirect.
- A host, a key, `console` or a role's place taken out of the team file is in force within one
  heartbeat, with no command run: a case shows the hub dropping that host's open connection. A host,
  a key, a place or `console` added is not in force until `up` or `fabrikito host reload`: a case shows
  it refused before and accepted after. `status` says when the file holds additions that are not in
  force, and when a changed file did not validate. Each change taken is a record.
- `host rotate` makes a second key pair and prints the new line. With both keys in the file and in
  force, both are accepted. With the old one under `retired`, it opens no connection. `host rotate
  --finish` removes the old private key.
- A key folder made for another team file is refused.
- Every file under `<state>/relay/` is owner-only and is not written through a link. Seats of this
  team, and of other teams on the host, have a `Read` and an `Edit` deny on it.
- The relay's pane shows one line for each event, and never a message's text.

### F. Delivery into a seat, and `say` across hosts

Acceptance criteria:
- `say <role>` for a seat of another host writes to the outbox, and within 10 seconds prints
  `accepted for <role> (on <host>)`, `queued for <role>:` with why, or `NOT-RELAYED:` with a reason.
  It writes one line to `messages.log` (`relayed`, `queued` or `NOT-RELAYED`) and exits with status 0
  for the first two. A text over 64 KiB, a line that starts with a `[from ...]` label, and more than
  30 messages a minute from one sender are refused on the sending host.
- The receiving relay delivers through `say`'s delivery: the stand-in's key log holds exactly
  `[from <role>@<host>]` and the text, and the receiving host's `messages.log` has the `delivered`
  line. A `say` run by a seat or by a person cannot produce a label with a host in it.
- Messages for one seat are delivered in the order the hub accepted them.
- When `say` refuses, the relay tries again and reports why. `give_up_after` after the hub accepted a
  message, the hub records it as not delivered, with the last reason or "its host has not fetched it",
  and tells the receiver's relay to drop it. The receiver delivers no message past that time by its
  own clock either. Afterwards the text is in no folder on any host.
- The sender's relay tells its seat with one `[from fabrikito]` notice when no `delivered` came after
  `notice_after`, and with one when the message is given up. The words come from that relay's own
  template: the short id, the receiver, a reason from the fixed list, a time. Never the message's
  text, and never words from another host. No notice follows a notice.
- `kind: notice` crosses only as a code and its fields. `kind: message` from the sender `fabrikito`
  is refused by the hub and by the receiving relay.
- A message the relay may have typed before it stopped is delivered again, with a line that says it
  may be a repeat.
- `say all` types into this host's seats as today, hands the relay one copy for each seat elsewhere,
  and its outcome names every role not reached and why.
- `say --as-owner <role>` crosses as the owner only from the console host, at a terminal on input and
  output, under no tmux server. One case for each condition that fails: nothing crosses as the owner.
  Each crossing is a record of its own kind. The hub and the relays refuse `owner` in every other
  case.
- A message to a triage role across hosts is delivered, and afterwards no log, record or folder on any
  host holds its text, a hash of it or the signature over it.
- The relay's delivery uses an entry of `say` that a seat cannot use: called from inside a seat, it is
  refused.
- With two hosts or more, the rendered prompt has section 5's lines and stays within 199 lines for the
  example team. With one host or no block, it is byte for byte the base's. The generated settings then
  also set `isolatePeerMachines`, and the PR says what a live check of it showed, or that none was run.
- `status` shows a `NOTICE` for a seat with messages from other hosts waiting, with their number and
  since when.

Get a second opinion from a fresh reviewer: this code types into a session.

### G. The directory, and `status` for every seat

Acceptance criteria:
- Each relay reports what section 7 lists, at least every `relay.heartbeat`. The hub takes a report
  only from a pinned host, about itself.
- Every `FabrikitoFetch` answer carries the directory, and each relay stores it. `status` reads the
  stored copy and makes no network call: a case runs it with the hub stopped.
- `status` on any host shows every seat with its host. A seat of another host shows its state and the
  age of the reading, and `?` after three intervals. It shows the relay and hub line, and section 7's
  notices, one case each: the hub not answering, a host unreachable, a team-file digest that differs,
  additions not in force, clocks more than 30 seconds apart, different versions, Claude Code not signed
  in on a host, and a seat running where the file does not place it.
- Everything in `status` that came from another host is escaped as `run-exclusive` escapes a lock
  holder's record: a case with control characters and a label-like line in a `Status:` line.
- `status --hosts` prints the directory.
- `up` refuses to start a seat that the directory shows running on another host. `up --here <role>`
  starts it, and that is a record.
- Once #315 and #316 are on `main`, the report carries `working` or `idle` with its age, and the list
  of seats without work covers every host. The `fabrikito:team-status` skill reads `status` for seats
  of other hosts, and treats their `Status:` lines as their own claim.

### H. The central message log

Acceptance criteria:
- Each relay sends every new line of its host's `messages.log`, and its own events, as records
  numbered from 1 with no gap, each with the hash of the one before, and signs the end of each report
  with the host key. It reads the log as it grows.
- The hub stores each host's records in that host's file, each as the bytes it received with its own
  receipt time beside them, and never rewrites a line. A report that does not continue the hub's copy
  is refused, with where the hub is. A different record for a `seq` the hub holds: both are kept, and
  `status` says the chain is broken.
- With the hub stopped, a relay keeps its place and sends when the hub is back: nothing is lost and
  nothing arrives twice.
- A `messages.log` that was replaced, that shrank, or whose sent part changed is an event of its own,
  and sending goes on.
- `log verify` passes on an untouched log. It fails, naming the host and the `seq`, for a changed
  byte, a removed record, two records swapped, and a signed end that does not verify with that host's
  key.
- `log` prints all hosts' records in the order the hub received them, with options for a time span, a
  role and a host. For one message between hosts it shows the hub's record, the fetch and the delivery
  under one id.
- `say`, the hook and the relay call one escaping function in one file. A case feeds the same texts
  (control characters, U+2028, U+2029, bidi marks, invalid UTF-8) through each and compares the bytes.
- The body rule is one function that every writer uses.
- Every seat but `em` has a `Read` deny on `<state>/hub/`, and every seat an `Edit` deny, in both
  spellings. Seats of other teams on the host get the `Read` deny too. An observer role gets no allow
  there.
- Nothing deletes a record. A host's file is continued in a new file each month, with the chain
  running on: a case crosses a month's end with a test clock.

### I. Checkpoints

Acceptance criteria:
- Every ten minutes in which records arrived (a shorter time under test), the hub writes a checkpoint:
  each host's last `seq` and hash, the time, the hash of the checkpoint before it, and the key that
  signs. It signs the exact bytes after a fixed first line.
- Every `FabrikitoFetch` answer carries the newest checkpoint. Each relay checks its signature with
  the hub's key from its own team file, that it continues the ones it holds, and that its own entry
  matches what it sent. Then it appends it to a file of its own. Each kind of mismatch shows in that
  host's `status`, one case each.
- Each message carries the hash of the newest checkpoint its sender holds, inside what the sender
  signed. A receiving relay that holds another hash for the same checkpoint says so in `status`: a
  case runs a hub that serves two histories.
- `log verify` checks each checkpoint's signature, its place in the chain and its entries against the
  logs. `log verify --witness <file>` fails for a hub log cut short after a checkpoint that another
  host holds.
- A checkpoint signed with a key now under `retired` still verifies. The hub keeps the certificate of
  each key it has seen beside the log, and uses one only when its hash is listed in the team file.

### J. Usage for each seat

Acceptance criteria:
- With a `hosts:` block, each seat's generated settings and its launch script both set section 9's
  variables to explicit values: the metrics exporter on; the log and trace exporters `none`; the
  switches for prompts, tool details and request bodies off; the endpoint and the protocol by the
  variables for metrics alone; the resource attributes for the team, the role and the host; the token.
  Without the block, settings and launch scripts are byte for byte the base's.
- The relay's metrics listener binds `127.0.0.1` only, on `hosts.<id>.usage_port` or on a port that
  `up` picked and recorded. A request without the token is refused.
- From an export the relay keeps token counts by type and model, and the cost. A case posts an export
  that carries an e-mail address and an account id, and shows that neither is stored or sent on.
- Totals for each seat and hour go to the hub in the relay's reports. `fabrikito usage`, on any host,
  prints seat, host and team for 5 hours, 24 hours and 7 days. With the hub away it prints this host's
  own figures and says so.
- The PR names what is left for a live check: the form of a real export on the Claude Code version in
  use, and which wins when the settings and the launch script differ.

### K. The account's limit windows, and the warning

Acceptance criteria:
- With a `hosts:` block, a seat's settings name fabrikito's status line command. It saves the 5-hour
  and 7-day windows (the percentage used and the reset time) with the time into the state folder,
  prints nothing of its own, then runs the owner's status line command from their settings on the
  same input and prints its output unchanged. With none configured, it prints nothing.
- `say` still finds the input box with it in place: a case has the stand-in draw a status line.
- The newest reading from any seat is the account's. The relay sends it, the hub keeps the newest
  across hosts, and `usage` prints it with its age and its seat. With no reading, `usage` says so.
- When a window passes `relay.usage_warn`, the engineering manager gets one notice for that window, as
  a code and three fields. `off` sends none.
- The command opens no credential file.

### L. The verified line for a message from another host

Needs F, and [#332](../../../issues/332), [#333](../../../issues/333) and
[#334](../../../issues/334) on `main`.

Acceptance criteria:
- With the message-check mode not `off`, the relay has `say` end its delivery with a tag made with
  this host's team key, naming the sending role and host. `messages.log` records the text without the
  tag.
- For a prompt that starts with a `[from <role>@<host>]` label and ends with a valid tag, the checking
  hook adds the verified line. A label with a host in it and no valid tag gets "not verified". The
  hook never blocks.
- A tag made with another host's key does not verify: a case uses two state folders.
- The prompt's rule from #334 covers it with at most one added clause.
- With the mode `off` or absent, everything is byte for byte what F produces.

### M. Measure Claude Code's side with real sessions

No product code. Not to be started until the owner approves running real sessions: it uses the
account, as [#326](../../../issues/326) did.

Acceptance criteria, on a throwaway team on a private tmux server, each row "observed" or "could not
be checked" with the Claude Code version:
- A plugin script that submits a prompt to its own session: whether it starts a turn in an idle seat;
  what happens during a turn; what the model is told about who sent it; what happens after an
  interrupt; in each permission mode a team uses; loaded from the fabrikito plugin.
- Whether a plugin script is given a `SendMessage` whose receiver is no session on this machine before
  the tool fails, and can take it over.
- The status line data in a seat that nobody is attached to: whether the command runs, and whether it
  carries the limit windows on the account's plan.
- The usage metrics as JSON: the form of a real export, and which wins when the settings and the
  process environment differ.
- `isolatePeerMachines` in a seat without Remote Control: whether anything changes, and what happens
  when the seat tries a message to another machine.
- A recommendation: keep the paste or replace it, and for which paths, and what F, J and K must
  change.

### N. Docs, and a live check on two real hosts

Acceptance criteria:
- A new page, `docs/hosts.md`: set up a second host (fabrikito at the same version, the relay's Ruby,
  `host init`, the team file, the logins); the hub's address and what must be able to reach it; enrol,
  reload, rotate and remove a host; move a seat; read `status`, `log` and `usage`; and what is and is
  not protected.
- `docs/how-it-works.md`, `messaging.md`, `safety.md`, `team-file.md`, `commands.md`,
  `troubleshooting.md`, `facts.md`, `README.md` and `teams/example.yaml` agree with what was built, and
  the release notes have the upgrade steps.
- The live check, with real sessions on a macOS host and an Ubuntu host. It needs the owner's word,
  because it uses the account. It covers: a message each way, and a reply; a receiving seat at a
  dialog; a host unplugged; the hub stopped and started; `status` on both; `log verify`; the usage
  totals and the limit windows. And the A2A project's test kit and command-line client against the
  hub: what passes, what does not, and whether they can present a client certificate.
- A comment gives what was run and seen, with "could not be checked" for the rest. This page's status
  line and its "Not verified" list are updated with it.

## Not verified

- **Linux, and two hosts.** Nothing on this page ran on Linux or between two machines. Ubuntu's Ruby
  3.2 with OpenSSL 3, and a macOS relay talking to a Linux hub, were not run. Issue A does.
- **macOS and a process that listens.** Whether the application firewall or macOS's local network
  privacy stops a listener or a client that was started from a tmux session, as macOS's privacy rules
  stop a seat's file access today without the `wrapper`, was not checked. Issue A does.
- **Real sessions.** Every claim about Claude Code is from its documentation, or from the measurement
  for #326 on one machine. A relay handing a message to `say` for a real session was not run.
- **A2A.** The card and the exchange in section 4 are built from the specification's text and protobuf.
  They were not run against the A2A project's test kit, its command-line client or another
  implementation. Whether those tools can present a client certificate was not checked.
- **Usage.** The metrics' exact form as JSON on 2.1.316, which of a seat's settings and its process
  environment wins, the status line's limit fields on the owner's plan and in a seat nobody is attached
  to, and running the owner's own status line command after fabrikito's were not run.
- **`isolatePeerMachines`** in a seat without Remote Control.
- **Typed text during a turn.** #326 saw Claude Code take it at once, for one prompt. A queue of
  deliveries into a seat that is in a long turn was not run.
- **The plugin-script way into a seat** (section 12): documentation only.
- **Costs.** The relay's own CPU and memory, a TLS handshake for each message, a request held open by
  each host and a report every 15 seconds were not measured.
- **The numbers.** The times (10 seconds, 25 seconds, 5 minutes, 1 hour, 15 seconds, 10 minutes, 30
  days) and the limits (64 KiB, 512 KiB, 30 and 60 messages a minute, 200 and 1000 messages, 4 and 16
  MiB, 8 and 16 connections) are judgements.
- **The oldest Ruby and OpenSSL the relay accepts.** The probe ran on Ruby 4.0 with OpenSSL 4.1. Ruby
  3.2 with OpenSSL 3.0, the versions Ubuntu 24.04 ships, were not run.
- **The account's terms** for one account on several machines are the owner's to read.
