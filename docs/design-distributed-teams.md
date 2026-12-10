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
exists only through Anthropic's servers [docs]. This page adds the transport, the identity
that goes with it, a directory, status, a central log and central usage figures.

## The decisions in short

| Question | Decision |
|---|---|
| Protocol between hosts | **A2A 1.0**, as [#502](../../../issues/502) assumes: the JSON-RPC binding over HTTPS, one endpoint for each seat. A seat is a message-only agent: `SendMessage` is answered at once with a short `Message`, and a reply is a new `SendMessage` in the other direction. No tasks, no streaming, no push notifications. What A2A has no field for (who sent it, when, for which team) travels in one extension of fabrikito's own. |
| What runs on each host | One new process for each team on each host, the **relay**, started by `up` and stopped by `down`. It listens for the other hosts, sends what its own seats address to them, and puts what arrives in front of the right seat. It is Ruby's standard library only, like the rest of fabrikito. |
| Topology | Relays talk to each other directly. One host is the **hub**: it also keeps the directory, the central message log and the usage totals. Messages do not pass through the hub, so two hosts keep working while the hub is down. |
| Security between hosts | **Mutual TLS with pinned keys.** Each host makes its own key pair. The team file lists every host's public key, and a relay talks only to a peer whose key is in its team file, in both directions. A peer without a pinned key is refused during the TLS handshake, before any request is read. |
| Identity in the team file | A new `hosts:` block names each host, its address and its public key, and each role names its host. The unit that is authenticated is the **host**: a relay may speak only for the roles the team file places on its host. A key for each seat would prove nothing more while every seat of a host runs as one OS user ([#29](../../../issues/29)). |
| What crosses the network | Text for a seat, and bookkeeping for the hub. Nothing else: no command, no file, no start or stop of a seat. `up` and `down` stay commands that someone runs on each host. |
| Messages on one host | Unchanged: Claude Code's own `SendMessage`. Only a message for a seat on another host goes through the relay, and a seat sends one with `say`. |
| How a message enters a seat | The relay on the seat's host delivers it through `say`'s existing delivery, labelled `[from <role>]`. That is the one way in that has been measured on this project, and it works with every model provider. A plugin interface of Claude Code that may replace the paste is measured in a separate issue. |
| The owner's voice | Stays local. A relay refuses a message from another host that claims to be the owner, the launcher or a test driver. The team file may name one host as the owner's console, and only from there may the owner's `say` cross to another host. |
| Directory | The team file says where each seat is meant to run and how to reach its host. The hub adds what is true now, from a heartbeat every relay sends: which hosts answer, which seats are up, and each seat's state. |
| Status | `status` on any host shows every seat of the team: its own seats as now, the others from the directory with the age of the reading. |
| Central message log | Every host ships its message log to the hub as it grows. Records are numbered for each host and hash-chained, the hub adds the time it received each, and it signs checkpoints that every host keeps a copy of. A record that is missing, changed or out of order shows. Bodies that are kept out of the log today stay out. |
| Usage | Each seat exports Claude Code's own usage metrics (tokens and estimated cost) to the relay on its host, tagged with its role. The hub adds them up for each seat, host and team. The account's limit windows are read from the one place Claude Code gives them to a script, the status line data. fabrikito never touches the account's credentials. |
| A team on one host | Nothing changes. A team file without `hosts:` gives the same `check` output, settings, launch scripts and prompts, byte for byte, and starts no relay. |
| Windows, other providers, other harnesses | Not built here. The design keeps them possible: what crosses the network is HTTPS and JSON with no bash, tmux or Unix socket in it, the relay reaches a seat through one small set of operations that another harness can implement, and usage is collected with OpenTelemetry, which Claude Code exports on every provider. |

## What was checked, and how

Each claim on this page is marked with how it is known:

- **[read]**: from reading fabrikito's code and docs at `73fe488`.
- **[spec]**: from the A2A specification, version 1.0.1 (2026-05-28), and its protobuf file, which the
  specification names as the normative definition.
- **[docs]**: from Claude Code's documentation. It describes version 2.1.341. fabrikito is tested on
  2.1.316, and a feature that needs a newer version is named as such.
- **[measured]**: observed with real Claude Code 2.1.316 sessions for
  [#326](../../../issues/326), the measurement posted on [#311](../../../issues/311).
- **[ran]**: run for this design on one macOS host (macOS 27.3, the system Ruby 2.6.10 with LibreSSL
  3.3.6, no gems), on the loopback interface only.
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
        host "mini" (the hub)                         host "build1"
  +-----------------------------------+        +-----------------------------------+
  |  seats: em, tl, sec               |        |  seats: fs1, fs2, qa              |
  |    |  say fs1 "..."        ^      |        |    ^  [from em] ...               |
  |    v                       |      |        |    |  (say's delivery)            |
  |  relay  <---- mutual TLS, pinned keys, A2A SendMessage ---->  relay            |
  |    |                              |        |    |                              |
  |  hub: directory, central log,  <--+--------+--- heartbeat, log records, usage  |
  |       usage totals                |        |                                   |
  +-----------------------------------+        +-----------------------------------+
```

- A **host** is a machine that runs some of the team's seats. It has an id in the team file, like a
  role id. Each host has its own checkout, worktrees, state folder, tmux server, run lock, Claude Code
  login and GitHub login. Hosts share nothing on disk: all they share is the git remote and the team
  file's text.
- The **relay** is one process for each team on each host. It has four jobs:
  1. listen for the team's other hosts, and accept a message only from a pinned peer, for a seat that
     runs here, from a role that runs there (section 6);
  2. send what this host's seats address to seats elsewhere;
  3. deliver what arrives to the right seat, in order, and say so when it cannot;
  4. tell the hub what is true on this host: its seats' states, its new log records, its usage figures.
- The **hub** is one of the hosts, marked in the team file. Its relay does the four jobs like any other,
  and also keeps the three things the team has one copy of: the directory, the central message log and
  the usage totals. The hub is where the engineering manager's seat should run, since that seat reads
  the log.

**Where the relay runs.** `up` starts it in a tmux session of its own, `<prefix>-relay`, on the team's
tmux server, as the memory watcher is started in `<prefix>-watch`
([design](design-resources.md#where-it-runs)). So it lives as long as the team does on that host,
`status` shows it and says when it is missing, `up` starts it again, and a whole-team `down` stops it
with the seats. It is not a seat: it runs no `claude`, has no prompt, and `say`, `view` and `attach` skip
it. `check` refuses the role id `relay` and a `roles.<id>.session` of `<prefix>-relay`. A relay that is
down loses nothing: what its seats send waits in a folder until it is back (section 5), and the other
hosts keep what they have for it.

**How the relay talks to the commands on its host.** Through files in `<state>/relay/`, never through a
socket: `say` puts an outgoing message there, the relay puts each result and the latest copy of the
directory there, and `status` reads them. A folder works the same on every platform, needs no port and
no second secret, and keeps a message across a restart of either side. Every file is owner-only, is
never written through a link ([#194](../../../issues/194)), and every seat has a `Read` and an `Edit`
deny on the folder, which is an accident guard like the other path rules ([Safety](safety.md)).

## 3. The team file: hosts and identity

One team file describes the whole team, and every host has a copy of the same file. A new top-level
block lists the hosts, and each role names the host it runs on:

```yaml
hosts:
  mini:
    address: mini.example.net:7421    # where the other hosts reach this host's relay
    key: sha256:6f1c...e02a           # this host's public key, as `fabrikito host key` prints it
    hub: true                         # exactly one host: directory, central log, usage totals
    console: true                     # optional, at most one: the owner's `say` may cross from here
  build1:
    address: 10.0.4.12:7421
    key: sha256:91ab...77c0
    repo: { path: /srv/work/checkout }                      # this host's own values, where they
    storage: { volume: /mnt/data, root: example-worktrees } # differ from the top-level ones
    state: /mnt/data/fabrikito-state/example

roles:
  em:  { host: mini, ... }
  fs1: { host: build1, ... }
```

- **`hosts.<id>`**: an id in the form of a role id. `address` is a name or an IP address with a port,
  and there is no default port, so two teams on one host never share one by accident. `listen`
  (optional) is the address the relay binds when it is not the one the others dial. A relay binds
  one address, and `check` warns about a wildcard address (`0.0.0.0`, `::`).
- **`key`**: the SHA-256 of the host's public key (the DER form of its SubjectPublicKeyInfo), in hex.
  It may be a list of two during a rotation (below). It is not a secret.
- **`hub`** on exactly one host, **`console`** on at most one.
- **Per-host values.** `repo.path`, `storage`, `state` and `sessions.claude.wrapper` may be set under a
  host, because each host has its own disks and, on macOS only, its own wrapper. A value not set there
  is the top-level one.
- **`roles.<id>.host`** is required for every role once the file has a `hosts:` block. There is no
  default host: a seat that started on the wrong machine because a key was left out is the kind of
  mistake the team file refuses everywhere else.
- **`hosts.delivery`** and **`hosts.heartbeat`** (optional) hold the few timings of sections 5 and 7.
- A file with `hosts:` and one host is valid. It gives a one-host team the relay's other work: the
  log's integrity (section 8) and the usage figures (section 9).

`limits:` ([#422](../../../issues/422)) is the model for how the block is added: every key is optional
or refused with its name, `check` shows the result before anything acts on it, and the ids later code
needs are reserved in the same step [read].

**Which host am I.** A host is the entry whose `key` matches the key pair on this machine. `fabrikito
host init <id>` makes the pair once and prints the `key:` line to paste into the team file. `fabrikito
host key` prints it again. The private key never leaves the host and is never in the team file, an
environment variable, a command line, a prompt, a log line or the output of any command. It is kept
outside the state folder and the repository, in a folder of the user's that only fabrikito uses (beside
the run lock's folder: `~/Library/Application Support/fabrikito/` on macOS, `~/.local/state/fabrikito/`
on Linux), in a folder of mode 700 as a file of mode 600, and every seat has a `Read` and an `Edit`
deny on it. The state folder is the wrong place for it: its path is one of the per-host values, it can
be on a removable volume, and another team's observer may read parts of it.

With a `hosts:` block and no matching key on this machine, `check` says so and names the command, and
`up` refuses.

**Checked here, and not checked here.** Every command still validates the whole file's text: keys,
ids, placeholders, prompts. What it checks against the disk (the checkout, a project folder, the
mount, a temp folder, the RAM that `limits:` divides) it checks only for this host's values and this
host's roles. `check` prints the host of every role, and for a role of another host it prints the
values with "not checked on this host".

**That every host has the same file.** Nothing ships the team file: the owner copies it to each host,
as they install fabrikito on each. So each relay sends a digest of the parts of the file that the team
must agree on (the team's name, every host's id, address and keys, every role's id and host) with each
heartbeat and each message. A host whose digest differs from the hub's is named in `status` on every
host, with a `NOTICE` that says which file to compare. A difference does not stop messages by itself.
What stops one is the checks of section 6, which each relay makes against its own copy: a host whose
key is not in my file cannot connect to me, and a role my file places elsewhere cannot be spoken for.
This extends [#331](../../../issues/331), which records the same kind of digest for each seat.

**Enrolling, rotating and removing a host.**

- *Enrol:* run `fabrikito host init <id>` on the new host, add the entry with the printed key to the
  team file, and copy the file to every host. A relay reads the team file again when it changes and
  takes the new host within one heartbeat. Running seats keep the roster they started with until they
  restart, as today ([How it works](how-it-works.md#what-up-does), step 4).
- *Rotate:* `fabrikito host rotate` makes a second key pair. The entry lists both keys while the file
  goes round, then only the new one.
- *Remove, or revoke after a host is lost:* take the entry out, or its key, and copy the file to every
  host. Each relay drops the host when it reads the change: it closes its connections and refuses new
  ones. A host that has not yet received the new file still talks to the removed one, and the digest
  `NOTICE` names it.

## 4. The protocol between hosts: A2A 1.0

A2A (Agent2Agent) 1.0 defines an agent's public description (the Agent Card), a `SendMessage` operation
that answers with a `Message` or a `Task`, task operations, streaming and push notifications, over three
bindings [spec]. fabrikito uses the smallest part that carries what seats say to each other.

| A2A | Here |
|---|---|
| Agent | A seat. The relay on its host is the A2A server for every seat of that host, and the A2A client for what they send. |
| Binding | JSON-RPC 2.0 over HTTPS, the only standard binding the Ruby standard library can serve (gRPC needs HTTP/2 and protobuf). No binding is mandatory in 1.0 [spec]. |
| Endpoint | `https://<host address>/seats/<role>`, one HTTP `POST` route for each seat. |
| Agent Card | `GET https://<host address>/seats/<role>/.well-known/agent-card.json`. Its fields come from the team file on that host: the name `<team>/<role>`, the role's title, one skill ("takes a short text message for this seat"), `text/plain` in and out, the JSON-RPC interface at version `1.0`, the mutual TLS scheme as its one security requirement, and fabrikito's extension as required. |
| `SendMessage` | The one operation that does something. The message has one text part, a `messageId` the sending relay makes, and the role `ROLE_USER`, which in A2A means "from the client", not "from a person". |
| The answer | A `Message` at once, never a `Task`: "accepted", sent only after the receiving relay has stored the message on disk. The specification allows a direct `Message` and names agents that always answer so "message-only agents" [spec]. |
| A reply | A new `SendMessage` from the other seat's relay, to the first seat's endpoint. A2A has no reply-to field. |
| `contextId` | One conversation for each pair of seats: a fixed id made from the team's name and the two role ids. Both relays accept it, as the specification lets an agent do [spec]. |
| Task operations, streaming, push notifications, extended card | Answered with the fixed errors the specification gives for an agent without them: `GetTask` and `CancelTask` with `TaskNotFoundError`, `ListTasks` with an empty list, streaming and subscribing and the extended card with `UnsupportedOperationError`, push configuration with `PushNotificationNotSupportedError` [spec]. |
| Version | Every request carries `A2A-Version: 1.0`. A request with another version, or none (which means 0.3), gets `VersionNotSupportedError` [spec]. |

**Why messages and not tasks.** A task in A2A is a unit of work whose result comes back on the task. A
seat's message is not that: an assignment is answered hours later by a separate message, or by a pull
request. A `Task` answer would also make a calling client wait: `SendMessage` blocks until the task
ends unless the caller asks otherwise, and the server cannot change that [spec]. A `Message` answer is
correct whatever the caller asked for, and needs no task store. A seat can add tasks later for callers
that expect them (section 12), without changing what the team's own relays send.

**The extension.** A2A 1.0 messages carry no sender and no time, and identity is "handled at the
protocol layer, not within A2A semantics" [spec]. So every message between relays carries one
extension, named by a URI of fabrikito's own (`urn:fabrikito:team-message:1`), declared in each card as
required and listed in the `A2A-Extensions` header. Its data sits in the message's `metadata` under
that URI, where the specification puts extension data:

```json
{"jsonrpc": "2.0", "id": "1", "method": "SendMessage", "params": {"message": {
  "messageId": "6dbc13b5-bd57-4c2b-b503-24e381b6c8d6",
  "role": "ROLE_USER",
  "contextId": "example/em+fs1",
  "parts": [{"text": "Take issue 123. The brief is in its first comment."}],
  "extensions": ["urn:fabrikito:team-message:1"],
  "metadata": {"urn:fabrikito:team-message:1": {
    "team": "example", "from": "em", "fromHost": "mini", "to": "fs1",
    "sentAt": "2026-12-10T09:14:03.120Z", "teamFile": "sha256:1b7e...", "fabrikito": "0.6.0"}}}}}
```

The answer is a `Message` with the role `ROLE_AGENT`, the same `contextId`, the text `accepted`, and
under the same URI the time the receiving relay stored the message. Nothing in `metadata` is trusted
because it is there: section 6 says what each field is checked against. A new URI is made for a
breaking change to the extension, as the specification requires [spec].

**What is not used, and why.**

- *Signed Agent Cards.* Optional in 1.0, and two official SDKs produce different bytes for the same
  card, so a signature made by one does not verify with the other [spec]. Here a card is served only
  inside a connection whose two ends have proved their pinned keys, and its text comes from the
  reader's own team file. No model reads a card: published attacks on A2A put instructions into a
  card's description, and a relay only compares fields.
- *Bearer tokens, API keys, OAuth.* Each is a shared or issued secret to hand out and renew for every
  pair of hosts. A key pair for each host, pinned in the team file, needs no issuer and no secret in
  the file.
- *The 0.3 wire format.* One tool that speaks A2A by itself today, Gemini CLI, most likely speaks 0.3.
  Answering 0.3 as well is small (other method names and enum spellings), and belongs to the release
  that adds another harness (section 12).

## 5. The life of a message

`em` runs on `mini`, `fs1` on `build1`.

**1. The seat sends.** The roster in each seat's prompt gains a host column, and the prompt says that a
seat on another host is reached with `say`, not `SendMessage`:

```
./fabrikito say fs1 "Take issue 123. The brief is in its first comment."
```

`say` works out its sender as it does today (`TEAM_ROLE`, or the seat it runs inside) and refuses what
it refuses today. The receiver runs on another host, so it types into no pane. It writes the message
into the relay's outbox folder and waits up to ten seconds for the relay's result:

| `say` prints | Meaning | Line in this host's `messages.log` |
|---|---|---|
| `accepted by build1 for fs1` | The relay on `build1` has stored the message. | `relayed` |
| `queued for fs1:` and why (`build1` does not answer, or no relay runs on this host), and until when the relay keeps trying | Nothing is lost. The message is in the outbox, and the relay sends it when it can. | `queued` |
| `NOT-RELAYED:` and a reason | The message was not taken: the text is too large, the role is not in the team file, or `build1` refused it (section 6). | `NOT-RELAYED` |

`accepted` means what `sent` means for `SendMessage` today: the message is in the receiver's inbox, and
the seat has not seen it yet.

**2. The relay on `mini` sends it** as an A2A `SendMessage` to `https://<build1's address>/seats/fs1`,
over a connection on which each side has proved its pinned key (sections 4 and 6).

**3. The relay on `build1` accepts it.** It makes the checks of section 6, stores the message in its
inbox folder for `fs1`, and only then answers `accepted`. A `messageId` it has already stored gets the
same answer again and is not stored twice, so a sender that lost the answer can send again safely. The
specification leaves that to the agent [spec].

**4. The relay on `build1` delivers it.** It hands the message to `say`'s own delivery on that host,
with the sender's role as the label:

```
[from em] Take issue 123. The brief is in its first comment.
```

So every check `say` makes before it types (the seat is up, runs `claude`, shows its input box, the box
is empty, nobody is scrolling) holds for a message from another host too, and `say` writes its
`delivered` or `NOT-DELIVERED` line to `build1`'s log as for any `say`. Messages for one seat are
delivered in the order they were accepted, one at a time.

- When `say` refuses (the seat is down, at a dialog, or its box holds text), the relay tries again:
  after 5 seconds, then at growing intervals up to a minute.
- After `hosts.delivery.notice_after` (default 5 minutes) the sender is told once, by a notice that
  travels back the same way: `[from fabrikito] your message to fs1 (6dbc13b5) is not delivered yet:
  fs1 is at a dialog. build1 keeps trying until 10:14.`
- After `hosts.delivery.give_up_after` (default 1 hour) the relay stops, records `NOT-DELIVERED`, and
  tells the sender so. The message stays in a `failed` folder on `build1` for the owner to read. It is
  never delivered late without a word.
- A notice names the message by the first eight characters of its id, the receiver and a reason from a
  fixed list. It never repeats the message's text, and asks for nothing: what a `[from fabrikito]`
  notice may ask is already bounded in the memory design
  ([what a seat is told](design-resources.md#5-what-a-seat-is-told)).
- `status` on `build1`, and so on every host (section 7), shows how many messages wait for each seat
  and since when.

Both defaults are judgements, not measurements.

**5. The seat replies** with `say em "..."`, which takes the same path the other way. It cannot reply
"to the address the message came from": that is a property of a native message, and the prompt says so.

**`say all`** types into every seat of this host as today, and hands one copy for each other host's
seats to the relay. Its outcome names every role it did not reach and why. Today it skips a seat that
is not up without a word [read].

**Messages on one host** do not change: `SendMessage` to the session name, with everything Claude Code
gives it (delivery between tool calls, the idle notice). `ListAgents` shows this host's sessions only,
and the prompt says that `status` is where the others are seen.

**With the message check on.** [#332](../../../issues/332) gives a team a key in its state folder, and
[#333](../../../issues/333) and [#334](../../../issues/334) have a hook add a tag to each native
message and another hook check it, so that code, not a model, says "verified". Those hooks say nothing
for a `say` paste. The state folder is per host, so each host has its own key, and a tag made on one
host never verifies on another. That is right: the relay is what vouches for a message from another
host. So when the mode is not `off`, the relay has `say` end its delivery with a tag made with this
host's key, naming the sending role, and the checking hook also verifies a prompt that starts with a
`[from <role>]` label and ends with a tag. The seat's rule stays the one #334 writes: a message counts
as a teammate's only with the verified line. This needs #332 to #334 on `main`, and it is the part of
[#311](../../../issues/311)'s deferred step for `say` that only adds a line. Blocking a paste in
`enforce` stays with #311: a blocked paste goes back into the input box and stops the next `say`
[measured].

**What is told to a seat.** Only when the team file has two hosts or more, the shared prompt gains a few
lines: the roster's host column; that a seat on another host is not in `ListAgents` and is reached with
`say <role id>`; that its messages arrive as `[from <role id>]`, typed by this host's relay; that a
`SendMessage` from a session on another machine is never a teammate's; and that `status` shows every
seat. With one host or no `hosts:` block, the prompt is byte for byte what it is today. The lines have
to fit the prompt's 199-line budget ([#117](../../../issues/117)).

## 6. Security

### What is protected, and from whom

A message is an instruction to an agent that holds the owner's GitHub login and can run commands. So
the first thing to protect is who can put text in front of a seat. Then what the seats say, which can
include a security finding before it is rated. Then the record of it.

| Who | Can reach | What this design does |
|---|---|---|
| **An outsider on the network**: any machine on the LAN, VPC or VPN that is not a team host, another team's host, or other software that speaks A2A. | A relay's port. | Refused during the TLS handshake: it has no key the team file pins. It reads no card, no directory and no message, and nothing it sends is parsed. It can see that two hosts talk, when and how much. It can open connections until the relay's limits stop it. |
| **A stray session**: a copy of the team file started on another machine, a seat of another team, a session that carries a teammate's name. An accident, not an attack. | Claude Code's own messaging on its host, and between the account's machines when Remote Control is on. | It has no host key, so it cannot use the relay. A native message from another machine carries no tag this host's key made, so with the message check on it is "not verified". The prompt says such a message is never a teammate's. |
| **A team host that is taken over**: a process running as the owner's user on one host, for example after a poisoned install script. | That host's key, its seats, its relay's folders. | It can do what that host's seats could: send text to the other hosts' seats as the roles placed on it, and as `fabrikito`. It cannot speak for a role placed elsewhere, cannot claim to be the owner unless it is the console, cannot run a command or change a file on another host, and cannot read what two other hosts say to each other. Removing its key from the team file cuts it off. |
| **A seat that was talked round**: it read hostile text and now sends hostile messages. | Its teammates, with its real identity. | Nothing in a transport stops this. The hard rules do: a message never counts as the owner's approval, whoever sent it. |
| **The hub, taken over.** | The directory, the central log, the usage totals. | It reads every logged message. It can show a false directory, so `status` lies. It cannot forge a message from one host to another, because messages do not pass through it and its key speaks only for its own roles. It can rewrite its copy of the log, which the checkpoints the other hosts keep will show (section 8). |

Not in scope: the owner, the model provider, someone with root on a host, and someone with the
machine in their hands.

### What a relay checks

Every connection, in both directions: TLS 1.2 or newer with an ephemeral key exchange and an
authenticated cipher, TLS 1.3 when both ends offer it. Each side presents a certificate and the other
accepts it only when the SHA-256 of its public key is in its own team file. The certificates are
self-signed and carry no name that matters: the key is the identity, so there is no certificate
authority to run and no host name to verify. On the macOS system Ruby with no gem, such a listener
accepted a pinned client over TLS 1.3, refused a client with another key during the handshake, and a
client refused a server with another key [ran].

Then, for every `SendMessage`, in this order. The first check that fails ends the request with an A2A
error and a reason from a fixed list, and is recorded (the time, the peer host, the reason, never the
text):

1. The pinned key names the peer host, from my team file.
2. The request is A2A 1.0, carries the extension, is valid JSON and UTF-8, and is not over the size
   limit (64 KiB of text).
3. `team` is my team's name.
4. `fromHost` is the peer host.
5. `from` is a role that my team file places on the peer host. Or it is `fabrikito`, for that host's
   own notices. Or it is `owner`, and the peer is the host my team file marks as the console. Nothing
   else: never `launcher`, never `live-test`, never an id that is not in my file.
6. `to` is the role in the URL, and my team file places it on this host.
7. The peer is within its rate (a default of 60 messages a minute for each host).
8. A `messageId` already stored is answered as before and not stored again.

The hub's bookkeeping routes (section 7) are checked the same way: a pinned peer, and a host may
report only about itself.

### What crosses, and what does not

A relay accepts text for a seat, and on the hub a host's own heartbeat, log records and usage figures.
It has no route that starts or stops a seat, runs a command, reads or writes a file, or changes a
setting. So the most a peer can do to another host is what a teammate's message can do, and the
prompt's hard rules bound that as they do today.

**The owner's voice.** A seat takes unlabelled input in its pane as the owner, and a `[from owner]`
label as the owner's `say`. Neither may arrive from another host by default: a relay types only
labelled text, and it refuses `owner` from any host but the console. With `console: true` on one host,
the owner's `say` from a terminal there reaches seats elsewhere as `[from owner]`. That is a choice the
team file makes in the open: whoever controls that host can then speak as the owner to every seat. A
team that leaves it out reaches a remote seat by attaching to it on its own host, over SSH.

### What this does not protect

- **Inside a host nothing changes.** Every seat of a host, the relay and every other process of the
  user are one OS user. Any of them can read the host's key, write into the relay's outbox or type
  into a pane. The denies on those paths are an accident guard, as [Safety](safety.md) says of every
  path rule. So the relay proves which **host** a message came from, and no more: a role's name on a
  message from `build1` means "something on `build1` said it was `fs1`". [#29](../../../issues/29)
  makes the boundary real inside a host, and with it a key for each seat becomes worth having.
- **The engineering manager's host is the one that matters most.** Whoever controls it speaks as the
  manager to every seat. Put that seat on the host you trust most, which is also the hub.
- **A copied key.** A host's private key in another machine's hands is that host, until the key is
  taken out of the team file on every host.
- **The team file is the root of trust, and it is copied by hand.** Whoever can edit a host's copy
  decides whom that host trusts. The digest shows a difference, after the fact.
- **A message is text for a model.** A teammate's message can be wrong or hostile and still be
  authentic.
- **Flooding by a team host** is slowed by the rate limit and shown in `status`, not prevented.
- **The central log's bodies are readable on the hub** by its user. They are not encrypted at rest.

### Keeping seats off Claude Code's messaging between machines

Seats are not started with Remote Control, so sessions on other machines do not list them. As a second
guard, the generated settings of a team with two hosts or more set `isolatePeerMachines`, which makes
Claude Code ask before a message leaves the machine, in every permission mode [docs]. A seat that tries
stops at a prompt, which is the wanted result for something that must not happen. How that setting
behaves in a seat without Remote Control was not checked.

### The listener

The relay is new code that listens on a network, and it runs as the owner's user. What keeps that
small:

- The handshake comes first. A peer without a pinned key never reaches the HTTP parser.
- The parser takes only what the protocol needs: one request for each connection, a request line and
  headers of at most 8 KiB, a body of at most 64 KiB for a message and 1 MiB for a batch of log
  records, a time limit on every read, and at most 16 connections at once.
- The routes are fixed: a seat's card and endpoint, for a role of this host, and on the hub the
  bookkeeping routes. Anything else is `404`.
- Text from the network is data. It is parsed as JSON, never as YAML or code, and reaches `say` as one
  argument, never through a shell string. `say` then strips control characters as it does for any
  message.
- The relay dials only addresses from its own team file and follows no redirect.
- What it writes to a log is escaped by the one definition the message log uses, and a test holds every
  writer to it (section 8).

## 7. The directory and status

**The directory has two halves.** The team file is the half that is decided: which host each seat is
meant to run on, the host's address and its key. The hub keeps the half that is observed: which hosts
answer now, and what each says about its seats.

A2A defines no registry, and names direct configuration as one of its three ways to find an agent
[spec]. It has no operation and no published extension for presence, usage or audit records either
[spec]. So the hub's bookkeeping is three routes of fabrikito's own, JSON over the same listener and
under the same checks as section 6, where a host reports only about itself:

| Route on the hub | A relay sends | The hub answers |
|---|---|---|
| `POST /hub/v1/heartbeat` | This host's report (below), every `hosts.heartbeat` (default 15 seconds). | The directory: every host's latest report and its age, the hub's time, and the newest log checkpoint (section 8). |
| `POST /hub/v1/log` | New log records (section 8). | How far the hub holds this host's records. |
| `POST /hub/v1/usage` | New usage figures (section 9). | Nothing but success. |

A host's report holds: its id, its time in UTC, the versions of fabrikito and Claude Code, its
platform, its team-file digest (section 3), and for each seat the team file places on it:

- whether it is up, and whether its `claude` executable was replaced under it, as `status` works them
  out on that host today;
- `working` or `idle` with its age, once [#315](../../../issues/315) records it;
- the first line of its progress note (the `Status:` line), cut to 200 characters and escaped;
- how many messages from other hosts wait for it, since when, and why;
- any seat running there that the team file now places on another host.

The hub keeps the latest report of each host. A host it has not heard from for three intervals is
`unreachable`, with the time of its last report. Each relay keeps the directory from the hub's last
answer in `<state>/relay/`, with the time it got it.

**`status` shows every seat.** It reads that file and makes no network call. Seats of this host are
shown as today. A seat of another host shows its host, its state and the age of the reading, and `?`
when the reading is older than three intervals:

```
ROLE  SEAT                  HOST    SESSION      STATE           WORKDIR            EXE
em    Engineering Manager   mini    example-em   up              /path/to/checkout  /path/to/claude
fs1   Software Engineer     build1  example-fs1  up, 12 s ago    (on build1)        (on build1)
qa    QA Engineer           build1  example-qa   down, 12 s ago  (on build1)        -
relay: up. hub: this host. build1: heard 12 s ago.
NOTICE fs1: 2 messages from other hosts wait since 09:14 (its input box holds text).
NOTICE build1: its team file differs from the hub's. Compare the hosts: block and each role's host.
```

`status` also names: a relay that is not running; a hub that does not answer, and since when; a host
whose clock differs from the hub's by more than 30 seconds; hosts that run different versions of
fabrikito or Claude Code; and a seat that runs on a host the team file no longer places it on. With
[#316](../../../issues/316), the list of seats without work covers every host, from the reports'
`Status:` lines, and the `fabrikito:team-status` skill reads it there instead of from `ListAgents` and
the other seats' note files, which it cannot reach on another host.

`status --hosts` prints the directory itself: each host's address, the short form of its key, when it
was last heard, its versions and its seats. The same list is what another A2A client would need to
find a seat: for each seat, the URL of its Agent Card.

**Moving a seat** to another host: push its branch (the `fabrikito:handoff` skill commits work in
progress), stop it with `down <role>` where it runs, change `roles.<id>.host`, copy the file to every
host, and run `up <role>` on the new host. `up` refuses to start a seat that the directory shows
running on another host.

## 8. The central message log

**What is in it.** Everything each host's `messages.log` holds today, from every host, plus what the
relays did:

- every line `say`, `flush` and the `SendMessage` hook write on a host, as written;
- for each message between hosts, a record from each end: sent and accepted, delivered or not
  delivered and why, or refused and why. These carry the message's id, the two roles, the two hosts
  and the SHA-256 of the text. They do not carry the text, which is in the lines.

So for a message between hosts the log shows what today's log cannot show for any message: that it
arrived, and when it was put in front of the seat.

**How it gets there.** `messages.log` stays what it is on each host: the same five fields, the same
writers. The relay reads it as it grows and sends each new line to the hub, with the relay's own
events, as records:

```json
{"host": "build1", "seq": 4182, "time": "2026-12-10T09:14:04.031Z", "kind": "line",
 "data": "2026-12-10T10:14:03\tem\tfs1\tdelivered\tTake issue 123. ...", "prev": "sha256:5d0c..."}
```

- `seq` counts a host's records from 1 with no gap. `prev` is the SHA-256 of that host's previous
  record, byte for byte. So the hub, and anyone who reads its files later, can tell a record that is
  missing, changed or out of order.
- `time` is the relay's clock in UTC when it read the line. The line keeps its own local time inside
  it, as written. The hub adds `received`, its own clock, to each record it stores.
- The hub stores each host's records in a file of that host, `<state>/hub/log/<host>.jsonl`, and never
  rewrites one. A batch must continue where the hub's copy ends. One that does not is refused, with
  where the hub is, and the relay sends from there. If a host sends a different record for a `seq` the
  hub already holds, the hub keeps both and `status` says the chain is broken.
- While the hub does not answer, a relay remembers how far it got. Each host's own log is the buffer,
  so a hub that is down for a day loses nothing.

**Checkpoints.** Every ten minutes in which records arrived, the hub writes a checkpoint: for each
host, the `seq` and hash its copy ends with, and the time. It signs the checkpoint's exact bytes with
its host key, and sends the newest checkpoint with every heartbeat answer. Every relay appends the
checkpoints it has not seen to a file of its own. So the hub cannot quietly shorten or rewrite the log
after the fact: a checkpoint on any other host would no longer match.

- `fabrikito log verify`, on the hub, checks every chain, every checkpoint's signature against the
  hub's key in the team file, and every checkpoint against the chains.
- `fabrikito log verify --witness <file>` checks the hub's log against a checkpoint file copied from
  another host.
- `fabrikito log`, on the hub, prints the records of all hosts in the order the hub received them,
  with options to select a time span, a role or a host.

**One definition of escaping.** A message's text is escaped before it is written to a log, so that a
record stays on one line and holds nothing that acts on a terminal
([The message log](messaging.md#the-message-log)). Three programs write that field today, and the
relay is a fourth. The integrity of the central log does not rest on how a line displays: it is in the
chain and the checkpoints. But one definition, in one place, is what every writer uses, and a test
feeds the same texts through every writer and compares the bytes.

**What is kept out.** The body of a message to or from the security seat is not logged today
([#227](../../../issues/227)), and [#492](../../../issues/492) widens that to every triage role. The
writers apply the rule on each host before a line exists, so such a body never reaches the hub's log.
It does cross the network once, to the receiving relay, which keeps it in its inbox until `say` has
delivered it and then removes it. A relay's own records never hold a body.

**Who can read it.** The hub's log folder is the hub user's alone (mode 700, files 600). Every seat
has a `Read` deny on it except the role `em`, as for the message log today, and that seat must run on
the hub to read it: `check` warns when it does not. This is the accident guard it is today, with more
in the file. Nothing deletes a record. A host's file is continued in a new file each month, and the
chain runs on across files.

**What the log still does not hold.** As today: a kickoff, what the owner types into a pane, Claude
Code's own notices, and a native message from a session outside the team. And one new limit: a line
that a host wrote but lost before its relay shipped it (a lost disk) is in no chain, so nothing shows
that it is missing. For a message between hosts the other end's record still shows it.

## 9. Usage

**For each seat.** Claude Code exports its own usage as OpenTelemetry metrics, on every provider
[docs]. The launch script of each seat sets the variables for it, when the team file has a `hosts:`
block:

- metrics only (`CLAUDE_CODE_ENABLE_TELEMETRY`, `OTEL_METRICS_EXPORTER=otlp`), with no log or trace
  exporter, so no prompt, response or tool content is exported;
- to the relay on the same host, over the loopback interface, as JSON
  (`OTEL_EXPORTER_OTLP_PROTOCOL=http/json`, which 2.1.316 does not default to [docs]);
- tagged with the seat (`OTEL_RESOURCE_ATTRIBUTES` holding the team, the role and the host), because
  a session's own id changes at every `/clear`.

The relay listens for them on `127.0.0.1` only, on the port after its own unless
`hosts.<id>.usage_port` names another, and takes only requests that carry a token `up` made for this
team on this host. From each export it keeps two metrics: `claude_code.token.usage` (input, output,
cache read and cache creation tokens, for each model) and `claude_code.cost.usage`. It drops every
other attribute, the account's id and e-mail address among them. It adds the figures up for each seat
and hour and sends them to the hub.

`fabrikito usage`, on any host, prints the totals for each seat, host and the team, for the last 5
hours, 24 hours and 7 days. The cost is Claude Code's own estimate at list prices [docs]. For a
subscription it is a measure of how much each seat used, not a bill.

**For the account.** All seats share one Claude account at first, so the figure that stops the team is
the account's: how much of its 5-hour and 7-day windows is used, and when each resets. Claude Code gives
those two figures to a script in one documented place, the data it hands to a status line command, and
only for subscription plans [docs]. No API of Anthropic's reports them for such an account [docs]. So
each seat's generated settings name a status line command of fabrikito's. It saves the two windows,
with the time, into the state folder, and then runs the owner's own status line command, if their
settings have one, on the same input, so that a pane looks as it did. The limits are the account's, so
the newest reading from any seat is the reading. `fabrikito usage` prints it with its age and the seat
it came from.

fabrikito never reads or uses the account's stored login. Claude Code's documentation names a program
that uses the saved login, "such as a tool that shows your usage", as a cause of being logged out
[docs].

None of this section was run. [#13](../../../issues/13) plans a notice for a waiting seat and
documentation of `/usage`; this collects the figures that page can only tell the owner how to read by
hand.

## 10. The commands, and what stays per host

| Command | On a team with a `hosts:` block |
|---|---|
| `check` | Validates the whole file's text, and the disk for this host only (section 3). Prints the hosts (id, address, the key's short form, hub, console, and which one this machine is) and each role's host. Warns about: no host key on this machine; a wildcard listen address; the role `em` placed off the hub; a triage role and `em` on different hosts (below). |
| `host init <id>`, `host key`, `host rotate` | New: make, print and replace this host's key pair (section 3). |
| `up` | Starts this host's roles and its relay. A role of another host named on the command line is refused, naming its host. With no role, one line lists the roles that run elsewhere. |
| `down` | Stops this host's roles. A whole-team `down` also stops this host's relay. It says that seats on other hosts are not touched. |
| `status` | Every seat of the team (section 7). |
| `say` | Local seats as today, seats elsewhere through the relay (section 5). |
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
  and its notices go to that host's seats. Its notices to the engineering manager go through `say`, so
  they reach a manager on another host.
- **Progress notes and triage records.** A note stays on its seat's host, and its first line travels in
  the heartbeat (section 7). Triage records stay on the security seat's host. The manager reads them by
  path today, so for the first release the triage role and `em` belong on one host, and `check` warns
  when they are not.
- **Other teams and observers** ([Safety](safety.md)) are found and read on each host as today.

A team file without `hosts:` is a one-host team, and nothing of this page applies to it: `check`'s
output and each seat's settings, launch script and prompt are byte for byte what they are today, no
key is made and no relay starts.

## 11. When something fails

| What fails | What happens |
|---|---|
| A relay stops | Its host's seats keep working and keep messaging each other. `say` to another host still writes to the outbox and says `queued`, naming the missing relay. `status` says the relay is not running, and `up` starts it. The other hosts see the host as unreachable. |
| A host is down or cut off | Each sender's relay keeps the message and tries again. The sender is told once after `notice_after`, and again when the relay gives up after `give_up_after`. |
| The hub is down | Messages between the other hosts flow as before. `status` says since when the hub has not answered and shows the directory's age. Log records and usage figures wait on each host and are sent when the hub is back. |
| The receiving seat is in a turn | `say` types into its input box as today, and Claude Code takes typed text during a turn [measured]. |
| The receiving seat is down, at a dialog, or its box holds text | The message waits in order, the relay tries again, the sender is told, and after `give_up_after` it is recorded as not delivered (section 5). |
| An answer is lost on the way back | The sender sends the same `messageId` again and gets the same answer. The message is delivered once. |
| A host stops after it accepted a message | The message is on its disk. It is delivered when the host is back, or recorded as not delivered if that is past `give_up_after`, and the sender is told then. Meanwhile the sender has `accepted` and sees the host as unreachable. |
| A relay stops while `say` was typing | It cannot know whether the text went in. After a restart it delivers the message again, with one line before it that says it may be a repeat. A message is delivered at least once, and a possible second time is marked. |
| A relay's disk is full | It refuses a message it cannot store, so the sender keeps it, instead of accepting what it would lose. |
| Clocks differ | Nothing is refused for its time, for the reason [#311](../../../issues/311) gives for tags: a late message is not a forged one. `status` warns past 30 seconds. The central log orders by the hub's own receipt time and by each host's numbering. |
| Team files differ | Each relay follows its own copy. A message from a role that the receiver's file places elsewhere is refused and recorded, and `status` names the host whose file differs (section 3). |
| A copy of the team file is started on a team host (a test copy) | A host's key folder records the team file it was made for, and a relay started from any other team file refuses to use it. So a throwaway copy cannot speak as the host. Its own state folder and tmux server are what keep it apart today, and that does not change. |

## 12. Later: Windows, other providers, other harnesses

Not built by this design's issues. What the design does so that each stays possible:

- **Windows hosts.** What crosses the network is HTTPS and JSON, the relay and the commands talk
  through files, and the relay uses threads and Ruby's own TLS, with nothing that needs `fork`, a Unix
  socket or tmux. A Windows port still has to bring what fabrikito as a whole needs there: Ruby and a
  shell, a platform layer as the [Linux design](design-linux.md) added, and a way to hold a seat
  without tmux and to put text into it. Claude Code runs natively on Windows and documents background
  sessions as its way to run several sessions with no terminal multiplexer, as a research preview
  [docs]. Seats under WSL 2 are Linux seats.
- **Other model providers.** A provider is a set of environment variables for a seat [docs], so a
  per-role provider is a launch-script matter. What this design uses works on every provider:
  same-machine messaging, hooks and the usage metrics [docs]. One thing does not: the account's limit
  windows exist only for subscription plans, so a seat on another provider adds to the totals and to no
  window.
- **Other harnesses.** The relay needs four things from whatever runs a seat: start it, put a text in
  front of it, say what state it is in, and report its usage. The first set is Claude Code in tmux.
  Another harness brings its own set on its host, and nothing on the wire changes. A harness that
  speaks A2A itself, or is wrapped by one of the A2A project's own bridges, can be listed as a host
  with one role and its own pinned key. That needs three small additions, all later: taking the sender
  from the pinned key when the extension is absent, answering the 0.3 wire format, and tasks for
  callers that expect an answer on a task.
- **A cleaner way into a seat.** Claude Code's plugin scripts can submit a prompt to their own session
  when it is idle, and are given each message the session sends or receives [docs]. That is documented
  for every provider and was never run here. If it holds unattended, the relay could hand a message to
  a seat without typing, and a seat could use `SendMessage` with the name of a seat on another host.
  One issue measures it. Nothing else depends on the result.
- **A key for each seat**, once [#29](../../../issues/29) gives seats their own OS users.

## 13. How it is tested

A new e2e area, `hosts`, runs two or three "hosts" on one machine. Each has what a host has of its
own: a state folder, a tmux server, a run lock, a clone of the run's bare repository, a copy of the
team file, a key folder, and a relay on `127.0.0.1` with a port the kernel picks. The seats run the
stand-in `claude`. The tmux guard keeps each host's commands on its own server, so a case that passes
shows that nothing reached across by tmux.

- **A message crosses.** `say` on host A: the stand-in's key log on host B holds exactly the label and
  the text; A's log says `relayed` and B's `delivered`; the central log holds both ends under one id.
- **An outsider.** A client with a key that is not pinned is refused in the handshake, and the relay's
  count of parsed requests does not move.
- **Each check of section 6**, one case each, none stored and each recorded: a role the peer does not
  host, `owner` from a host that is not the console, `launcher` and `live-test`, a receiver that is not
  on this host, another team's name, a wrong version, a missing extension, text over the limit, JSON
  that does not parse, bytes that are not UTF-8.
- **Once only.** The same `messageId` sent twice is delivered once.
- **A seat that cannot take it.** A box that holds text: the message waits, is delivered when the box
  is cleared, the sender gets one notice after `notice_after`, and with the box never cleared the
  message is recorded as not delivered and is not delivered afterwards.
- **A host that is away.** The message is queued, and sent when the relay is back. With three hosts and
  the hub's relay stopped, the other two still exchange a message, and their records reach the hub when
  it returns.
- **Status.** A seat of another host with its age, `?` after three intervals, the notice for a team
  file that differs, a seat on the wrong host.
- **The log.** The chains verify. A changed byte, a removed record and two records swapped each fail
  `log verify`. A hub log cut short fails against another host's checkpoint file.
- **Escaping.** The same texts through `say`, the hook and the relay give the same bytes.
- **Bodies kept out.** A message to the security seat on another host is delivered, and its text is in
  no log on any host.
- **Usage.** A usage export posted with a seat's tag and token shows in the hub's totals. One without
  the token is refused. No attribute beyond the kept ones is stored.
- **One host, no block.** Without `hosts:`, the output of `check` and each seat's settings, launch
  script and prompt are byte for byte the base's, and no relay and no key exist.
- **The stop guard.** The relay is stopped and started through one function that, under test, refuses
  a process outside the run, as the memory watcher's signals are.

What one machine cannot show: two process tables, two platforms, and real Claude Code, since the
stand-in has no messaging, no status line and no metrics. So the last issue is a live check with real
sessions on a macOS host and an Ubuntu host, which needs the owner's word because it uses the account.
It also runs the A2A project's own test kit and command-line client against a relay. The Linux CI job
runs the `hosts` area, and that is the first time the relay's TLS runs on Ubuntu's Ruby and OpenSSL.

## 14. Out of scope

- Starting, stopping or changing a seat on another host over the network.
- A relay on a public address, or reaching a host through NAT. The hosts are on one private network.
- Worktrees, state or temp folders shared between hosts.
- Moving a seat's progress note with the seat, and reading triage records from another host.
- More than one hub, and a hub that fails over. More than one role that may read the log: `em` is a
  fixed id today [read], and a team with several managers gives the log to one.
- Encrypting the log's bodies at rest.
- A key for each seat ([#29](../../../issues/29) first).
- Alerts or stops when usage reaches a budget. This design collects and shows.
- Windows hosts, other providers, other harnesses, A2A tasks, streaming, push notifications and the 0.3
  wire format (section 12).

## 15. Implementation issues

To be filed in milestone v0.6.0 and listed here, each with acceptance criteria and its dependencies,
before this page goes to review. The planned split, in order:

| Order | Issue | What it adds |
|---|---|---|
| 1 | A | `hosts:` in the team file, the host key (`host init`, `host key`), and `check`. Nothing acts on it yet. |
| 1 | L | A measurement, no product code: Claude Code's plugin scripts as a way into a seat. |
| 2 | B | The commands act on this host's seats: `up`, `down`, `status`, `view`, `attach`, `flush`, and the roster's host column. |
| 2 | C | The relay's transport: the pinned listener and client, A2A `SendMessage`, cards, the checks, the inbox and outbox. |
| 3 | D | The relay in a team: started by `up`, stopped by `down`, shown by `status`. Reading a changed team file. `host rotate`. |
| 4 | E | Delivery into a seat, and `say` across hosts: retries, notices, giving up, `say all`, the prompt's lines. |
| 5 | F | The hub's heartbeat and directory, and `status` for every seat. |
| 6 | G | The central log: shipping, numbering and chains, `log`, `log verify`, one escaping definition. |
| 7 | H | Checkpoints the hub signs and every host keeps. |
| 8 | I | Usage for each seat, and `usage`. |
| 9 | J | The account's limit windows. |
| 10 | K | The verified line for a relay delivery, with the message check of #332 to #334. |
| 11 | M | Docs, and a live check on a macOS host and an Ubuntu host with real sessions. |

## Not verified

- **Linux.** Nothing on this page ran on Linux. The relay's listener was run on the macOS system Ruby
  only. Ubuntu's Ruby 3.2 with OpenSSL 3, and a macOS relay talking to a Linux one, were not run.
- **Two hosts, and real sessions.** Every claim about Claude Code is from its documentation or from
  the measurement for #326 on one machine. A relay handing a message to `say` for a real session was
  not run.
- **A2A.** The card and the exchange in section 4 are built from the specification's text and protobuf.
  They were not run against the A2A project's test kit, its command-line client or another
  implementation.
- **Usage.** The metrics' exact form over `http/json` on 2.1.316, the status line's limit fields on the
  owner's plan, and running the owner's own status line command after fabrikito's were not run.
- **`isolatePeerMachines`** in a seat without Remote Control.
- **Typed text during a turn.** #326 saw Claude Code take it at once, for one prompt. A queue of
  deliveries into a seat that is in a long turn was not run.
- **The plugin-script way into a seat** (section 12): documentation only.
- **Costs.** The relay's own CPU and memory, a TLS handshake for each message, and a heartbeat every
  15 seconds were not measured.
- **The defaults.** The times (10 seconds, 5 minutes, 1 hour, 15 seconds, 10 minutes) and the limits
  (64 KiB, 60 messages a minute, 16 connections) are judgements.
- **The account's terms** for one account on several machines are the owner's to read.
