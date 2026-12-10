# Decision log: one team on several hosts

The decisions behind [Design: one team on several hosts](design-distributed-teams.md)
([#502](../../../issues/502)). Each entry says what was decided, the options it was chosen from, why,
who decided, and whether it waits for the owner.

- **Decided by** names a role: `em` is the engineering manager, to whom the owner delegated the design
  calls, and `tl2` is the tech lead who wrote the design. A decision that is the owner's own (another
  protocol than A2A, a cost, anything outward-facing, a security risk accepted) is marked **waits for
  the owner**, and the design carries on with the recommended option until the owner answers.
- A decision can be reopened in review. The entry is then changed in place, with the date and who asked.

## In short

| # | Decision | Decided by | Waits for the owner |
|---|---|---|---|
| E1 | One seat writes the design alone, and the other tech lead covers its reviews meanwhile. | em | no |
| E2 | Two files, this one and the design, in one pull request. | em | no |
| E3 | The design's author files the implementation issues directly, in milestone v0.6.0. | em | no |
| E4 | The reviewers are the second security seat (security) and the tech lead (design). The owner merges. | em | no |
| E5 | Three checkpoints: an outline with the protocol choice and a threat model sketch; the full draft with the issues filed; the review points answered. | em | no |
| 1 | The protocol between hosts is A2A 1.0. No other protocol is proposed. | tl2 | no |
| 2 | The JSON-RPC binding, message-only agents: an immediate `Message` answer, no tasks, no streaming, no push notifications. | tl2 | no |
| 3 | A2A 1.0 only on the wire. The 0.3 format waits for the release that adds another harness. | tl2 | no |
| 4 | One private A2A extension carries the sender, the time and the team. Agent Cards are not signed. | tl2 | no |
| 5 | One process for each team on each host, the relay, in a tmux session that `up` starts and `down` stops. | tl2 | no |
| 6 | Ruby's standard library only: an HTTP listener on `socket` and `openssl`, no gem, no SDK. | tl2 | no |
| 7 | Relays talk to each other directly. One host is the hub for the directory, the log and usage. Messages do not pass through it. | tl2 | no |
| 8 | Mutual TLS with a key pair for each host, pinned in the team file. No certificate authority, no shared secret. | tl2 | no |
| 9 | The authenticated unit is the host. A relay speaks only for the roles placed on its host. A key for each seat waits for #29. | tl2 | **yes** (risk accepted) |
| 10 | The private key lives on its host, outside the state folder and the repository, and is bound to one team file. | tl2 | no |
| 11 | One team file for all hosts, with a `hosts:` block, per-host values, and a required `host` for each role. The owner copies it. | tl2 | no |
| 12 | Hosts compare a digest of the team file. A difference is shown, and does not by itself stop messages. | tl2 | no |
| 13 | Messages on one host stay Claude Code's own. Only a message for another host goes through the relay, sent with `say`. | tl2 | no |
| 14 | A message enters a seat through `say`'s existing delivery. A cleaner way in is measured, not assumed. | tl2 | no |
| 15 | `accepted` means stored by the receiving relay. Delivery follows in order, with retries, one notice, and a point where the relay gives up and says so. | tl2 | no |
| 16 | Nothing but text for a seat, and bookkeeping for the hub, crosses the network. No remote start, stop or command. | tl2 | no |
| 17 | The owner's voice does not cross hosts, except from one host the team file may mark as the console. | tl2 | no |
| 18 | Claude Code's own messaging between machines is not used, and seats are kept off it. | tl2 | no |
| 19 | The directory is the team file plus what the hub hears in heartbeats. Addresses are fixed in the team file. | tl2 | no |
| 20 | The hub's bookkeeping is three routes of fabrikito's own on the same listener, not A2A. | tl2 | no |
| 21 | The central log is every host's message log, shipped as numbered, hash-chained records, with checkpoints the hub signs and every host keeps. | tl2 | no |
| 22 | The log's bodies are not encrypted at rest on the hub. What is kept out of the log today stays out. | tl2 | **yes** (risk accepted) |
| 23 | New records carry UTC times. Nothing is refused for its time. | tl2 | no |
| 24 | Usage for each seat comes from Claude Code's OpenTelemetry metrics, sent to the relay on the same host. | tl2 | no |
| 25 | The account's limit windows come from the status line data. fabrikito never uses the stored login. | tl2 | no |
| 26 | A team file without `hosts:` is unchanged byte for byte. A `hosts:` block with one host is valid. | tl2 | no |
| 27 | Disks, logins, the gate, memory limits, notes and triage records stay per host. The triage role and `em` share a host in the first release. | tl2 | no |
| 28 | Windows, other providers and other harnesses are kept possible, and not built. | tl2 | no |
| 29 | The last issue is a live check with real sessions on two real hosts. | tl2 | **yes** (cost) |
| 30 | With the message check on, a relay delivery gets a tag from the receiving host's own key. | tl2 | no |

## The entries

### E1 to E5. How the work is run (em)

Decided by the engineering manager when the issue was assigned, on the owner's instruction to "make all
decisions necessary to keep the design moving". They are recorded here because the brief asks for every
significant decision in one place. The checkpoints are Thursday noon, Friday noon and Friday night, with
the design due before Saturday morning.

### 1. The protocol between hosts is A2A 1.0

- **Options:** (a) A2A 1.0, the issue's assumption; (b) SSH, with the sending host running a restricted
  command on the receiving host; (c) a message broker on one host (NATS, MQTT); (d) a protocol of
  fabrikito's own over HTTPS; (e) Claude Code's own messaging between machines; (f) MCP between hosts.
- **Why (a):**
  - It is the owner's stated protocol, and it fits. A2A 1.0 lets an agent answer `SendMessage` with a
    plain message and implement nothing else, so the part fabrikito needs is one HTTP route.
  - It is the one open standard for messages between agents of different harnesses, which the issue
    names as a later goal. One harness speaks it natively today, and the A2A project ships bridges for
    the others.
  - (e) goes through Anthropic's servers, needs a claude.ai login at both ends, stores transcripts
    there while connected, and reports no delivery. (b) gives a peer's key a shell unless every host's
    forced command is right, and is no step toward other harnesses. (c) adds software to install and
    run on every team. (d) is what (a) costs, without the standard. (f) is a protocol for tools, not
    for messages between agents.
- **What A2A does not give:** a sender, a time, presence, usage and audit records. Decisions 4 and 20
  cover them.
- **Waits for the owner:** no. The design keeps the protocol the owner named.

### 2. JSON-RPC, message-only agents

- **Options:** (a) answer `SendMessage` with a `Message` at once, a reply being a new `SendMessage` the
  other way; (b) create a task for each message and have the sender poll it for delivery; (c) tasks
  with push notifications.
- **Why (a):** a seat's message has no result that comes back on a task. A task answer makes a blocking
  caller wait until the task ends, and the server cannot change that. (a) needs no task store, is valid
  1.0, and is what the specification calls a message-only agent. Delivery is tracked by the relays
  themselves (decision 15). JSON-RPC is the one standard binding the Ruby standard library can serve.
- **The strongest argument against:** a generic A2A client expects the answer on its own task. A seat
  can add tasks for such callers later without changing what the team's relays send.

### 3. A2A 1.0 only

- **Options:** (a) 1.0 only; (b) 1.0 and 0.3.
- **Why (a):** every relay is fabrikito's own, so one version is enough. The one harness that speaks
  A2A natively most likely speaks 0.3, which matters when another harness joins, not before.

### 4. One private extension, no signed cards

- **Options for the sender and time:** (a) a private extension in `metadata`; (b) wait for the proposed
  `sender` field; (c) put them in the text.
- **Why (a):** it is the mechanism the specification gives for what the core lacks. (b) is not in any
  release. (c) would let a message's text claim a sender.
- **Options for cards:** (a) unsigned, served only inside a pinned connection; (b) signed with JWS.
- **Why (a):** signing is optional, and two official SDKs produce different bytes for the same card.
  The card's text comes from the reader's own team file, and no model reads it.

### 5. A relay for each team on each host, in a tmux session

- **Options:** (a) a tmux session `<prefix>-relay` on the team's server, as the memory watcher runs;
  (b) a detached process with a pid record, as the planned tmux-server watcher runs; (c) a launchd or
  systemd unit; (d) no process, with SSH doing the delivery.
- **Why (a):** it lives exactly as long as the team does on that host, `status` and `down` already
  know sessions, and a person can attach to it. A relay has nothing to deliver to once the team's tmux
  server is gone, so it need not outlive it, which is (b)'s one advantage. (c) is an install step
  outside the repository. (d) goes with option (b) of decision 1.
- **The strongest argument against:** a relay that dies with the tmux server cannot report that the
  server died. The hub sees the host go quiet, which is the same signal.

### 6. Ruby's standard library only

- **Options:** (a) `socket`, `openssl`, `json`; (b) WEBrick; (c) an official A2A SDK (Python, Go,
  JavaScript, Java, .NET); (d) a gem.
- **Why (a):** fabrikito installs nothing. WEBrick left the standard library in Ruby 3.0, so it is on
  macOS's Ruby 2.6 and not on Ubuntu's 3.2. There is no official Ruby SDK. A pinned mutual TLS listener
  on (a) ran on the macOS system Ruby with no gem.
- **The strongest argument against:** hand-written HTTP parsing in a process that listens on a network.
  The design keeps it small: the handshake first, fixed routes, hard limits.

### 7. Direct between relays, with a hub for bookkeeping

- **Options:** (a) relays talk directly and one host keeps the directory, log and usage; (b) every
  message passes through the hub; (c) no hub at all.
- **Why (a):** it is how A2A is meant to be used (find an agent, then call it), two hosts keep working
  while the hub is down, and the hub cannot forge a message between two other hosts. The log does not
  need (b): same-host messages never pass a hub either, so every host ships its log in any case.
- **The strongest argument for (b):** one place that enforces every check and logs before it forwards,
  and only one host that listens. Against it: the hub becomes a single point of failure for all
  messages, and whoever controls it can speak for everyone.

### 8. Mutual TLS with pinned keys

- **Options:** (a) a self-signed key pair for each host, its SHA-256 in the team file; (b) a team
  certificate authority; (c) bearer tokens over TLS; (d) rely on the network (WireGuard, Tailscale
  identity); (e) SSH keys.
- **Why (a):** the team file already is what every host trusts, so a pin there needs no authority to
  run and no secret to hand out or renew. Removing a line revokes a host. (b) adds a root key to
  protect. (c) puts a secret for each pair of hosts somewhere. (d) holds only on a VPN that gives
  identity, and the issue also names a LAN and a VPC.

### 9. The host is the authenticated unit (waits for the owner)

- **Options:** (a) a key for each host; (b) a key for each seat; (c) one secret for the team.
- **Why (a):** every seat of a host runs as one OS user, so a seat's key would be readable by every
  other seat there and would prove nothing a host key does not. (c) cannot tell hosts apart.
- **The risk this accepts:** a role's name on a message proves only which host said it. Whoever
  controls a host can speak as each role placed on it. The owner accepted the same limit for one host
  on 2026-11-11 ("a guard is enough", with #29 as the boundary). This extends it to several hosts, so
  it is put to the owner again.

### 10. Where the private key lives

- **Options:** (a) a per-user folder outside the state folder and the repository; (b) the state folder;
  (c) the team file's folder.
- **Why (a):** the state folder's path is itself a per-host value, it can be on a removable volume, and
  another team's observer may read parts of it. The key folder records the team file it was made for,
  so a test copy of the file cannot use it.

### 11. One team file for all hosts

- **Options:** (a) one file with a `hosts:` block and per-host values; (b) a file for each host plus a
  shared part; (c) the hub hands the file to the others.
- **Why (a):** one file to review and to compare. (c) would let whoever controls the hub rewrite every
  host's rules. `host` is required for each role, because a default would start a seat on the wrong
  machine without a word.

### 12. A digest shows a file that differs

- **Options:** (a) show the difference and let each relay's own checks decide each message; (b) refuse
  every message from a host whose digest differs.
- **Why (a):** (b) stops the whole team each time the file is being copied round. What must hold for a
  message (the peer's key, the sender's host, the receiver's host) each relay checks against its own
  copy anyway.

### 13. Native messages on one host, `say` across hosts

- **Options:** (a) keep `SendMessage` on one host and use `say` for another host; (b) send every
  message through the relay; (c) make `SendMessage` reach another host through a plugin script.
- **Why (a):** native messages are delivered between tool calls and are what the message check of
  #311 covers, and a one-host team must not change. `say` already is the seats' way to reach a seat
  that `SendMessage` cannot. (c) depends on an interface nobody here has run (decision 14).
- **The strongest argument against:** a seat has two ways to send and must pick by the roster.

### 14. Into a seat through `say`'s delivery

- **Options:** (a) `say`'s paste; (b) Claude Code's inbox socket; (c) a channel; (d) a plugin script
  that submits a prompt; (e) a hook that wakes the session.
- **Why (a):** it is the one way that was measured on this project, it works on every provider, and
  its refusals are known. (b) has no published message format. (c) is a preview that asks for
  confirmation at every start. (d) and (e) are documented and were never run here, so one issue
  measures (d).

### 15. What `accepted` means, and when a relay gives up

- **Options:** (a) answer once the message is stored, deliver afterwards; (b) hold the answer until the
  seat has the message.
- **Why (a):** a seat can be at a dialog for an hour, and A2A callers do not wait that long. The sender
  is told once when a message still waits (5 minutes) and again when the relay gives up (1 hour). Both
  times are judgements.

### 16. Only text and bookkeeping cross the network

- **Options:** (a) no remote control; (b) `up`, `down` and `status` of another host through the relay.
- **Why (a):** a route that starts a process is a route an attacker wants. With (a) the most a peer can
  do to another host is what a teammate's message can do.

### 17. The owner's voice stays local, with one console

- **Options:** (a) never across hosts; (b) from one host the team file marks; (c) from any host.
- **Why (b):** with (c), taking over any host is speaking as the owner to every seat. (a) is the
  default, and (b) is the owner's choice, written in the team file.

### 18. Not Claude Code's messaging between machines

- **Why:** see decision 1, option (e). Seats are started without Remote Control, and a setting makes
  Claude Code ask before a message leaves the machine.

### 19. The directory

- **Options for addresses:** (a) fixed in the team file; (b) registered with the hub at start.
- **Why (a):** one less thing that can be spoofed or go stale, and a private network can give a host a
  stable name. (b) can be added without changing the rest.

### 20. The hub's routes are not A2A

- **Why:** A2A has no operation and no published extension for presence, usage or audit records. Three
  JSON routes under the same checks are smaller and more honest than a fourth use of `SendMessage`.

### 21. The central log

- **Options:** (a) each relay ships its host's log as it grows, with its own records for messages
  between hosts; (b) every message passes the hub, which logs it; (c) one new structured log replaces
  `messages.log`.
- **Why (a):** it logs same-host messages too, changes no writer, and a hub that is down loses nothing.
  Numbering and a hash chain for each host show a record that is missing or changed. Checkpoints that
  every host keeps show a hub that rewrote its copy.
- **From the second security seat's early read:** integrity belongs in the log's structure (chained or
  signed records, the time of receipt at the log), not in how a line displays, and one definition of
  escaping must hold for every writer.

### 22. Bodies are not encrypted at rest (waits for the owner)

- **Options:** (a) owner-only files on the hub; (b) encrypt each body for an auditor's key.
- **Why (a) for now:** today's log is a plain file with the same guard, and (b) needs a key that no
  host holds, which is a design of its own.
- **The risk this accepts:** whoever controls the hub's user reads every logged message of the team.

### 23. Times

- **Why:** two hosts' local times cannot be compared. Refusing a late message would refuse real ones,
  the reason #311 gives for tags.

### 24 and 25. Usage

- **Options for each seat:** (a) OpenTelemetry metrics; (b) parsing transcript files; (c) the status
  line's cost field.
- **Why (a):** documented, on every provider, tagged for each seat. (b) is an internal format that
  changes between versions.
- **Options for the account's limits:** (a) the status line data; (b) a plugin script; (c) calling
  Anthropic with the stored login.
- **Why (a):** it is the documented place a script is given them. (c) is what the documentation names
  as a cause of being logged out.

### 26. One host

- **Why:** the house rule for a new feature (#332 to #334 carry the same criterion).

### 27. What stays per host

- **Why:** each is right for one machine (the run lock protects a machine's load), or needs a design of
  its own to move (triage records hold unfixed findings).

### 28. Kept possible, not built

- **Why:** the issue says the first release is Claude Code only and asks to assume Windows later.

### 29. A live check on two real hosts (waits for the owner)

- **Why:** the stand-in `claude` has no messaging, status line or metrics, and one machine cannot show
  two platforms. The check uses the account and needs a second host, so it waits for the owner's word,
  as #326 did.

### 30. The message check and the relay

- **Why:** the key of #332 is per state folder, so per host. A tag from another host must not verify
  here, and the relay, which checked the sending host, is the right one to vouch on this host.
