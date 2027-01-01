# Running a team from a pinned release

A team normally runs from the checkout of fabrikito it was started from. Its seats call that
checkout's `fabrikito` for `say`, run its hooks, load its plugin, and keep their state under its
`.state/<team>/`. So every change that lands in that checkout reaches the running seats at once,
mid-task. To keep a team on a known version while this repository keeps changing, run it from a
checkout of its own, fixed at a release, and upgrade it only when you choose to ([#189](../../../issues/189)).

The placeholders below stand for your own paths and names:

| Placeholder | What it is |
|---|---|
| `<install>` | Your main checkout of fabrikito. |
| `<release>` | A tag or a commit of fabrikito, for example `v0.4.0`, the latest release tag. Release tags are annotated. The messages of `v0.1.0` to `v0.3.0` hold that release's notes, including any change to the state layout; from `v0.4.0` the notes are the release's page in `docs/` ([Release notes: 0.4.0](release-0.4.0.md)), and the tag's message holds only its name. Creating and pushing a tag is the owner's step. A commit works the same way, and `check` names a lightweight tag as well as an annotated one. |
| `<releases>` | A folder outside `<install>` that holds one checkout per release, for example `<releases>/fabrikito-<release>`. |
| `<state>` | The team's state folder, outside every checkout, on the same volume as `<install>`. |
| `<team>` | The team's name (`team:` in the team file). |
| `<name>` | The project's folder under `projects/`, the one the team file's prompt paths name. |

## What comes from where

Every path a seat uses comes from the checkout whose `fabrikito` ran `up` for it, and stays fixed
until that seat restarts:

| What | Where it comes from |
|---|---|
| `say` | The seat's `TEAM_SCRIPT` (set in its tmux session) and the `fabrikito` path in its prompt. Both name that checkout's `fabrikito`. |
| Hooks | The seat's settings name that checkout's `lib/session_start.sh`, `lib/log_message.sh`, `lib/stop_gate.sh`, `lib/turn_state.sh` and `lib/access_check.sh`. |
| Plugin | The seat's launch script passes `--plugin-dir` with that checkout's `plugin/`. |
| Knowledge pages | `/fabrikito:knowledge` and its pages are files in that checkout's `plugin/skills/knowledge/`, loaded with the plugin, so a team reads its release's pages. |
| Prompts | Rendered at `up` from that checkout's `roles/` and the team file's prompts. |
| State | The team file's `state:`, here `<state>`, so every release shares one state folder: progress notes, the message log, triage records, the gate's counters and the team's copies of claude. Without `state:`, that checkout's `.state/<team>`, which can be a symlink to `<state>` (the older way, [below](#set-up-a-release-checkout)). |

`./fabrikito check` prints the checkout it runs from and its `git describe`, for example
`install   : <releases>/fabrikito-<release> at <release>`. A checkout with uncommitted changes ends
in `-dirty`.

Name the state folder in the team file, `state: <state>` ([#264](../../../issues/264)). `up`, `check`, `say`,
the hooks and every seat read it from there, so no link is needed and every release of the team file
points at one folder. Do not use `TEAM_STATE_DIR` for a pinned team: it is for throwaway teams and
tests, and wins over the key. (`up` gives the seat's session the folder it used only when it had
`TEAM_STATE_DIR` in its own environment.) `check` prints the state folder and where it came from, and
warns when the default `<checkout>/.state/<team>` also exists and leads somewhere else: the key moves
nothing, so a team that adds it to a running team's state moves the old folder there first. Running
seats keep their old settings until they restart. Stop them before the folder moves: once the team's
state folder is another one, `down` and the other commands that reach a seat stop at a seat started
with the old one, until it is handed over with the command the refusal prints
([`sessions`](team-file.md)).

## Set up a release checkout

1. Make the checkout from your main checkout:

   ```
   git -C <install> fetch --tags
   git -C <install> worktree add --detach <releases>/fabrikito-<release> <release>
   ```

2. Copy the team file, its host file if it has one, and the project's prompts into it. All are
   git-ignored, so the checkout starts without them. The host file ([#768](../../../issues/768)) is read
   from beside the team file: left behind, the release would run on the team file's own `state:` and
   `repo.path`, which can be another state folder, and start a second set of seats beside the first:

   ```
   cp <install>/teams/<team>.yaml <releases>/fabrikito-<release>/teams/
   [ ! -e <install>/teams/<team>.host.yaml ] || cp <install>/teams/<team>.host.yaml <releases>/fabrikito-<release>/teams/
   mkdir -p <releases>/fabrikito-<release>/projects
   cp -pR <install>/projects/<name> <releases>/fabrikito-<release>/projects/
   ```

   Make `projects/` first: a new checkout has no `projects/` folder, so without it `cp` makes
   `projects/` itself the copy of `<name>`. The prompts then land at `projects/project.md`, not
   `projects/<name>/project.md`, and `check` fails with `prompt file not found`
   ([#218](../../../issues/218)). `teams/` needs no `mkdir`, because it is tracked (it holds
   `example.yaml`).

   Keep the prompt paths in the team file relative to it (`../roles/common.md`, `../projects/<name>/...`),
   so each checkout uses its own copy. An absolute path keeps pointing at whichever checkout it names.
   The team file must sit in that checkout's `teams/`, or `up` treats the team as a throwaway one
   ([Throwaway teams](commands.md#throwaway-teams)).

3. Point the checkout at the shared state folder. Add `state: <state>` to the team file (once; each copy
   of the file carries it), and no link is needed. A team that runs without `state:` links the folder
   in instead (optional, the older way, which `state:` replaces):

   ```
   mkdir -p <releases>/fabrikito-<release>/.state
   ln -s <state> <releases>/fabrikito-<release>/.state/<team>
   ```

From then on, run every command for this team with that checkout's `fabrikito` and team file:
`<releases>/fabrikito-<release>/fabrikito -c <releases>/fabrikito-<release>/teams/<team>.yaml <command>`.

A seat protects the checkout it runs from by its paths, and no other. A release checkout is a worktree
of your main checkout, so another team on this machine, one working on fabrikito above all, could edit
it and change the code the pinned team runs at its next start; and the pinned team's own seats could
edit a sibling checkout, the one a rolling upgrade restarts them into among them
([#195](../../../issues/195), [#221](../../../issues/221)). Name the releases folder in every team file on
this machine, the pinned team's own included, or in each one's host file, since it is a path on one host:

```yaml
releases: /path/to/releases
```

Every seat of those teams then gets an `Edit` deny on every checkout in the folder, written as globs under
it (`/path/to/releases/*/lib/**`), in both spellings of the folder:

- each checkout's `fabrikito`, `factory.sh`, `lib/`, `roles/` and `plugin/`: what a pinned team runs;
- its `teams/` and `projects/`: the team file and prompts a pinned team starts from at its next `up`
  (you copy them in from a terminal, which a deny does not stop);
- for a team that does not run from a checkout in the folder, its `.state/` too, which covers a pinned
  team's state reached through a link there.

A checkout added to the folder later, as a rolling upgrade adds one, is covered by the rules already
written, with no edit to a team file and no restart. A team that runs from a checkout in the folder gets
no `.state/` deny: its own progress notes may be reached through a state link there, and a deny wins over
the allow the seat's settings give its note ([#219](../../../issues/219), [#264](../../../issues/264)). If a
deny does cover a seat's real note path, `check` warns, naming the seat and the rule.

The key names one folder. Keep every release checkout on this host in it, each one itself: a link in the
folder to a checkout elsewhere is named only as spelled through the folder, so `check` warns about it and
does not count it. For a checkout kept anywhere else, add a deny on its folder by hand to the files of the
teams that do not run from it, as before the key: `deny: ["Edit(//path/to/other/releases/**)"]` (an
absolute path takes `//` in a rule), never in the file of a team that runs from it, where it would cover
its notes through a state link.

Two or more pinned teams can share the folder. Give each of them `state:` and remove the state links from
their checkouts (step 3's older way): a team that runs from the folder has no `.state/` deny there, so
another pinned team's state reached through a link in its checkout would be covered only by an
`other_teams` entry that names the link, and not even then when `check` also finds that state folder
beside this team's own: the found folder's own path is the one denied.

`check` prints the folder and the number of checkouts in it (`releases  : <folder> (<n> checkouts)`), the
number of these denies in each seat's line, and a warning for anything in the folder that is not a
fabrikito checkout and for each link that leads out of it: the folder is for release checkouts only.
`check` and `up` refuse a folder that is not an absolute path (`/...`, `~` or `~/...`, with no `..`) or is
not there, `/`, one that is or holds the storage volume, and one that is, holds or sits inside, by either
spelling, the team's repository, a seat's working folder, the state folder or a seat's temp folder. A team
that keeps its state in its release checkout (no `state:`, the older link way) names its state folder with
`state:` before it sets `releases:`. `down`, `status`, `say` and the other commands that reach a running
team check only the value's form, so a running team can still be stopped.

What the denies do not cover:

- git: `git worktree remove` or `prune` from another team's seat removes a checkout, and git writes
  into a checkout as into any worktree;
- a command that writes another way, as for every `Edit` deny ([Safety](safety.md));
- a checkout outside the folder, or reached through a link in it.

The shared `<state>` folder, which holds the pinned team's notes, log and records, needs the same care
in both directions, and fabrikito finds neither direction itself. It finds another team's state only
as a real folder beside its own: `<state>` is not beside the other teams' folders, and the pinned
team's checkout holds only a link to it, which is never followed. So list them under `other_teams` (see [Safety](safety.md)), in **both** team files:

- in every other team's file, the pinned team's `<state>`:
  `other_teams: [{ state: /path/to/state }]`;
- in the pinned team's file, each other team's state folder, for example
  `other_teams: [{ state: <install>/.state/<other team> }]`.

A listed folder that doesn't exist yet, or is still empty because that team hasn't run `up`, is
accepted, and `check` says so. If the pinned team works on fabrikito itself, so that its
`repo.path` is `<install>`, it may still list `<install>/.state/<other team>` although that is inside
its repository: a team's state folder whose parent is a real folder named `.state` is the one thing
inside its own work that a team may list. That holds only once the other team has run `up`: until then
the folder is missing or empty, and such a folder inside the repository is refused.

Each seat then gets a Read deny on the listed team's triage records, message log and notes, and an Edit
deny on the whole folder, from its next start. Add `observers: [<role>]` to an entry for a role the
owner allows to read that team's log and notes. That log can carry private security reports sent to
the EM, so an observer treats it as a possible security finding not yet rated and sends the EM and one
triage holder (`sec` by default) only a pointer: see
[Safety](safety.md). The observer's prompt says so too ([#225](../../../issues/225)). Run `check` with
each team file to see the denies.
Like the other rules, these are accident guards: a shell command that reads or writes there another
way is not stopped.

## Move an existing team to a release (once)

The team's state is moved, not copied, so nothing is left behind:

1. Ask every seat to write its handoff (the `fabrikito:handoff` skill), and wait until each has.
2. Note what to check afterwards: the number of files in `<install>/.state/<team>/notes/`, the last line
   of `<install>/.state/<team>/messages.log`, and the number of records in `triage/`, if there is one.
3. Stop the team from the main checkout: `<install>/fabrikito -c <install>/teams/<team>.yaml down --yes`.
4. Move the state folder: `mv <install>/.state/<team> <state>`. `<state>` must not exist yet: if it
   does, `mv` puts the folder inside it, at `<state>/<team>`, and the link would then point one level
   too high, so `up` would start with no notes and no log. Check right after the move that
   `<state>/notes/` and `<state>/messages.log` exist. On one volume, the move is a rename, and nothing is
   copied or lost. To another volume, `mv` copies and then deletes: do it only with every seat down, and
   check the counts before you rely on it.
5. Set up the release checkout as above, steps 1 to 3.
6. Move the team file out of the main checkout's `teams/`, so the main checkout cannot start this team
   by mistake.
7. Check that nothing was lost: the same number of notes in `<state>/notes/`, the same last log line, and
   the same triage records.
8. Run `check` from the release checkout, then `up`. `up` writes new settings, prompts and launch
   scripts, and a new copy of claude if needed. The notes, the log and the records carry over, and each
   seat's prompt names its note through the link.

## Upgrade to a newer release (rolling)

1. Set up a checkout for the new release, with `<new>` for `<release>`: steps 1 to 3 of
   [Set up a release checkout](#set-up-a-release-checkout), the `mkdir` of `projects/` included, linked
   to the same `<state>`.
2. For each seat in turn, once it has written its handoff:

   ```
   <releases>/fabrikito-<new>/fabrikito -c <releases>/fabrikito-<new>/teams/<team>.yaml down --yes <role>
   <releases>/fabrikito-<new>/fabrikito -c <releases>/fabrikito-<new>/teams/<team>.yaml up <role>
   ```

3. When no seat runs the old release, remove its checkout (below).

A seat not yet restarted keeps running the code it started with: its `say`, hooks and plugin all name
the old checkout, which the upgrade does not change. So keep the old checkout in place until its last
seat has restarted. To see which release a seat runs:
`tmux show-environment -t '=<prefix>-<role>:' TEAM_SCRIPT`.

During the overlap, old and new seats share the state folder: the message log, the notes, the locks
`say` takes and the claude copies. They can message each other, and both write the same log. The
commands of one copy of the team file reach the seats the other copy started, because a session is the
team's by the state folder and the repository `up` stored in it, not by the path of the team file
([`sessions`](team-file.md)). That is safe only while the two releases agree on two things:

- **The state layout.** If the new release's notes (up to 0.3.0 its tag's message:
  `git -C <install> tag -n99 -l <new>`, and for 0.3.0 also [Release notes: 0.3.0](release-0.3.0.md),
  step 3; from 0.4.0 its page in `docs/`) say it changed what is kept in the state folder, or how,
  upgrade with a full restart instead. [Release notes: 0.4.0](release-0.4.0.md#when-you-upgrade) says
  a team on a pinned release restarts as a whole.
- **The team file.** Each checkout has its own copy of the team file, and an old seat's `say` reads the
  old copy. A changed team file (a role added or removed, a changed prefix or session name, a changed
  roster) needs a full restart, not a rolling one.

A full restart: handoffs, `down --yes` from the old checkout, then `up` from the new one.

A pinned team gets a new team-file key by moving to a release that has it. `check` on an older release
rejects the key as unknown, `roles.<id>.tmpdir` ([Temp files](team-file.md#temp-files)) for one. So add it
only to the new checkout's copy of the team file. That key changes no roster and an old seat never reads it
from the new copy, so a rolling upgrade is enough, and each seat picks it up when it restarts.

## Remove an old release checkout

Once no seat runs it, remove the state link and the team file by their exact paths, then the checkout:

```
rm <releases>/fabrikito-<old>/.state/<team>
rmdir <releases>/fabrikito-<old>/.state
rm <releases>/fabrikito-<old>/teams/<team>.yaml
git -C <install> worktree remove <releases>/fabrikito-<old>
```

Removing the link deletes the link, never the shared state it points to. (In the live check on #189,
`git worktree remove`, with or without `--force`, also deleted only the link when it was left in
place. Remove it by its path anyway, so nothing relies on that.) Git-ignored files do not stop
`git worktree remove`, which deletes them with the checkout, the copied project prompts included.

Updating Claude Code is unchanged: see [Updating Claude Code](updating-claude-code.md). The
copies of claude live in the shared state folder. From 0.5.0 on, a copy's folder names the platform
as well as the version (`bin/claude-<version>-<os>-<machine>/`, [#704](../../../issues/704)), so a
release before 0.5.0 and one from 0.5.0 on each make a copy of their own; releases on the same side of
that line share theirs.
