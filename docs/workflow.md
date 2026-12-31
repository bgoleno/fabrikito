# How work is tracked

Two rules every seat follows, and what the launcher does to support them: every change starts as an
issue, and every seat keeps a progress note. Then how a security point found in a review is held on a
pull request until `sec` clears it, and five rules for a pull request in review.

## Issues first

Every change starts as an issue. The shared prompt (`roles/common.md`) makes this a hard rule for every
seat: no change starts without an issue, and the engineering manager files one when it is missing. A
pull request names at least one issue. It says `Closes #<n>` for each issue it completes (one pull
request may close several issues, one `Closes #<n>` each) and `Refs #<n>` for an issue it does not
complete (see `.github/pull_request_template.md`), so each issue closes exactly when its change lands
and the board stays honest.

GitHub closes an issue at the merge when a closing keyword (`close`, `fix`, `resolve` and their forms)
comes right before its reference, whatever the words around it: "does not close #12" closes #12
([#245](../../../issues/245)). So a closing keyword goes only before an issue the pull request completes.
The pull request template says so, and
[`fabrikito:ready-for-review`](../plugin/skills/ready-for-review/SKILL.md) has the author check what
GitHub will close (`gh pr view <pr> --json closingIssuesReferences`) before asking for review.

A general lesson a seat learns about a tool or platform, one that would still hold on a project it has
never seen, can become a knowledge page: a short page of checked facts that fabrikito ships. The seat
never writes the page. The shared prompt has it send the engineering manager the fact, how it was seen,
the versions, and the issue or pull request where it was seen, and the EM files an issue for the page.
A lesson that comes from a security finding goes to `sec` and the EM first. No issue is filed for it
until `sec` rates it, and for a medium or higher, nothing is filed until the fix is merged and the owner
allows disclosure. A lesson the seat is not sure about (whether it touches a security finding or a
guard, such as a permission rule, a hook or the tmux guard) counts as one. A page states a tool's
behaviour or a safe practice, never a weakness of fabrikito or of the project the team works on, an
exploit or its steps. [`fabrikito:retro`](../plugin/skills/retro/SKILL.md) names a knowledge page as
one place a principle can go, under the same rule. See [Knowledge pages](knowledge.md) for what a page
holds and how it is reviewed.

## Progress notes

Each seat keeps a short progress note, `.state/<team>/notes/<role>.md`: a first line that says
whether it has work ([below](#the-status-line-and-the-check-for-seats-without-work)), then its current
task, branch, state, next step and what it is waiting for. The shared prompt tells it to rewrite the note whenever
a task changes state and to work on one task at a time. The note is outside the worktree, so it
survives `down` and `up` and a recreated worktree; `up` only makes the folder, and nothing removes a
note.

Every seat's generated settings have a `SessionStart` hook (`lib/session_start.sh`, no matcher, so
it runs at startup, on resume, after `/clear` and after a compaction). It prints the note (cut at 80
lines or 6000 bytes), the branch, uncommitted files and the last 10 commits of the seat's working
directory, and Claude Code adds that to the seat's context. After the note it prints what to do with
it, on every path (no note, an unreadable note, a missing or non-git folder): name the task and next
step in the first reply, follow the kickoff, and trust the repository over the note. That text moved
here from the shared prompt ([#117](../../../issues/117)), so a seat whose hooks are all off goes without
it, as it goes without the note. The note is the seat's own writing, so treat it as a reminder, not
a record: when it and the repository disagree, the repository wins.

- Control characters other than tab and newline (and DEL) are dropped from everything the hook
  prints, so a terminal escape in a note or a commit subject arrives as plain text.
- `git status` and `git log` each have their own time limit (4s and 3s), well inside the hook's 10s,
  and a repository's fsmonitor program is not run. Claude Code drops all of a hook's output when the
  hook runs past its timeout, so a slow status on a cold volume costs the seat its file list, not its
  note.
- Each seat may edit only its own note: the others are denied (see [Safety](safety.md)).
- The hook is a convenience, not a control, so it does not override a user who switched every hook
  off: with `disableAllHooks: true` in `~/.claude/settings.json`, a seat without a gate gets no note,
  and `check` prints a `hooks` line naming those seats.

### The Status line, and the check for seats without work

A note starts with one line that says whether the seat has work ([#313](../../../issues/313)). The
shared prompt gives its three forms:

| First line | Meaning |
|---|---|
| `Status: working: <URL>` | The seat has work: the issue or pull request at that URL. |
| `Status: waiting: <the named thing, with its URL>` | The seat cannot go on until that thing happens. |
| `Status: free` | The seat has nothing left. It also says so in its report to the engineering manager. |

A brief's `Needs:` line names each thing that must be on the base branch before the work can start (a
file, a feature, a decision), or "none" ([#314](../../../issues/314)). It says what the work needs from
each dependency, never only "after #A, #B and #C merge": a pull request the work needs nothing from
does not hold it up. A seat whose needs are not all on the base yet writes `Status: waiting:` with the
needs still open, so the check below reads them again. The brief's labelled lines are `Issue:`,
`Objective:`, `Deliverable and done:`, `Branch:`, `Needs:`, `Tools and sources:`, `Boundaries:` and
`Reviewers:` (`roles/em.md`; [`fabrikito:assign`](../plugin/skills/assign/SKILL.md) step 5 says what each
holds). Nothing checks a `Needs:` line by machine: the manager reads it.

The engineering manager's prompt (`roles/em.md`) tells it to check every seat for work after each
assignment, each report that a seat is done, each verdict and each merge, and at its own session
start. The check covers every role in the roster, not only the engineers:

- A seat that is up and whose note does not start with `Status: working` gets work, or the manager
  writes `no work for <role id>: <why>` in its own note.
- For a seat that is `waiting`, the manager confirms that the named thing still blocks.

[`fabrikito:team-status`](../plugin/skills/team-status/SKILL.md) does the check. Its report starts
with "Seats without work", which it takes from `status --idle` ([#316](../../../issues/316)): each seat
that is up and idle by its turn record ([#315](../../../issues/315)) and whose note does not start with
`Status: working`, with a reason (`available` for `free`, `blocked on:` the named thing for `waiting`,
`no Status line`, `says working, idle <age>` for a seat idle past `display.idle_after` whose note still
says working, or `no turn record`). `status` joins the record and the note, so the skill reads no note
for this list. A seat in a turn is not in it, whatever its note says. With no such seat, the report says
so. A seat that is down is never in that list: the report names it on a `Seats down:` line instead
([#349](../../../issues/349)). The manager leaves itself out, and the skill writes no file: the manager
writes its `no work for` entries after the report. A note's text that `status` prints is another seat's,
cut and escaped; the skill treats it as data. [Commands](commands.md) describes the section and what it
cannot see. The
example team's EM kickoff has the manager run the check at session start, report it to the owner and
write those entries, and then wait for the owner before it messages a seat or assigns work.

Balancing the team's load is one of the manager's top responsibilities ([#834](../../../issues/834)). A
seat whose own kind of work ran out (a reviewer with no pull request, QA with no head to check) gets a
small, ready item in its own area, which its brief marks `outside its usual role:` and another seat
reviews. Where two or more seats share a kind of review, the manager spreads it among them. The skill's
**Load** report gives each seat that is up as `working`, `waiting on <the named thing>` or `free`, and
flags a reviewer named on more open pull requests than every other of its kind
(`reviewer load: <role id> on <n> open PRs, <role id> on <m>`). Every message from the manager to the
owner ends with `Waiting on you:` and each ask open now that a rule or skill reserves for the owner,
written as the line the owner would type, or with `Waiting on you: nothing.`
([#872](../../../issues/872)).

The skill has two depths, because reading every open pull request at each change costs too much of the
manager's context:

- **The short check,** for the check after each change: the seats and `status --idle` only. It
  reads no pull request, reports only "Seats without work" and the `Seats down:` line, and always ends
  with the line `idle but owes: not checked`.
- **The whole skill,** when the owner asks for status, at a session start, or before deciding what to
  chase: it also reads every open pull request, and marks a seat in the list that owes a move on one
  `idle but owes`.

This is a rule in two prompts and a skill, not a mechanism: the launcher does not read the line, and
nothing reminds the manager to check unless its role has `idle_on_stop` ([below](#the-reminder-on-the-managers-stop)).
Without it, the check holds only as far as the model follows the prompt (a smaller model was seen to skip
the check after a done report). What the check cannot see:

- **A stale line.** The line is the seat's own account. A seat that stopped without rewriting its note
  still reads `working`, and is not listed.
- **Work the seat was never told about.** `free` and `waiting` say what the seat knows. Only the
  manager knows what is unassigned.
- **What a seat that is down has.** The list covers seats that are up; a seat that is down is named
  on the `Seats down:` line, whatever its note says.

### The reminder on the manager's stop

With `idle_on_stop: true` on a role (`teams/example.yaml` sets it on `em`; off by default), that seat gets a
`Stop` hook of its own, `lib/idle_stop.sh` ([#317](../../../issues/317), the design in
[#312](../../../issues/312)). When the seat ends a turn, the hook reads `status --idle`'s list, leaves out
the seat's own role, and compares each entry (the seat, its class, the time it has been idle since) with
what it has shown before, kept in `<state>/idle/<role>`:

- **Something new** sends the stop back once, with the whole list and fixed advice: assign each seat work or
  write in the note why not, and for a blocked seat, check what it waits on. Each line of the list gives the
  seat, its class and how long it has been idle, never what the seat waits on: that is the seat's own text,
  and a Stop hook's reason reaches the manager as hook feedback, which Claude Code has the model treat as the
  user's. `status --idle` shows it, as the output of a command the manager runs. An entry is new when the
  seat was not shown it: a seat newly in the list, a seat idle since a new time, or a seat in a new class.
  A `blocked` entry is new again once `display.idle_recheck` (default `60m`) has passed since it was shown,
  so a block that has lifted gets a second look.
- **Nothing new:** it prints nothing and the stop goes through, at no cost.
- **A stop already sent back** goes through, so it never sends the same stop back twice. Claude Code marks a
  stop that any `Stop` hook sent back, the gate's too, so while the gate sends stops back the reminder waits,
  and shows what is new at a later stop.
- **A seat that leaves the list** is dropped from the record, so it is shown again when it comes back, even
  with the same entry (a seat with no turn record, restarted and stuck again).
- **Any failure** lets the stop through: status failing or slower than 10 seconds, a record that is a link,
  input it cannot read. It is a reminder, not a safety control, so it fails open, unlike the gate's hook.

It only reads: it messages no seat and types into no pane, and the text it sends back is fixed text and
computed values. A seat with `gate_on_stop` too has both hooks, each in a group of its own, and each works
without the other. Seats are denied `Edit` on `<state>/idle/`.

How it looks in the manager's pane: Claude Code 2.1.316 was seen to show the reminder as
`Stop hook error: fabrikito: the list of seats without work ...`, and after the turn `Stop hook error occurred`.
That is the label of the stop sent back, not a failure of the hook.

What it does not cover: a moment when the manager is idle and nothing arrives (the whole team asleep, or a
seat that stops without reporting). The hook runs only when the manager ends a turn, so the list is then
seen at its next turn, or by whoever runs `status`. A timer or watcher that wakes the manager is left out.

## Held security points

Rule 5 of the shared prompt applies to every seat: a possible security finding goes to `sec` and the
engineering manager first, and nothing about it goes in an issue, a pull request or a commit until
`sec` rates it ([#239](../../../issues/239)). So a reviewer or QA seat that finds a security point does
not write it on the pull request: only `sec`
rates a finding, and anyone who can read the repository can read a PR comment. The point goes to `sec`
and the engineering manager, and the PR gets a marker that holds its merge until `sec` clears it
([#184](../../../issues/184), [#203](../../../issues/203)). The skills hold the exact steps; this is
the shape of it:

- **The marker.** For each point, once, its reporter posts a PR comment whose whole text is one line,
  `<role id>: one point sent to sec and the EM`, and sends `sec` and the EM the point with the
  marker's URL. For a point `sec` finds about an open PR, wherever it finds it (its own review of that
  PR, another PR, an alert or a report), `sec` posts `sec: one change sent to the author and the EM` on
  that PR at once, before rating it, unless a reporter's marker for the point is already there
  ([#170](../../../issues/170)). Like a reviewer's marker, it says only that a point is being triaged:
  a point rated low or ruled out is cleared, and one rated medium or higher holds until its fix is
  reviewed. The same words inside a longer comment are not a marker.
- **The reference.** The reporter's verdict or QA report names the point only by a line of its own,
  `held point: <marker URL>`, with nothing about the point itself. A later verdict that still has the
  point repeats that line and posts no new marker.
- **The clearance.** Once a point is fixed and reviewed at a head, rated low, ruled out or (for code
  already on the base) tracked where its triage record says, `sec` posts
  `sec: held points for #<n> cleared at <short sha>: <comment id>, <comment id>`, naming each marker
  it clears by its comment id (the number after `issuecomment-` in its URL). It counts only at that
  head: a new commit needs a new clearance. Nothing else clears a hold, not a message and not a
  `READY` alone.
- **Markers stay.** No seat deletes or edits a marker, even one posted by mistake: `sec` checks that
  it is a mistake and clears it with the same line. Deleting a marker clears nothing. The merge train
  stops when a marker it saw earlier in the same run, or one that a verdict, QA report or clearance
  refers to, is gone or changed. It keeps no record from one run to the next, so a marker deleted
  between runs stops it only through a reference to it in a verdict, QA report or clearance (a
  `held point:` line or a clearance line); `sec`'s own verdict gives that line too, as the other
  reviewers' do ([#207](../../../issues/207)).
- **Order is by id, never by time.** Where the merge train decides which comment is the latest, it
  compares comment ids or review ids, because GitHub can give a later comment an earlier time. A
  comment id and a review id cannot be compared with each other, so where the result turns on which
  of the two came first, the train stops and asks.

Where each part lives:

| Skill | What it holds |
|---|---|
| [`fabrikito:review-pr`](../plugin/skills/review-pr/SKILL.md), step 7 | A reviewer's marker, its `held point:` line and a marker posted by mistake. |
| [`fabrikito:verify-behavior`](../plugin/skills/verify-behavior/SKILL.md), step 8 | The same for QA's report. |
| [`fabrikito:security-triage`](../plugin/skills/security-triage/SKILL.md), step 6 | `sec`'s own marker, and the clearance line. |
| [`fabrikito:merge-train`](../plugin/skills/merge-train/SKILL.md), step 5 | What holds a merge and what clears it, and the order by id. |

## A pull request in review

Five rules size review to the risk, keep a head that a reviewer has judged from changing under the
review, and keep one run of the gate per head. They are prompt and skill text: nothing in the launcher
enforces them.

- **Review sized to the risk** (the owner's decision, [#254](../../../issues/254)). A change gets one
  reviewer by default, a tech lead. `qa` or `sec` joins only when the change touches permissions,
  hooks or merge steps, or a reviewer names a risk with a `Requires:` line; a file on
  `fabrikito:merge-train`'s list of security-sensitive changes still requires `sec`. Where the
  team file names other triage holders, one of them counts ([#616](../../../issues/616)), and a renamed
  file counts by its old path as well as its new one ([#556](../../../issues/556)). The engineering
  manager names them on the brief's `Reviewers:` line
  ([`fabrikito:assign`](../plugin/skills/assign/SKILL.md) step 5), and the engineer asks only those.
  A live check that starts seats in a throwaway team (never the team's own) needs a named risk the
  test suite cannot reach, and uses the fewest seats that can show it ([`fabrikito:verify-behavior`](../plugin/skills/verify-behavior/SKILL.md)
  step 5). Reviewers cite the author's gate rather than run it again, and the manager's whole run on
  the stack stays before every merge: both are in the gate rule below.

- **No push to a judged head without notice.** Once a reviewer has posted READY or PASS at a pull
  request's head, QA or a triage holder (`sec` by default) says it is checking that head, or the
  engineering manager says it is merging it, the author does not push to that branch without first
  telling the manager and those reviewers why. A needed fix is a new head, announced as one, and an update with a base that has
  moved is pushed only when the manager or the merge procedure asks for it. The rule is in the shared
  prompt (`roles/common.md`, [#235](../../../issues/235)).
- **A follow-up comment has two forms.** `fabrikito:merge-train` stops and asks when a required reviewer
  posts a comment that names the head after that reviewer's latest verdict and the comment is not a
  verdict. So a reviewer's or QA's note about a head already judged either names no commit and points at
  the earlier verdict by its URL, or is a whole new verdict (or QA report) for that head
  ([#243](../../../issues/243)). The forms are in
  [`fabrikito:review-pr`](../plugin/skills/review-pr/SKILL.md) and
  [`fabrikito:verify-behavior`](../plugin/skills/verify-behavior/SKILL.md), each under "A follow-up about
  a head you already" judged or checked. A comment in neither form still stops the merge.
- **One run of the gate per head, by the author** (the owner's decisions, [#394](../../../issues/394)
  and [#431](../../../issues/431)). Every seat's prompt states the pace once, in its generated **Testing**
  section ([#640](../../../issues/640)), which the review skills point to and
  [Gate](gate.md#on-a-pull-request) describes: at each head the author runs every check the base
  defines, with the test suite narrowed to the parts the change touches, and whole where it cannot be
  narrowed and for a change to the gate, runs the new cases red on the old code, and posts each result
  with the parts it ran and its counts. Reviewers and QA cite that run and do not run the suite again
  unless the review finds a reason. Before merging, the engineering manager stacks the cleared pull
  requests on the base and gates the stack once with the whole gate (the test suite in CI or on the
  host, [Before a merge](gate.md#before-a-merge)); on a failure it runs the gate on part of the stack
  to find the pull request at fault (`fabrikito:merge-train` step 6). In this repository
  the narrowed run is `E2E_AREAS` ([A run of some areas](testing.md#a-run-of-some-areas)), and its
  result line names the areas it ran. The author posts the result as a pull request comment that starts
  with the author's role id and names the head
  ([`fabrikito:ready-for-review`](../plugin/skills/ready-for-review/SKILL.md) step 7). The tech lead and
  `sec` run the gate's quick checks themselves (in this repository, `bash -n`, `ruby -c` and
  `test/lint-portable.sh`) and cite the author's run in their verdict (`e2e: author's run at <sha>,
  <result line>`); they run the whole test suite only when the review finds a reason, and say why
  ([`fabrikito:review-pr`](../plugin/skills/review-pr/SKILL.md) step 6). A change to the gate is such a
  reason. The three skills define it in the same words ([#416](../../../issues/416)): **a change to the
  gate** is any of these: a change to the list of checks in the file that defines the gate (the
  contribution guide, `CLAUDE.md` or `AGENTS.md`), or to the command of any of them; a change to the
  test entry point, other than adding a test file to the list of files it runs; a change to a helper or
  stand-in program that more than one test file uses; a change to the list of files a syntax check
  covers; or a check or an assertion removed or narrowed, in any file. Adding a test case, or changing
  one so that it still asserts at least what it did, is not a change to the gate, unless it also changes
  what other cases or the count rely on (where cases share one shell: a counter, a helper or a
  variable). The author's gate comment says which with a line of its own, `Gate change: no` or `Gate
  change: yes: <which part>; every check the base defines ran, the suite whole`; reviewers and QA judge
  from the diff, and a `no` that the diff contradicts is blocking. A result posted for another head does
  not count. QA runs the red and green of the new cases and its live checks, not the suite again
  ([`fabrikito:verify-behavior`](../plugin/skills/verify-behavior/SKILL.md) step 7). Before the merges
  it makes through [`fabrikito:merge-train`](../plugin/skills/merge-train/SKILL.md), the engineering
  manager gates exactly what lands: the pull requests stacked on the base in order, each with the
  gate's quick checks, and the whole test suite once, on the top of the stack, before any of them
  merges (steps 3 and 6; one whole run per stacked batch, the owner's pace ruling,
  [#453](../../../issues/453)). That run is in CI, on the top of the stack pushed to a `stack/` branch,
  where the base has a workflow that runs on such a push, and on the host otherwise
  ([Before a merge](gate.md#before-a-merge)). That run, not a reviewer's, is the last whole run before such a merge.
  If it fails, the engineering manager bisects the stack to find the first pull request at fault and
  merges only those below it; before any merge, it compares the run's counts with the base's last whole
  run. A lower merge of the stack has no whole run of its own, and the merge gate comment says so (step
  10, [Before a merge](gate.md#before-a-merge)). A pull request the owner merges by hand has had no
  whole run: only the author's run, often narrowed, is behind it, and the next train compares its counts
  with the last whole run on record before it. A failure that shows only sometimes gets fewer runs to
  show in.
- **A closing keyword only before an issue the pull request completes:** see
  [Issues first](#issues-first).

