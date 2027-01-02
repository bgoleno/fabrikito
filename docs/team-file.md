# The team file

A team is one YAML file. This page explains its parts and how a new worktree is set up.
[`teams/example.yaml`](../teams/example.yaml) documents every key in comments: it is
the reference for each key, and the file to copy.

## Its parts

- `repo`, `project`, `owner`: the local checkout, its GitHub repo (`owner/name`), the GitHub Project the
  team tracks work on, and the human it works for. The prompts name them, so this is the only edit to
  retarget a team. `repo.gate` is the repo's pass/fail command: see [The gate](gate.md).
  `repo.docs_repos` (optional) lists up to 10 more repositories (`owner/name`, none equal to
  `repo.github`, none twice) that a Technical Writer seat may change; `check` lists them and every prompt
  can name them as `@@DOCS_REPOS@@`. fabrikito makes no checkout of them and adds no permission rules
  for them: see [Safety](safety.md). The writer clones one under its own `TMPDIR`, which is outside the
  seat's working directory, so in a permission mode that prompts, an edit there waits for a human unless
  a permission rule allows it. Give the writer seat a `tmpdir` ([Temp files](#temp-files)), so that its
  clones are in one known folder a rule can name.
- `storage`: `volume` and `root`. Every worktree is created under `<volume>/<root>/`. The volume must be
  mounted, checked from the mount table when a worktree is created; the launcher never falls back to
  another disk. It must be a mount point itself, as written, not a link to one: on macOS the
  `/Volumes/<name>` link to the boot disk does not qualify as `storage.volume`, though a `state:` path
  may use it. On Linux, see [Storage on Linux](#storage-on-linux).
- `team`: the team's name. Keep it unique among your team files. A role's temp folder ends in
  `/<team>/<role>` ([Temp files](#temp-files)) and the default state folder is `<install>/.state/<team>`, so two
  team files of one name share the temp folder of every role they both have, and the state folder unless one
  sets `state:`. Each seat has an `Edit` allow on its own temp folder and may remove files there, so a seat of
  one team then reaches the other team's files ([#241](../../../issues/241)). `check` warns about another team
  file under `teams/`, subfolders included, with the same `team:`, naming both files and the roles whose temp
  folders are one folder (a host file can move them apart), and about one whose roles' temp folders are this
  team's under another name. A file it cannot read or parse, or whose host file it cannot, is named as one it
  could not compare ([#827](../../../issues/827)). It is a warning, not a refusal. `check` does not see the team
  files of another install, such as a pinned release's `teams/` ([Running a team from a pinned
  release](pinned-release.md)).
- `state` (optional): the team's state folder (settings, launch scripts, prompts, message log, progress
  notes, triage records), an absolute path or `~/...`. Without it, `<install>/.state/<team>`. `up`,
  `check`, `say`, the hooks and every seat read it from the team file, so a team run from a pinned
  release needs no link in each release ([Running a team from a pinned release](pinned-release.md)).
  Precedence: `TEAM_STATE_DIR` (throwaway teams and tests), then the host file's `state` ([The host
  file](#the-host-file)), then the team file's `state`, then the default; `check`
  prints the folder and which of the three it is, and `up` prints it before it writes anything. The
  folder `TEAM_STATE_DIR` names is held to the same refusals as the key's (below), by every command,
  and an empty or relative value is refused: an empty one would mean the folder the command runs in.
  When it names a folder that is not this one, `up` also refuses it if the folder's record names
  another team file, or if it holds anything and has no record, unless `up --state-from-env`
  ([The state folder from the environment](commands.md#the-state-folder-from-the-environment)). The key moves nothing, so a team that adds it to an
  existing state folder moves that folder first; `check` warns when the default folder is still there
  and is a different one. Running seats keep the state folder they started with until they restart,
  and a command run with another one stops at them (`sessions`, below): stop the seats before the
  folder changes, or hand each over with the command the refusal prints.
  `check` refuses a relative path, the home folder or a folder holding it, a folder inside the
  repository, a seat's working directory, the worktree folder or a checkout of fabrikito (a folder under
  `<install>/.state/` is allowed, and only there), a volume that is not mounted, and a folder that is, holds or sits
  inside another team's state folder (one in `other_teams` or one `check` finds by its `settings/`,
  `launch/` and `prompts/`). The other teams `check` finds are the folders beside the state folder, so
  a state folder shared with other teams' folders in one parent treats them as other teams.
- `message_check` (optional, [#332](../../../issues/332)): `off` (the default, and when absent), `warn` or
  `enforce`. With `warn`, `up` makes a team key in `<state>/key/` before any seat starts, and a full `down`
  removes it; a seat's message to a teammate goes out tagged with it ([#333](../../../issues/333),
  [Tagged messages](messaging.md#tagged-messages)), and each seat checks every peer's message as it arrives,
  marking it verified or not and blocking none ([#334](../../../issues/334),
  [Checked on arrival](messaging.md#checked-on-arrival)). `check` shows the mode
  on its `messages` line when it is not `off`, and `status` says whether a key exists and since when.
  Every command refuses a value that is no mode (YAML reads a bare `on` or `yes` as `true`, which is
  refused; a bare `off` is `off`). `check` and `up` also refuse `enforce`, and a key folder or file that is
  a link or not the user's own with owner-only access; `down` and `status` still run with those. With the
  mode not `off` they refuse a seat set to a permission mode the tag does not cover (`plan`, `manual`;
  [Tagged messages](messaging.md#tagged-messages) lists those it covers), and a seat in `auto` with a
  `deny` or `ask` rule on `SendMessage`; `check`
  names each seat in `auto`, whose messages to teammates skip auto mode's review. With
  seats of the team running and no key, `up` makes none and refuses: a seat started with `off` has no deny
  on a key, so run a full `down`, then `up`. With `off` and no key folder, nothing of the team's own
  changes: no key, and the same rules, prompts and `check` output as before. The one difference is the
  `Read` deny on each other team's key that every team's seats get. A key folder left from an earlier run
  while the mode is `off` still gets this team's denies, until a full `down` removes it.
  [Safety](safety.md) says what the key proves and what it does not.
- `sessions`: tmux name prefix, an optional claude `wrapper`, `args`, and an optional default `model`,
  `effort` and `permission_mode`. Unset means the flag is omitted and the seat inherits
  `~/.claude/settings.json`. `sessions.claude.auto_memory` (default `false`: Claude Code's auto memory
  is off in every seat) and `sessions.claude.agent_teams` (default `false`: Claude Code's experimental
  agent teams are off in every seat, [#12](../../../issues/12)) take `true` or `false`; a role's own
  `auto_memory` or `agent_teams` overrides them for its seat ([Safety](safety.md) says what each one
  sets). `check` and `up` refuse a prompt in `args` (`-p`, `--print`, `--prefill`,
  `--cloud`, a word that is no flag's value, or an item over two lines): it would reach every seat as its first turn with no label, as if the owner had
  typed it. They also refuse any control character (a line break, a carriage return, a tab, an escape) in an
  `args` item or a `model` value, which reaches claude the same way ([#154](../../../issues/154)). `sessions.claude.plugin` (default `true`) loads the fabrikito plugin into
  every seat: see [The fabrikito plugin](plugin.md). Two teams on one tmux server need two prefixes:
  `up` stores its state folder and `repo.github` in each session it starts, and `up`, `down`, `say`,
  `flush`, `attach`, `view` and `titles` stop at a session whose stored state folder or repository is
  not their own, naming the value that differs and the `tmux set-environment` command that hands the
  session over (a session started before these were stored has neither, and is taken for the seat
  until it next starts). One team file run with another state folder (`TEAM_STATE_DIR` on `up` and
  not on `down`) is stopped the same way. The state folder is stored as its path and again as hex
  digits, and the hex copy is the one compared, because tmux 3.0 to 3.4 print a path that holds a `$`
  before a letter, `_` or `{` with a backslash added ([#505](../../../issues/505)). A session
  started before the hex copy was stored is compared by the path: on those tmux versions, with such a
  state folder, the team's commands stop at it as at another team's, until it restarts or is handed
  over with the command the refusal prints, which sets both.
- `sessions.tmux_server` ([#320](../../../issues/320), [#323](../../../issues/323)): which tmux server
  the seats run on.
  - `own` (also when the key is absent, since 0.5.0): a server of the team's own, at the socket
    `<state>/tmux/server`. Every command finds it from
    its state folder alone (the team file's, or the one `TEAM_STATE_DIR` names), whatever `TMUX` or
    `TMUX_TMPDIR` say, so `down` finds the seats only in the state folder `up` used. A
    `tmux kill-server` run against another server, the default one or another team's, ends none of the
    team's seats ([Safety](safety.md)).
    `check` prints the socket and its length. `check` and every command that reaches the server refuse
    a socket path longer than tmux takes (103 bytes on macOS, 107 on Linux) and a `tmux/` folder that
    is a link, not a folder, not yours, open to others, or holds a link named `server`
    ([Troubleshooting](troubleshooting.md#check-or-up-stops-refusing-to--with-sessionstmux_server-own)).
    A team file outside `teams/` runs in this mode only with a state folder of its own, or with
    `--real-team`, which runs it on the server in its state folder: for a copy of a real team's
    file, the real team's server ([Throwaway teams](commands.md#throwaway-teams)).
    Reach the server yourself with `tmux -S <the socket check prints>`, for example
    `tmux -S <socket> ls`.
  - `default`: the server a plain `tmux` reaches from the shell that runs fabrikito, as before 0.5.0,
    when it was also the value with no key. A team file that leaves the key out moved to its own server
    in 0.5.0: stop such a team with the old version before you upgrade
    ([Release notes: 0.5.0](release-0.5.0.md)).

  Keep `sessions.prefix` unique on the machine in either mode: Claude Code's `SendMessage` addresses a
  seat by its session name across every server. To switch a running team from one server to the other,
  run `down` first, then change the key and run `up`. Each command looks on the server the key names,
  so with the key changed under running seats it does not find them. `up` then starts no seat at all
  when a seat it would start has a worktree that a running seat works in; only when every seat it would
  start works in a project folder does it start them, each a second session beside the running one
  ([The commands](commands.md#the-commands)). Two team files in `teams/` with one state folder (the same `team:` and no `state:`, or
  one `state:`) share one team's records and, in this mode, one server: `check` names the other file.
- **Removing or renaming a role, or changing `sessions.prefix` or a role's `session`,** changes the
  session names the file gives, while the seats started from the old file keep running under their old
  names. Run `down` before the edit and `up` after it. If the file was edited first, `status` names each
  such seat on a `LEFTOVER` line and `down --yes` stops it ([Commands](commands.md#the-commands)).
- `permissions` (`deny`, `ask`, `allow`), at the top level and per role: see
  [Safety](safety.md). fabrikito adds no rule that names the launcher. The prompts show the launcher's path
  shell-quoted when it holds anything but letters, digits, `_ - . , : + / @` and non-ASCII characters (#728):
  `'/Volumes/Your Drive/fabrikito/fabrikito' status`, not `/Volumes/Your Drive/fabrikito/fabrikito status`. So a
  rule you write for the launcher's commands names it in that quoted form, the form a seat types. A rule with a
  `*` between the launcher's name and its command matches both forms (#731). For example, to stop a seat from
  stopping the team: `deny: ["Bash(*/fabrikito* down*)"]`. The `*` after `/fabrikito` matches the `'` that
  closes a quoted path, or nothing after a bare one, so the rule matches
  `/Volumes/YourDrive/fabrikito/fabrikito down` and `'/Volumes/Your Drive/fabrikito/fabrikito' down` alike;
  `Bash(*/fabrikito down*)` would miss the quoted one. A deny, not an ask, so that a seat is refused at once
  instead of waiting at a prompt. Each `*` matches any text, so the rule also denies any command with
  `/fabrikito` in it and ` down` after that, such as a `say` whose message holds the word, or a `grep` for
  `/fabrikito down`: write those another way.
- `mcp_servers` (optional) and `roles.<id>.mcp`: the optional tool servers (MCP) a seat gets
  ([#242](../../../issues/242)). A seat gets none unless its role's `mcp:` names one. `mcp_servers` maps a
  name (letters, digits, `-` and `_`, no double underscore, no underscore at either end) to a definition in
  the shape of an entry of a `.mcp.json` file, with a `command` or a `url`; write `${VAR}` for a secret,
  never its value. A role's `mcp:`
  is a list of those names, with `browser` for the browser tools and the names of Claude Code's account tools
  (`Artifact`, `ArtifactData`, `ArtifactComments`, `RemoteTrigger`, `SendToProject`, `SendToProjectContext`, `DesignSync`,
  denied to a seat unless named, [#897](../../../issues/897)), or the word `inherit` for everything your own
  Claude Code configuration loads. `roles.<id>.mcp_no_ask: [browser]` takes away the ask that comes with
  the `browser` grant. A team file without these keys keeps working, with no server in any seat. `check`
  lists each seat's grant, and a seat picks up a change at its next `up`: see
  [Safety](safety.md#tool-servers-a-seat-is-granted).
- `other_teams`: other teams' state folders that aren't beside this team's own, each with the
  `observers` allowed to read its log and notes. That log does not hold the body of a message to or from
  `sec` (#227), but it can still carry private security reports sent to the EM, so an observer treats it
  as a possible security finding not yet rated and sends the EM and one triage holder (`sec` by default)
  only a pointer: see [Safety](safety.md).
- `releases` (optional): the folder that holds one fabrikito checkout per release ([Pinned
  releases](pinned-release.md), [#195](../../../issues/195)). Every seat gets an `Edit` deny, by glob under
  the folder in both spellings, on each checkout's code (`fabrikito`, `factory.sh`, `lib/`, `roles/`,
  `plugin/`), team files (`teams/`) and prompts (`projects/`), and, when the team does not run from a
  checkout there, on its `.state/` ([Safety](safety.md)). An absolute path (`/...`, `~` or `~/...`, with no
  `..`) to a folder that is there; it may not be `/`, nor be or hold the storage volume, nor be, hold or sit
  inside the repository, a seat's working folder, the state folder or a seat's temp folder. `check` prints
  it with the number of checkouts in it, and warns about anything there that is not one and about each
  link that leads out of it. One folder per team file: keep every release checkout in it. Without it,
  nothing changes.
- `limits` (optional): memory limits for the host's reserve, the team, each seat and each job, the age
  at which a detached job is to be stopped, variables for each job, and the watch interval
  ([design, section 3](design-resources.md#3-the-limits-and-the-team-file)). The memory watcher
  ([How it works](how-it-works.md#the-memory-watcher)) enforces the team's, each seat's and each job's memory
  limits; the reserve, `max_age` and `env` are not enforced yet. `check` reads them, refuses a value it cannot use (naming the key), and prints the host's RAM (from
  `sysctl` on macOS, `/proc/meminfo` on Linux), the reserve, the team's limit and each seat's memory and
  job limits. Sizes take `M`, `G` or a percentage of RAM. The defaults: a reserve of 25%; an `auto` team
  limit of RAM minus the reserve, divided by the teams `check` adds up (this one, `other_teams` and the
  ones it finds, up or not); an `auto` seat limit of the larger of half the team's limit and the job limit
  plus 1 GB for the seat's `claude`, never more than the team's; a job limit of 2.5 GB. `check` warns when
  the teams' limits add up to more than RAM minus the reserve (it counts another team at its `auto`
  share, as it cannot read that team's file), and when the team's limit (`auto` or not) or a seat limit
  set in the file is under the job limit plus 1 GB. `roles.<id>.limits` overrides `memory` and `job` for one seat. The role ids
  `watch` and `fabrikito`, and a session named `<prefix>-watch`, are reserved for the memory watcher.
- `display` (optional): the iTerm view ([The iTerm view](commands.md#the-iterm-view); macOS only) and
  how many lines a seat keeps.
  - `iterm` (`true` or `false`, default `true`): whether `up` opens the view.
  - `primary`: the role id shown on the left, default the first role.
  - `window` (`full` or `keep`, default `full`): whether the window is sized to its screen.
  - `scrollback` (a whole number of lines, or `inherit`; default `1000`): the lines each pane of the
    view keeps in iTerm2, through an iTerm2 profile of the team's own that `view` writes
    ([Scrollback](commands.md#scrollback), [#427](../../../issues/427)). `inherit` writes no profile:
    the panes use your default iTerm2 profile, and `check` warns when that one keeps unlimited
    scrollback.
  - `history` (a whole number of lines, default `10000`): the lines each seat's tmux pane keeps. `up`
    sets tmux's `history-limit` for the seat's session only, on macOS and Linux alike.
- `prompts.common` and a per-role `prompt` (file) or `prompt_text` (inline). Placeholders such as
  `@@ROSTER@@`, `@@GITHUB_REPO@@`, `@@PROJECT_URL@@` and `@@WORKTREE_ROOT@@` are filled in per seat.
- `prompts.project` (optional): a file with your project's specifics, such as what the product is,
  folders that are off limits, a running instance never to touch, the gate and the merge procedure.
  Every seat's prompt is the common prompt, then this file, then the role's prompt and skills, so a
  team can keep the shipped prompts and add only this. It takes the same placeholders, may not
  contain a `[from ...]` label (nor may a kickoff), read by the rule `say` uses
  ([Messaging](messaging.md), #663), and seats may not edit it. `check` shows it, with the longest rendered
  prompt, and warns when a seat's prompt goes over 199 lines, the limit for every seat
  ([#117](../../../issues/117)). This file adds its own lines and one blank line to every seat's prompt.
  The shipped writer leaves room for a file of 15 lines ([#347](../../../issues/347)). When the file takes
  a seat over the limit, move procedure out of it into a skill or a docs page the prompt points to, or
  shorten it. Without it, prompts are unchanged.
- `roles`: ordered; each has `title`, `workdir` (`project` folder or `worktree`), a prompt, and
  optional `model`, `effort`, `session`, `kickoff`, `summary`, `skills`, `tmpdir`
  (see [Temp files](#temp-files)), `triage`, and `mcp` with `mcp_no_ask` (above).
- `workdir.name` (a `worktree` role): the worktree's folder name under the storage root, `team-<role id>`
  by default. It must be unique in the file: `check` refuses two roles that resolve to one working
  folder when either is a worktree seat (a copied role block that kept its `name:`, a `name:` equal to
  another role's default folder, or a `project` path that is a worktree seat's folder), naming both,
  with the folders compared as real paths ([#411](../../../issues/411), [#710](../../../issues/710)).
  Two `project` roles on one folder pass, with a note. The commands that stop, list or message a running
  team do not refuse it. `check` and `up`
  also refuse a link at a worktree seat's path, whatever it leads to. And `up` starts a worktree seat
  only in a worktree of `repo.path` of its own: an existing folder at its path that is not one (a clone
  of its own, a folder inside another repository or inside the main checkout, or the main checkout
  itself) is refused, named, with how to move it aside.
- `session` (per role): the seat's tmux session name, in place of `<prefix>-<role id>`. It may not hold a
  `.`, a `:` or a `#`, and must not start with `$`. In a tmux target a `:` ends the session's part and a leading
  `$` makes a session id, so no command could reach the session by its name. Some tmux builds (Ubuntu
  24.04's) turn a `.` into `_` when they make the session, and tmux reads a `#` there as the start of a format
  ([#709](../../../issues/709)), so the seat would run under another name. Every command refuses such a name,
  naming the key ([#461](../../../issues/461)), so a team file is valid on every host or on none.
  Every command acts only on the session whose name is exactly the seat's, by that session's id: tmux would
  otherwise take a name that is a terminal's (`ttys003`, `pts/3`) for the session of the client attached on
  it, when no session has that name ([#709](../../../issues/709)).
- `triage` (per role): `true` or `false`, whether the role holds the security-triage record folder,
  `<state>/triage/`: it may read and write the records there, and `up` makes the folder when any role
  holds it. Without the key only the role with id `sec` holds it. Set `triage: true` on a second
  security seat; `triage: false` takes the folder from `sec`. The role with id `em` reads the records
  and may not hold them, so `triage: true` on it is refused. Every other seat is denied the folder.
  The holders are also the seats the shared rules send a possible security finding to, beside the EM,
  and the ones that rate it (`@@TRIAGE@@` in `roles/common.md`, [#554](../../../issues/554)): each signs
  its triage lines with its own role id, and the merge train counts a clearance, and the review of a
  security-sensitive change, only from a holder. The role prompts name them too where a finding, a
  marker or that review goes ([#616](../../../issues/616)). With no holder at all, the rules still name
  `sec`, and `check` warns, since no seat can then write a triage record.
  `check` names the holders and each seat's access. See [Second security seat](safety.md#second-security-seat).
- `idle_on_stop` (per role): `true` or `false`, off by default; `teams/example.yaml` sets it on `em`. When that
  seat ends a turn and the list of seats without work holds an entry it has not been shown, its stop is sent
  back once with the list ([#317](../../../issues/317)). `display.idle_recheck` (default `60m`, at least one
  minute) is how long after it showed a blocked seat it shows that seat again. See
  [The reminder on the manager's stop](workflow.md#the-reminder-on-the-managers-stop).
  A role added while the team runs is started by the next `up`, but the seats already running do not
  know it until they are restarted: see [What `up` does](how-it-works.md#what-up-does), step 4.
- `review` (optional): `review.knowledge` lists the role ids that review a pull request that changes a
  file under `plugin/skills/knowledge/`, for example `review: { knowledge: [tl, dw, sec] }`. fabrikito
  ships no fixed set. The list must name at least one role, each a role id of this team, none twice.
  Every seat's prompt names the set, in those roles' rows of the roster (which a prompt holds through
  `@@ROSTER@@`), and `check` shows it on its `reviews` line. It only adds reviewers:
  - `fabrikito:review-pr` lets a named seat that is not otherwise a reviewer review such a pull
    request, and no other; a tech lead or security engineer in the set reviews every pull request, as
    before;
  - `fabrikito:assign` adds the set to `Reviewers:` for work that changes those pages, except the
    role it gives the work to;
  - `fabrikito:merge-train` requires each of them for such a pull request, keeping every reviewer it
    already requires (a tech lead always, `sec` for a security-sensitive file).
  - A member of the set who wrote the pull request is not required (the owner's rule). The other
    reviewers' verdicts say so on a line `Author: <role id> (review.knowledge)`, and
    `fabrikito:merge-train` drops it only when the latest assignment record on each issue the
    pull request closes gives it the work and every such verdict at the head carries that line. A
    role the work was reassigned from stays a reviewer, and if those records name different roles,
    nobody is dropped.

  Without the key nothing changes; with it, no prompt grows a line.
- `skills` (per role): skills to name in that seat's prompt, each a name (`plugin:name` for a plugin's
  skill) with an optional note on when to use it. They are listed after the role's prompt with a note
  that a skill may not be installed; naming one installs nothing. The example team lists commonly
  useful ones from the superpowers plugin and Claude Code's bundled skills. `check`, and `up` for each seat
  it starts, warn about a `fabrikito:<name>` entry that the fabrikito plugin the team runs has no skill
  folder for (`plugin/skills/<name>/SKILL.md`), as when a team on an older release names a newer skill,
  and about every `fabrikito:` entry when `sessions.claude.plugin` is off. A warning does not stop a start.
  Other names are not checked ([#294](../../../issues/294)).
- `testing` (optional): the pace the team tests at, and overrides of its single keys. See [Testing](#testing).
- `notify` (optional, [#830](../../../issues/830)): the owner's notifier, the command `fabrikito notify` runs to
  tell the owner that a PR needs them or was merged ([Commands](commands.md), `notify`). Part A of the merge
  policy ([#828](../../../issues/828)).
  ```yaml
  notify:
    command: [/usr/local/bin/notify-owner, --topic, team]   # the program, then its arguments: no shell
    timeout: 20                                               # seconds, 1 to 120; 20 when absent
  ```
  - `command` is a list of strings, none empty, with no NUL or newline. The message is added as one more
    argument, the last.
  - **Its environment is a fixed one:** `PATH=/usr/bin:/bin:/usr/sbin:/sbin`, `LANG`, and `HOME` as the user
    database gives it for your account, and nothing else of the seat's that runs `fabrikito notify`. A wrapper
    that reads a credential from the keychain names its tools by their full paths, or finds them on that `PATH`.
  - **Where the program may be:** `check` and `up` refuse a program that is not an absolute path to a
    regular executable file with one name, or whose real path is inside a seat's working folder, the worktree
    folder, the main checkout, the state folder, a seat's temp folder or a system temp folder (`/tmp`,
    `/var/folders`, `TMPDIR` and the like): a seat writes there, so it could change what
    runs as the owner's notifier. A link from elsewhere into one of those is refused too. Every seat gets an
    `Edit` deny on the program the team file names and on the one `up` recorded, each as written and by its
    real path. A send runs the real path it checked, and only while it is still that file.
  - **What is used:** what `up` recorded when it last started a role with `may_merge: true` from outside
    every seat, never the team file as it is now. A changed `notify:` takes effect at the next such `up`.
  - `check` shows `notify    : <program> (<timeout>s), with an Edit deny on the program in every seat`, or
    `notify    : none`. The host file may not set it.

## Testing

Every seat's prompt has a generated **Testing** section that states what is run before a task, at each
head and at the merge gate ([On a pull request](gate.md#on-a-pull-request)); the skills that run or cite
the gate point to it. `testing.pace` picks the process it states, one of three presets
([#639](../../../issues/639), [#735](../../../issues/735)):

```yaml
testing: { pace: balanced }   # thorough | balanced | lean; no key is balanced
```

| | `thorough` | `balanced` (no key) | `lean` |
|---|---|---|---|
| the author at each head | every check, the test suite whole | every check, the suite narrowed to the parts the change touches | the quick checks (every check but the test suite), and the suite whole for a change to the gate |
| the new cases run red on the old code | yes | yes | yes |
| the merge gate: one whole run on the stacked pull requests | yes | yes | yes, and it is the first whole run of a change other than a change to the gate |
| before a task: cite the base's merge gate | yes | yes | yes |

- `thorough` suits a small team or a fast test suite. The merge gate still runs once on the stack, since
  pull requests that pass alone may not pass together.
- `balanced` is the process [On a pull request](gate.md#on-a-pull-request) describes. The suite is narrowed by the
  repository's own option (its contribution guide names it), and run whole where it cannot be narrowed and
  for a change to the gate.
- `lean` suits a slow suite with few pull requests in flight. A failure shows only at the merge gate,
  which then bisects the stack more often.

In every preset, reviewers and QA cite the author's results and run the suite only when the review finds a
reason. Under `lean` there is no run of the suite at the head to cite, but for a change to the gate: the
section says that reviewers and QA cite the quick checks and the red run in its place, so the gate skills,
which otherwise wait for one, do not stall ([#735](../../../issues/735)).

Next to `pace`, a team file may override single keys of the preset ([#736](../../../issues/736)). Each
replaces its own key and changes only its own sentence of the section; the rest is the preset's:

```yaml
testing:
  pace: balanced
  author_run: whole      # whole | areas | quick: what the author runs at each head (the table's first row)
  red_run: optional      # required | optional: the new cases run red on the old code, result posted
  merge_gate: whole      # whole: the one value (#639: no other until a team asks)
  pre_task: run          # cite | run: before a task, cite the base's merge gate, or run the whole gate on it
```

- `pre_task: run`: before a task a seat runs the whole gate on the base, under `run-exclusive`, and reports
  its result line in place of the citation (`fabrikito:start-task` step 4).
- `red_run: optional`: the section says the red run is optional on this team. Under `author_run: quick`,
  what reviewers and QA cite names the red run only where the author ran one.
- A combination with no whole run of the test suite before a merge, or with `pre_task: cite` and nothing
  to cite, is refused naming its keys. While `merge_gate` takes only `whole`, no team file can reach one.

`check` prints the effective settings and where they came from, for example
`testing   : pace balanced (default): author_run areas, red_run required, merge_gate whole, pre_task cite`.
An override is marked on its own field, `pre_task run (override)`; one equal to the preset's value is shown
as the preset's. Every command refuses a `testing` that is not a mapping, a key under it other than `pace`
and the four above, and a value outside its key's list, naming the key.

## The host file

A team file can run on more than one host. Each host keeps its own paths in a host file beside the team
file ([#768](../../../issues/768)), which is git-ignored as every file in `teams/` but the examples is:

- **Its name** is the team file's with `.yaml` (or `.yml`) replaced by `.host.yaml`: `teams/myteam.yaml`
  has `teams/myteam.host.yaml`. It is found beside the file the team file's path leads to, so `-c myteam`
  reaches it, and a team file reached through a link reads the host file beside the file the link leads to,
  not one beside the link. A host file named `.host.yml` is refused, naming the `.host.yaml` name it must have.
  A team file whose own name ends in neither `.yaml` nor `.yml`, reached through a link, has no host file: a
  host file beside the link is refused, naming it, since it would not be read ([#782](../../../issues/782)).
- **What it may set,** and nothing else:
  - `repo.path`, `storage.volume`, `storage.root`, `state`, `releases`;
  - `sessions.claude.wrapper`;
  - `other_teams` and `limits`, each replacing the team file's whole value;
  - `roles.<id>.tmpdir`, and `roles.<id>.workdir.path` for a `project` seat.

  `teams/example.host.yaml` is a commented example.
- **How it applies:** each value it sets replaces the team file's, for every command, hook and generated
  file (settings, launch script, prompt), and gets the same checks as the team file's own. A host file
  whose `state:` names a folder inside the repository is refused as the team file's would be.
  `TEAM_STATE_DIR` still wins over its `state:`.
- **`check`** prints the host file's path and each value it set, after the team file's line, and names
  `state: in the host file` as the state folder's source when it set one.
- **What is refused,** by every command, naming the host file and the key:
  - a key outside the list (`team:` among them);
  - a role the team file does not have;
  - a `workdir.path` for a seat that is not a project seat;
  - a key with no value;
  - a host file that is not a regular file;
  - a file that cannot be read, or a text that does not parse, each named with the step that failed.

  An empty host file sets nothing.
- **It is never a team file.** `-c` refuses one, by its path or by a name ending in `.host`. The lookups
  of team files under `teams/` (`check`'s note on another team file with the same state folder, and the
  rule for a throwaway run's state folder, #633) pass a host file over by its name, whatever it holds. For
  those lookups, another team's own state folder is the one its host file names, when it names one; a
  team whose state folder here is not known is counted as having this one: its host file is there but cannot
  be read or does not parse, or names a `state:` that is not `/...`, `~` or `~/...` (one the team's loader
  refuses), or a `.host.yml`
  is beside it. `check`'s note and the throwaway refusal then say that its state folder on this host is not
  known, and why, rather than that it is the same ([#782](../../../issues/782)).
- **A seat may not edit it,** as it may not edit the team file: its settings deny `Edit` on the host
  file, whether or not there is one yet ([Safety](safety.md)).

## Checked at load time

Unknown keys, missing prompt files, duplicate session names and unknown placeholders are errors at load
time, before anything starts. So is a team file, host file or prompt file that is there but cannot be read
(mode 000, for example): every command, `status` among them, stops with one line naming the file and saying
it could not be read, and `up` starts no seat ([#825](../../../issues/825)).

Text is UTF-8 whatever the locale (`LC_ALL=C`, cron, `env -i`): the team and prompt files, and the
values the launcher fills in from outside them (`TEAM_SCRIPT`, `TEAM_LOG`, `TEAM_STATE_DIR`,
`CLAUDE_CONFIG_DIR`, the home folder, the team file's own path), so non-ASCII paths and names work in
prompts, kickoffs and settings. Invalid UTF-8 in any of them is an error that names where it came from.

## Storage on Linux

On Linux, `storage.volume` names a mount point: a path that is the target of an entry in the kernel's
mount table (`/proc/self/mountinfo`), as written, not a link to one. That is a second disk under
`/mnt/<name>`, a drive mounted at `/media/<user>/<label>` (or `/run/media/<user>/<label>`), or on a host
with one disk, `/home` when it is a file system of its own, or `/` itself. The danger is the same as on
macOS: a drive meant for `/mnt/data` that is not mounted leaves `/mnt/data` an empty folder on the root
file system, where `mkdir` succeeds. So, as on macOS, `up` checks that the volume is mounted, and that the
folder it is about to use is on it, before it makes a worktree or a seat's temp folder, and makes nothing
if not. A `state:` path under `/mnt/<name>`, `/media/<user>/<name>` or `/run/media/<user>/<name>` needs
that mount point mounted.

**On a server, mount the disk through `/etc/fstab`.** A drive under `/media/<user>` is mounted when
someone logs in to a desktop, so on a host with no desktop login it is not there and `up` refuses. An
`fstab` entry mounts it at boot, for example (the file system's `UUID` is in `blkid`'s output):

```
UUID=<uuid>  /mnt/data  ext4  defaults,nofail  0  2
```

Then `sudo mkdir /mnt/data`, `sudo mount /mnt/data`, and give your user the folders fabrikito uses
there (`sudo chown <user> /mnt/data`, or a folder under it). <!-- fstab advice: not checked on a host yet (design-linux.md section 3) -->

`check` adds, on Linux, the volume's file-system type and two warnings, neither a refusal:

- the volume is mounted `noexec`: the gate, the bootstrap and the end-to-end test run programs from the
  worktrees and temp folders;
- the volume is vfat, exFAT or NTFS: these hold no Unix owners or modes, so the owner-only temp folders
  protect nothing ([Temp files](#temp-files)).

When the volume is `/`, `check` says so: there is no second disk that could be missing, so the check
cannot fail and protects nothing. The overlap checks of `state:` and `other_teams` ignore case on both
platforms, so two folders whose names differ only in case count as one, as they are on an exFAT drive.

## Temp files

`roles.<id>.tmpdir` sets where a seat's temp files go. The launch script exports two variables from it,
so the setting belongs to the seat and not to the tmux server, whose environment holds one value for
every team on it:

```yaml
storage: { volume: /Volumes/<drive>, root: Projects/myteam-worktrees }
roles:
  fs1:
    tmpdir: /Volumes/<drive>/tmp/myteam/fs1
```

- `TMPDIR=<tmpdir>`. `mktemp "$TMPDIR/name.XXXXXX"` creates its file there. Give `mktemp` that explicit
  template: a bare `mktemp` was seen to ignore `TMPDIR` on macOS.
- `CLAUDE_CODE_TMPDIR=<tmpdir>/claude`. Claude's scratchpads and task output go under it. Setting `TMPDIR`
  alone leaves them on the internal disk.

The folder must be inside `storage.volume` and end in `/<team>/<role>`, the team's name and then the role
id, as the last two folders (`/Volumes/YourDrive/tmp/example/fs1` for role `fs1` of team `example`). Two
teams on one host share role names, so a folder without the team can collide; with the two names anywhere
in the path, team `a`'s role `b` and team `b`'s role `a` could both name `.../a/b`. Every command refuses
another layout when it loads the team file, giving the form it wants and the path it got
([#251](../../../issues/251)). Two team files with the same `team:` still name the same folders for their
roles of the same name, which `check` warns about (`team` above). `check` shows each role's folder. While the volume is mounted it also refuses a path
that another mount leads off the volume, and a path where any folder below the volume (the temp folder, its
`claude/` or a folder above them) is a symlink, wherever it points and even when it points nowhere, or is
no folder at all, such as a plain file. The refusal names that name. A link there would make the seat's
folder wherever it leads, another team's included, while `check` shows the path as written
([#251](../../../issues/251)). Links at or above the volume itself are not checked. A path with a space or
a glob character (`*`, `?`, `[`) is accepted as written.

A folder on that path that the shell running `check` cannot enter (by its mode, or on macOS for want of a
privacy grant) is not a refusal in `check`: it prints a `NOTICE` for that seat, naming the folder and the
reason (`denied`, `missing`, `not a folder` or `error`), says that it did not see where the temp folder
leads, and goes on with its other checks. `up` proves the path again before it makes anything, and refuses,
saying that it cannot enter the folder, if it cannot either ([#940](../../../issues/940)).

Loading also refuses a `tmpdir` that is, holds or sits inside another role's `tmpdir` (two roles naming
one folder included), the team's state folder, the repository or any seat's working directory, or that is
or holds the worktree folder (inside it, beside the worktrees, is fine), and as every command loads the
team file, one with such an overlap is refused by all of them after the upgrade, `say` and `down`
included: run `check` with the new version before a restart ([#300](../../../issues/300)).

With the key set, the seat's hard rule 6 in `roles/common.md` also lets it run `rm -rf` in its own temp
folder ([#244](../../../issues/244)): on a path in it named in full, with no `..`, that is no link and goes
through none, never by a pattern, and never the folder itself or its `claude/` itself (where Claude Code keeps the
seat's live scratchpads and task output). This is prompt text, not a permission rule. A seat without the
key gets rule 6 as before.

`up` makes the folder and its `claude/`, owner-only, before it starts anything, for each seat it is about
to start. It refuses if the volume is not mounted, the same as for a worktree, and creates nothing: `mkdir`
under an unmounted `/Volumes` path (or `/mnt/<name>` on Linux) would land on the internal disk. It also
refuses a symlink or a name that is no folder anywhere on the path below the volume, as `check` does, and
checks again just before it makes the folder, since a link can appear after `check`. A running seat keeps
what it started with and picks up a change at its next start.

Owner-only (mode 700) guards against other OS users, and only on a volume that honours ownership. It
keeps out nobody on a volume mounted `noowners` (Finder's "ignore ownership on this volume"), and every
seat runs as the same user in any case. Separate folders keep two seats' temp files apart, and two
teams', by accident guard only, as with the other rules in [Safety](safety.md): this is not a security
boundary between seats, and any seat can read and write another seat's folder: nothing denies it, and in
a permission mode that prompts its `Edit` and `Write` tools ask first.

In a permission mode that prompts, a `Write` outside a seat's working directory would wait for a human, so
the generated settings give each seat an `Edit` allow on everything in its own `tmpdir`
([#252](../../../issues/252)), in both spellings of the path (as configured and with links resolved), with
any glob character in the path escaped, so the rule covers that one folder. While a folder of the path below
the volume is a symlink, the allow is the path as configured only: resolved, it would name the link's
target, which `check` and `up` refuse anyway. No seat gets one on another role's or another team's folder,
and a seat without `tmpdir` gets none. It is an allow, the weakest list: a deny rule above it still wins.
`check` shows it on the seat's `added:` line.

The denies on other teams' state folders ([Safety](safety.md)) do not cover temp folders: no seat is
denied another team's temp folder. Keep private material, an unfixed security finding above all, in the
triage folder, never in a temp folder. Nothing clears temp files on the volume. They stay after a seat
stops, so the volume's encryption and backup matter for them as much as for the worktrees.

A role with no `tmpdir` behaves as before: the seat takes `TMPDIR` and `CLAUDE_CODE_TMPDIR` from whatever
started it, and `check` shows `(inherit)`. There is no default folder, because the choice is explicit per role.

A team pinned to a release gets the key by moving to a release that has it: see
[Running a team from a pinned release](pinned-release.md).

## New worktrees

A worktree `up` creates is a fresh checkout of `repo.base`: none of the main checkout's git-ignored
files are there (an `.env`, local config), and nothing is installed. Two optional `repo` keys set it up
before its seat starts, the way Claude Code's own worktrees use `.worktreeinclude` and an install
command ([docs](https://code.claude.com/docs/en/worktrees)):

- `repo.copy`: paths relative to the main checkout, copied into the new worktree (files or folders;
  meant for small files). A path that does not exist is a warning; a file the worktree already has is
  left as it is. Paths must stay inside the checkout. Only real files and folders are copied: a path
  that is or contains a symlink, or that a symlinked folder would lead out of the checkout or out of
  the worktree, stops the setup.
- `repo.bootstrap`: a command run with bash in the new worktree after the copy, with no terminal input
  and with `TEAM_ROLE` (the seat's role id) and `TEAM_REPO` (the main checkout) set, for example
  `npm ci` or `uv sync`. Its output is shown, indented, as it runs. It runs without the messaging and
  tmux variables of a seat that runs `up`: every variable whose name starts with
  `CLAUDE_CODE_MESSAGING_` (today `CLAUDE_CODE_MESSAGING_SOCKET` and `CLAUDE_CODE_MESSAGING_TOKEN`,
  and any that a later Claude Code adds), `CLAUDECODE`, `TMUX` and `TMUX_PANE`. So a seat's messaging
  token does not reach an install script. A role with a `tmpdir` ([Temp files](#temp-files)) has that
  folder as the bootstrap's `TMPDIR`, as its seat does, so an install's temp files go to the same place
  ([#253](../../../issues/253)); a role without one keeps the `TMPDIR` of the shell that runs `up`.
  Every other variable of the shell that runs `up` does reach it, and an
  install command runs third-party scripts (package install hooks, for example) with them. There is no
  time limit. If it fails, or `up` is interrupted meanwhile
  (Ctrl-C, TERM, HUP), `up` stops the bootstrap and stops before starting the seat; a worktree it has
  just made is removed (by that exact path), so the next `up` starts over.

When both have finished, `up` marks the setup done (`<state>/setup/<role>`, with the worktree's path).
Every later `up` checks that mark for a worktree it finds, and redoes the copy and the bootstrap
before the seat starts when the mark is missing: after a start that was killed or crashed midway, or
when `repo.copy` or `repo.bootstrap` was added after the worktree was made. A failure there leaves
that existing worktree as it is (it may hold work). Neither runs for a `project` workdir. `check`
shows them.

That later setup acts on the tree as it is then, which is the tree the seat left, and the bootstrap
runs what it holds with the variables of the shell that runs `up`. So `up` redoes it only in a
worktree of `repo.path` whose tree is clean (no changed or new files) at a commit that `repo.base`
contains (the remote branch: a local branch named like it does not count), with `origin` still the repository `repo.github` names. In any other unmarked worktree (a
task branch with work in progress, a branch fetched from elsewhere, uncommitted files) `up` runs
neither the copy nor the bootstrap. It says so in one line, with the command to run the bootstrap by
hand once you have looked at the tree and the `repo.copy` paths to copy yourself, and starts the seat
in the tree as it is; it says so again at each `up` until the tree is clean at the base, and then sets
it up. One exception keeps a half set-up worktree from getting a seat: `up` records the commit a setup
began at (`<state>/setup/<role>.pending`), and a setup that never finished is redone, whatever files
it left, while HEAD is still at that commit and no seat has been started there since. A KILL of `up`
cannot be caught, so a bootstrap it had started may still be running: the next `up` then finds a
process at work in the worktree and starts neither the seat nor a second bootstrap there, naming the
pid; stop it, or let it end, and run `up` again.

An interrupt (Ctrl-C, TERM, HUP) while git is still adding a new worktree is handled the same way, with
or without a setup: once git returns, `up` removes that worktree by its exact path and starts no seat
([#198](../../../issues/198)).

`up` starts the roles in file order and stops at the first one it cannot start, this setup included:
the seats started before it keep running, and the next `up` starts the rest (it skips running seats).

### Credentials

Do not list real credentials in `repo.copy`: each copy is another file on the worktree volume that a
seat works in. Use development values, or have the bootstrap fetch what it needs. The example team's
`Read` deny on `.env` files covers a copied `.env` like the original. That deny stops the file tools and
the file commands Claude recognises, not `git show` of a committed file or a recursive grep: see "What
the rules cannot do" in [Safety](safety.md).

### Package stores

When worktrees are on another volume, tools that hard-link from a shared store (pnpm, uv) can only
link within one volume, so with the store on the internal disk and the worktrees elsewhere each
worktree gets full copies instead. Point the store at the worktree volume from the bootstrap, for
example `pnpm install --store-dir /Volumes/<drive>/.pnpm-store` or
`UV_CACHE_DIR=/Volumes/<drive>/.uv-cache uv sync`. A plain download cache (npm's) works from either
disk.
