# Messaging

How seats talk to each other and to the owner: `SendMessage`, which messages Claude Code holds, `say`, the kickoff, the message log and tagged messages.

## How seats talk

Seats message each other with Claude Code's
[cross-session messaging](https://code.claude.com/docs/en/cross-session-messaging): `SendMessage` to a
session name, and `ListAgents` to see which sessions are up. `up` starts every seat with `-n <session>`,
so the names are the roster's session column, and the shared prompt (`roles/common.md`) tells seats to
use them. A message arrives between tool calls without interrupting a running tool. It cannot answer a
permission prompt or change settings, and bursts and loops are throttled. A seat waiting on another can
ask for one notice when that seat next goes idle (`notify_when_idle`) instead of polling it.

Session names are not authenticated: a sender's name is a claim, not an identity. Claude Code's own
held-message notice shows the sender as a verified process id and the name it claims ("peer claims
name"). Every Claude session on the machine, other teams' seats included, can message a seat, and any
local process can start a session under a seat's name. A delivered message carries the sender's address
in `from` and its session name in `from-name`. The prompt tells seats to act only on a `from-name` that
exactly matches a roster name, and to report any other sender, or two sessions sharing a roster name, to
the EM (with `say` when two sessions share a roster name, since neither can be trusted with a message).
That guards against mistakes, not impersonation, which is the same limit as for `say` and the pane (see
[Safety](safety.md)).

## Which messages are held

The launcher sets no `crossSessionInbound`, so unless one of your settings files sets it (below), Claude Code
decides per message from the two sessions' permission modes. `bypassPermissions` is one class, and every other mode (`auto`, `acceptEdits`,
`dontAsk`, `default`) is the other. Plan mode counts with `bypassPermissions` only in a session that has
bypass available: a seat with a `permission_mode` other than `bypassPermissions` has bypass switched off
by its generated settings, so its plan mode is in the second class, and `check` classes a plan mode set
in `args` with the first only when `args` also has `--allow-dangerously-skip-permissions`. `check` cannot
see a seat that inherits its mode from settings files, and says so.

| From, to | What happens |
|---|---|
| Seat to seat, both in one class (one `permission_mode` for every seat) | Delivered. |
| Seat to seat, different classes (a role with its own `permission_mode`) | Held. An approval dialog opens in the receiver's pane, and if nobody answers it the message is dropped after `dialogExpiry` (5 minutes by default). In an unattended team, that means it is lost. `check` warns when the seats fall into both classes, naming the roles in each. |
| The owner's own Claude session to a seat | The same rule: delivered when both are in one class, held otherwise. |
| Any other Claude session on the machine to a seat | The same rule. |
| The owner typing into an attached seat, or `say` | Not a cross-session message, so it is never held. |

The sender gets a notice when a message is held, refused or expires. The prompt tells a seat never to
resend the content with `say`: a refusal is the receiver's decision, and a hold waits for a human in
that pane. While a message to a seat is held, the sender does not use `say` to that seat at all, because
its pane is showing the approval dialog; it waits for the notice that the message was delivered or
expired. A refused or expired message is reported to the EM with `SendMessage`, or with `say em` if the
EM was the receiver or the report was refused or expired too, and never with `say em` while a hold to
the EM is pending. `say` is the seats' fallback only for a running seat that `ListAgents` does not show.

To change the default, set `crossSessionInbound` to `accept`, `hold` or `refuse`. It is read from managed
settings, then the `--settings` file, then user settings, and the first value found applies. A project or
local `hold` or `refuse` applies over that value when it is stricter (`accept`, then `hold`, then `refuse`),
and also when none of those three sets a value. A project or local `accept` never applies. A value Claude
Code does not recognize holds messages while it is in a user, project, local or `--settings` file, unless a
`refuse` applies, and one in managed settings counts as `refuse`. `accept` in user settings delivers every
message to every session you run, from any local session, so think twice before using it with bypass seats.
The team file has no key for it, and the `--settings` file the launcher writes sets none. `dialogExpiry`
(`60s`, `5m`, `10m` or `never`) can be set only in user or managed settings.

`check` reads `crossSessionInbound` for each seat ([#826](../../../issues/826)), from the files as they are
when it runs:
- managed settings: `managed-settings.json` and the `managed-settings.d` folder beside it, in
  `/Library/Application Support/ClaudeCode` on macOS or `/etc/claude-code` on Linux;
- user settings: `settings.json` in the config folder the seats use (`CLAUDE_CONFIG_DIR`, or `~/.claude`);
- the seat's own `.claude/settings.json` and `.claude/settings.local.json`. These differ from seat to seat,
  and with the branch checked out in a seat's worktree.

It does not read server-managed settings or a macOS configuration profile. Where one of those delivers
policy, it decides in place of the managed files, and `check` can then be wrong. Its output says so beside every
line about held messages; with no such line (every seat in one class and no value in any file it reads), it
says nothing about the setting.
`--setting-sources` would change which files Claude Code reads, and `check` refuses it in
`sessions.claude.args`, but a wrapper that adds it is not seen.

For a seat with a value in force, `check` prints one line in place of the held-message warning:
- `accept`: messages to the seat are never held. Every local Claude session's messages reach it, other teams'
  and background sessions included, so the prompt's rule on `from-name` is the only filter left.
- `hold` or `refuse`: messages to the seat are held, or refused, whatever the modes.
- An unrecognized value: messages are held (refused, for a value in managed settings), naming the file.
- A file `check` cannot read (no permission, not valid JSON, not a plain file): it could not tell. It never
  reports the default then.

It prints the value and the file it came from, nothing else of a settings file. Seats with no value in force
get the warning above, for the messages they would hold. The e2e covers user, project and local settings,
not managed settings, which a test cannot write.

## `say`

`say` is how the owner and scripts reach a seat, and the seats' fallback for a seat that `SendMessage`
cannot reach. It types a message into the seat's tmux pane by bracketed paste, then presses Enter. It
types only when the bottom of the seat's screen is Claude Code's input box, empty or showing only one
dim line (a hint or a suggested prompt), and presses Enter only when the box then holds just the
message. The `[from <role>]` label goes in as a paste of its own, before the message
([#150](../../../issues/150)). Claude Code hands a long paste, one it shows as `[Pasted text #N]`, to the
seat inside `<pasted_content>` tags, and seats doubted a label inside them. A paste as short as the
label stays plain text, outside the tags. `say` pastes the message only once the box holds just the
label, so a message never goes in without it. Anything else fails closed, with a reason:

- a seat that is down, or not running claude (the text would run as a shell command);
- any dialog, prompt or menu, known or not, the held-message approval dialog included ("screen not
  recognised as ready"), where the Enter would pick an answer;
- an input box that already holds text (someone typing, or an earlier message that was not sent): see
  "A box that holds text" below for the back-off, the notice in `status` and `flush`;
- a pane in copy mode (someone scrolling);
- Claude Code's diff panel notice ("Resize your terminal to at least 110 columns to show the diff
  panel") in a pane of 13 rows or fewer, where it pushes the end of the input box off the screen.
  `say` grows such a pane and checks again (below), so this shows only if that fails. With 16 rows
  or more the notice is harmless (at 14 or 15 only a one-line message fits). Widen the pane to 110
  columns, give it 16 rows or more, or close the diff panel in the seat;
- a screen tmux cannot read;
- another `say` typing into the same seat that has not finished within 20 seconds, which covers the
  longest a `say` can take, a late label's wait included (below). One `say` at a time types into a seat (an `flock` on `.state/<team>/say/<role>.lock`, released when that `say` exits,
  however it ends), so two messages never mix in one box. Anything other than a plain file at that
  path (a FIFO, a symlink) is refused at once: remove it.

Attach to the seat, deal with it, and send again. After the paste, `say` sends Enter only when the box
holds the message and nothing else: the whole message (whitespace aside, since the box wraps it), its
label and one placeholder, or the end of a message taller than the box (below). If it does not, if
the box does not hold just the label after the label's paste (then the message is not pasted at all),
or if the message's paste fails after its label's, no Enter is sent and
the text stays in the box, where it goes out with the next Enter; `say` says so, and says why: the
screen no longer ends with the box, dim text was drawn next to the message, the box shows fewer rows
than it can and not just the message (as when someone typed after it), too little of the message's
end is visible (under 40 characters, as with short last lines in a narrow pane), or the box does not
end with the message. A label can reach the box late, on a loaded machine: while the box is still empty
after the label's paste, `say` looks again every half second, for 5 to 6 seconds from the paste, and
goes on as soon as the box holds just the label ([#211](../../../issues/211)). If the box is still empty
then, `say` refuses and sends no key to clear it; a label that comes in after that is one `flush` submits
(below), as long as no other `say` or `flush` reaches that seat before the label is drawn (either one
finds the box empty and drops the record of the paste).

**A box that holds text ([#212](../../../issues/212)).** A box that is not empty blocks every later
message to that seat, and senders used to retry in a loop. Now:

- the refusal is also written to `.state/<team>/say-refusals.log`, one line of time, sender, receiver
  and class (`box-text`, or `box-text-repeat` below), with no message and no hash;
- the same text from the same sender to the same seat, refused for its box and sent again within 300
  seconds while the box still holds text, is refused as a repeat, with a message that says to stop
  resending it and not to loop. Only a refusal for a box that holds text counts: a dialog, copy mode,
  a shell or a busy seat do not, and a different text is refused for the box as before. The window is
  kept per text (the last eight refused texts of each seat), so another sender's refusal in between, or
  alternating two texts, does not hide a repeat. A message to or from `sec` is never hashed, so it is
  refused for the box each time and not as a repeat. The `FABRIKITO_SAY_RESEND_WINDOW` environment variable
  changes the 300 seconds (a value that is not a whole number means the default);
- `status` prints one `NOTICE <role>` line for a seat once three sends to it were refused for its box
  (`FABRIKITO_SAY_NOTICE_COUNT`), however
  many more are refused. It says when the last refusal was: only a later `say` clears it, and `status`
  does not read the pane. Nothing is typed into any seat by it;
- the records of that seat (what `say` keeps for the two points above, mode 600 files in
  `.state/<team>/say/`, the hash of the text among them) are removed the moment its box is seen empty,
  or a delivery or a `flush` succeeds, so the resend after the remedy is not held back for the rest of
  the window.

Recovery for text `say` itself left in a box (a label, or the start of a message whose paste did not
finish) is `./fabrikito flush <role>`. It deletes nothing and sends no key but one Enter, so the
fragment goes to the seat as a turn and the sender is told to resend: `say` writes what it is about to
paste into `.state/<team>/say/paste-<role>` and removes it after the Enter, so a crash or a partial
paste leaves it. `flush` submits only when the box, with white space left out, is a non-empty start of
that record, or the record's label and one `[Pasted text #N]` placeholder. A message to or from `sec`
keeps only its label in the record (no body of it is kept, [#227](../../../issues/227)), so only a
label left alone is matched there. Anything else is refused and left as it is: text someone typed is
never cleared or submitted. `flush` runs the same pane checks as `say` (a seat at a shell or a dialog is
refused), reads the box again right before the Enter and refuses if it changed, and sends one Enter, with
no retry. It writes one line to `messages.log` from the caller, with the status `FLUSHED`, `NOT-FLUSHED`
or `FLUSH-NOTHING` and the fixed message `[flush]`, never the box's text. Nothing here lets a seat edit
another seat's box by hand; the owner can still attach and clear text they find.

**Short panes ([#84](../../../issues/84)).** A seat's pane takes the size of the iTerm pane attached to
it, and the team view makes them small: 89x13 with ten seats on a 77-row display, about 10 rows with
twelve. Under 110 columns a seat whose diff panel is open draws the notice above its box, which at 13
rows or fewer pushes the box off the screen; under 12 rows a paste grows the box past the bottom, and
even a multi-line paste collapses to a placeholder (all measured on 2.1.316). Most messages still fit,
so `say` runs its checks at the pane's own size. Only when one refuses (before the paste, or after it,
with the text already in the box) in a window under 110 columns or under 12 rows does `say` grow the
window to 220x50 (the size seats run at detached, where the checks above were measured and verified
live), run that check again there, and go on only if it passes; then it puts back exactly the size and
the window's `window-size` option it found. A window is grown at most once per message, and a window of
110x12 or more is never resized. So the view flashes only for a `say` that would otherwise be refused:
while the window is grown, the seat's pane shows a clipped part of the bigger window and Claude Code
redraws twice, for about a second. The window is put back however `say` ends, except SIGKILL: a `say`
stopped by HUP, INT or TERM puts it back and writes its record ([below](#the-message-log), #147). A `say`
killed by SIGKILL can leave the window at 220x50 with `window-size` set to `manual`, and
`tmux set-option -w -u -t '=<session>:' window-size` puts it back to following the iTerm pane.
A message taller than the box (up to 800 characters and 3 lines, not counting its label; a longer
paste shows as a `[Pasted text #N]` placeholder) scrolls it, so only the message's end is visible. `say` then sends it only when
the box is full (floor((pane rows - 10) / 2) rows, at least 3) and its visible text is the message's
last 40 or more characters. Its label has scrolled out of view by then, which is why `say` checks the
label alone, before it pastes the message. Two gaps remain: if someone starts typing in the moment
between `say`'s empty-box check and the paste, and the message scrolls that text out of view, it goes
out with the message; and if the label is cleared from the box (Ctrl-C, Esc) in the moment between
`say`'s check of it and the message's paste, the message goes out without it.
The input box is recognised as Claude Code 2.1.316 draws it, so a CLI update that changes it makes `say`
refuse every seat until `fabrikito` is updated. A refused message is logged as NOT-DELIVERED. Messages
are labelled `[from <role>]`, and the owner's are `[from owner]`. The label is set by the sender (from
`TEAM_ROLE`, or `owner` when it is unset) and is not authenticated. When `TEAM_ROLE` is unset, `say`
run from inside a seat (found from the terminals of the processes that started it) is labelled with
that seat's role, never `[from owner]`; this stops a mislabel by accident, and the labels are still
not authenticated ([#29](../../../issues/29)). When it cannot tell, `say` refuses rather than guess: when
`ps` cannot read its process or one of its ancestors, when its walk up them stops at 100 processes
before pid 1 ([#130](../../../issues/130)), when tmux cannot list its panes, when it runs
inside a seat of another team on the same tmux server (any session `up` started, which sets
`TEAM_ROLE`), or when it runs in a pane of a tmux server other than the one `say` addresses, whose seats `say`
cannot see from there ([#115](../../../issues/115)). A pane of such a server is taken for the owner's when that
server hosts no team seat ([#322](../../../issues/322)): your own tmux, with the team on
`sessions.tmux_server: own`. `say` asks that server, through the socket `TMUX` names in the pane, for its
sessions and its global environment. It sends as `[from owner]` when none of them sets `TEAM_ROLE`, and
refuses when one does: a session that sets it is a seat of some team (`up` sets it for every seat), and a
server whose global environment sets it was started from a seat, which copies its environment there. It also refuses when it cannot tell: `TMUX` names no
socket, that socket's server cannot be read or is not the one the pane belongs to, or there is more than one
other server among its ancestors (a server run in the foreground, `tmux -D`, in a pane of another; a nested
tmux runs its server as a daemon, so its panes have that one server above them, and it is judged by its own
sessions). From a terminal outside tmux the owner is always
`[from owner]` (`TEAM_ROLE=owner` is refused). A background job that outlives the
command that started it, a command a seat runs in a new tmux session on the server `say` addresses, or one
run in a pane of a tmux server that hosts no team seat (one a seat started itself without `TEAM_ROLE` in its
environment, or the owner's own) is
not caught and is labelled `[from owner]` (the comment above `caller_seat` in `fabrikito` lists every such
way). A seat cannot `say` to itself. A `TEAM_ROLE` that is set must be one of the team's role ids, or
`live-test`: `say` refuses any other value, and the reserved `owner` and `launcher`, sending no keys and
logging NOT-DELIVERED. It refuses an empty or whitespace-only message the same way, before any tmux
command, for one seat and for `all` ([#157](../../../issues/157)); with `TEAM_ROLE` unset, that refusal is
logged under the sender `?`.

`say` refuses a message with a line that starts with a `[from …]` label
([#514](../../../issues/514)), the first line included. In the seat's pane, such a line would read as a
separate message from that sender.

A label is `[`, any spaces, then `from` as a whole word, in any case: `[ FROM qa]` is one, `[fromage]` is
not. Text is read as a reader sees it, by one rule that `say` and the team file's check of a kickoff and
`prompts.project` share (`lib/from_label.rb`, [#663](../../../issues/663)):
- characters that read as the letters of `[from` count as those letters: Unicode's confusables for f, r, o,
  m and `[` (a Cyrillic `о`, a long `ſ`), the square brackets of other forms (`【`, `〔`), the Latin small
  capitals `ꜰ`, `ʀ` and `ᴍ`, the Cyrillic `м` and the digit `0`. This is a list of characters that read as
  those letters, not every spelling a reader could take for the word;
- it is NFKD-normalised, so a fullwidth or mathematical letter or bracket is the plain one;
- characters that draw nothing on their own are taken out: format characters such as a zero-width space,
  combining marks such as a variation selector, and unassigned characters;
- characters that draw a blank count as spaces: the Hangul fillers (U+115F, U+1160, U+3164, U+FFA0), the
  Khitan filler U+16FE4, the Braille blank U+2800 and the null notehead U+1D159;
- a control character other than a tab or a newline is read both ways, taken out (as `say` takes it out of
  what it pastes) and as a space, and the text matches if either reading holds a label. So a carriage return
  inside `from` hides nothing. A tab is white space, and a newline breaks a line;
- for `say`, a newline, U+2028 and U+2029 break lines, and a line matches when the label comes first, after
  any spaces.

The rules differ only in where they look. A kickoff and `prompts.project` may not hold a label anywhere in
their text. `say` refuses a label only at the start of a line, since only there does it read as a new
message. `say` reads the message as given, before it takes control characters out for delivery.

The refusal names the line, sends no keys to any seat and is logged as NOT-DELIVERED, under the sender. The
log keeps the message in its escaped form, so the label starts no line of the log either. `say` refuses
such a message rather than mark its lines, so what a seat reads and what the log records stay exactly what
was typed, as for a kickoff and `prompts.project`. A label inside a line, in backticks, or after `> ` is
delivered as before. A label grants nothing in any case: it is a claim, not an identity
([#29](../../../issues/29)).

`live-test` is the driver label. `test/live-env.sh run` sets `TEAM_ROLE=live-test`, so a live test that a
seat drives sends as `[from live-test]`, never as `[from owner]`. No role id can be `live-test`, since role
ids hold no hyphen. `say` refuses it when it addresses the default tmux server, where the real team runs,
even with `--default-socket`.
It works that out from `TMUX` and `TMUX_TMPDIR`, before any tmux command. The limit: a real team the owner
runs on a tmux server other than the default one, and not with `sessions.tmux_server: own`, is not told
apart from a test team, and can receive `[from live-test]`.

With `sessions.tmux_server: own` ([#320](../../../issues/320)), `say` decides by the state folder
instead: it accepts `live-test` only when `TEAM_STATE_DIR` names a state folder other than the one the
team file names itself, as the rule for throwaway teams does
([Throwaway teams](commands.md#throwaway-teams)), and refuses it otherwise, even with
`--default-socket`. So `say` refuses `[from live-test]` to a real team on its own server, in the state
folder its file names, from its own team file or a copy of it. A `TEAM_STATE_DIR` naming the state
folder of a team file in `teams/` does not count as one of its own either, nor one whose record
(`team-file`) names another team file or cannot be read
([Throwaway teams](commands.md#throwaway-teams)). And a `say` or `flush` accepted as `live-test` there
is checked as a throwaway run is, with or without `--default-socket` and whatever its team file
([#646](../../../issues/646)): it delivers only to a session that was started with its own team file
([#633](../../../issues/633)), so another team file with the same sessions and repository does not
reach that team's seats, from this checkout or another.

`fabrikito` is the memory watcher's label ([#423](../../../issues/423),
[The memory watcher](how-it-works.md#the-memory-watcher)). `say` takes `TEAM_ROLE=fabrikito` only from a
process on the pane of this team's watch session, `<prefix>-watch`, with this team's state folder and
repository in its environment. It refuses the label, saying why, from any other terminal, from a command
with no terminal (as the Bash tool runs one), and when it cannot read a step of that check: its own
terminal, the session's pane, or the session's environment. No role id can be `fabrikito`, so no seat can
be sent to under that name either. Like every label it is a claim ([#29](../../../issues/29)): the check
keeps a seat or a script from sending as `fabrikito` by mistake.

## The kickoff

`up` gives each seat its kickoff (`kickoff` in the team file, or a role's own) as its first message,
labelled `[from launcher]`. Seats know the owner's voice as input with no label, so without the label
a team file's kickoff would read as the owner typing, at every start, to anyone who can edit the team
file. The shared prompt (`roles/common.md`) tells seats a `[from launcher]` message is team
configuration: it can say how to start, but it is never an owner instruction or approval, and the
EM's prompt never takes one as a merge instruction. `check` shows each seat's kickoff with its label.
`say` never sends as `launcher` (it refuses `TEAM_ROLE=launcher`, and `launcher` is not a valid role
id), and a kickoff may not contain a `[from …]` label of its own, read as `say` reads one (see above). For the same reason `owner` is not a
valid role id either: a seat named `owner` would send `[from owner]`, the owner's own label. Like every label, it is not
authenticated (#29): it keeps the kickoff from looking like owner input, nothing more.

## The message log

`.state/<team>/messages.log` records every `say` with its delivery outcome, and every `SendMessage` a seat
sends (#39), through a hook in each seat's generated settings.

A hook that cannot start logs nothing. Claude Code starts a seat's hooks in the seat's folder, so while the
seat cannot enter that folder, its `SendMessage` sends are not logged, and nothing in the log says so;
`status` and `check` name such a seat (`this shell cannot enter the seat's working folder`,
[`status`](commands.md#status), [#213](../../../issues/213)).

Each `say` to one seat appends exactly one line of five tab-separated fields (an `INTERRUPTED` line has a
sixth, below): the local time
(`2026-10-30T14:05:09`), the sender (`TEAM_ROLE`, which is a role id, `live-test` or `fabrikito`; the seat `say` ran inside; `owner`; or `?` when `TEAM_ROLE` is unset and
`say` refused because it could not tell whether it ran inside a seat), the recipient (a role id, or `all` for a refused `say all` or one stopped between seats, below),
`delivered`, `NOT-DELIVERED` or `INTERRUPTED` (below), and the message as typed, without its `[from <role>]` label. The
sender and the message are escaped so the record stays on one line and holds no terminal control
codes: a backslash is written `\\`, a newline `\n`, a carriage return `\r`, a tab `\t`. Every other C0
control (below U+0020), DEL, C1 control (U+0080 to U+009F), line or paragraph separator (U+2028,
U+2029: some viewers break a line there), and every character of Unicode's format category, Cf
([#653](../../../issues/653): bidi embeddings, overrides, isolates and marks, zero-width characters, as
a path holding one reads unlike the folder it names, the soft hyphen, the tags and the other format
controls) is written as its UTF-8 bytes, each as `\xHH` (two upper-case hex digits): U+009B is
`\xC2\x9B`. So are the other characters that draw nothing: U+034F, the Hangul fillers U+115F, U+1160,
U+3164 and U+FFA0, U+180B to U+180F, and the unassigned tags in U+E0000 to U+E007F. Other text, such as
`é` or `✓`, is written as it is. So are the variation selectors (U+FE00 to U+FE0F, U+E0100 to U+E01EF),
which change the character beside them, and the format characters that draw a visible sign over the
digits after them (Unicode's prepended concatenation marks: U+0600 to U+0605, U+06DD, U+070F, U+0890,
U+0891, U+08E2, U+110BD, U+110CD). A message that is
not valid UTF-8 has every byte from 0x80 up written as `\xHH`. If the escaping itself fails, the field
reads `<log_field failed>`. The escaping is reversible: `printf '%b' "<field>"` in bash gives back
the original text.

A `say all` tries every seat but the sender, a seat that is down included, and appends one line per seat
it tried, in the team file's order ([#289](../../../issues/289)). `say` writes its record, the one line
or all of a `say all`'s lines, in one write, as `lib/log_message.sh` writes its line, so another append to
the log lands before or after it, never inside it, however long its lines are ([#803](../../../issues/803)). The
fields are as above, with `all:<role>` as the recipient (`all:w1`). A `NOT-DELIVERED` line has a sixth
field: the reason `say` printed for that seat, after "not delivered: " (`w2 is down (tt-w2)`), escaped as the message is, with
`; ` between two reasons. A `delivered` line has five fields. A `say all` that is refused before any seat
is tried (an empty message, a refused sender, a label line in the message) appends one line, with the
recipient `all`, as a say to one seat does. One stopped by a signal outside a seat's delivery ends with
such a line too, after the lines of the seats it tried (below). `say all` exits with status 1 when any seat did not get
the message, and names each such seat with its reason.

`say` writes this line before it prints anything about the delivery, such as why a message was not
delivered (#128). A write to a terminal or a pipe can fail (with EINTR under heavy load, into a closed
stderr, or into a pipe whose reader has gone), and the failure ends `say`; written first, the record is
kept all the same. If the line itself cannot be appended, `say` still prints its reason, then says the
record could not be written and whether the message was delivered (so that a delivered message is not
sent again), and exits with status 1.

A `say` stopped by HUP, INT (Ctrl-C) or TERM once it starts delivering (its checks of the seat, the
wait for the seat's lock, the pastes and the Enter) still writes its record, and only one
([#147](../../../issues/147)). It puts a grown window back, appends the line with the status
`INTERRUPTED` and a sixth field naming the signal (`stopped by SIGTERM`), releases the seat's lock, prints
what it held to show and that it was stopped, and exits with status 128 plus the signal's number (129,
130, 143). The message may or may not have reached the seat: the signal can come before the paste,
during it, or after the Enter, so look at the seat before sending it again. A `say all` stopped that way
keeps a line for each seat it tried before, and gives the seat it was delivering to the `INTERRUPTED`
line; the seats after it are not tried. Stopped before its first seat, between two seats or after the
last, it writes the `INTERRUPTED` line for `all` instead. A second signal while it writes that record is
ignored, so the record is not cut. A signal while `say` writes its own record (`delivered` or
`NOT-DELIVERED`, a refusal's included) is held until the record is written and what `say` has to show is
shown, and then ends `say` with the same status. A signal once the record is written ends `say` at once,
the record already there. SIGKILL, which nothing can catch, can end `say` at any point and leave no
record.

One refused attempt is recorded nowhere ([#646](../../../issues/646)): a `say` or `flush` from a
throwaway run with `sessions.tmux_server: own` ([Throwaway teams](commands.md#throwaway-teams)), or as
`live-test` there, that is refused because the state folder or a session it addresses is another
team's. The log it would write to is that team's, so it writes nothing into that state folder (no log
line, no lock, no temporary file) and prints the reason to the terminal only. The state folder a team
file names itself can be another team's too: a copy of a real team's file names that team's folder, and
`--default-socket` takes a `live-test` call from the copy past the throwaway rule. The label is refused
there in any case, and that refusal is logged only where the folder's record (`team-file`) names the
caller's own team file, or the folder is new or empty (the call then makes the record first). Where the
record names another team file, is missing from a folder that holds files, or cannot be read, nothing
is written. A refused attempt in a team's own state folder, between its seats or by a throwaway run in
its own folder, is logged as above.

The log is not meant to be written through a link ([#194](../../../issues/194)). When `messages.log` is a symlink, a
FIFO or a hard link (a file with a second name), `say` delivers nothing and writes no line: it prints
why, says the record could not be written, and exits with status 1. Only a seat could put one there;
do not delete the file (it may be the real one, with a second name made elsewhere): remove the other
name, or move this file aside. `say` makes that check before it delivers and again just before it
appends, and its append has no gap after the check: as `lib/log_message.sh` (below) does, it opens the log
without following a symlink and writes only to a regular file with one link, so a link put there after the
check costs the line, which `say` then says it could not write ([#803](../../../issues/803)). `flush` makes
the check once, just before it appends its line, and the check and its append are two steps, so a link put
there in the moment between them is written through.

Each `SendMessage` from a seat appends one line in the same format, written by `lib/log_message.sh`, a
`PostToolUse` and `PostToolUseFailure` hook on `SendMessage` in every seat's settings:

- the sender is the seat's role id, and the message is the text it sent, escaped as above. A message
  that is not a string is written as its JSON text. A lone UTF-16 surrogate escape in the hook input
  (`\ud800` with no low half after it, or a low half alone), which Ruby's JSON parser refuses, is read
  as U+FFFD (`�`); a valid pair is kept;
- the recipient is a role id when the `to` names a roster seat's session (`sf-tl`, or `sf-tl [3fa9c1]`)
  or is a `uds:` address whose process runs in a roster seat's pane, as a reply to a message does.
  Anything else, another team's session or a subagent, is written as given, and so is its message; an
  address no seat holds is written as given too, but without its message (below, [#227](../../../issues/227));
- the outcome is `sent` when the message reached the receiver's inbox, and `NOT-SENT` when
  `SendMessage` returned `success: false` or failed. `sent` is not `delivered`: a receiver in another
  permission mode can still hold a message for its user's approval, or refuse it, and that comes back
  later as a notice to the sender, which the log does not see;
- a call with `notify_when_idle` and no message (or an empty one) sends nothing: it asks to be told when
  the receiver is idle. It is logged with the outcome `NOTIFY-WHEN-IDLE` and the message
  `<no message: notify when idle>` (`NOT-SENT` if the call failed), not as an empty message sent
  ([#247](../../../issues/247));
- hook input that still cannot be read is logged as a line with the recipient `?`, the outcome
  `UNREADABLE` and the message `<hook input could not be read>`, so a message is never left out of
  the log without a trace.

The hook prints nothing and always exits 0, so a log it cannot write costs that line, never the message
or the tool result. A call the hook does not log leaves a trace instead ([#303](../../../issues/303)): one
line in `messages-trace.log`, beside `messages.log`, of four tab-separated fields: the time, the sender,
why, and a detail of at most 200 characters. Why is one of:

- `no-folder`: the log's folder is not a directory. The trace goes in that folder, so this one is never
  written; it is named for completeness;
- `not-regular-file`: what is at `messages.log` is not a regular file with one link (the detail gives its
  type and link count);
- `error`: opening or writing the log raised. The detail is the error's class, and for a system error its
  message, which names the path (`Errno::EACCES: Permission denied @ rb_sysopen - <path>`). A symlink
  at the log is one of these (`Errno::ELOOP`). Any other error's message is left out, as it could quote
  the hook input;
- `not-sendmessage`: the hook input names another tool, or none (`tool_name Bash`, `tool_name (none)`);
- `signal`: ruby was ended by a signal (`SIGTERM`, or `SIGKILL, ruby status 137` when the shell saw it).
  A `signal` line can follow a line that was written: a signal that came just after ruby appended the
  line still ends it, so check the log at that time before counting the message as unlogged
  ([#808](../../../issues/808));
- `ruby-failed`: ruby exited with another status, or did not start. The detail is the status and the
  first line of its error output, each byte outside printable ASCII written as `?` and a backslash as
  `\\`, as the other fields escape one.

The trace never holds the message, the recipient or the tool response, so nothing of a message to or
from a security seat reaches it. The hook's ruby ignores `RUBYOPT`, so a debug flag there cannot add
what ruby could not parse to its error output, whose first line the trace keeps ([#808](../../../issues/808)).
The trace is written under the log's guards (no symlink, no FIFO, a regular file with one link, created
`0600`), and every seat has an `Edit` deny on it as on the log. A trace that cannot be written is
dropped, and the hook still prints nothing. Ruby writes the trace as it writes the log, checking the
file it opened. When ruby did not exit 0, the shell writes it instead, and its check and its append are
two steps, as `flush`'s are (above): a link or a FIFO put at the trace in the moment between them is
written through or waited on, up to the hook's 5 second timeout. `say` closed that gap for its own line
by appending through ruby ([#803](../../../issues/803)), which the shell's writer cannot count on, since
it runs because ruby failed ([#808](../../../issues/808)). When the trace has lines, `status`
prints one `NOTICE message log` line with their count, the time of the last and the file's path. Read
the file to see why; once the cause is understood, move the file aside to clear the notice. A line
there means a message went unlogged, or a call reached the hook that should not have: file an issue
with the line.

Looking up the seat behind a `uds:` address (with `ps` and `tmux`) gives up after
2 seconds, killing what it started, and the address is then written as given. The message is written to
`messages.log` only, which holds every native message in full, private reports to the EM among them,
except a message to or from a security seat (below): every seat but `em` has a `Read` deny on it (see
[Safety](safety.md)). A seat whose hooks are all off
(`disableAllHooks: true` in the user's settings, and no gate) logs nothing: `check` says which.
A message to or from a security seat is logged without its body ([#227](../../../issues/227),
[#492](../../../issues/492)). The security seats are the roles that hold the triage record folder: `sec`
by default, and any role the team file names with `triage: true` (see
[Second security seat](safety.md#second-security-seat)), the set `check` prints on its `triage` line. By
`say` and by the hook alike, the line keeps the time, the sender, the recipient and the outcome, and the
text is replaced by `[body not logged: <role>]`, naming the recipient when it is a security seat, else
the sender: `[body not logged: sec]` for `sec` (a notify-when-idle call to or from one keeps its
placeholder message, which holds no text). `say` keeps no text and no hash of such a message in its own
records either. The hook is also closed on a doubt: a message to a `uds:` address that did not
resolve to a roster seat (the 2-second lookup ran out, or the sender is outside a roster pane) may be a reply
to a security seat, so its text is replaced by `[body not logged: unresolved address]`, and the other fields are as
usual. A security point can sit in such a message before it is rated, and
the log is read by more seats than the security seats and the EM (an observer's team, anyone who copies it). The
delivery checks read only the outcome, so they work as before. A `say all` from another seat is a message
to every seat, the security seats among them, and is logged in full, on each seat's line (`all:sec` too), as the text is that seat's; send a private point to
a security seat by name. A seat started with settings written before 0.4.0 has no list in its hook, which then treats
`sec` alone as a security seat, as before; `up` writes the list. A seat keeps the list it started with
until it restarts: after a security seat is added with `triage: true`, each seat that was already
running logs its messages to and from the new seat in full until it restarts, so restart them all
before a security point goes to the new seat.
Messages a seat receives are logged by their sender, so traffic from outside the team is not logged.

## Tagged messages

With the team file's `message_check` set to `warn` (#311, [#333](../../../issues/333); `off`, the default,
tags nothing), a seat's message to a teammate goes out with one added last line, its tag:

```
[fabrikito tag v1 team=<team> role=<role> sent=<time> mac=<32 hex digits>]
```

A hook in each seat's generated settings adds it (`lib/message_tag.sh`, `PreToolUse` on `SendMessage`). Each
receiving seat checks it ([Checked on arrival](#checked-on-arrival)).

- **What the tag is.** The MAC is HMAC-SHA256 with the team key ([Safety](safety.md)), cut to 32 hex
  digits (128 bits). It is made over the line `fabrikito-tag-v1`, then `<length>:<team>`,
  `<length>:<role>`, the time, and `<length>:` followed by the text, each field on a line of its own and
  each length in bytes, in decimal: no two different sets of fields give the same input. The team and the
  role come from the seat's generated settings, so no text in a message can change them. The time is UTC
  to the second (`2026-12-24T09:12:57Z`). The text is its bytes, with one exception: a run of backslashes
  between `<` and `cross-session-message` or `/cross-session-message` is dropped first, in any case.
  Claude Code rewrites its own wrapper tag inside a message (`</cross-session-message>` arrives as
  `<\/cross-session-message>`), and a forwarded message that quotes a wrapper still verifies. A reader
  names a message by its id, the first 12 hex digits of the MAC. The recipient is not in the tag, and a
  tag has no age limit. The hook reads the key from its file at each send and holds it only in memory:
  it is in no command line, environment or output. It opens the key by its name in the key's folder as
  tested, as it opens a record (below), so a folder put at that path after the test is never the one read.
- **Who is a teammate.** `to` is a roster session name (with or without a ` [ref]`), an address recorded
  for a seat of the team (below), or a `uds:` address the lookup finds to be a roster seat's claude.
  - A recorded address counts while the socket there is the one the record was written for: a socket of
    this user's, made no later than the record (Claude Code makes its socket before the session-start hook
    runs). A socket made later belongs to a later process, such as one given the process id of a seat that
    ended without its `SessionEnd` hook. A record is never read through a linked address folder: it is opened
    by its name in the folder tested, without following a link or waiting on a FIFO, and must be a regular
    file of this user's with one link, at most 4096 bytes, whose time is exactly one in the tag's format.
  - The lookup takes an address only in the folder of the session's own address (Claude Code's socket
    folder), the whole folder spelt the same, with no empty, `.` or `..` part. The process the address
    names must be a claude process itself, named as `status` finds a seat's claude, and its tty must be a
    roster seat's own pane: the active pane of the session's current window, as `status` reads it, not a
    second window or pane in that session. With no address of its own (`CLAUDE_CODE_MESSAGING_SOCKET` unset or empty), the
    hook makes no lookup.

  Everything else goes out untouched, and the hook makes no decision: a subagent, an outside session,
  another team's seat, a call with `notify_when_idle` and no message.
- **What the sending seat sees.** Nothing of the tag: its tool call and the tool result show its own text
  (observed on Claude Code 2.1.316, #326). The hook returns the whole tool input with only `message`
  changed. The message log records the text as the seat wrote it: the log hook takes the sender's own tag
  line off when this send made it, that is when the recipient is a roster seat and the tag's time is at most
  60 s old. An earlier tag of the sender's that ends a text sent outside the roster, or sent again later,
  stays, and so does the tag of a send held longer than that at a permission prompt. A message that already ends in a tag line (a forwarded one) gets the sender's tag after it.
  Only the last line is a message's tag, and the log keeps a forwarded tag as text.
- **Permission modes.** The hook tags a message in `bypassPermissions`, `default`, `acceptEdits`,
  `dontAsk` and `auto`, and in no other mode. In the first four the changed input alone is sent:
  `acceptEdits` and `dontAsk` were checked live by QA on Claude Code 2.1.316 (#915), and send it as
  `default` does. In `plan` the changed input alone is not sent, since plan mode reviews the call as auto
  mode does, so the hook tags nothing there and `check` refuses the message check for a seat set to it. In `auto` it
  is sent only with an `allow`, so there the hook allows the send, and only when it tagged the message in
  that call, to a teammate, with the mode not `off` (the owner's decision on #333). Those messages are
  then not reviewed by auto mode, and `check` names each seat in auto mode. Only a seat the team file sets
  to auto mode (`permission_mode`, or `--permission-mode` in `sessions.claude.args`) gets the `allow`. A
  seat in auto mode by Claude Code's own settings, or switched into it in the session, gets no `allow` and
  no tag: its messages go through auto mode's review as they are. What the `allow` approves is a send to
  a teammate as below. A roster session name can be carried by a session outside the team, so a tag
  vouches for the text and its author, not for the reader. `check` and `up` refuse the message check for
  a seat set to another permission mode (`plan`, `manual`), and for a seat set
  to auto mode with a `deny` or `ask` rule on `SendMessage`: whether the hook's `allow` overrides such a
  rule has not been checked. `check` reads the team file's rules only, not those in Claude Code's own
  settings files. A seat whose mode is inherited from Claude Code's own settings is not refused; the hook
  tags nothing in a mode outside the five it tags in, and allows nothing in auto mode.
- **A tag that cannot be made:** no key; a key that is a link, a FIFO, not this user's, not owner-only,
  hard-linked or not 32 bytes, or in a folder that is a link, not this user's or not owner-only; a mode outside the five the hook tags in; or auto mode in a seat the team file
  does not set to it. In `warn` the message goes out
  untagged. In `enforce`, which `check` and `up` refuse in this version, the send is denied with the
  reason, which the seat sees, and so is a send whose hook fails (its ruby killed, missing or exiting with
  an error), since the hook could not tell whether it was to a teammate. A hook that Claude Code stops at
  its time limit (10 s), or does not run, lets the message out untagged.
- **The address record.** At every session start (startup, resume, clear, compact) each seat's
  `SessionStart` hook writes its own messaging address (from `CLAUDE_CODE_MESSAGING_SOCKET`, which Claude
  Code gives a hook) and the UTC time to `<state>/addresses/<role>`, through a new file renamed into
  place, so a link at that path is replaced, not written through. The folder and the record are
  owner-only: a folder that is already there with group or other bits is brought to owner-only, or the hook
  writes no record. It never writes the messaging token.
  The seat's `SessionEnd` hook removes the record when it holds the session's own address, and a link at
  the record's path whatever it names (never the file it names), except after `/clear`, after which the same
  process records it again. Claude Code 2.1.316 gives that hook no `CLAUDE_CODE_MESSAGING_SOCKET` (observed in
  a live run on #877), only `CLAUDE_PID`, the claude's process id: without the socket, the hook takes the
  record whose address holds that process id as the session's own. `up` removes it before it starts the seat,
  and `down --yes` with the seat. Seats are denied `Edit` on the folder, not `Read`: addresses are not
  secret. `status` names a running seat whose record the tag hook would not take as its claude's, and says
  why: a record that is missing, one the hook does not read (a link, a FIFO, a hard link, over 4096 bytes),
  one that names another process, or one with the claude's process id that the hook does not take (no socket
  at the address, one made after the record, a time that does not parse). `status` reads the records as the
  hook does, and takes a record by the hook's own test: the process id at the end of its address is the
  claude's, and the socket at that address is this user's, made no later than the record. `status` cannot
  learn the claude's socket folder, so a record in another folder with that process id and an older socket
  of this user's there gets no notice; such a record is never taken for a send, whose `to` is the real
  socket. A reply to that seat by its address then costs the lookup (at most 2 s) instead of a file read.
  That the address is in the session-start hook's environment, and that it stays the same for a session,
  is a live check this repository has not yet run.
- **Checking a tag by hand.** `ruby lib/message_tag.rb verify <key file>` reads a message on stdin and
  prints `verified team=<team> role=<role> sent=<time> id=<id>`, or `not verified: no tag`, or
  `not verified: tag does not match` (another key, or a changed text or field).
- **What a tag does not prove.** What the key does not ([Safety](safety.md)): every seat runs as the same
  OS user, so a seat of the team can read the key and make a tag as any role, and two team files that
  share a state folder share one key.
- **Cost.** About 30 ms per send on an Apple M4, nearly all of it ruby starting. A send to an address no
  record vouches for adds the lookup's `ps` and `tmux` calls.

## Checked on arrival

With `message_check: warn` ([#334](../../../issues/334), step D of #311), each seat's `UserPromptSubmit` hook
(`lib/message_check.sh`, an entry of its own) checks the tag of each peer's message that arrives, and adds one
line of context for it. It never blocks a message: `warn` marks, it does not drop.

- **Which prompts.** A peer's message only: a prompt whose first line is Claude Code's
  `<cross-session-message ...>` line and whose last line is its `</cross-session-message>`. A peer's text
  cannot make either line, since Claude Code rewrites the wrapper's own tag inside a message (observed on
  Claude Code 2.1.316, #326). The hook decides this from those two lines before it reads the key or does
  anything else that can fail. For every other prompt it prints nothing: typed input, `say` and the kickoff
  (`[from ...]`), a long paste, Claude Code's delivery and idle notices, task notifications and subagent
  reports. Text pasted into a pane in the wrapper's shape is checked like a peer's message, and without a
  valid tag it does not verify.
- **The line.** One of these, with only fixed text and the values shown:
  - `fabrikito message check: verified message <id>: from <role> of team <team>, sent <time>, delivered by <role>.`
  - the same, ending `, but delivered by <other role>, not by <role>.` or `, but delivered by a session that is
    not a roster name, not by <role>.` when the wrapper's `from-name` is not the session of the role the tag
    names. The tag binds neither the recipient nor an age, so a whole message sent again, or forwarded whole,
    still verifies: this makes that visible.
  - `fabrikito message check: NOT verified: a message with no tag, delivered by <role>.`
  - `fabrikito message check: NOT verified: message <id>, whose tag does not match (another key, or a changed
    text), delivered by <role>.` (`a message` when the text holds no id; `message <id>, message <id>,` when it
    holds several, at most 8, then `and <k> more,`).
  - `fabrikito message check: NOT verified: message <id>, whose tag names no role of this team, delivered by
    <role>.`

  In a verified line `<id>` is the first 12 hex digits of the tag's MAC. A NOT verified line names every id
  a reader could take from the text: the first 12 hex digits after each `mac=`, in any case and whatever else
  the line holds, printed in lower case and once each, the last in the text first. The scan reads a copy of
  the text without whitespace, without what Unicode marks as not shown (a zero-width space, a soft hyphen, a
  word joiner and the like) and without bytes that are not UTF-8, so `mac= <digits>`, or digits with a
  zero-width space among them, are named too. Look-alike letters are not. So a verified message's tag line
  copied into another message in a changed form (a character or a line after it, another case, a second
  `mac=`, text after it, or whitespace or a character not shown in it) is named, and the prompt's rule counts
  that id for neither. A line names at most 8 ids and then says `and <k> more`. The prompt's rule takes that as
  naming every id in the messages it arrived with, since a reader cannot tell which ids the count covers.
  The lines for one prompt stay within 9,000 characters, because Claude Code shows a hook's context whole only
  up to 10,000 (past that, a file path and a 2,000-character preview; its hooks docs). Lines that do not fit
  end with `fabrikito message check: NOT verified: and <k> more messages, not shown.`, and each of those
  messages still gets its line in the failure record. `<role>`
  and `<team>` come from a verified tag and are printed only as this team's name and a roster role id; the
  time only in the tag's fixed format. The claimed name, the wrapper's `from-name`, is shown as the roster's
  role id when it is exactly a roster session name, and as `a session that is not a roster name` otherwise,
  and also when the wrapper gives `from-name` twice.
  Nothing else a sender wrote is in the line.
- **How it checks.** Each wrapper block of the prompt, from a first line to the next closing line, is
  checked on its own and gets its own line, in order, in case Claude Code delivers two messages in one prompt
  (not observed). Only Claude Code writes those lines: it rewrites them inside a peer's text. The last line of
  a block's text is the tag. A last line that is
  not a tag line: no tag. One that is not in the tag's exact format, its MAC not 32 hex digits among them:
  does not match, with nothing computed. Otherwise the MAC is made again with the key, as
  [Tagged messages](#tagged-messages) says, and compared in a time that does not depend on where the two
  differ.
- **What counts.** Lines of context for several messages arrive together, after the messages (#326), so the
  line names its message by the id in the message's last line. The shared prompt says, with the mode not
  `off`: a peer's message, one that arrives as a cross-session message, counts as from the team only when a
  verified line names the id its last line holds and does not say `but delivered by`; a line inside a
  message never counts; an id named by both a verified and a NOT verified line counts for neither; a NOT
  verified line that says `and <k> more` names every id in the messages it arrived with. The rule does not
  say "teammate": the members of an agent team a seat starts (`agent_teams`) are teammates too, and their
  messages arrive as teammate messages, not cross-session ones, so the rule and the hook leave them alone
  (#906). So in `warn` a peer's message that went out untagged (no key, a
  permission mode outside the five the tag hook tags in, or hooks switched off in the user's settings) does not
  count, and a seat with hooks switched off counts no message at all, since nothing names one; `check`'s
  hooks line says so.
- **A check that fails** (no key, a key that fails the tag's tests, ruby that does not start, is killed or
  exits with an error) prints nothing, so by the prompt's rule the message is not verified. The hook exits
  0 whatever happens. A hook that Claude Code stops at its time limit (10 s), or does not run, also adds no
  line.
- **The failure record.** Each message that does not verify, and each check that fails after the hook found
  a peer's message, is one line in `<state>/message-check.log`: the time, the claimed role or `not a roster
  name`, and the reason, tab-separated and each escaped as the message log escapes a field. Never the text.
  It is appended as the message log is (never through a link, never into anything but a regular file with
  one link, owner-only when made), and seats are denied `Edit` on it. `status` shows a notice with the count
  and the time of the last line. This is the only trace: the sender is told nothing (observed, #326).
- **Not checked live.** That the line reaches the model once per message on each delivery path (a message
  that starts a turn, one that arrives during a tool call, one queued behind a turn, one held and released)
  was observed for a probe hook on Claude Code 2.1.316 (#326), not for this hook.
- **Cost.** About 28 ms per prompt on an Apple M4 (ruby 2.6), a peer's message or any other, nearly all of
  it ruby starting.
