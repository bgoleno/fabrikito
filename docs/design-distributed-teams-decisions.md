# Decision log: one team on several hosts

The decisions behind [Design: one team on several hosts](design-distributed-teams.md)
([#502](../../../issues/502)). Each entry says what was decided, the options it was chosen from, why,
who decided, and whether it waits for the owner.

- **Decided by** names a role: `em` is the engineering manager, to whom the owner delegated the design
  calls, and `tl2` is the tech lead who wrote the design. A decision that is the owner's own (another
  protocol than A2A, a cost, anything outward-facing, a security risk accepted) is marked **waits for
  the owner**, and the design carries on with the recommended option until the owner answers.
- A decision can be reopened in review. The entry is then changed in place, and says what it was
  before and who asked.
- Three sources fed the decisions besides the issue: an early read of the first draft by the second
  security seat, and two designs written independently for comparison, one on A2A and one that had to
  avoid it.

## In short

| # | Decision | Decided by | Waits for the owner |
|---|---|---|---|
| E1 | One seat writes the design alone, and the other tech lead covers its reviews meanwhile. | em | no |
| E2 | Two files, this one and the design, in one pull request. | em | no |
| E3 | The design's author files the implementation issues directly, in milestone v0.6.0. | em | no |
| E4 | The reviewers are the second security seat (security) and the tech lead (design). The owner merges. | em | no |
| E5 | Three checkpoints: an outline with the protocol choice and a threat model sketch; the full draft with the issues filed; the review points answered. | em | no |
| E6 | The relay must not run on the macOS system Ruby. A team with hosts needs a supported runtime on each host. | em | no (the owner may reverse it) |
| E7 | A changed team file takes trust away at once, and adds trust only at `up` or an explicit reload. | em | no (the owner may reverse it) |
| 1 | The protocol between hosts is A2A 1.0. No other protocol is proposed. | tl2 | no |
| 2 | The JSON-RPC binding, message-only agents: an immediate `Message` answer, no tasks, no streaming, no push notifications. | tl2 | no |
| 3 | A2A 1.0 only on the wire. The 0.3 format waits for the release that adds another harness. | tl2 | no |
| 4 | One private A2A extension: data on each message, and two methods for fetching and reporting. Agent Cards are not signed. | tl2 | no |
| 5 | A star: every message between hosts passes through one hub, the only host that listens. The other hosts only connect out. | tl2 | no |
| 6 | One process for each team on each host, the relay, in a tmux session that `up` starts and `down` stops. | tl2 | no |
| 7 | The relay's runtime is a Ruby from the host's package manager, standard library only. Not a compiled program. | tl2 | no |
| 8 | Mutual TLS 1.3 with a key pair for each host, the peer's own key pinned in the team file. No certificate authority, no shared secret. | tl2 | no |
| 9 | The authenticated unit is the host. A host speaks only for the roles placed on it, and signs what it sends. A key for each seat waits for #29. | tl2 | **yes** (risk accepted) |
| 10 | The private key lives on its host, outside the state folder and the repository, one for each team, bound to one team file. | tl2 | no |
| 11 | One team file for all hosts, with a `hosts:` block, per-host values, and a required `host` for each role. The owner copies it. | tl2 | no |
| 12 | Hosts compare a digest of the team file. A difference is shown, and does not by itself stop messages. | tl2 | no |
| 13 | Messages on one host stay Claude Code's own. Only a message for another host goes through the relay, sent with `say`. | tl2 | no |
| 14 | A message enters a seat through `say`'s existing delivery, labelled with the role and the host. A cleaner way in is measured, not assumed. | tl2 | no |
| 15 | `accepted` means recorded and stored by the hub. The hub keeps the clock for giving up, and a sender is told by its own host's relay. | tl2 | no |
| 16 | Nothing but text for a seat, and bookkeeping for the hub, crosses the network. No remote start, stop or command. | tl2 | no |
| 17 | The owner's voice does not cross hosts, except from one console host, at a terminal, with an explicit flag. | tl2 | no |
| 18 | No host can put its own words under the `fabrikito` label on another host. A notice crosses as a code and fields. | tl2 | no |
| 19 | Claude Code's own messaging between machines is not used, and seats are kept off it. | tl2 | no |
| 20 | The directory is the team file plus what hosts report to the hub. Only the hub has an address. | tl2 | no |
| 21 | The central log: the hub records each message before it stores it, every host ships its own log, records are chained and signed, and the hub's checkpoints are kept and checked by every host. | tl2 | no |
| 22 | The hub reads every message that crosses, and the log's bodies are not encrypted at rest. What is kept out of the log today stays out. | tl2 | **yes** (risk accepted) |
| 23 | New records carry UTC times. A message is refused for its time only past 30 days. | tl2 | no |
| 24 | Usage for each seat comes from Claude Code's OpenTelemetry metrics, sent to the relay on the same host. | tl2 | no |
| 25 | The account's limit windows come from the status line data, with one warning to the manager. fabrikito never uses the stored login. | tl2 | no |
| 26 | A team file without `hosts:` is unchanged byte for byte. A `hosts:` block with one host is valid. | tl2 | no |
| 27 | Disks, logins, the gate, memory limits, notes and triage records stay per host. The triage role and `em` share a host in the first release. | tl2 | no |
| 28 | Windows, other providers, other harnesses and agents that are not fabrikito's are kept possible, and not built. | tl2 | no |
| 29 | Two measurements and a live check need real hosts or real sessions. | tl2 | **yes** (cost) |
| 30 | With the message check on, a relay delivery gets a tag from the receiving host's own key. | tl2 | no |
| 31 | Hard limits on what a peer can send and store, and on connections that have not proved a key. | tl2 | no |
| 32 | A faster way to revoke a key, pushed by the hub, is left out of the first release. | tl2 | no |

## The entries

### E1 to E5. How the work is run (em)

Decided by the engineering manager when the issue was assigned, under the owner's delegation of the
design calls. They are recorded here because the brief asks for every significant decision in one
place. The checkpoints are Thursday noon, Friday noon and Friday night, with the design due before
Saturday morning.

### E6. The relay's runtime must be supported (em)

- **What:** the relay, which speaks TLS on a network, must not run on the macOS system Ruby 2.6. A
  team that uses hosts needs a supported runtime on each of them. The launcher keeps the system Ruby
  for now.
- **Why:** raised in the security seat's early read. That Ruby reached its end of life in 2022, its
  TLS library changes only with macOS, and Apple has said that future versions of macOS will not
  include scripting runtimes.
- **Who:** the engineering manager, under the owner's delegation, on 2026-12-10. It is in the owner's
  review, and the owner may reverse it. Which runtime is decision 7.

### E7. Trust is taken away at once and added by a person (em)

- **What:** when a team file changes, a relay applies what removes trust (a host, a key, a role's
  place, `console`, `hub`) at once, and what adds trust only at `up` or `fabrikito host reload`.
- **Options:** (a) the relay applies every change when the file changes, which the first draft had;
  (b) every change waits for `up`; (c) removals at once, additions at a human step.
- **Why (c):** with (a), any process on a host that can edit the file adds a key and has it accepted a
  moment later, where today a team-file change acts only at `up`. With (b), a lost host stays trusted
  until someone restarts things. Failing toward less trust is safe.
- **Who:** proposed by the security seat's early read, decided by the engineering manager on
  2026-12-10. The owner may reverse it.

### 1. The protocol between hosts is A2A 1.0

- **Options:** (a) A2A 1.0, the issue's assumption; (b) SSH, with each host running a restricted
  command on a hub; (c) a message broker on one host (NATS, MQTT); (d) a protocol of fabrikito's own
  over HTTPS; (e) Claude Code's own messaging between machines; (f) MCP between hosts.
- **Why (a):**
  - It is the owner's stated protocol, and it fits. A2A 1.0 lets an agent answer `SendMessage` with a
    plain message and implement nothing else, and lets an extension add what is missing.
  - It is the one open standard for messages between agents of different harnesses, which the issue
    names as a later goal. One harness speaks it natively today, and the A2A project ships bridges for
    the others.
  - (e) goes through Anthropic's servers, needs a claude.ai login at both ends, stores transcripts
    there while connected, and reports no delivery. (c) adds software to install and run for every
    team. (d) is what (a) costs, without the standard. (f) is a protocol for tools, not for messages
    between agents.
- **The strongest alternative is (b).** The design written to avoid A2A chose it and judged it
  narrowly better for a first release: OpenSSH does the authentication and the encryption, so
  fabrikito writes no TLS listener. It was not taken because it needs a login service on the hub, a
  wrong `authorized_keys` line grants a shell where a wrong HTTP handler leaks a message, and it is no
  step toward agents of other harnesses. Its main ideas were taken into this design: the star, the
  pull-only hosts, and recording before queuing (decisions 5 and 21).
- **What A2A does not give:** a sender, a time, holding a message for a receiver that is away,
  presence, usage and audit records. Decisions 4, 20 and 21 cover them.
- **Waits for the owner:** no. The design keeps the protocol the owner named.

### 2. JSON-RPC, message-only agents

- **Options:** (a) answer `SendMessage` with a `Message` at once, a reply being a new `SendMessage`;
  (b) create a task for each message and have the sender poll it; (c) tasks with push notifications.
- **Why (a):** a seat's message has no result that comes back on a task. A task answer makes a blocking
  caller wait until the task ends, and the server cannot change that. (a) needs no task store, is valid
  1.0, and is what the specification calls a message-only agent. JSON-RPC is the one standard binding
  the Ruby standard library can serve.
- **The strongest argument against:** a generic A2A client expects the answer on its own task. A seat
  can add tasks for such callers later without changing what the team's relays send.

### 3. A2A 1.0 only

- **Options:** (a) 1.0 only; (b) 1.0 and 0.3.
- **Why (a):** every relay is fabrikito's own, so one version is enough. The one harness that speaks
  A2A natively most likely speaks 0.3, which matters when another harness joins, not before.

### 4. One private extension, no signed cards

- **Options for what A2A lacks:** (a) a private extension: data in each message's `metadata`, and two
  methods of its own for fetching and reporting; (b) separate HTTP routes beside A2A for the
  bookkeeping, which the first draft had; (c) wait for the fields proposed upstream.
- **Why (a):** it is the mechanism the specification gives, and it lets an extension add methods. So
  everything between hosts is JSON-RPC on one listener with one parser, which is less to get wrong
  than (b). (c) is in no release.
- **Options for cards:** (a) unsigned, served only inside a pinned connection; (b) signed with JWS.
- **Why (a):** signing is optional, and two official SDKs produce different bytes for the same card.
  The card's text comes from the hub's own team file, and no model reads it.

### 5. A star, with one hub that listens

- **Options:** (a) relays talk to each other directly and one host only keeps the directory, the log
  and usage, which the first draft had; (b) every message passes through the hub, and the other hosts
  only connect out; (c) no hub at all.
- **Why (b):**
  - One listener, not one for each host. The listener is the riskiest new code, and the early security
    read listed what it takes to harden one. In a star that is done once, on the host the owner trusts
    most, and no other host opens a port.
  - One door: a host taken out of the hub's team file is cut off at that moment.
  - The hub records a message before it stores it, so the record of messages between hosts is complete
    by construction, and each seat's messages have one order.
  - The independent design that had to avoid A2A arrived at the same shape.
- **The strongest argument against, and what answers it:**
  - While the hub is down, no message crosses between hosts. Each relay keeps what its seats send, and
    seats of one host keep talking. The hub is also where the engineering manager runs, so a team with
    its hub down is without its manager in any case.
  - The hub reads every message. It cannot forge one: the receiving host checks the sending host's own
    signature (decision 9).
- **Changed on 2026-12-10** from (a) to (b), after the early security read and the two comparison
  designs. The independent A2A design had chosen (a), because a hub does not complete the log for
  messages between seats of one host. That stays true, and decision 21 covers those.

### 6. A relay for each team on each host, in a tmux session

- **Options:** (a) a tmux session `<prefix>-relay` on the team's server, as the memory watcher runs;
  (b) a detached process with a pid record, as the planned tmux-server watcher runs; (c) a launchd or
  systemd unit; (d) no process, with SSH doing the delivery.
- **Why (a):** it lives exactly as long as the team does on that host, `status` and `down` already
  know sessions, and a person can attach to it. A relay has nothing to deliver to once the team's tmux
  server is gone, so it need not outlive it, which is (b)'s one advantage. (c) is an install step
  outside the repository. (d) goes with option (b) of decision 1.
- **The strongest argument against:** a relay that dies with the tmux server cannot report that the
  server died. The hub sees the host go quiet, which is the same signal.

### 7. The relay runs on a package manager's Ruby

- **Options:** (a) a Ruby that the host's package manager updates (Homebrew on macOS, the archive on
  Ubuntu), standard library only; (b) one compiled program for each platform, for example in Go;
  (c) an official A2A SDK in another language; (d) the system Ruby with WEBrick.
- **Why (a):**
  - The TLS library is then patched by the host's own updates, with no fabrikito release. With (b)
    the project would have to rebuild and publish a program for every fix in its TLS code.
  - (b) needs a build and release process, and publishing programs for others to run is a new,
    outward-facing duty, or else a compiler on every host.
  - It is the language of the rest of fabrikito, and its tests.
  - (c) brings a language runtime and third-party packages. (d) is what E6 rules out, and WEBrick left
    Ruby's standard library in 3.0.
- **What a relay refuses:** a Ruby older than 3.2, a TLS library that is not OpenSSL 3 or newer, and
  one without TLS 1.3. `check` shows what it found.
- **The strongest argument against:** a second Ruby on a macOS host, and HTTP parsing written by hand.
  The design keeps the parser strict and small, behind the handshake.

### 8. Mutual TLS 1.3 with pinned keys

- **Options:** (a) a self-signed key pair for each host, its SHA-256 in the team file; (b) a team
  certificate authority; (c) bearer tokens over TLS; (d) rely on the network (WireGuard, Tailscale
  identity); (e) SSH keys.
- **Why (a):** the team file already is what every host trusts, so a pin there needs no authority to
  run and no secret to hand out or renew. Removing a line revokes a host. (b) adds a root key to
  protect. (c) puts a secret somewhere for each host. (d) holds only on a VPN that gives identity, and
  the issue also names a LAN and a VPC.
- **From the early security read:** only the key of the certificate the peer proved it holds counts,
  never one further up its chain; it is checked again after the handshake; sessions are not resumed;
  and TLS 1.3 only, which also keeps the client's certificate out of the clear.

### 9. The host is the authenticated unit (waits for the owner)

- **Options:** (a) a key for each host; (b) a key for each seat; (c) one secret for the team.
- **Why (a):** every seat of a host runs as one OS user, so a seat's key would be readable by every
  other seat there and would prove nothing a host key does not. (c) cannot tell hosts apart, and
  cannot remove one.
- **With it:** each host signs every message it sends, and the receiving host checks that signature
  against its own team file. So the hub, which carries every message, cannot write one.
- **The risk this accepts:** a role's name on a message proves only which host said it. Whoever
  controls a host can speak as each role placed on it. The owner accepted the same limit for one host
  on 2026-11-11 ("a guard is enough", with #29 as the boundary). This extends it to several hosts, so
  it is put to the owner again.

### 10. Where the private key lives

- **Options:** (a) a per-user folder outside the state folder and the repository, one for each team;
  (b) the state folder; (c) the team file's folder.
- **Why (a):** the state folder's path is itself a per-host value, it can be on a removable volume, and
  another team's observer may read parts of it. The key folder records the team's name and the team
  file's real path, so a test copy of the file cannot use it. It gets the run lock folder's checks, and
  it is kept out of Time Machine.

### 11. One team file for all hosts

- **Options:** (a) one file with a `hosts:` block and per-host values; (b) a file for each host plus a
  shared part; (c) the hub hands the file to the others.
- **Why (a):** one file to review and to compare. (c) would let whoever controls the hub rewrite every
  host's rules. `host` is required for each role, because a default would start a seat on the wrong
  machine without a word. The relay's numbers are in a block of their own, `relay:`, because every key
  under `hosts:` is a host's id.

### 12. A digest shows a file that differs

- **Options:** (a) show the difference and let each relay's own checks decide each message; (b) refuse
  every message from a host whose digest differs.
- **Why (a):** (b) stops the whole team each time the file is being copied round. What must hold for a
  message (the peer's key, the sender's host, the receiver) the hub and the receiving relay each check
  against the file they have in force.

### 13. Native messages on one host, `say` across hosts

- **Options:** (a) keep `SendMessage` on one host and use `say` for another host; (b) send every
  message through the relay; (c) make `SendMessage` reach another host through a plugin script.
- **Why (a):** native messages are delivered between tool calls and are what the message check of
  #311 covers, and a one-host team must not change. `say` already is the seats' way to reach a seat
  that `SendMessage` cannot. (c) depends on an interface nobody here has run (decision 14).
- **The strongest argument against:** a seat has two ways to send and must pick by the roster, and a
  message between seats of one host is logged by a hook, not by the hub.

### 14. Into a seat through `say`'s delivery, labelled with the host

- **Options:** (a) `say`'s paste; (b) Claude Code's inbox socket; (c) a channel; (d) a plugin script
  that submits a prompt; (e) a hook that wakes the session.
- **Why (a):** it is the one way that was measured on this project, it works on every provider, and
  its refusals are known. (b) has no published message format. (c) is a preview that asks for
  confirmation at every start. (d) and (e) are documented and were never run here, so one issue
  measures (d).
- **The label** is `[from <role>@<host>]`, from the early security read: it says exactly what was
  proved, the host, and a `say` run by a seat or a person cannot produce it.

### 15. What `accepted` means, and who gives up

- **Options:** (a) the hub answers once the message is recorded and stored, and delivery follows; (b)
  hold the answer until the seat has the message.
- **Why (a):** a seat can be at a dialog for an hour, and A2A callers do not wait that long.
- **The clock** is the hub's: one place decides that a message is given up (1 hour), and the receiver
  never delivers past that time. The sender is told once when a message still waits (5 minutes) and
  once when it is given up, by its own host's relay, so it hears even when the other host is gone.
  The times are judgements.

### 16. Only text and bookkeeping cross the network

- **Options:** (a) no remote control; (b) `up`, `down` and `status` of another host through the relay.
- **Why (a):** a route that starts a process is a route an attacker wants. With (a) the most a host can
  do to another is what a teammate's message can do.

### 17. The owner's voice stays local, with one console

- **Options:** (a) never across hosts; (b) from one host the team file marks; (c) from any host.
- **Why (b), narrowed:** with (c), taking over any host is speaking as the owner to every seat. (a) is
  the default. On the console host a crossing also needs the flag `--as-owner` and a terminal under no
  tmux server, from the early security read: `say` labels a message as the owner's whenever it finds
  no seat among its ancestors, and the known ways a seat's command ends up there must not reach every
  host.

### 18. No words of another host under the `fabrikito` label

- **Options:** (a) notices cross as text, which the first draft had; (b) a notice crosses as a code and
  a few fields, and the receiving relay writes the line.
- **Why (b):** from the early security read. A seat takes a `[from fabrikito]` line as the launcher's.
  With (a), every host could put its own words under that label on every other host.

### 19. Not Claude Code's messaging between machines

- **Why:** see decision 1, option (e). Seats are started without Remote Control, and a setting makes
  Claude Code ask before a message leaves the machine.

### 20. The directory

- **What:** the team file says where each seat runs. The hub adds what each host reports. Only the hub
  has an address, since every seat is reached through it.
- **Options for the hub's bookkeeping:** two methods of the extension (decision 4), or routes outside
  A2A. See decision 4.

### 21. The central log

- **Options:** (a) the hub records each message between hosts before it stores it, and every host also
  ships its own log; (b) only what each host reports; (c) one new structured log replaces
  `messages.log`.
- **Why (a):** the hub's record makes the log of messages between hosts complete without trusting any
  host's report, and shipping covers messages between seats of one host, changes no writer, and loses
  nothing while the hub is down.
- **Integrity, from the early security read:** it belongs in the log's structure, not in how a line
  displays. Each host numbers, chains and signs its records. The hub stores the bytes it received
  apart from its own receipt time. Checkpoints are a chain, are signed after a fixed first line, and
  every host checks its own entry in each and keeps them, so a hub that rewrites its copy or shows two
  histories is found out. Retired keys stay listed so that old signatures can be checked. One
  definition of escaping holds for every writer.

### 22. What the hub can read (waits for the owner)

- **Options:** (a) the hub handles messages in the clear and keeps the log in owner-only files; (b)
  encrypt each message for the receiving host, and each logged body for an auditor's key.
- **Why (a) for now:** today's log is a plain file with the same guard, the hub must read a message
  to record it, and (b) needs keys that the hub does not hold, which is a design of its own.
- **The risk this accepts:** whoever controls the hub's user reads every message between hosts and
  every logged message of the team. A body that the log keeps out still passes through the hub's disk.

### 23. Times

- **Why:** two hosts' local times cannot be compared. Refusing a late message would refuse real ones,
  the reason #311 gives for tags. The 30 days bound how long a relay must remember the ids it has
  delivered, so that an old message cannot be passed on twice.

### 24 and 25. Usage

- **Options for each seat:** (a) OpenTelemetry metrics; (b) parsing transcript files; (c) the status
  line's cost field.
- **Why (a):** documented, on every provider, tagged for each seat. (b) is an internal format that
  changes between versions. Every variable is set explicitly and in two places, from the early
  security read, so that the owner's own settings cannot send a seat's figures elsewhere.
- **Options for the account's limits:** (a) the status line data; (b) a plugin script; (c) calling
  Anthropic with the stored login.
- **Why (a):** it is the documented place a script is given them. (c) is what the documentation names
  as a cause of being logged out. One warning goes to the manager when a window passes 80 percent.

### 26. One host

- **Why:** the house rule for a new feature (#332 to #334 carry the same criterion).

### 27. What stays per host

- **Why:** each is right for one machine (the run lock protects a machine's load), or needs a design of
  its own to move (triage records hold unfixed findings).

### 28. Kept possible, not built

- **Why:** the issue says the first release is Claude Code only and asks to assume Windows later. The
  star helps: a host that is not the hub needs no open port. An agent that is not fabrikito's would
  reach a seat at the hub with its own pinned key, which needs additions the design lists.

### 29. Measurements and a live check on real hosts (waits for the owner)

- **What:** issue A needs a second host on the network, and no Claude Code session. Issue M and the
  live check of issue N run real sessions, which uses the account.
- **Why:** the stand-in `claude` has no messaging, status line or metrics, and one machine cannot show
  two platforms, a real network, or what macOS does to a process that listens. The cost and the second
  host are the owner's to grant, as for #326.

### 30. The message check and the relay

- **Why:** the key of #332 is per state folder, so per host. A tag from another host must not verify
  here, and the relay, which checked the sending host's signature, is the right one to vouch on this
  host.

### 31. Hard limits

- **What:** 64 KiB for a text and 512 KiB for a request; 30 messages a minute for a sender and 60 for
  a host; at most 200 messages and 4 MiB waiting for a seat, and 1000 and 16 MiB for a host; 8
  connections that have not proved a key, 2 from one address, apart from 16 for pinned hosts.
- **Why:** from the early security read. Without them one host fills another's disk, and any machine
  on the network locks the hosts out by holding connections open. A full queue refuses and never
  drops. The numbers are judgements.

### 32. No pushed revocation yet

- **Options:** (a) a host is revoked by taking it out of the team file, on the hub first; (b) the hub
  also pushes a signed notice that makes every relay refuse a key at once.
- **Why (a):** in a star, taking a host out of the hub's file already cuts it off from the team at that
  moment. (b) would close the time until the other hosts' files are updated, in which they still accept
  that host's signature on a message, but only the hub can pass them one. And (b) would let a hub that
  was taken over cut hosts off.
