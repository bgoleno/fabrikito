# fabrikito

A launcher that starts a team of Claude Code sessions for a software project: one persistent tmux
session per seat, each told its role, each in its own git worktree, able to message each other, shown
together in one iTerm tab. Read `README.md` for the overview, `docs/` for use, and
`teams/example.yaml` for every config key.

## Layout
- `fabrikito`: the launcher (bash). Commands: check, up, view, titles, status, say, flush, attach, migrate, down,
  pause, notify, run-exclusive.
- `lib/team_config.rb`: parses and validates a team YAML file for the script (system ruby, no gems).
- `lib/from_label.rb`: the one reading of a `[from ...]` label, shared by the team file's kickoff check and
  `say`'s message check (#663).
- `lib/notify.rb`: the owner's notifier (#830): the team file's `notify` key, the record `up` keeps of it, and what
  `fabrikito notify` checks, sends and logs. Mixed into `TeamConfig`.
- `lib/run_exclusive.rb`: `fabrikito run-exclusive`, one heavy command at a time on the host (#214).
- `lib/server_watch.rb`: the watcher `up` starts, one per state folder, that records when the team's tmux
  server stopped and whether `down` did it (#324).
- `lib/resources.rb`: the memory watcher (#423), which `up` runs in the team's `<prefix>-watch` session; its
  record is `<state>/resources.log`. Not the watcher of the server above.
- `lib/screen_bounds.js`: usable area of the screen a point is on, for sizing the iTerm window.
- `lib/iterm_profile.rb`: the one writer of a team's iTerm2 profile, which bounds the scrollback of the
  view's panes (#427). The folder is an argument, so a test writes a throwaway one, never the user's.
- `lib/message_tag.sh`, `lib/message_tag.rb`: the message check's tag (#333): the hooks a seat has when `message_check` is
  not off, which tag a message to a teammate with the team key (and, in a seat the team file sets to auto mode, allow
  that send) and keep each seat's messaging address.
- `roles/`: generic prompts. `teams/example.yaml`: documented example team file.
- `test/e2e.sh`: end-to-end test with a stand-in `claude`, a private tmux server and a throwaway repo: the entry point,
  with the shared setup, count and cleanup.
- `test/e2e/`: the e2e cases by area, sourced by `test/e2e.sh` in the order of its `AREAS`; `lib.sh` (helpers
  more than one area uses) and `fake-claude.c` (the stand-in). A new case goes in its area's file, with a
  name no other assertion prints (the run fails on a repeat); a new area file goes in `AREAS`, states what it
  needs in `E2E_NEEDS` (#429), and ends with `e2e_end=<its name>`.
- `test/e2e-exit-trap.sh`: checks that the exit trap and the cleanup of `test/e2e.sh` reach no tmux server but
  the run's own (#306). Stand-in tmux only, so it starts no server and can run alone; one e2e case runs it.
- `test/e2e-entry.sh`: checks what `test/e2e.sh` refuses at entry (a volume, temp or checkout path with
  whitespace, a glob character, a colon or shell syntax) and that its git commands act on its own throwaway
  repositories only. Recording stand-ins, so it can run alone; one e2e case runs it.
- `test/e2e-lanes.sh`: checks `E2E_JOBS` (#146): a laned run counts each area once, in the lane that owns it, and
  fails for any failure a lane reports that it does not count, or a lane with no RESULT
  line. Stub areas and stand-ins, so it can run alone; one e2e case runs it.
- `test/e2e-removes.sh`: checks that no `rm`, `rmdir` or `git worktree remove` in the e2e files it is given
  takes an expansion without quotes (#760). It reads the files and runs nothing of them. `test/e2e-entry.sh`
  runs it on `test/e2e.sh` and every area file; a run narrowed by `E2E_AREAS` runs it as one case of its own.
- `test/e2e-pid-names.sh`: checks that no line of the e2e files it is given names a folder or file by the pid
  alone (`-$$`, `_$$`, `.$$`) unless it ends with `# pid-name-ok: <reason>` (#701, #760). It reads the files
  only. The exclusive area runs it on `test/e2e.sh` and every area file; a narrowed run runs it as one case
  of its own.
- `test/guard/tmux`: the tmux guard (#307), first on the PATH of an e2e run and of `test/live-env.sh run`: it
  passes a tmux call on only to a socket inside the run's own folders (`TMUX_GUARD_ROOTS`), by `-S`, and
  fails any other, naming it. `test/e2e-tmux-guard.sh` checks it with a stand-in as the real tmux.
- `test/live-env.sh`: a private tmux server and state folder for a live test (docs/testing.md, Live tests).
- Git-ignored, local to each project: `teams/*` other than the example, `projects/`, `.state/`.

## Rules for this repo
- Nothing tracked may name a specific project, person, drive or path of the user's. A project's own team
  file and prompts live in the git-ignored `teams/` and `projects/`. Scan after `git add` and before
  committing (`git grep --cached` reads what is staged, so it sees what the commit will hold, a new file
  included), with your own values in place of `<names>` and `<owner login>`:
  `git grep --cached -n -i -E "<names>" | sed -E 's#github\.com/<owner login>/fabrikito(\.git)?([^-_.A-Za-z0-9]|$)#\2#g' | grep -i -E "<names>|^Binary file "`
  must print nothing. For a binary file `git grep` prints only `Binary file <path> matches`, which the
  last `grep` keeps: check such a file by hand. `<names>` is one pattern, `a|b|c`: your login and your name, your e-mail address,
  the user name in your home folder's path, each drive name, and the name of each other project you run
  a team for (fabrikito's former name, `software-factory`, which the docs and tests keep for the old lock
  folder, #273, is not one). The `sed` removes the one allowed form, the repository's own URL, and only where the
  repository name ends there, so a name elsewhere on that line, or in a URL to `fabrikito-<x>`, still
  prints. Run the same `grep -i -E "<names>"` on the commit message too. Report the result as "name scan:
  nothing printed", never with your values filled in: they are what the scan looks for. The scan covers
  every tracked file, the knowledge pages (`plugin/skills/knowledge/`) included; their own check, in the
  skills e2e area, refuses what a list of names cannot catch (#508).
- Issues first: every change to this repository starts as a GitHub issue, filed before work begins. Its PR
  names at least one issue and links each issue it completes with its own `Closes #<n>` (one PR may close
  several issues; `Refs #<n>` for an issue it does not complete), and fills in
  `.github/pull_request_template.md`.
- Gates: `bash -c 'rc=0; for f in "$@"; do bash -n "$f" || rc=1; done; exit $rc' gate fabrikito lib/*.sh test/*.sh test/e2e/*.sh test/guard/tmux`,
  `bash -c 'rc=0; for f in "$@"; do ruby -c "$f" || rc=1; done; exit $rc' gate lib/*.rb`
  (one check for each file: `bash -n a b` and `ruby -c a b` check only `a`), `test/lint-portable.sh` (no
  platform form such as `stat -f` or `sed -i` outside `lib/platform.sh` and `lib/platform.rb` unless the line
  ends with `# portable-ok: <reason>`, #380), and
  `env -u TMUX TEST_VOLUME=/Volumes/<a mounted, writable volume> test/e2e.sh` (all assertions must pass; it takes the
  host's run lock itself and waits for its turn, #309).
- A run of some e2e areas: `E2E_AREAS="<areas>"` before that last command runs only the areas it names and the
  areas they need, and its result line says so (`docs/testing.md`, A run of some areas). The author of a pull
  request posts such a run at each head, for the areas whose files the change edits or that read a file it
  edits (`docs/gate.md`, On a pull request). It does not replace the gate: the merge gate's whole run is the whole e2e
  with the command above as it is, or the CI whole runs (both jobs must pass) on the stack's top commit pushed
  to a `stack/` branch that `docs/gate.md` (Before a merge) describes.
- Do not run the e2e test, or any experiment, against the user's real tmux server: unset `TMUX` and use
  `TMUX_TMPDIR`, as the test does. Never kill or restart seats of a running team without being asked.
- Commit or push only when asked. The repository is public: write issue, PR, comment and commit text for a
  public reader, with no local paths, drive names, people's names, e-mail addresses or other projects'
  names, no credential or token, and nothing about an unfixed security finding (report one as `SECURITY.md`
  says). Use the placeholders the docs use, such as `/Volumes/YourDrive`.

## Things that cost time
General facts about tmux, bash, ruby, macOS and iTerm are knowledge pages, in
`plugin/skills/knowledge/pages/` with an index in that skill's `SKILL.md` (a seat reads them as
`/fabrikito:knowledge`). Each line below names its page and keeps only what is fabrikito's own.
- A tmux target written `=name` needs a trailing colon: `pages/tmux-exact-target-colon.md`.
- tmux uses the default server's folder when `TMUX_TMPDIR` names a folder that is not there:
  `pages/tmux-tmpdir-missing-folder.md`. A test that stops a server names its socket (`tmux -S`), after
  checking the socket is there (#306).
- In an e2e run and under `test/live-env.sh run`, `tmux` is the guard (#307): a call whose socket is outside
  the run's folders fails with `tmux-guard: refused`. A case that means to reach another server names that
  folder in `TMUX_GUARD_ROOTS`, and a command run with `env -i` passes the variable on.
- A seat's pane runs a login shell, which builds `PATH` again (`pages/login-shell-rebuilds-path.md`): a
  stand-in first on the `PATH` of `up` is not first in the seat. Only in a guarded run (`TMUX_GUARD_DIR`,
  which `test/e2e.sh` and `test/live-env.sh run` export) does `up` start the pane in a bash that reads no
  startup file, with the tmux guard first, and put it first again in the launch script and, through the
  session start hook, for the Bash tool (#353); a team started normally is unchanged. The stand-in `claude`
  of the e2e also puts the guard first itself; a case that makes a call the guard must refuse checks
  `command -v tmux` first and does not make the call otherwise (#307).
- bash 3.2 runs the EXIT trap in a pipeline or background child (`pages/bash32-exit-trap-in-pipeline-child.md`):
  the e2e's trap checks it is the top shell by pid (`e2e_top` in `test/e2e.sh`).
- `pane_current_command` names a launcher's bash (`pages/tmux-pane-command-under-launcher.md`): claude runs
  under a bash launcher in a seat, so fabrikito detects it from the processes on the pane's tty.
- A seat moved with `/bg` (Claude Code's agent view) leaves its pane at a shell and goes on in its worktree as
  `claude bg-spare`, under a `claude bg-pty-host` that holds its terminal (`pages/claude-code-agent-view.md`):
  nothing that finds a seat by its pane or its tty reaches it. Claude Code's docs do not list
  `--append-system-prompt`, which carries the seat's prompt, among the flags that carry over (#928).
- `say` pastes into a pane. It must refuse a pane at a shell (the text would run) or at a startup dialog
  (Enter picks "No, exit").
- macOS: seats started from tmux have no responsible app, so `~/Downloads` and removable volumes give
  EPERM; claude is run through the wrapper configured in the team file. A shell function in `~/.zshrc`
  never applies to a bash launcher.
- iTerm: Finder's desktop bounds span all displays, so window sizing uses NSScreen. Scripting iTerm waits on
  a macOS Automation prompt (`pages/iterm-automation-prompt.md`): fabrikito runs osascript with a time
  limit (`run_osa` in `lib/platform.sh`).
- `lib/*.rb` runs on macOS's system ruby 2.6 (`pages/macos-system-ruby-2-6.md`).
- bash 3.2 does not restart a pipe write interrupted by SIGCHLD (`pages/bash32-interrupted-pipe-write.md`):
  under heavy load, an e2e run can fail one assertion with `echo: write error: Interrupted system call`
  from fabrikito (#101). Rerun only for that exact message; for any other failure a green rerun is not
  evidence.
