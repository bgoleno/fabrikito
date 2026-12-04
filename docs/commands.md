# Commands

What fabrikito needs, on macOS and on Linux, every `fabrikito` command and its options, which team file
a command uses, and the iTerm view. For what `up` does step by step, see [How it works](how-it-works.md).

## Requirements

macOS or Ubuntu 24.04 LTS, `tmux`, `claude` (Claude Code), `git` 2.36 or later (for
`git worktree list -z`), `gh`, and `ruby` (it parses the YAML: the system ruby on macOS, which ships
with it; Ubuntu's `ruby` package on Linux). Optional: a wrapper program that runs claude (see
`sessions.claude.wrapper`). A C compiler is needed only for `test/e2e.sh`.
<!-- every Linux requirement in this paragraph needs B to F (#377 to #381) -->

`fabrikito` finds out which platform it is on from `uname -s`, with no setting to change it, and stops
on any other platform before it reads a team file: `error: unsupported platform: <name> (fabrikito runs
on macOS and Linux)`.

### Linux

Ubuntu 24.04 LTS is the only Linux that is tested. Install its packages: <!-- "tested": needs F #381 (the CI job) -->

```
sudo apt install tmux git ruby
sudo apt install lsof                 # for migrate, for now
sudo apt install build-essential      # only to run test/e2e.sh
```
<!-- lsof: until #377 is complete (migrate's part comes after PR #387) -->

and `gh` and Claude Code as their own instructions say. The versions tested are those of the 24.04
archive: git 2.43.0, tmux 3.4, bash 5.2.21, ruby 3.2.3. Ubuntu 22.04 is not supported (its git, 2.34.1,
is older than 2.36), nor is any other distribution or WSL 2.
<!-- the tested versions: needs E #380 (host block) and F #381 (CI) -->

What differs from macOS:

- **No view.** There is no iTerm on Linux, so there is no view of all seats: `up` starts the seats,
  prints one line saying there is no view and how to attach, and exits 0; `view` exits 1 and prints the
  `attach` command for each running seat. `view --print` prints the layout on both platforms, and
  `display.iterm` is ignored on Linux, so one team file works on either. Use `./fabrikito attach <role>`,
  or arrange the seats in your own terminal. `titles` works as on macOS. <!-- needs D #379 -->
- **The storage volume** is any mount point in the kernel's mount table: a second disk under `/mnt`
  (on a server, mount it through `/etc/fstab`), a drive under `/media/<user>`, or `/home` or `/` on a
  host with one disk. See [Storage on Linux](team-file.md#storage-on-linux). <!-- needs C #378, D #379 -->
- **The wrapper** (`sessions.claude.wrapper`) is used as on macOS when it is set. Linux has no privacy
  grants for it to hold, so a team does not need one; it is still a way to run claude through another
  program (`nice`, for example).
- **The team's own copy of `claude`** is kept on Linux too. macOS's privacy grants are not a reason
  there, but the others are: every seat runs one known version, and `status` can tell when a seat's
  file was replaced ([Updating Claude Code](updating-claude-code.md)). On Linux it is a copy
  (`cp --reflink=auto`, a clone where the file system can make one), and `status` finds the running
  file through `/proc/<pid>/exe`, so `status` does not need `lsof`. <!-- needs B #377 --> `migrate` still
  uses `lsof` to find the processes working in a worktree, which is why it is in the packages above.
- **Not checked yet on a Linux host:** cross-session messaging between seats, `say` against a real
  Claude Code, and the seats' hooks. The end-to-end test runs on Linux with a stand-in `claude`
  ([Testing](testing.md#on-linux)); the check with a real one is still to come
  ([#382](../../../issues/382)).

## The commands

```
cp teams/example.yaml teams/team.yaml     then edit it: repo, project, storage, roles
./fabrikito check                        validate the team file, show where everything lives
./fabrikito up [role...]                 start the team (all roles, in file order)
./fabrikito status                       which seats are up, and where each works
./fabrikito view                         open an iTerm tab with every running seat in a pane
./fabrikito titles                       set each running seat's terminal title (role | title | session)
./fabrikito say <role|all> "..."         type a message into a seat (seats use SendMessage)
./fabrikito flush <role>                 submit, with one Enter, a message fragment say itself left in a seat's
                                          input box (deletes nothing; refuses anything else)
./fabrikito attach <role>                attach your terminal (detach: ctrl-b d)
./fabrikito migrate [role...]            remove clean worktrees that are not on the storage volume
                                          (never one a running process works in)
./fabrikito down --yes [role...]         kill seats (worktrees are kept)
./fabrikito run-exclusive -- <command>   run a heavy command (a gate, an e2e run) one at a time on this
                                          host, waiting for the run before it (needs no team file)
./fabrikito -c path/to/other.yaml up     use a different team file
```

Options:

- `up --no-view` starts the seats without opening the iTerm view.
- `view --print` prints the AppleScript that would build the view, for every role in the team file,
  running or not, and opens nothing.
- `down` without `--yes` lists the seats it would kill and kills nothing.
- `attach` with no role attaches to the first role in the team file. Run from inside tmux, it switches
  your tmux client to the seat instead of attaching.
- `--default-socket` (on `up`, `down`, `say`, `flush`, `attach`, `view` and `titles`) lets a team file
  outside `teams/` run on the default tmux server: see [Throwaway teams](#throwaway-teams). On `say`,
  `flush` and `attach` it must be the first argument.
- `-c` (or `--config`) comes before the command.
- `fabrikito` can be run through a symlink to its file (relative or absolute, or a chain of links, for
  example one in a folder on your `PATH`): it follows the links to the real file and finds its `lib/`
  beside that one ([#263](../../../issues/263)).
- `run-exclusive` takes the command after `--`, as an argument list. See
  [One heavy run at a time](gate.md#one-heavy-run-at-a-time) for the lock and what it covers.

## Which team file

The team file is `-c`, else `$TEAM_CONFIG`, else `teams/team.yaml`. `teams/example.yaml` documents every
key. Team files other than the example, and anything under `projects/`, are git-ignored so each
project's specifics stay out of this repository. Keep a project's own prompts under `projects/<name>/`
and point the team file at them.

## Throwaway teams

`up` takes a team file outside `teams/` for a throwaway one (a test) and will not start its seats on your
default tmux server, where a real team runs: run it on a private server (see
[Live tests](testing.md#live-tests)), or pass `up --default-socket` if that team is meant to run there. `down`
(with or without `--yes`), `say`, `flush`, `attach`, `view` and `titles` apply the same rule before any tmux call,
because a copy of a real team file shares its session prefix and would reach the real seats: kill them,
type into them, show them or relabel them ([#105](../../../issues/105), [#124](../../../issues/124)).
`status` only reads, and `migrate` keeps any worktree a running process works in, on whatever server
([#121](../../../issues/121)). It reads each worktree's path whole, so a path with a newline in it is
acted on under its full path and shown escaped, never split in two ([#134](../../../issues/134)).
`up --default-socket` passes the option on to the view it opens. So a throwaway team file never goes in
`teams/`, neither this checkout's nor a worktree's copy of it: there every command takes it for a real
one. Put it in a temporary folder and run it on a private server.

## The iTerm view

The view is macOS only: on Linux there is none ([Linux](#linux)).

`up` opens a new iTerm tab showing every running seat, unless `--no-view` is given or `display.iterm`
is `false`; `view` opens it any time. The primary seat (`display.primary`, default the first role) is
the left half at full height, since it is the one you talk to. The others fill rows on the right, two
per row, and an odd last seat gets a full-width row. The window is sized to the usable area of the
screen it is on (`display.window: full`). Each pane is a `tmux attach` to the seat's session, so
closing the tab detaches and never stops a seat. Each pane's header reads `<role> | <title> | <session>`:
the launcher sets tmux's `set-titles-string` on every seat (at start, and again by `view` or `titles`).
The first run asks macOS for permission to control iTerm.
