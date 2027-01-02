# Safety

What the permission rules in each seat's generated settings cover, and what they cannot do.

Each seat starts with a generated settings file, `.state/<team>/settings/<role>.json`, passed with
`--settings` and rewritten read-only on every `up`. It holds the team's `permissions` merged with the
role's (team first; a role can add or tighten a rule, never loosen one), plus what fabrikito adds:

- an `Edit` deny on the files that would change a seat's next start or its live rules: the generated
  settings, launchers, prompts and tool-server files (`mcp/`, [#242](../../../issues/242)), the copies of
  claude the seats run (`bin/`, [#50](../../../issues/50)), the mark `up` writes once a new worktree's
  `repo.copy` and `repo.bootstrap` have finished (`setup/`, [#10](../../../issues/10)), the record of the files each seat was started with
  ([#331](../../../issues/331)), the message log and its trace (`messages-trace.log`, [#303](../../../issues/303)), the memory
  watcher's log (`resources.log`, [#423](../../../issues/423)), the gate's state, each seat's turn-state record (`turns/`, [#315](../../../issues/315)), the EM reminder's record of the seats it has shown (`idle/`, [#317](../../../issues/317)) and each seat's access record (`access/`, [#213](../../../issues/213)), the team file, its
  host file (`<team>.host.yaml`, [#768](../../../issues/768), whether or not there is one yet) and its prompts, the launcher (`fabrikito`, `lib/`, `roles/`, `plugin/`), any plugin given with `--plugin-dir`
  in `args`, and the claude `wrapper` (its whole `.app` bundle, if it is in one), the owner's notifier (`notify.command`'s program, and the
  record of it under `<state>/notify/`, [#830](../../../issues/830)), the main checkout's `.mcp.json`, `.claude/settings.json`,
  `.claude/settings.local.json`, `.claude/CLAUDE.md`, and `.claude/hooks/`, `rules/`, `skills/`,
  `agents/` and `commands/` (not the root `CLAUDE.md`, which is project work), its `.git/hooks/`,
  `.git/config`, `.git/config.worktree`, each `.git/worktrees/*/config.worktree`, `commondir` and `gitdir`,
  and each submodule's hooks and config under `.git/modules/`, which git runs or reads in every worktree
  (an accident guard for the `Edit` tool, not for git, such as a hook installer or `git config`, or a
  command run through another shell; it covers nothing when the main checkout's `.git` is a file, which
  `check` notes, or when `core.hooksPath` points the hooks elsewhere), the
  seat's own `.claude/settings.json` and `settings.local.json`, and Claude Code's user settings, MCP
  config, instructions, user-level rules (`rules/`) and extensions under `~/.claude` and in `~/.claude.json` (and, when
  `CLAUDE_CONFIG_DIR` is set where `up` runs, under that folder too, with the `.claude.json` inside
  it; each seat's launch script pins the same value, so a seat uses a folder its rules protect, and
  the default folder stays protected for sessions started without the variable). `.claude/worktrees/` stays editable: Claude
  Code puts the worktrees it makes there, including those of a worktree seat's subagents, which land
  under the main checkout. A path that runs through a symlink is denied both as configured and as its
  real path, which stops `rm` and `mv` of a protected link; repointing a link with `ln -sf` is not a
  file command Claude Code checks, and is not stopped (checked on 2.1.316). The seat's own `.mcp.json`
  stays editable as project work. A seat does not load it ([Tool servers a seat is
  granted](#tool-servers-a-seat-is-granted)), except a seat with `mcp: inherit`: there its servers normally
  need approval in a startup dialog, but with a user setting such as `enableAllProjectMcpServers` on they
  load unprompted at the next start;
- an `ask` on any push to the base branch (from `repo.base`), forced or not, since changes land through
  PRs. It is an early warning for a project whose base branch has no protection. The real control is a
  ruleset on the base branch that blocks force-push and deletion and requires a PR; where one exists,
  this ask is redundant. It covers a push written `git push ...` and one written
  `git -C <dir> push ...` ([#346](../../../issues/346)), the form the writer prompt gives for a clone
  of a repository listed in `repo.docs_repos`: the clone is outside the seat's working directory,
  where a `cd` does not last to the next command. The ask matches command text, not a repository, so
  it names the base branch of this project, and it covers a docs repository only when that
  repository's default branch has the same name. The team file names a docs repository as
  `owner/name` alone, so fabrikito does not know any other name. For a docs repository whose default
  branch is named otherwise, `trunk` say, add the same ask to the team file's `permissions`:
  `ask: ["Bash(git -C * push * trunk)", "Bash(git -C * push * trunk *)"]`, and the same with `:`, `+`
  and `/` in place of the space before `trunk`, for a refspec, a forced push or a full ref name. The
  `*` between `-C` and `push` matches any text, so any `git -C` command with the word `push` later in
  it and then the base's name (after a space, `:`, `+` or `/`) is asked too, and stops at a prompt.
  For example `git -C <dir> commit -m "docs: say how to push to main and why"`,
  `git -C <dir> stash push -m "wip before merging main into it"`,
  `git -C <dir> log --grep push origin/main` and `git -C <dir> grep -n push origin/main`. Keep the two apart: commit with `-F <file>`, as the
  writer prompt does; give a stash a message without the base's name, or none; and write a search
  pattern so that the text ` push ` does not appear in the command (`'[p]ush'`), or put the ref
  before the pattern (`git -C <dir> log origin/main --grep push`). A bare `git -C <dir> push` while
  on the base branch is not caught (see "What the rules cannot do" below). The real control is the
  same as for the base: a ruleset on that repository's default branch that requires a PR. The merge
  denies and asks name no repository, so they cover a `gh pr merge` in a docs repository clone as
  they do anywhere;
- on macOS, an `Edit` deny on iTerm2's `DynamicProfiles` folder and everything in it
  ([#427](../../../issues/427)), as written and by its real path, whether or not the folder is there
  yet. It is the folder `view` writes the team's iTerm2 profile in. iTerm2 loads every file of that
  folder, a profile can carry a command to run and text to send when a pane opens, and the view names
  its profile by its name, whichever file holds it: so the deny covers the folder, not the team's file
  alone. No seat has a reason to edit it. It is an accident guard as the other `Edit` denies are ("What
  the rules cannot do" below). [Scrollback](commands.md#scrollback) says what `view` writes there, and
  that it replaces the file whole each time;
- a `Bash` deny on a typed `tmux kill-server` or `tmux kill-session` ([#308](../../../issues/308)), and
  on a typed `pkill tmux` or `killall tmux` ([#358](../../../issues/358)), for every seat: each can end
  other seats, or every team on the machine, since teams on the default tmux server share it (a team
  on a server of its own: below). It is a deny and not an
  ask, because an ask parks a seat at a prompt until someone answers, and a deny answers at once in
  every mode. Each tmux command is listed with every short form tmux takes for it (`kill-ser` to
  `kill-serve`, `kill-ses` to `kill-sessio`; tmux refuses `kill-s` and `kill-se` as ambiguous). The 108
  tmux patterns are each of those 9 spellings alone, with arguments after it (`-t`), with options
  before it (`-S`, `-L`), and each of those behind `env`. The 8 others are `pkill` and `killall` with
  `tmux` among their patterns or names, with options or others before it, after it, or both; `tmux`
  is a whole word, so `pkill -f tmuxinator` is not caught. Every pattern starts at the command word,
  so a `grep` for these words, or a commit message that names them, matches no rule unless it is
  typed behind `env` (see the false matches under "What the rules cannot do"). What a seat uses
  instead: `test/live-env.sh down <dir>` stops a test server (see
  [Live tests](testing.md#live-tests)), and `test/live-env.sh run <dir> tmux ...` reaches one;
  `fabrikito down` stops a team; anything on a running team goes to the EM. Those, and the e2e test,
  make their tmux calls from scripts, which a Bash rule does not see, so they work as before. A team
  file that has an `ask` or an `allow` on one of the same patterns is refused at load time, as for any
  rule a stronger one makes useless: remove it;
- an `Edit` allow on the seat's own progress note (see [Progress notes](workflow.md#progress-notes)), which is
  outside its working directory and would otherwise prompt in a mode other than bypass, and an `Edit`
  deny on every other seat's note: a note is put into its seat's context at each start, so a seat
  that could write another's would have a lasting channel into it;
- an `Edit` allow on everything in the seat's own temp folder, `roles.<id>.tmpdir`
  ([#252](../../../issues/252)), for a role that has one: the folder is outside the seat's working
  directory, so a `Write` there would otherwise prompt in a mode other than bypass. It covers that one
  folder, in both spellings (as configured and with links resolved; only as configured while a
  folder of the path below the volume is a link), with any glob character in the path escaped, so it
  matches no other folder. It never covers another role's temp folder, and a seat without `tmpdir` gets
  none. Two team files are never compared, so it covers another team's temp folder only if that one is
  nested inside this seat's, or the two team files share a `team:` value; nothing checks either. It is an allow, the weakest list, so a deny above it still wins.
  See [Temp files](team-file.md#temp-files);
- a `Read` deny on the message log, `.state/<team>/messages.log` (both spellings, when a symlink makes
  them differ), and on the `say/` folder next to it (what `say` keeps of a message it has pasted and not
  yet submitted, #212), for every seat but the role with id `em`: the log holds every `SendMessage` in full. A
  team with no `em` role has the deny on every seat. This is an accident guard, not a boundary: every
  seat runs as the same OS user (#29), and a command that reads the file some other way is not stopped;
- an `Edit` deny, for every seat, on the state folder's records that only fabrikito writes
  ([#325](../../../issues/325)): the watcher's folder `watch/` (its lock, the server it watches, `down`'s
  mark and the records of the tmux server's stops), the team's own tmux folder `tmux/` (its socket and
  `server.pid`), `say/` and `say-refusals.log`, in both spellings. A record of a stop can hold a snapshot of
  the user's processes, cut command lines of other teams' among them, so `watch/stops/` also has a `Read`
  deny for every seat but the role with id `em`, as the message log has (the owner's decision on #325). A
  seat can no longer remove `say/box-*` or `say/paste-*`: on a new host your own terminal does
  ([Moving a team to another host](how-it-works.md#moving-a-team-to-another-host));
- rules on the security-triage record folder, `.state/<team>/triage/` (#138), where the
  `fabrikito:security-triage` skill has a security seat write its records. A record can hold an unfixed
  medium-or-higher finding. The folder is outside every working directory, so without a rule each
  write and read would prompt in a mode other than bypass. Each role that holds the folder gets an
  `Edit` and a `Read` allow on `triage/**`, the role with id `em` a `Read` allow (and an `Edit` deny),
  and every other seat an `Edit` and a `Read` deny, all in both spellings. By default the one holder is
  the role with id `sec`; a team file names others with `triage: true` (#343, see
  [Second security seat](#second-security-seat) below). `up` makes the folder (mode 700, set on an
  existing folder too) when some role holds it; nothing deletes a record. A team where no role holds
  it gets no record folder, and every seat but `em` is denied it. `check` prints who holds the folder
  on its `triage` line and each seat's access on its `added` line, and warns about a role that lists
  the skill but does not hold the folder, and about a team where no role holds it (the rules then
  still send a finding to `sec`, #616). Like the log's, these denies are an accident guard, not a
  boundary. As with any settings change, a seat that is already running when `up` writes these rules
  keeps its old settings until it restarts;
- the **team key** ([#332](../../../issues/332)), when the team file's `message_check` is `warn` (`off`, the
  default, makes none; `check` and `up` refuse `enforce` in this version). Seats tag their messages to
  teammates with it ([#333](../../../issues/333), [Tagged messages](messaging.md#tagged-messages)), and each
  seat checks every peer's message as it arrives and marks it verified or not, blocking none
  ([#334](../../../issues/334), [Checked on arrival](messaging.md#checked-on-arrival)). In auto mode the tag hook allows those sends, so auto mode does not review
  them, and `check` names each such seat. Every seat gets an `Edit` deny on the address records the tag
  hook trusts (`<state>/addresses/**`), not a `Read` one. `up` makes the key before any seat starts: 32
  bytes from the system's secure random source, in `<state>/key/team.key`, a file of mode 600 in a folder of
  mode 700. It is written to a new owner-only file and renamed into place, so no reader sees part of a key or
  a wider mode. With no seat of the team running, `up` replaces any key left from an earlier run (a crash, or
  a server that stopped without `down`); with seats running, it keeps the one they use, and with no key it
  makes none and refuses, since a running seat may have been started with `off` and has no deny on a key: run
  a full `down`, then `up`. A full `down --yes` that leaves nothing of the team running removes it, whatever
  the mode, also when it runs in a seat of the team and its own session's end stops it, and so does `pause`.
  While the mode is `off`, a key folder left from an earlier run still gets this team's denies. `check` and
  `up` refuse a key folder that is a link, is not this user's or is not owner-only, and a key file that is a
  link, is not this user's regular file, has a second hard link or has group or other permission; `down`
  removes nothing through a linked folder. Every seat of this team gets a `Read` and an `Edit` deny on
  `key/**`, in both spellings; other teams' seats get a `Read` deny on it (below). The key is in no
  environment, command line, prompt, log or output: `check` and `status` name its file, and `status` says
  since when it exists.
  A valid tag shows that the message was made with this state folder's key (once seats check tags, #311).
  It does not show more than that:
  - Every seat runs as the same OS user (#29), so the denies are an accident guard: a seat's shell can
    still read the file.
  - Two team files that resolve to one state folder share one key: a second file in `teams/` with the
    same `team:` and no `state:`, or a host file ([The host file](team-file.md#the-host-file)) that points
    two team files at one folder. `check` already warns of both;
- denies on **other teams' state folders** (#197), when more than one team runs on the machine. For each
  other team's folder, every seat gets a `Read` deny on its `triage/**` and on its team key (`key/**`,
  #332, observers included, whatever either team's `message_check`, and whether or not that team has a key
  yet) and an `Edit` deny on all of it, plus a `Read` deny on its `messages.log` and `notes/**` unless the
  seat's role observes that team. A seat started under another state folder than the team file's own
  gets the same denies on the team file's own folder, its key included.
  All are written in both spellings. The other teams' folders come from two places:
  - **Found:** every real folder beside this team's own in the state root (`.state/`) that holds
    `settings/`, `launch/` and `prompts/`. A symlink there is never followed. `check` names the links
    it skips: list one under `other_teams` if it is another team's state.
  - **Listed:** `other_teams` in the team file, for a state folder elsewhere (a pinned team's, see
    [Pinned releases](pinned-release.md)), each with its `observers`. These are the roles of this
    team the owner allows to read that team's log and notes, never its triage records:

    ```yaml
    other_teams:
      - { state: /path/to/other/state, observers: [qa2] }
    ```

  A listed folder may not be, hold or sit inside this team's own state folder, its repository, its
  worktree folder or a seat's working directory, whether or not it exists yet. The one exception is a
  team's state folder whose parent is a real folder named `.state`, which may sit inside them once that
  team has run `up` (a pinned team working on fabrikito lists `<install>/.state/<team>`). If
  it exists, it must be a team's state folder itself (holding `settings/`, `launch/` and `prompts/`),
  not its checkout or `.state/` above it. Outside them, one that doesn't exist yet, or is still empty,
  is accepted, and `check` says so. A folder that holds only a `.DS_Store` file counts as empty; a
  folder or a link of that name is content ([#229](../../../issues/229)). `check` lists the
  other teams found and listed, and each seat's denies. Settings are written at `up`, so a team that starts
  after a seat does is covered from that seat's next restart. Teams on one machine still share the
  machine user, so these denies are an accident guard, like the others: a command that reads or
  writes another way is not stopped. They also share the shared `claude` executable the copies come
  from, and the default tmux server when a team file says `sessions.tmux_server: default`; any other
  team is on a server of its own (the table of what two teams share is below).

  These denies cover state folders only, not temp folders (`roles.<id>.tmpdir`): no seat is denied
  another team's temp folder. Private material, an unfixed security finding above all, belongs in the
  triage folder, never in a temp folder. Nothing clears temp files on the volume either. They stay there
  after a seat stops, so the volume's encryption and backup matter for them as much as for the worktrees
  ([Temp files](team-file.md#temp-files), [#251](../../../issues/251)).

  The launcher itself keeps a test run out of another team's state folder
  ([Throwaway teams](commands.md#throwaway-teams)). A team file outside `teams/` is a throwaway one, and
  on its own server (the default) it runs only in a state folder of its own: `TEAM_STATE_DIR` naming a
  folder that is not the one the team file names itself, not the one any team file under `teams/` names
  (subfolders included, folders compared as the disk compares them), and whose record says it is this
  team file's. The record is `team-file` in the state folder: every `up` writes the path of its team
  file there, as a new file renamed into place, and a seat is denied writes to it, as to the message
  log. A throwaway run that takes a folder that was empty makes the record under its own name instead
  and never replaces one, so two such runs at once cannot both take the folder. A throwaway run reads it only as a regular file with one name, and compares the file it names
  with its own team file as files, not as text. A record that names another file, no record in a folder
  that holds anything, and a link, a FIFO, a folder or other text there all refuse the run before it
  writes anything into the folder or starts or reaches a session; only a folder that is missing or
  empty is free to take. A `say` or `flush` as a live test is held to the same rule with or without
  `--real-team`, and a refused throwaway `say` or `flush` writes nothing into the other team's
  state folder or message log. Nor does a refused live-test one in the folder its team file names
  itself, unless the record says that folder is this file's or the folder is new
  ([#646](../../../issues/646)). This too guards against a mistake, not an
  attack: the record is a file the machine user can write, `--real-team` from your own shell
  overrides the rule, `status` and `migrate` do not apply it, and with
  `sessions.tmux_server: default` the throwaway rule does not read the record: a throwaway run is kept
  apart there by its tmux server, not by its state folder.

  `up` reads the record for every team file, from any shell, when `TEAM_STATE_DIR` names a folder that
  is not the one the team file names itself: a record that names another team file, no record in a
  folder that holds anything, or a record `up` did not write refuses it before it writes anything or
  makes any tmux call, because it would otherwise write its files into another team's state folder,
  replace that team's record and start its seats there. The message names the folder and the team file
  the record names; `up --state-from-env` goes on when the folder is meant. A team file that has moved
  or been renamed reads as another file, so its old folder is refused too until that flag is passed
  (it fails closed). Like the throwaway rule, this guards against a mistake, not an attack
  ([The state folder from the environment](commands.md#the-state-folder-from-the-environment),
  [#694](../../../issues/694)).

  An observer may read the observed team's message log, which records that team's messages in full
  except those to or from `sec` (their body is not logged, [#227](../../../issues/227)), so it can still
  carry the private reports its seats send to the EM: an unfixed security point among them, before it is
  rated ([#222](../../../issues/222)). An observer treats everything in that log as a possible security
  finding not yet rated, under the visibility rule of its prompt ([`roles/common.md`](../roles/common.md)):
  it never quotes the log anywhere, and sends the EM and one triage holder (`sec` by default) only a
  pointer to what it saw: the team and the time of the log line, and its line number when several lines
  share that time ([#862](../../../issues/862));
- the flags and rules that decide which optional tool servers (MCP) a seat loads
  ([#242](../../../issues/242)): none unless the team file grants one. See [Tool servers a seat is
  granted](#tool-servers-a-seat-is-granted);
- with `releases:` in the team file or its host file ([#195](../../../issues/195)), an `Edit` deny on every
  fabrikito checkout in that folder, where teams pinned to a release run from
  ([Pinned releases](pinned-release.md)): each checkout's `fabrikito`, `factory.sh`, `lib/`, `roles/` and
  `plugin/`, and its `teams/` and `projects/`, the team files and prompts a pinned team starts from. They
  are globs under the folder (`<releases>/*/lib/**`), in both spellings, so a checkout added later is
  covered by the rules already written. A team that does not run from a checkout there is denied each
  checkout's `.state/` too; a team that does is not, since its own notes may be reached through a state
  link there. `check` refuses a folder that is `/`, is or holds the storage volume, or is, holds or sits
  inside the repository, a seat's working folder, the state folder or a seat's temp folder, and warns about
  anything in it that is not a fabrikito checkout and about each link that leads out of it, whose target
  the denies do not name. An accident guard like the others: `git worktree remove` or `prune`, and a
  command that writes another way, are not stopped.

`permission_mode` (in `sessions.claude`, or per role) picks the mode; the example uses `auto`.
`bypassPermissions` skips every prompt and is meant for an isolated machine only. Deny rules hold in
every mode, bypass included, and ask rules still prompt there, so a seat that hits one waits until
someone answers. `say` will not deliver to a seat at a permission prompt or any other dialog (see
[`say`](messaging.md#say)): attach and answer it yourself. These rules add to the ones in `~/.claude/settings.json`
and the repo's `.claude/` settings, which still apply. `check` shows each seat's mode and rules, and is
where load-time errors (unknown modes, malformed rules, a permission flag in `args`) are reported.
It also warns, without stopping a start, about seats whose modes would hold messages between them
([Which messages are held](messaging.md#which-messages-are-held)), and about any role whose rules have neither a
deny nor an ask on each of the merge patterns, unless that role is marked `may_merge: true` (a YAML
boolean, so an unquoted `yes` or `on` also counts as true). The patterns, the ones `teams/example.yaml`
denies or asks on ([#85](../../../issues/85)):

- `Bash(gh pr merge *)`: `gh pr merge`, with or without arguments.
- `Bash(gh pr -* merge *)` and `Bash(gh pr -* merge)`: the same with a flag before the subcommand
  (`gh pr -R o/r merge 5`, `--repo o/r`, `--repo=o/r`). The space after `merge` keeps
  `gh pr -R o/r view 5 --json mergeable` out.
- `Bash(gh api *pulls/*/merge*)` and `Bash(gh api graphql*mergePullRequest*)`: the REST and GraphQL merge.
- `Bash(gh api graphql*enablePullRequestAutoMerge*)`: auto-merge.
- `Bash(gh api graphql*mergeBranch*)` and `Bash(gh api *repos/*/merges*)`: merging a branch without a PR.

A team file written before these were added gets the warning until it has them. Known false matches:
a `gh pr -R o/r <subcommand>` whose later text has ` merge ` in it, and `gh api` reads whose path or
query names these. Not covered: a GraphQL query read from a file or stdin (`-F query=@q.graphql`,
`--input`), `curl` or other HTTP clients against the API, `gh` aliases, extensions and scripts, a
`git push` of a merge commit to the base branch (the base-branch push ask covers that), and other
hosts' CLIs.

Claude Code's auto memory is off in every seat: the generated settings set `autoMemoryEnabled: false`
and `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1`, and the launch script exports the variable. Auto memory lives
in one folder per repository (`<config>/projects/<repo>/memory/`), shared by all its worktrees, and its
`MEMORY.md` loads into every session there, the owner's own in the main checkout included
([docs](https://code.claude.com/docs/en/memory#storage-location)). A seat's note there would reach every
other seat and the owner without review, outside the PR process. Set `auto_memory: true` under
`sessions.claude`, or on a role, to leave it to Claude Code's own settings (that seat's launch script
unsets the variable, so it is not inherited from a tmux server started inside a seat). `check` shows it per seat
in the MEMORY column.

Claude Code's agent teams ([docs](https://code.claude.com/docs/en/agent-teams)), an experimental
feature, are off in every seat unless the team file sets `agent_teams: true` under `sessions.claude` or on
a role ([#12](../../../issues/12)). A seat left off gets `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=0` in its
settings, which outrank the owner's, so teams the owner turned on for their own sessions do not reach it.
A seat with the switch gets `1` and `teammateMode: in-process`: its teammates run inside the seat's own
process, never in a split pane, as `say`, `status`, `view` and `down` take a seat to be one pane. Its
teammates start with its permission mode and rules, a teammate's permission prompt stops the seat's pane
until a human answers it, and they are not resumed after a restart. The team's messages, between
teammates too, go into the message log under the seat's role, as the seat's own do: in full, or without
bodies for a role that holds the triage records. Its prompt gets one line on when a team fits and how to end one; every seat's prompt says when
a subagent fits.

Turning auto memory off stops a seat from writing memory by itself, but not from editing that folder
with its file tools. So every seat with auto memory off also gets an `Edit` deny (which covers the
Write tool too) on the repository's auto-memory folder, in every config folder and both spellings of
the main checkout's path ([#108](../../../issues/108)). Claude Code names the folder after that path, with
every non-alphanumeric character turned into `-`; a name over 200 characters is matched by its first
200 and a `*`, because Claude Code appends a hash to it. When `projects/`, the folder under it or its
`memory/` is a link, the deny also names the folder where the link leads ([#498](../../../issues/498); for a name cut
to 200 characters, only a link at `projects/` is followed), and
`check`'s `added:` line counts the spellings. As with the other denies, Bash redirects, `tee`
and `cp` into the folder are stopped too, and a script that opens the file itself is not (checked on
Claude Code 2.1.314). `check` names the deny in each seat's `added:` line.

A project seat whose folder is not part of the repository (another clone, a worktree of one, another
repository, or a folder outside git) has a memory folder of its own, which your sessions in that folder
load ([#409](../../../issues/409)). That seat's deny covers it too, in the same spellings. Claude Code
names it after the main checkout of the folder's repository, or, outside git, after the folder itself.
fabrikito finds that checkout by reading the `.git` files from the seat's folder up, without running
git there. In a submodule, or a clone made with `--separate-git-dir`, it takes the folder that holds
the `.git` file (not checked against Claude Code). `check` names that checkout in the seat's `added:` line. For a worktree of a
bare repository, which has no main checkout, or a `.git` file that cannot be read, `check` warns that
the deny does not cover the seat's folder. Worktree seats, and project seats inside the repository or
in a worktree of it, share the repository's folder, so they get only that deny. The deny covers only
these default folders: if you set `autoMemoryDirectory` in your settings, or
`CLAUDE_CODE_PROJECT_DIR_NAME` beside `CLAUDE_CONFIG_DIR`, your sessions load memory from another
folder, and the deny keeps protecting a folder nobody reads, with no warning.

These rules are an accident guard, not a security boundary: every seat runs as the owner's OS user,
with the owner's GitHub credential, and can change what loads. [#29](../../../issues/29) tracks making
them a boundary.

What the rules cannot do:

- A Bash rule matches the command text. The same program under another path (`/usr/bin/gh`), inside
  `sh -c`, in a script, or reached another way is not matched: for example a bare `git push` or a bare
  `git -C <dir> push` while on the base branch, `git push --all` or `--mirror` (plain or with `-C`),
  which push a local base that is ahead, a push with a git option before `-C` (`git -c k=v -C <dir>
  push`) or written with `--git-dir` (`git --git-dir=<clone>/.git push origin <base>`), or `gh api`
  with a PATCH or DELETE on `git/refs/heads/<base>`. The text is matched as
  written, quotes included, so a word a rule names is not matched when it is quoted: a quoted tmux
  subcommand (`tmux 'kill-server'`), a quoted `pkill` pattern (`pkill "tmux"`), or a quoted branch
  name in a push (`git push origin "main"` where the base is `main`). All three were measured on
  Claude Code 2.1.316: the tmux and `pkill` forms ran where the unquoted ones were denied, and
  `git push origin "main"` and `git -C <dir> push origin "main"` ran with no ask where an allow rule
  covered `git`, while the unquoted forms were asked. More patterns would not close this, since a
  word can be quoted in many places.
- A `Read` deny covers Claude's file tools and the file commands it recognises in Bash (`cat`, `head`,
  `tail`, `sed`, `tee`, redirects). It does not cover `grep -r` over a folder, `git show` of a committed
  file, or a Python or Node script that opens the file itself. A `Read` deny on `.env` files keeps a
  seat from opening one by accident; it does not keep a value out of its reach (the Read tool and `cat`
  were refused, while `git show` and a recursive grep returned a dummy value, on Claude Code 2.1.316,
  [#248](../../../issues/248)). Keep real credentials out of the repository and the worktrees.
- The protected-path `Edit` denies stop the file tools, redirects, and `cp`, `mv` and `rm` with a
  protected file as the target (checked on Claude Code 2.1.316). They match the command text Claude
  writes, so they do not stop the same command run through another shell or a script (`sh -c 'cp …'`,
  which qa checked gets through), or a program that writes the file itself, such as a Python or Node
  script.
- The deny on ending a tmux server or session is a guard against the accident of typing a command
  that does it, not a boundary. The boundary is elsewhere: a tmux server per team, the default since
  0.5.0 ([#305](../../../issues/305), [#323](../../../issues/323)), and tests whose tmux calls can reach
  only their own server ([#306](../../../issues/306), [#307](../../../issues/307)).
  - **What the boundary is.** A team whose file leaves out `sessions.tmux_server`, or sets it to `own`,
    runs on a server at the socket `<state>/tmux/server` ([#320](../../../issues/320),
    [The team file](team-file.md#its-parts)), and every fabrikito command names that socket with `-S`.
    A tmux command that names no socket reaches the team only from a process whose `TMUX` names the
    team's server: a pane of it, and anything a seat starts. So a stray `tmux kill-server` from
    elsewhere, another team's `down`, or the loss of the default server ends none of its seats (an e2e
    case runs a `kill-server` with `TMUX` unset and finds both teams' seats still up), and `down` ends
    the team's sessions by name, never its server.
  - **What it is not.** Every team runs as one machine user, so any process of that user can name the
    socket, signal the server or remove the socket file. Inside the team, tmux sets `TMUX` in every
    pane to that pane's server, and a seat's tools, subagents and hooks inherit it: any bare tmux
    command a seat runs reaches its own team, a `send-keys` or a `kill-session` as much as a
    `kill-server`. And `pkill tmux`, `killall tmux` or a `kill` of the server's pid end any server. So
    the deny on `tmux kill-server`,
    `tmux kill-session`, `pkill tmux` and `killall tmux` stays. Nothing denies a `kill` of a pid.
    Messaging and session names stay machine-wide: Claude Code's `SendMessage` reaches a seat by its
    session name whatever server it runs on, so `sessions.prefix` must stay unique on the machine. A
    team with `sessions.tmux_server: default` is on the server a plain `tmux` reaches, as every team was
    before 0.5.0, and none of the above holds for it.
  - **What two teams on one machine share:**

    | Shared thing | On purpose? | Where it is handled |
    |---|---|---|
    | The tmux server | No. Since 0.5.0 each team has its own, unless its file says `default` | This section ([#305](../../../issues/305)). |
    | The user's tmux config (`~/.tmux.conf`), read by every server | Yes: seats behave as your tmux does | Unchanged: a server per team does not keep it out. |
    | The run lock (`run-exclusive`, one per user) | Yes: one heavy command at a time on the host ([#214](../../../issues/214)) | [One heavy run at a time](gate.md#one-heavy-run-at-a-time). |
    | The state root, with one folder per team named by `team:` | Per team. Two team files with one state folder (the same `team:` and no `state:`, or one `state:`) share it, and with it one server | `check` names the other file ([#320](../../../issues/320)); seats are denied other teams' state folders ([#197](../../../issues/197)). |
    | Temp folders | Per seat where the team file sets `tmpdir`; otherwise the user's own | `check` warns of a team file in `teams/` whose roles share this team's temp folders ([#827](../../../issues/827)). |
    | The worktree volume, and for two teams on one repository the repository (refs, worktree list, stash) | The volume: yes. The repository: by git's design | Unchanged. |
    | The message channel | No, but any Claude session on the machine can message any other; the message log is one per team | [#311](../../../issues/311), open. |
    | Session names | Machine-wide in `ListAgents` and `SendMessage` | `sessions.prefix` must stay unique on the machine. |
    | The `claude` install, `~/.claude`, the `gh` login, the git identity, the OS user | Yes: one user | [#29](../../../issues/29), open: why none of this is a security boundary. |
  - With `own`, `up` starts the server with the variables that make a shell a seat's left out, since a
    server takes its environment from the client that starts it and every pane inherits it. So a team
    started from inside a seat does not hand that seat's identity to its own seats. Left out: the
    seat's `TEAM_*` (but `TEAM_ROLE=live-test`), `TMUX`, `TMUX_PANE`, the variables Claude Code sets in
    its own process (its session id, messaging socket and token among them), `CLAUDE_EFFORT`,
    `DISABLE_AUTOUPDATER`, `CLAUDE_CODE_DISABLE_AUTO_MEMORY` and a `run-exclusive` holder's marker,
    which would let every seat skip the host lock. `TMPDIR` and `CLAUDE_CODE_TMPDIR` each go only while
    they are a role's temp folder: the seat's launcher marks its folder in `TEAM_TMPDIR`, and each of
    the two goes while it is that folder or a folder under it, so a seat's `TMPDIR` changed to a folder
    of its own (a `mktemp -d` one) goes too, and the seat's `CLAUDE_CODE_TMPDIR` goes even after its
    `TMPDIR` was changed or unset. "Under" goes by whole path segments, a trailing slash changing
    nothing: `<folder>-other` is not under `<folder>`. It compares the paths as written and as the disk
    takes them, so a value that reaches the folder through a link, or is spelled with `//`, `.` or `..`,
    is the seat's too. A `..` right after a link goes up from where the link leads, as the disk takes it.
    On the disk the folders are compared by identity (the same file, not the same name), so a spelling
    in other letter case is the seat's too on a volume that does not tell case apart (macOS's default).
    A value with a part not made yet is read three ways, and is the seat's when any of them lands in the
    seat's folder: by its deepest folder that exists; as a program that makes it one folder at a time
    (`mkdir -p`) does, so a `..` out of a part not made yet climbs to where that part would be made, past
    a link, and a later link is followed from there ([#687](../../../issues/687)); and by its text, as a
    program that joins paths as text does: for the folder `<parent>/<name>`,
    `<parent>/<missing>/../<name>/x` is the seat's. A folder that cannot be entered is taken by the
    folder above it, as the disk has it. Each comparison can only make a value the seat's, never keep
    one. The mark is compared on the disk
    while it is a folder, and as written otherwise. Without
    the mark, they go while `CLAUDE_CODE_TMPDIR` is `TMPDIR`'s `claude/`, compared as written. So a
    `TMPDIR` or a `CLAUDE_CODE_TMPDIR` of the user's own, outside the seat's folder, stays and reaches a
    seat with no `tmpdir`, as on the default server. A user who set such a pair
    themselves loses it too, as it cannot be told from a seat's. On macOS the seat's `TMPDIR` gives way to
    the per-user one a terminal gets, and on
    Linux the server then has no `TMPDIR`. Under Claude Code, names of the shape of its process
    variables (`CLAUDE_CODE_SESSION*` and `CLAUDE_CODE_` names ending in `_TOKEN`, `_SOCKET`, `_PORT` or
    `_ID`) go too, as do the variables its Bash tool sets (`GIT_EDITOR` only when it is `true`). The
    user's sign-in (`CLAUDE_CODE_OAUTH_*`), the user's other `CLAUDE_*` settings and a live test's run
    lock stay. A variable Claude Code adds later under another shape is not caught until the list names
    it. The default server is the user's, started by
    them, and `up` leaves its environment alone.
  - Covered, when typed: `tmux kill-server` and `tmux kill-session` with every short form tmux takes
    for them, with options before and arguments after, alone or behind `env`; and `pkill tmux` and
    `killall tmux`, with options or other patterns or names before or after `tmux`.
  - Not covered: a script that runs one of those (a stray `kill-server` in a test script is what
    stopped every seat of two teams on 2026-11-10), `sh -c`, tmux under another path, `pkill` or
    `killall` behind `env`, through `sudo` or by a full path, `pkill` or `killall` with a pattern other
    than the word `tmux` that still names the server (`pkill` reads a regular expression:
    `pkill tmu`, `pkill -f bin/tmux`; `killall -m tmu`), `pkill` or `killall` behind `command` or
    `exec`, other commands that end a session or a window (`kill-window`, `kill-pane`,
    `respawn-pane -k`, `respawn-window -k`, `unlink-window -k`), and a `kill` with the server's pid (`kill $(pgrep tmux)`), which ends the same
    server.
  - False matches: any typed tmux command with one of the covered words, short forms included, as an
    argument of its own after the command, such as a `send-keys` of that text, is denied too; and on
    macOS, `killall -d tmux` and `killall -s tmux`, which only print what they would do. Behind `env`,
    any command with `tmux` and then a covered word is denied, because the patterns
    `env * tmux <word> *` and `env * tmux * <word> *` have a wildcard before `tmux`:
    `env -u TMUX test/live-env.sh run <dir> tmux kill-session -t <name>` and
    `env LANG=C grep -rn tmux kill-ses docs` are both denied. Type them without `env`:
    `test/live-env.sh run` unsets `TMUX` for its command itself, and neither matches a rule then.
- A subagent a seat starts with worktree isolation did not come under the `.claude/settings.json` in
  its worktree: it behaved as its parent session did (one check on Claude Code 2.1.316,
  [#53](../../../issues/53): a headless `claude -p` session in bypass mode in a throwaway repository,
  one `Bash` deny in the worktree's file). The subagent's matching command ran with no denial, and the
  parent session had no deny loaded. So a deny written into a worktree's settings did not bind such a
  subagent. The reverse was not checked: that a deny in the seat's own settings refuses the same
  command in its subagent. Two more paths were not checked: `EnterWorktree`, which moves the session
  itself into a worktree, and a separate `claude` process a seat starts from Bash. That process loads
  the project settings of its own folder and does not get the seat's generated `--settings` file at
  all, which is the general limit above: the rules guard against accidents. Severity as sec rated it:
  low (the checked path is ruled out; the unchecked ones fall under the general limit above).
- The hard rules are prompt text, and the shared prompt treats a subagent as knowing only its brief.
  It tells a seat to put into the brief the rules that apply to the subagent's work (the hard rules,
  what is out of bounds, where temp files go), and that the seat answers for what the subagent does
  ([#246](../../../issues/246)). The launcher does not check a brief.
- "Never force-push a branch you did not create" cannot be written as a pattern. Engineers keep
  force-pushing their own branches; only the EM is asked.
- Any process running as this user can type into a seat's pane, so an ask rule guards against
  accidents. It is not a gate that only the owner can pass.
- The EM merges only on the owner's word given as its own session's input, with no `[from …]` label
  (`roles/em.md`). That guards against relayed and mislabelled messages, not against impersonation:
  any process running as the owner's user can type into the EM's pane ([#918](../../../issues/918)).
- Seats act with the owner's GitHub rights, so they can change a ruleset or branch protection through
  the API. No rule here stops that (an ask that matched it would also stall seats reading the
  settings); [#29](../../../issues/29) tracks the fix. Running the seats under a separate GitHub
  account gives them a collaborator's rights instead, as long as your own GitHub credentials are out of
  their reach ([A machine account for the seats](machine-account.md#keep-your-credentials-out-of-the-seats-reach)).
- Settings above these files apply as well: managed settings, and, depending on the account, installed
  mods, which can approve calls these rules would stop.
- Paths in Read and Edit rules: `//path` is absolute, `~/path` is under the home folder, `./path` or a
  bare name is relative to the seat's folder. A single leading `/` anchors at the folder that holds the
  generated file, so it is refused.
- Claude Code matches permission rules against each part of a compound command (`;`, `&&`, `|`), but
  against the whole command text when it can't parse the command (for example `"$(...)"` in an
  argument, such as a PR body from `$(cat <<EOF ...)`, or `${...}` next to quotes). In default mode, a
  subshell `( ... )` or a command it can't parse prompts even when no rule matches (the reason varies:
  "can't be checked before it runs", "shell operators that require approval"); in bypass mode it
  prompts only when a rule matches (measured on 2.1.316, [#103](../../../issues/103); other modes not
  measured). So seats run `git push` as its own simple command: chained with an unparseable part, a
  `main` elsewhere in the command makes it match the base-branch ask. A prompt that names a rule
  (`Permission rule ... requires confirmation`) means the command's text matched an ask rule, even
  when the reason it shows is about parsing ("expansion obfuscation", "shell operators that require
  approval"): that reason only says why Claude Code could not narrow the prompt to the matching part.
  The shared prompt keeps the instructions (push alone, avoid a subshell, a named rule means a match)
  and leaves this mechanism here ([#117](../../../issues/117)).
- Seats push with `git push origin <branch>:<branch>` on a branch cut with `--no-track`. A branch cut
  with `git switch -c <branch> origin/main` has the base as its upstream, so under
  `push.default=upstream` a bare `git push`, or even `git push origin <branch>`, would push to the base.
- **An accepted risk: a seat's background session** ([#928](../../../issues/928)). Claude Code's agent
  view (`/bg`, the detach key, `claude --bg`) moves a session to Claude Code's supervisor (one per config
  folder), off the seat's pane, where it keeps working after the pane and `down` are gone. The owner keeps
  background sessions allowed, so nothing turns agent view off. Such a session keeps the seat's
  `--settings` and so its permission rules. The flags Claude Code's docs list as carried over do not
  include the `--append-system-prompt` that carries the team instructions. The docs do not say it is
  dropped, and #928's live check did not test it, so take it that the session may lack them. A session
  started with `claude --bg` keeps none of the seat's flags. `say` types into the pane, not into
  it, and `down` does not stop it. `status` names each claude process at work in a seat's worktree off
  its pane, and `down` says it does not stop one; ending one is Claude Code's own `claude stop <id>`
  ([Troubleshooting](troubleshooting.md)). The setting `disableAgentView` turns agent view off, for a
  team that wants it off.

The [sandbox](https://code.claude.com/docs/en/sandboxing) is the OS-level control that would hold
whatever the command text, but the launcher does not turn it on: seats run without one unless settings
that apply to them enable it. The hard rules in the shared prompt (`roles/common.md`) still apply;
read them before changing them. A seat started in a folder Claude Code has not seen stops at a trust
dialog until a human answers it once; `up` reports which seats those are. Answering it trusts the folder, and a
project's `.claude/` settings (`settings.json` and `settings.local.json`) then apply in the seat. Their `env` can send
the seat's requests, with its credential, to another address, and their `hooks` and helper commands run commands.
fabrikito's generated settings set none of these, so review a folder's `.claude/` settings before answering its trust
dialog. `check` and `up` name a file in the main checkout or a seat's folder that sets one of the keys they know of,
with the key and never its value ([#591](../../../issues/591)):
- in `env`: an API endpoint (`ANTHROPIC_BASE_URL` and each provider's), a provider (`CLAUDE_CODE_USE_*`), a key or
  token (`ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN` and the like, `AWS_BEARER_TOKEN_BEDROCK`),
  `ANTHROPIC_CUSTOM_HEADERS`, a proxy (`HTTPS_PROXY`, `HTTP_PROXY`, in either case), `NODE_EXTRA_CA_CERTS` or
  `NODE_TLS_REJECT_UNAUTHORIZED`, and the telemetry endpoints (`OTEL_EXPORTER_OTLP_*ENDPOINT`);
- at the top level: `hooks`, `apiKeyHelper`, `statusLine`, `fileSuggestion`, `awsAuthRefresh`, `awsCredentialExport`,
  `otelHeadersHelper`, `enableAllProjectMcpServers`, `enabledMcpjsonServers`, `enabledPlugins` and
  `extraKnownMarketplaces`.

That list is not every way a settings file changes a seat (`env` alone can change what the seat's own commands run,
through `PATH` for one), so a file they do not name still needs the review.

## Tool servers a seat is granted

A session you start yourself loads every optional tool server (MCP) your Claude Code configuration names:
your own servers, a project's `.mcp.json`, your plugins' servers, your account's connectors, and the browser
tools (Claude in Chrome) where they are on. A seat loads none of them unless the team file grants it
([#242](../../../issues/242)). What each seat gets, from its role's `mcp:` key:

| `roles.<id>.mcp` | The seat is started with | Rules fabrikito adds |
|---|---|---|
| absent (the default) | `--strict-mcp-config`, `--no-chrome` | deny `mcp__*` |
| `[docs]`, a list of names from `mcp_servers` | `--strict-mcp-config`, `--mcp-config=<state>/mcp/<role id>.json`, `--no-chrome` | deny `mcp__claude-in-chrome__*` |
| a list that holds `browser` | `--strict-mcp-config`, `--chrome`, and `--mcp-config=...` when the list names a server too | ask `mcp__claude-in-chrome__*`, unless the role has `mcp_no_ask: [browser]` |
| `inherit` | nothing | none |

- **Granting a server.** Define it once under the top-level `mcp_servers`, in the shape of an entry of a
  `.mcp.json` file (a `command`, or a `url`), and name it in the role's `mcp:` list, one line per seat
  ([`teams/example.yaml`](../teams/example.yaml) has a commented example). `up` writes that role's servers,
  and no others, to `<state>/mcp/<role id>.json`, read-only, and removes the file of a seat that has no
  grant. The file is in every seat's `Edit` denies. `check` shows each seat's grant on its `mcp  :` line.
- **A change takes effect at the seat's next `up`.** A running seat keeps the servers it started with.
- **A team file written before this key keeps working,** and gets the default: its seats lose the servers they
  took from your configuration at their next `up`. `check` shows `mcp  : none` for each seat, and for a role
  whose `allow` names a server's tools (`mcp__<server>__...`) and has no grant for it, a `note` with the line
  to add.
- **Secrets.** Never write one in the team file. Write `${VAR}` (or `${VAR:-default}`) in the definition:
  the file `up` writes holds that text, and Claude Code puts the value in when the seat starts, from the
  seat's own environment. A variable that is not set there is left as the text, and the server still starts
  (on 2.1.316 only the debug log says so).
- **The browser tools** act in your own browser, signed in as you, so the `browser` grant comes with an ask on
  them (an ask on a server's tool held in `bypassPermissions` and in `auto`; it was not checked on the browser
  tools themselves). `mcp_no_ask: [browser]` on the role takes the ask fabrikito adds away.
- **One tool of a granted server.** The role's `permissions` take MCP tools as any other: a deny on
  `mcp__tracker__delete_issue` keeps that tool from the seat, and an ask on `mcp__tracker__*` makes the seat
  wait for you before each call.
- **`mcp: inherit` fails open.** The seat loads what a session of your own would, and only its deny rules
  limit that; `check` says so on the seat's line. It is the only way to give a seat one of your account's
  connectors: a connector cannot be defined under `mcp_servers`, so connectors cannot be granted one at a
  time. Narrow an inherit seat with a deny for each server it must not use (`mcp__<server>__*`).
- **What stops `up` and `check`:** a name in `mcp:` that `mcp_servers` does not have; a grant beside a deny
  that takes all of that server's tools (`mcp__*` or `mcp__<server>__*`, in the team's `permissions` or the
  role's), since the seat would start the server and have none of its tools; a server named `inherit`,
  `browser`, `claude-in-chrome` or after an [account tool](#account-tools-a-seat-is-granted), or with a character outside letters, digits, `-` and `_`, a double
  underscore, or an underscore at either end; `mcp_no_ask` without the `browser` grant; `--mcp-config`,
  `--strict-mcp-config`, `--chrome` or `--no-chrome` in `args`; and, unless every role says `mcp: inherit`,
  an `--agents` value in `args` whose agent defines a server inside its `mcpServers`. Claude Code's
  documentation says `--strict-mcp-config` does not hold back a server passed that way (not checked live), so
  it would reach every seat: define the server under `mcp_servers` and leave its name in the agent's list.
  Under the same condition, an `--agents` value that fabrikito cannot read is refused, not passed on unchecked:
  one that does not parse as JSON (a trailing comma, an unpaired high surrogate escape, more than 100 levels
  of nesting) or is not a JSON object, and one with an `mcpServers` that holds a definition at the top of the
  value, beside the agents (so no agent can be named `mcpServers`).
- **What does not stop a running team.** `down`, `status`, `say`, `flush`, `attach`, `view`, `titles` and
  `notify` read no MCP data: only `up` writes a seat's MCP config. When the file of a running team gains a
  value this check refuses (a grant, a server's name or definition, `mcp_no_ask`, an `--agents` value), they
  print the first such refusal as a `warning:` and go on, so the team can still be listed, messaged and
  stopped ([#933](../../../issues/933)). `up`, `migrate`, `check` and `pause` refuse it as before. One of the
  four flags in `args`, and a key of the wrong shape (an `mcp:` that is neither `inherit` nor a list, an
  `mcp_servers` that is not a mapping), still stop every command, as any other refusal of the team file does.

Checked on Claude Code 2.1.316, with throwaway servers, in seats started by `up` in `bypassPermissions`:
a granted seat called its server's tool, the seat beside it had no such tool, and an ask on a tool held in
`bypassPermissions` and in `auto`. `--strict-mcp-config` with no file loaded no server of the user's, of the
project's `.mcp.json`, of a plugin or of the account. It did not turn the browser tools off in a seat on a
machine where they are on by default; `--no-chrome` did, which is why a seat without the `browser` grant
gets both. Not checked: the ask on the browser tools themselves, `mcp: inherit` in a seat, a `${VAR}` in a
seat or in a `url` (it was checked in the `args` and `env` of a server, in a session started by hand), and
any other version.

### Account tools a seat is granted

Claude Code has built-in tools that act through your claude.ai account without a tool server: `Artifact`
(publish a page), `ArtifactData` and `ArtifactComments` (write to a page's data and comments),
`RemoteTrigger` (start or manage a cloud agent), `SendToProject` and `SendToProjectContext` (send to a
project), and `DesignSync` (read, create and write a design-system project). Each is outward-facing, and
neither `--strict-mcp-config` nor the `mcp__*` deny reaches them, so a seat gets a plain deny on each one by
name unless the team file grants it ([#897](../../../issues/897)). The list is these seven names, fixed in
fabrikito: an account tool a later Claude Code adds is not denied until it is added there, so the default is
not a complete list.

- **Granting one.** Name it in the role's `mcp:` list, as written above, beside any servers and `browser`:
  `mcp: [Artifact]`, one line per seat. That seat has no deny on it; the other six stay denied, and so does
  every tool server the list does not name. The names are Claude Code's, in its case: `artifact` is not one,
  and stops `up` and `check` as an unknown server. No server may be named after one.
- **`check`** shows each seat's account tools on its `tools:` line, under its `mcp  :` line: `none`, the
  granted names, or `inherit`.
- **`mcp: inherit`** adds no deny on them either: the seat has them as a session of your own would, and only
  its deny rules limit them.
- **A team file written before this keeps working,** and gets the default at its next `up`. A team-level
  `deny` on these names (the rule to add until fabrikito denied them) stays valid beside fabrikito's own; to
  grant one to a role, take its name out of that `deny` first, since a grant beside a deny of the same name
  (or of `Name(*)`, which Claude Code reads as the whole tool, or of a glob with no specifier that matches
  the name, such as `Artifact*`) stops `up` and `check`. An `allow` or `ask` of
  the team's on one of them, in a seat with no grant, is dropped beside the deny, and `check` names each such
  `allow` in a `note` with the line to add. A deny with another specifier, such as `RemoteTrigger(...)`,
  beside a grant narrows the tool and is kept.
- **What the deny does,** seen live in `bypassPermissions` (Claude Code 2.1.316): a tool denied by name is not
  in the session at all. It is not in the tool list, and a tool search finds no match for it, so the seat
  cannot call it. A seat granted `Artifact` and `RemoteTrigger` had both, and only those two of the six
  checked. In print mode (`claude -p`) Claude Code offers none of the `Artifact` tools, whatever the grant.
  `DesignSync` was added to the list after that run and was not run live; its deny is the same plain rule.
- **A known gap: the `Agent` tool's remote isolation.** Where an account offers it, the `Agent` tool can start
  its agent remotely, as a cloud agent, through the account. The deny rules match tool names, not a tool's
  options, so this default does not block it: a seat that is allowed the `Agent` tool can use it. It was not
  checked live. This is the owner's decision on #897: the gap is named here, and no rule is added for it.

A grant decides what the seat's own session loads when it starts. Like the other rules it is an accident
guard: it does not limit what a granted server can reach once it runs, nor what a command the seat runs
can start.

## The owner's notifier

`notify:` in the team file ([#830](../../../issues/830)) names a program that runs as your user, unattended, whenever a seat with `may_merge: true` runs `fabrikito notify`. What fabrikito checks, and what it leaves to you:

- **The program is checked, its arguments are not.** `check`, `up` and every send refuse a program that is not an absolute path to a regular executable file, or whose real path is inside a folder a seat writes. The arguments after it are passed as they are: none should name a file seats can write, such as a config file in a worktree, or a seat could change what the notifier does.
- **Every seat can read the team file, and arguments show in `ps`.** A credential (a token, a private topic) goes in a wrapper script that reads it from the keychain, never in the argv.
- **Its output is readable by every seat.** What the program prints is kept, cut to 4 KiB, in `<state>/notify/output`, which every seat can read: a program should print nothing it would not show a seat.
- **What runs is what `up` recorded.** A changed `notify:` takes effect only at the next `up` of a role with `may_merge: true` run from outside every seat. The record is under the state folder, with an `Edit` deny for every seat. Seats run as your user, so this guards against accidents and relayed text, not against a process that sets out to change it.

## Second security seat

Security-triage records are read and written by the roles that hold the triage record folder: the
role with id `sec`, unless the team file says otherwise. The role with id `em` may read them and
never write them. Every other seat, and every seat of another team, is denied them. To add a second
security seat, give it another id, the same prompt and skills as `sec`, and `triage: true`:

```yaml
roles:
  sec2:
    title: Security Engineer (second)
    workdir: { type: worktree }
    prompt: ../roles/sec.md
    triage: true
    skills:
      - "fabrikito:security-triage": when a finding, alert or report reaches you, before it is written anywhere
```

`check` then lists it on the `triage` line beside `sec`, and gives it the same allow on its `added`
line. The message log keeps no body of a message to or from it, as for `sec` (see
[The message log](messaging.md#the-message-log)). A role that lists `fabrikito:security-triage` but does not hold the folder is warned about.
`triage: false` on `sec` takes the folder from it, and `triage: true` on `em` is refused. A seat that
is already running keeps its old settings until it restarts, and the seats already running learn of
a new one only when they restart (see [What `up` does](how-it-works.md#what-up-does), step 4).
