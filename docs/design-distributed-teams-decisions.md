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
- Besides the issue, these fed the decisions: three early reads of the drafts by the second security
  seat; two designs written independently for comparison, one on A2A and one that had to avoid it; two
  fresh reviews of the second draft, one that attacked its security and one that checked it against
  the issue, the code and the specification; and a check of the third draft against every finding.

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
| E8 | The hub's listener runs under an OS user of its own, with a folder between it and the relay. | em | no (the risk is not accepted, so nothing waits) |
| E9 | The gate may need the relay's Ruby on every host that runs it, beside the system Ruby. | em | no (the owner may reverse it) |
| 1 | The protocol between hosts is A2A 1.0. No other protocol is proposed. | tl2 | no |
| 2 | The JSON-RPC binding, message-only agents: an immediate `Message` answer, no tasks, no streaming, no push notifications. | tl2 | no |
| 3 | A2A 1.0 only on the wire. The 0.3 format waits for the release that adds another harness. | tl2 | no |
| 4 | One private A2A extension, required: signed data on each message, and two methods for fetching and reporting. Agent Cards are not signed. | tl2 | **yes** (see 33) |
| 5 | A star: every message between hosts passes through one hub, the only host that listens. The other hosts only connect out. | tl2 | no |
| 6 | One process for each team on each host, the relay, in a tmux session that `up` starts and `down` stops. | tl2 | no |
| 7 | The relay's runtime is a Ruby from the host's package manager, standard library only. Not a compiled program. | tl2 | no |
| 8 | Mutual TLS 1.3 with a key pair for each host, the peer's own key pinned. No certificate authority, no shared secret. | tl2 | no |
| 9 | The authenticated unit is the host. A host speaks only for the roles placed on it. A key for each seat waits for #29. | tl2 | **yes** (risk accepted) |
| 10 | A private key lives on its host, outside the state folder and the repository, one for each team, bound to one team file. The team file holds each host's whole public key. | tl2 | no |
| 11 | One team file for all hosts, with a `hosts:` block, per-host values, and a required `host` for each role. The owner copies it. | tl2 | no |
| 12 | Hosts compare digests of the team file. A difference is shown, and does not by itself stop messages. | tl2 | no |
| 13 | Messages on one host stay Claude Code's own. Only a message for another host goes through the relay, sent with `say`. | tl2 | no |
| 14 | A message enters a seat through `say`'s existing delivery, labelled with the role and the host, with every further line marked. A cleaner way in is measured, not assumed. | tl2 | no |
| 15 | `accepted` means recorded and stored by the hub. The sender signs when a message expires, and is told what became of it by its own host's relay. | tl2 | no |
| 16 | Nothing but text for a seat, and bookkeeping for the hub, crosses the network. No remote start, stop or command. | tl2 | no |
| 17 | The owner's voice does not cross hosts at all in the first release. | tl2 | no |
| 18 | No host can put its own words under the `fabrikito` label on another host. A notice crosses as a code and fields, and a table says who may send which. | tl2 | no |
| 19 | Claude Code's own messaging between machines is not used, and seats are kept off it. | tl2 | no |
| 20 | The directory is the team file plus what hosts report to the hub. Only the hub has an address. | tl2 | no |
| 21 | The central log: the hub records each message before it stores it, every host ships its own log, records are chained and signed, and the hub's checkpoints are kept and checked by every host. | tl2 | no |
| 22 | The hub reads every message that crosses, and the log's bodies are not encrypted at rest. What is kept out of the log today stays out, and triage roles run on the hub. | tl2 | **yes** (risk accepted) |
| 23 | New records carry UTC times. A message is refused for its time only when it has expired or expires too far ahead. | tl2 | no |
| 24 | Usage for each seat comes from Claude Code's OpenTelemetry metrics, sent to the relay on the same host. | tl2 | no |
| 25 | The account's limit windows come from the status line data, with one warning to the manager. fabrikito never uses the stored login. | tl2 | no |
| 26 | A team file without `hosts:` is unchanged byte for byte, with two named exceptions. A `hosts:` block with one host is valid. | tl2 | no |
| 27 | Disks, logins, the gate, memory limits and notes stay per host. | tl2 | no |
| 28 | Windows, other providers, other harnesses and agents that are not fabrikito's are kept possible, and not built. | tl2 | no |
| 29 | Two measurements and a live check need real hosts, a person, or real sessions. | tl2 | **yes** (cost) |
| 30 | With the message check on, a relay delivery gets a tag from the receiving host's own key. | tl2 | no |
| 31 | Hard limits on what a peer can send and store, and on connections that have not proved a key. An outsider can still slow new connections. | tl2 | **yes** (risk accepted) |
| 32 | A faster way to revoke a key, pushed by the hub, is left out of the first release. | tl2 | no |
| 33 | A message is handed over with A2A's `SendMessage`. Fetching what waits, and reporting, are methods of fabrikito's own extension. | tl2 | **yes** (is this within "A2A"?) |
| 34 | The design assumes one person's Claude account on that person's own hosts. | tl2 | **yes** (the account's terms are the owner's to read) |
| 35 | Everything a host acts on is an object signed by the host that made it, in one form. | tl2 | no |
| 36 | One role, `em`, reads the log and gets the warnings. A team with several managers gives those to one. | tl2 | **yes** (the issue asks for more) |
| 37 | A lost hub is set up anew, and every host sends its records again. | tl2 | no |
| 38 | Thirty-one issues, each for one seat and one pull request, in two lines of work that join. | tl2 | no |

## The entries

### E1 to E5. How the work is run (em)

Decided by the engineering manager when the issue was assigned, under the owner's delegation of the
design calls. They are recorded here because the brief asks for every significant decision in one
place. The options the manager weighed are not recorded here. The checkpoints are Thursday noon,
Friday noon and Friday night, with the design due before Saturday morning.

### E6. The relay's runtime must be supported (em)

- **What:** the relay, which speaks TLS on a network, must not run on the macOS system Ruby 2.6. A
  team that uses hosts needs a supported runtime on each of them. The launcher keeps the system Ruby
  for now.
- **Options:** (a) the system Ruby, which the first draft had; (b) a supported runtime.
- **Why (b):** raised in the security seat's first read. That Ruby reached its end of life in 2022,
  its TLS library changes only with macOS, and Apple has said that future versions of macOS will not
  include scripting runtimes.
- **Who:** the engineering manager, under the owner's delegation, on 2026-12-10. It is in the owner's
  review, and the owner may reverse it. Which runtime is decision 7.

### E7. Trust is taken away at once and added by a person (em)

- **What:** when a team file changes, a relay applies what removes trust at once, and what adds trust
  only at `up` or `fabrikito host reload`.
- **Options:** (a) the relay applies every change when the file changes, which the first draft had;
  (b) every change waits for `up`; (c) removals at once, additions at a human step.
- **Why (c):** with (a), any process on a host that can edit the file adds a key and has it accepted a
  moment later, where today a team-file change acts only at `up`. With (b), a lost host stays trusted
  until someone restarts things. Failing toward less trust is safe.
- **What the design adds to it:** the trust in force is a file that only `up` and `reload` add to,
  and that the relay itself takes entries out of. A relay compares it with the team file when it
  starts, so a restart neither adds a host nor brings one back. A team file that does not validate
  closes the relay instead of leaving the older trust in place. From the security review of the second
  draft and the check of the third. `host reload` and `up` are guards against accidents until #29: a
  process of the owner's user that sets out to run one can.
- **Who:** proposed by the security seat's first read, decided by the engineering manager on
  2026-12-10. The owner may reverse it.

### E8. The listener has an OS user of its own (em)

- **What:** the hub's network listener runs under an OS user of its own, with a spool folder that the
  hub's relay reads. Creating that user is a documented step of setting up the hub, and `check`
  verifies it.
- **Options:** (a) one process as the owner's user, and accept that a flaw in the network code reaches
  everything on the hub; (b) a user of its own for the listener; (c) two processes, with the second
  user optional and a warning without it, which the design's author first proposed.
- **Why (b):** the star puts the one network parser on the host the team trusts most. A flaw in it
  then reaches the listener's account and not the owner's. It does not have to wait for #29, since the
  listener runs no `claude`.
- **What the design adds to it:** the listener has a key of its own, so that it cannot sign as the
  hub, and everything a host acts on is signed by the host that made it (decision 35), so a listener
  that is taken over can read and stop messages and change none. The spool is two folders, each with
  one writer, so that such a listener cannot plant a link where the owner's relay writes. The `sudo`
  rule that starts it has a fixed form that `check` verifies. Both from the security seat's third
  read.
- **Who:** raised in the security seat's second read, decided by the engineering manager on
  2026-12-10. The risk is not accepted, so nothing waits for the owner.

### E9. The gate may need the relay's Ruby on every host that runs it (em)

- **What:** from the issue that brings the relay's first code (F1), the gate may require Ruby 3.2 or
  newer with OpenSSL 3 or newer, from the package manager, on every host that runs the gate. The
  launcher keeps running on the system Ruby beside it. The issue says so, and `check` names a missing
  one.
- **Options:** (a) the gate stays on the system Ruby, and the relay's files are checked in the Linux CI
  job alone; (b) the gate skips the relay's files and their e2e area on a host without that Ruby, and
  a pull request is reviewed on such a run; (c) that Ruby is needed wherever the gate is run for
  these issues, and a run that skipped the area is not one to review on.
- **Why (c):** with (a) or (b), a reviewer's gate on macOS passes without running any of the code that
  listens on a network. E6 makes that Ruby a need of every host of a team with hosts. This makes it a
  need of every host that gates the work too. It is a decision and not a detail of one issue,
  because it changes what the gate is and because installing the package is the owner's step.
- **Who:** raised in the tech lead's design review, decided by the engineering manager, under the
  owner's delegation, on 2026-12-10. It is in the owner's review, and the owner may reverse it.

### 1. The protocol between hosts is A2A 1.0

- **Options:** (a) A2A 1.0, the issue's assumption; (b) SSH, with each host running a restricted
  command on a hub; (c) a message broker on one host (NATS, MQTT); (d) a protocol of fabrikito's own
  over HTTPS; (e) Claude Code's own messaging between machines; (f) MCP between hosts.
- **Why (a):**
  - It is the owner's stated protocol, and it fits. A2A 1.0 lets an agent answer `SendMessage` with a
    plain message and implement nothing else, and gives a way to add what is missing.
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
  presence, usage and audit records. Decisions 4, 20, 21 and 33 cover them.
- **Waits for the owner:** no. The design keeps the protocol the owner named. Decision 33 puts one
  part of how it is used to the owner.

### 2. JSON-RPC, message-only agents

- **Options:** (a) answer `SendMessage` with a `Message` at once, a reply being a new `SendMessage`;
  (b) create a task for each message and have the sender poll it; (c) tasks with push notifications.
- **Why (a):** a seat's message has no result that comes back on a task. A task answer makes a blocking
  caller wait until the task ends, and the server cannot change that. (a) needs no task store, is valid
  1.0, and is what the A2A project's guide calls a message-only agent. JSON-RPC is the one standard
  binding the Ruby standard library can serve.
- **The strongest argument against:** a generic A2A client expects the answer on its own task. A seat
  can add tasks for such callers later without changing what the team's relays send.

### 3. A2A 1.0 only

- **Options:** (a) 1.0 only; (b) 1.0 and 0.3.
- **Why (a):** every relay is fabrikito's own, so one version is enough. The one harness that speaks
  A2A natively most likely speaks 0.3, which matters when another harness joins, not before.

### 4. One private extension, required, and no signed cards

- **Options for what A2A lacks:** (a) a private extension: signed data in each message's `metadata`,
  and two methods of its own for fetching and reporting; (b) separate HTTP routes beside A2A for the
  bookkeeping, which the first draft had; (c) wait for the fields proposed upstream.
- **Why (a):** it is the mechanism the specification gives for data on a message, and the project's
  guide says an extension may add methods. So everything between hosts is JSON-RPC on one listener
  with one parser, which is less to get wrong than (b). (c) is in no release.
- **Required:** a card declares the extension as required, because a message without it has no
  sender. The cost: a generic A2A client, the project's test kit among them, cannot send to a seat
  unless it can name the extension and sign. The live check records how far such tools get.
- **Options for cards:** (a) unsigned, served only inside a pinned connection; (b) signed with JWS.
- **Why (a):** signing is optional, and two official SDKs produce different bytes for the same card.
  The card's text comes from the hub's own team file, and no model reads it.

### 5. A star, with one hub that listens

- **Options:** (a) relays talk to each other directly and one host only keeps the directory, the log
  and usage, which the first draft had; (b) every message passes through the hub, and the other hosts
  only connect out; (c) no hub at all.
- **Why (b):**
  - One listener, not one for each host. The listener is the riskiest new code, and the first security
    read listed what it takes to harden one. In a star that is done once, and no other host opens a
    port.
  - One door: a host taken out of the hub's team file is cut off at that moment.
  - The hub records a message before it stores it, so the record of messages between hosts is complete
    by construction, and each seat's messages have one order.
  - The independent design that had to avoid A2A arrived at the same shape.
- **The strongest argument against, and what answers it:**
  - While the hub is down, no message crosses between hosts. Each relay keeps what its seats send, and
    seats of one host keep talking. The hub is also where the engineering manager runs, so a team with
    its hub down is without its manager in any case.
  - The hub reads every message, and its network code sits on the most trusted host. It cannot forge a
    message (decision 35), and the listener has a user of its own (E8).
- **Changed on 2026-12-10** from (a) to (b), after the first security read and the two comparison
  designs. The independent A2A design had chosen (a), because a hub does not complete the log for
  messages between seats of one host. That stays true, and decision 21 covers those.

### 6. A relay for each team on each host, in a tmux session

- **Options:** (a) a tmux session `<prefix>-relay` on the team's server, as the memory watcher is to
  run; (b) a detached process with a pid record, as the planned tmux-server watcher runs; (c) a launchd
  or systemd unit; (d) no process, with SSH doing the delivery.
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
  The design keeps the parser strict and small, behind the handshake, under a user of its own.

### 8. Mutual TLS 1.3 with pinned keys

- **Options:** (a) a self-signed key pair for each host, its public key in the team file; (b) a team
  certificate authority; (c) bearer tokens over TLS; (d) rely on the network (WireGuard, Tailscale
  identity); (e) SSH keys.
- **Why (a):** the team file already is what every host trusts, so a key there needs no authority to
  run and no secret to hand out or renew. Removing a line revokes a host. (b) adds a root key to
  protect. (c) puts a secret somewhere for each host. (d) holds only on a VPN that gives identity, and
  the issue also names a LAN and a VPC.
- **From the first security read:** only the key of the certificate the peer proved it holds counts,
  never one further up its chain; it is checked again after the handshake; sessions are not resumed;
  and TLS 1.3 only, which also keeps the client's certificate out of the clear.

### 9. The host is the authenticated unit (waits for the owner)

- **Options:** (a) a key for each host; (b) a key for each seat; (c) one secret for the team.
- **Why (a):** every seat of a host runs as one OS user, so a seat's key would be readable by every
  other seat there and would prove nothing a host key does not. (c) cannot tell hosts apart, and
  cannot remove one.
- **The risk this accepts:** a role's name on a message proves only which host said it. Whoever
  controls a host can speak as each role placed on it. The owner accepted the same limit for one host
  on 2026-11-11 ("a guard is enough", with #29 as the boundary). This extends it to several hosts, so
  it is put to the owner again.

### 10. Where keys live, and what the team file holds

- **Options for the private key:** (a) a per-user folder outside the state folder and the repository,
  one for each team; (b) the state folder; (c) the team file's folder.
- **Why (a):** the state folder's path is itself a per-host value, it can be on a removable volume, and
  another team's observer may read parts of it. The key folder records the team's name and the team
  file's real path, so a test copy of the file cannot use it. It gets the run lock folder's checks, and
  it is kept out of Time Machine.
- **Options for the team file:** (a) each host's whole public key; (b) a hash of it, which the second
  draft had.
- **Why (a):** a signature is checked with a key, not with its hash, and in a star a host never meets
  another host's certificate. With the key in the file, any host checks any other host's signature
  from its own team file and nothing else. Found by the review of the second draft.

### 11. One team file for all hosts

- **Options:** (a) one file with a `hosts:` block and per-host values; (b) a file for each host plus a
  shared part; (c) the hub hands the file to the others.
- **Why (a):** one file to review and to compare. (c) would let whoever controls the hub rewrite every
  host's rules. `host` is required for each role, because a default would start a seat on the wrong
  machine without a word. The relay's numbers are in a block of their own, `relay:`, because every key
  under `hosts:` is a host's id. The role id `relay` is reserved in every team file, as `watch` was.

### 12. Digests show a file that differs

- **Options:** (a) show the difference and let each relay's own checks decide each message; (b) refuse
  every message from a host whose digest differs.
- **Why (a):** (b) stops the whole team each time the file is being copied round. What must hold for a
  message (the peer's key, the sender's host, the receiver) each reader checks against the trust it
  has in force.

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
- **The label** is `[from <role>@<host>]`, from the first security read: it says exactly what was
  proved, the host.
- **Every further line is marked.** Options: (a) a check that refuses a text with a label in it; (b)
  the relay starts each further line with `| `, and a text that `say` would change is refused. Why
  (b): the security review of the second draft got a label past the kind of check (a) is, with a
  control character that `say` then removes. (b) needs no list of spellings. (a) stays as a guard
  against accidents. What may be typed is one definition that `say` and the relay both load: no
  character `say` removes, no line or paragraph separator, and not the closing tag of Claude Code's
  wrapper for pasted text, until that is measured.

### 15. What `accepted` means, and when a message expires

- **Options:** (a) the hub answers once the message is recorded and stored, and delivery follows; (b)
  hold the answer until the seat has the message.
- **Why (a):** a seat can be at a dialog for an hour, and A2A callers do not wait that long.
- **Expiry.** Options: (a) the hub keeps the clock for giving up, which the second draft had; (b) the
  sender signs the time a message expires, and each of the three parties stops at it. Why (b): with
  (a) a message could be typed after its sender was told it was given up, and a hub could hold one and
  pass it on weeks later. Found by the security review of the second draft.
- **Who tells the sender:** its own host's relay, from outcomes that the receiving host signed. So it
  hears even when the other host is gone, and the hub cannot report a delivery that did not happen.
  Once when a message still waits (5 minutes), once when it has expired (1 hour). The times are
  judgements.

### 16. Only text and bookkeeping cross the network

- **Options:** (a) no remote control; (b) `up`, `down` and `status` of another host through the relay.
- **Why (a):** a route that starts a process is a route an attacker wants. With (a) the most a host can
  do to another is what a teammate's message can do.

### 17. The owner's voice does not cross hosts

- **Options:** (a) never across hosts; (b) from one "console" host the team file marks, with a flag
  and a terminal, which the second draft had; (c) from any host; (d) with a key of the owner's own,
  whose passphrase is typed for each message.
- **Why (a):** the security review of the second draft showed that with (b) the hub and the receiver
  can check only which host sent the message, so one seat on the console host, talked round, speaks as
  the owner everywhere. (a) costs little: the owner runs `say` on the seat's own host, for example
  over SSH, which is the owner's voice as it works today. (d) is the form that would hold, and it is
  left for later.
- **Changed on 2026-12-10** from (b) to (a).

### 18. No words of another host under the `fabrikito` label

- **Options:** (a) notices cross as text, which the first draft had; (b) a notice crosses as a code and
  a few fields, and the receiving relay writes the line.
- **Why (b):** from the first security read. A seat takes a `[from fabrikito]` line as the launcher's.
  With (a), every host could put its own words under that label on every other host.
- **A table** says which host may send each code and which role may get it, from the security review
  of the second draft: without it any host could send any notice to any seat. The first code, the
  usage warning, goes from the hub to `em` only. A sender's own relay writes the notices about its
  messages, so those never cross.

### 19. Not Claude Code's messaging between machines

- **Options:** (a) use it; (b) leave seats free to use it beside the relay; (c) keep seats off it.
- **Why (c):** see decision 1, option (e). With (b), a message would cross outside the log and outside
  every check. The generated settings turn off connecting to Remote Control at startup and make Claude
  Code ask before a message leaves the machine.

### 20. The directory

- **Options:** (a) the team file says where each seat runs, and the hub adds what each host reports;
  (b) hosts register their own addresses and places with the hub.
- **Why (a):** what is decided stays in the file the owner controls, and a host cannot claim a place.
  Only the hub has an address, since every seat is reached through it.
- **Two smaller calls.** `up` refuses to start a seat that the directory shows running on another
  host, and `up --here` overrides it and is recorded: a wrong directory must not block a start for
  good. And a relay asks Claude Code every ten minutes whether it is signed in, so that a host with an
  expired login shows at the hub. The other option for each was to leave it out.

### 21. The central log

- **Options:** (a) the hub records each message between hosts before it stores it, and every host also
  ships its own log; (b) only what each host reports; (c) one new structured log replaces
  `messages.log`.
- **Why (a):** the hub's record makes the log of messages between hosts complete without trusting any
  host's report, and shipping covers messages between seats of one host, changes no writer, and loses
  nothing while the hub is down.
- **Integrity, from the security reads:** it belongs in the log's structure, not in how a line
  displays. Each host numbers, chains and signs its records. The order in which things reached the hub
  is inside the hub's own chain. Checkpoints are a chain of signed objects, and every host checks its
  own entry in each, keeps them, and writes into its own chain which one it holds, so a hub that
  rewrites its copy or shows two histories is found out. `log verify` says when it was run without
  another host's copy. Retired keys stay listed so that old signatures can be checked. One definition
  of escaping holds for every writer.
- **Who reads it:** the role `em`, on the hub. An observer of this team (a role of another team) keeps
  reading this host's own log, as today, and does not get the hub's. The other option was to give
  observers the central log, which would hand another team every host's messages.

### 22. What the hub can read (waits for the owner)

- **Options:** (a) the hub handles messages in the clear and keeps the log in owner-only files; (b)
  encrypt each message for the receiving host, and each logged body for an auditor's key.
- **Why (a) for now:** today's log is a plain file with the same guard, the hub must read a message
  to record it, and (b) needs keys that the hub does not hold, which is a design of its own.
- **The risk this accepts:** whoever controls the hub's user reads every message between hosts and
  every logged message of the team, and the listener's user sees each message as it passes.
- **What limits it:** a body that the log keeps out is not recorded, and every triage role must run on
  the hub (`check` refuses otherwise), so such a body never rests on a third host. From the security
  seat's second read.

### 23. Times

- **Options:** (a) refuse a message whose time looks wrong; (b) refuse only a message that has expired,
  or that expires more than a day ahead.
- **Why (b):** two hosts' clocks differ, and refusing a late message would refuse real ones, the
  reason #311 gives for tags. The expiry is what bounds how long a relay must remember the messages
  it has seen, so that an old one cannot be passed on twice.

### 24 and 25. Usage

- **Options for each seat:** (a) OpenTelemetry metrics; (b) parsing transcript files; (c) the status
  line's cost field.
- **Why (a):** documented, on every provider, tagged for each seat. (b) is an internal format that
  changes between versions. Every variable is set explicitly and in two places, from the first
  security read, so that the owner's own settings cannot send a seat's figures elsewhere. The relay
  takes the metrics on the loopback interface, the one place where it listens, with a token and
  limits.
- **Options for the account's limits:** (a) the status line data; (b) a plugin script; (c) calling
  Anthropic with the stored login.
- **Why (a):** it is documented, and it needs nothing that was never run here. (c) is what the
  documentation names as a cause of being logged out. One warning goes to the manager when a window
  passes 80 percent.

### 26. One host

- **Options:** (a) a team without `hosts:` is unchanged byte for byte; (b) every team gets the new
  parts.
- **Why (a):** the house rule for a new feature (#332 to #334 carry the same criterion). Two things
  fall outside it and are named: the role id `relay` is reserved, and a team beside one that has a
  relay gets denies for that neighbour's new folders.

### 27. What stays per host

- **Options:** (a) each of these stays on its host; (b) share or copy them between hosts.
- **Why (a):** each is right for one machine (the run lock protects a machine's load), or would need a
  design of its own to move.

### 28. Kept possible, not built

- **Options:** (a) build only for Claude Code on macOS and Linux, and keep the rest possible; (b)
  build for another platform or harness now.
- **Why (a):** the issue says the first release is Claude Code only and asks to assume Windows later.
  The star helps: a host that is not the hub needs no open port.

### 29. Measurements and a live check (waits for the owner)

- **What:** issue A needs a second host on the network, a person at the Mac's screen and an
  administrator on the hub, and no Claude Code session. Issue S and the live check of issue U run real
  sessions, which uses the account.
- **Options:** (a) measure before building, and check live at the end; (b) build on the documentation
  alone.
- **Why (a):** the stand-in `claude` has no messaging, status line or metrics, and one machine cannot
  show two platforms, a real network, a second OS user, or what macOS does to a process that listens.
  The cost, the second host and the people are the owner's to grant, as for #326.

### 30. The message check and the relay

- **Options:** (a) the relay tags its delivery with the receiving host's key; (b) one key for the
  whole team on every host.
- **Why (a):** the key of #332 is per state folder, so per host. A tag from another host must not
  verify here, and the relay, which checked the sending host's signature, is the right one to vouch on
  this host. (b) would put one secret on every host.

### 31. Hard limits

- **What:** 64 KiB for a text and 512 KiB for a request; 30 messages a minute for a sender and 120 for
  a host; at most 200 messages and 4 MiB waiting for a seat, and 1000 and 16 MiB for a host; 16
  connections that have not proved a key, 2 from one address; 3 for a host that has.
- **Options:** (a) limits that refuse; (b) none; (c) limits that drop the oldest.
- **Why (a):** from the security reads. Without them one host fills another's disk. A full queue
  refuses with "try again later" and never drops. The numbers are judgements.
- **The risk this accepts:** a machine on the network that is no team host can use up the listener's
  room for peers that have not proved a key, and so slow down a host that is trying to connect. Hosts
  that are connected stay connected. A firewall that lets only the team's hosts reach the port is what
  prevents it, and that is outside fabrikito.

### 32. No pushed revocation yet

- **Options:** (a) a host is revoked by taking it out of the team file, on the hub first; (b) the hub
  also pushes a signed notice that makes every relay refuse a key at once.
- **Why (a):** in a star, taking a host out of the hub's file already cuts it off from the team at that
  moment. (b) would close the time until the other hosts' files are updated, in which they still accept
  that host's signature on a message, but only the hub can pass them one. And (b) would let a hub that
  was taken over cut hosts off.

### 33. How far A2A carries a message (waits for the owner)

- **What:** a relay hands a message to the hub with A2A's `SendMessage`. The receiving host then
  fetches it with a method of fabrikito's own extension, and reports with another.
- **Options:** (a) the two methods of the extension; (b) the hub calls each host with `SendMessage`,
  so that both legs are A2A, and every host listens; (c) A2A's push notifications.
- **Why (a):** A2A has no way to hold a message for a receiver that is away, or to let a receiver come
  and get it. (b) is the first draft's shape, with a listener on every host. (c) needs every host to
  listen too, and the specification advises a sender to refuse the private addresses a team's hosts
  have.
- **Why it waits:** the issue names A2A as the protocol, and says another needs the owner's approval.
  This is A2A's own extension mechanism, not another protocol, but half of a message's way is not an
  A2A operation. The owner should see that and say whether it is what was meant.

### 34. One account on several hosts (waits for the owner)

- **What:** the issue says the whole team uses one Claude account at first. The design assumes that
  it is one person's account, signed in by that person on each of their own hosts.
- **Why it waits:** whether an account may be used that way is in the account's terms, which are the
  owner's to read. The design does nothing with the account's login.

### 35. Everything a host acts on is signed by the host that made it

- **Options:** (a) trust the connection: what arrives from the hub is what was sent; (b) sign each
  message, each outcome, each report, the directory and each checkpoint, by the host that made it, in
  one form, and have each reader check it against its own team file.
- **Why (b):** in a star the hub carries everything, and with E8 the listener does too. With (a),
  either could change a message, report a delivery that did not happen, or alter a notice. With (b)
  they carry and cannot change. The form is one for all: the signer makes the bytes once, and readers
  check the signature over the bytes as they are, so nothing is ever put into a canonical form.
- **In each object:** the host that signed it and which of its keys, so a reader knows which key to
  check with before it reads anything else. A message also carries a count for its pair of seats, so
  that a receiver sees when one went missing on the way. The other option was to prevent that, by
  holding later messages back, which would let one lost message stop a seat's traffic.
- **Where it came from:** the security seat's second read (what the hub could alter without a
  signature showing it) and the review of the second draft (the signed fields differed between
  sections).

### 36. One manager reads the log

- **Options:** (a) the role `em` alone, as today; (b) a list of roles in the team file.
- **Why (a):** `em` is a fixed id in today's code for reading the log, and the rule for triage roles
  is being widened separately (#492). The issue speaks of a group of managers: a team with several
  gives the log and the warnings to one of them, and the rest is a change of its own.
- **Why it waits:** the issue asks for "the same engineering manager, or group of engineering
  managers". Several managers can run on the hub and message every seat. Reading the log and getting
  the warnings is what only one of them has. The owner should see that this part is not met.

### 37. A lost hub

- **Options:** (a) each relay keeps the records it sent, and a new hub gets them again; (b) the hub's
  log is backed up and restored; (c) a second hub that takes over.
- **Why (a):** a new hub has new keys in any case, since the old key folder is kept out of backups on
  purpose. With (a) the other hosts' chains survive whole and still match the checkpoints they kept.
  What was only on the lost disk is gone: the hub's own chain, and its own seats' records if its state
  folder was there. (b) is the owner's own step for those and is in the docs. (c) is out of scope.
  Found by the review of the second draft, which had no path for this.

### 38. Thirty-one issues

- **Options:** (a) fourteen issues, which the second draft had; (b) twenty-two, which the third had;
  (c) thirty-one, in two lines of work that do not touch each other's files until they join.
- **Why (c):** the review of the second draft found four of the fourteen too large for one pull
  request, some orders that did not hold, and parts of the design that no issue built. The check of
  the third draft found the same of some of the twenty-two, and two that were to run side by side on
  one file. A check of the plan itself then found issues that needed a second OS user to test, and
  cut two more. In (c) the relay's code is built and tested by itself, in new files, while the
  launcher's changes go on beside it. No issue but A, W and Y needs a person, a second machine or a
  second OS user: the others hold the form with stand-ins, and Y checks the real thing.
