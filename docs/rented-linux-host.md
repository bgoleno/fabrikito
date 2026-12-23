# Running a team on a rented Linux host

A team can run on a Linux machine you rent for a period of work (a day, a sprint) and destroy when the
period ends. The machine is disposable. What the team needs again next period lives on a separate
volume that you attach to each new machine, and the credentials live only in memory. This page says
what goes where, how a period starts and ends, and how to harden the host. It names no provider: any
provider that rents an Ubuntu 24.04 machine and a volume you can attach to it fits.

The Linux requirements and what differs from macOS are in [Commands](commands.md#linux). The volume
rules are in [Storage on Linux](team-file.md#storage-on-linux). What the state folder holds, and what
moves between hosts, is in [How it works](how-it-works.md#what-the-state-folder-holds).

**Not checked on a rented host yet.** This page is built from fabrikito's code and docs and from the
end-to-end test, which runs on Ubuntu 24.04 with a stand-in `claude` ([Testing](testing.md#on-linux)).
No team has run a period on a rented host yet, and the host commands below (the firewall, `sshd`, swap,
core dumps, the encrypted volume, the tmpfs) are Ubuntu's standard ones, not run for this page. The seats'
messaging, `say` against a real Claude Code and the hooks are not checked on Linux at all yet
([#382](../../../issues/382)).

## What persists and what is disposable

| Where | What | Why |
|---|---|---|
| The persistent volume | The main checkout (`repo.path`), the seats' worktrees (`storage.volume` and `storage.root`), the team's state folder, the seats' temp folders (`roles.<id>.tmpdir`), and your fabrikito checkout | The worktrees hold work in progress, the state folder holds the progress notes, the message log and the triage records, and the main checkout holds the git objects every worktree shares. |
| The machine | The operating system, the packages, Claude Code and `gh`, the tmux server | Installed again each period. Nothing on it is needed next period. |
| Memory only (a tmpfs) | The GitHub token and the Claude Code sign-in | See [Credentials](#credentials). |

On the volume:

- **Mount it at the same path every period,** for example `/mnt/team`, through `/etc/fstab`
  ([Storage on Linux](team-file.md#storage-on-linux)). git records each worktree by its absolute path,
  in the worktree's `.git` file and in the main checkout's `.git/worktrees/`, and `up` takes an existing
  folder at a seat's path only when it is a worktree of `repo.path` of its own. A volume mounted
  elsewhere leaves every worktree pointing at a path that is not there.
- **Use the same user name and user id every period.** The files on the volume keep their owner, and
  `up` makes the temp folders owner-only.
- **Name the volume in the team file.** `storage.volume` is the mount point. `up` refuses to make a
  worktree or a temp folder while it is not mounted, so a machine that booted without the volume makes
  nothing on its own disk.
- **Keep the state folder on the volume:** keep your fabrikito checkout there (the default state folder
  is `.state/<team>/` inside it), or point the team file's `state:` key at a folder on the volume.
- **The team's copies of `claude`** are in the state folder (`bin/claude-<version>-<os>-<machine>/`), so
  they stay on the volume. A period that installs a new Claude Code version gets a new copy beside the
  old one, and the old one stays until you remove it: `check` lists every copy with the running seats that
  use it, and [Old copies](updating-claude-code.md#old-copies) says how to remove one that no seat runs,
  by its exact path. Each holds about 310 MB.

The seats' Claude Code conversations do not carry over to the next period: a seat starts a new
conversation and resumes from its progress note, as after `/clear`
([Moving a team to another host](how-it-works.md#moving-a-team-to-another-host)).

## Credentials

The team needs two credentials: the GitHub token the seats push and comment with (best a machine
account's, [A machine account for the seats](machine-account.md)), and Claude Code's sign-in. Each lives
in memory only, on a tmpfs, never on the persistent volume, in a snapshot or in a machine image. A
period starts with signing in again, and the credentials go when the machine is destroyed.

Make a tmpfs of your own for them, owner-only (here `/mnt/secrets`; the name is yours):

```
sudo mkdir -p /mnt/secrets
sudo mount -t tmpfs -o size=1g,mode=0700,uid=$(id -u),gid=$(id -g),nosuid,nodev secrets /mnt/secrets
mkdir /mnt/secrets/gh /mnt/secrets/claude
```

Do not use `/run/user/<uid>` (`XDG_RUNTIME_DIR`): systemd removes it when your last login session ends,
while the seats run on. Turn swap off ([Hardening the host](#hardening-the-host)): a tmpfs is memory, and
the kernel can write memory to swap on a disk.

Point both tools at it, in `~/.profile` on the machine (the boot disk, which holds the paths, not the
credentials), so your shell and the seats' shells get the same values:

```
export GH_CONFIG_DIR=/mnt/secrets/gh
export CLAUDE_CONFIG_DIR=/mnt/secrets/claude
```

Then sign in from a new login shell:

- **GitHub.** `gh auth login --with-token --insecure-storage < <the token file>`, then
  `gh auth setup-git`, as [The token](machine-account.md#the-token) says. `GH_CONFIG_DIR` is where `gh`
  keeps its configuration, and `--insecure-storage` makes it write the token there, in plain text on the
  tmpfs, even on a host with a system credential store, which would otherwise keep it elsewhere.
  `gh auth status` says where the token is kept: check that it is under `/mnt/secrets`. Bring
  the token file in on the tmpfs and remove it once `gh` has the token. `gh auth setup-git` writes only
  the helper's name to `~/.gitconfig`, no token. A seat's `gh` reads the token through `GH_CONFIG_DIR`,
  and its `git` asks `gh` for it over HTTPS. Keep the remotes on `https://`
  ([Keep your credentials out of the seats' reach](machine-account.md#keep-your-credentials-out-of-the-seats-reach)).
- **Claude Code.** Run `claude` once and sign in with a claude.ai account. On Linux, Claude Code keeps
  that sign-in in
  `.credentials.json` (mode 600) in its config folder, which is `CLAUDE_CONFIG_DIR` when that is set
  ([Claude Code's authentication docs](https://code.claude.com/docs/en/authentication)). `up` pins the
  `CLAUDE_CONFIG_DIR` of the shell it runs in into every seat's launch script, so each seat reads the same
  sign-in, and the rules that protect Claude Code's user settings under `~/.claude` cover that folder
  too ([Safety](safety.md)). The rest of Claude Code's user config (its settings and the seats'
  conversations) is in that folder too, so it is gone next period: size the tmpfs for the conversations.
  A Claude Console sign-in without an API key is not kept there: Claude Code's authentication docs say it
  is stored outside the configuration folder (on Linux, `~/.config/anthropic`, on the boot disk). This
  page does not use that kind of sign-in.

The other way to give Claude Code a sign-in, the `CLAUDE_CODE_OAUTH_TOKEN` variable that
`claude setup-token` makes a token for, puts the token in the environment of every process a seat
starts, as `GH_TOKEN` would for GitHub. This page does not use it.

Do not put a credential in the team file, in `repo.copy` ([Credentials](team-file.md#credentials)), in
a progress note or in a message: all of those are on the persistent volume. The seats run as your OS
user and can read what it can read, the tmpfs included: a machine account limits what a token can do,
and the rules guard against accidents only ([Safety](safety.md)).

## Attaching over ssh

`up` opens no view on Linux. It starts the seats, prints its `Attach with:` line and a line saying there
is no view, and exits 0 ([Commands](commands.md#linux)). The seats run in tmux on the host, so they keep
running when your ssh session ends (systemd's `KillUserProcesses=no`, Ubuntu's default, leaves a
logged-out user's processes running). To watch or type into a seat:

```
ssh <you>@<host>
cd /mnt/team/fabrikito
./fabrikito status
./fabrikito attach <role>        # detach with ctrl-b d
```

`./fabrikito view` prints the `attach` command for each running seat. Use your own terminal's tabs or
panes, one ssh session per seat you want to watch. Do not forward your ssh agent to the host
([Hardening the host](#hardening-the-host)).

## Starting a period

1. Create the machine and attach the volume. If the volume is encrypted, unlock it
   ([Hardening the host](#hardening-the-host)), then mount it at its usual path.
2. Harden the host ([below](#hardening-the-host)).
3. Install the packages and tools ([Commands](commands.md#linux)): `tmux`, `git`, `ruby`, `procps`, `gh`
   and Claude Code.
4. Check that the package installs left the core dump setting alone, before any credential is on the
   machine: `cat /proc/sys/kernel/core_pattern` must print `|/bin/false`
   ([Hardening the host](#hardening-the-host)).
5. Make the tmpfs and sign in, with the credentials on it ([Credentials](#credentials)).
6. From your fabrikito checkout on the volume: `./fabrikito check`, then `./fabrikito up`. The
   worktrees are already there, on their branches, and `up` starts each seat in its own. Each seat reads
   its progress note at its start.

## Ending a period

Every seat hands off and pushes before the machine goes away. Work that is not pushed is still on the
volume, but a period should end with every branch on the remote, so the volume is never the only copy.

1. Ask every seat to run `fabrikito:handoff`, for example with `./fabrikito say all "..."`. It commits
   and pushes the seat's work on its own branch and rewrites its progress note.
2. Run `./fabrikito pause` from your own ssh session, outside the seats. Without `--yes` it is a dry
   run: it names every seat whose note is missing or has no `Status:` line, whose worktree has
   uncommitted or untracked files, or whose branch has commits its remote branch does not, and a run of
   the team's that holds the run lock ([Commands](commands.md#the-commands)). Fix what it names. On a
   host whose `/proc` is mounted with `hidepid`, `pause` needs more ([Commands](commands.md#linux)).
3. Run `./fabrikito pause --yes`. It checks again, stops the team (`down --yes`), checks each seat again
   on the head `down` left, and writes a resume record for each worktree seat in the state folder.
4. Unmount the volume (and lock it, if it is encrypted), detach it, then destroy the machine. The tmpfs,
   and the credentials on it, go with the machine's memory.

The next period on a new machine with the same volume, mounted at the same path, needs no more than
[Starting a period](#starting-a-period). To start the team on a host that does not get this volume
instead (another provider, or your own Mac), follow
[Moving a team to another host](how-it-works.md#moving-a-team-to-another-host) after step 3: carry the
state folder, clone the repository there, write a host file with that host's paths, then `up`.

## Hardening the host

These are Ubuntu 24.04's standard settings. fabrikito does not set or check any of them.

What they protect against: the tmpfs, swap off, core dumps off and the encrypted volume keep the
credentials and the work out of snapshots, images and a disk the provider reuses. They do not keep them
from the provider of the running machine, which can read its memory, the tmpfs included, and the
unlocked volume while it runs.

- **A firewall that allows ssh only.** With `ufw`: `sudo ufw default deny incoming`,
  `sudo ufw allow OpenSSH`, `sudo ufw enable`. fabrikito runs no server and needs no inbound connection
  but your ssh. A provider's own firewall in front of the machine does the same job; keep at least one of
  the two.
- **No agent forwarding.** Do not connect with `ssh -A` or `ForwardAgent yes`. A forwarded agent lets
  any process of your user on the host, a seat included, sign with your keys while you are connected
  ([A machine account](machine-account.md#keep-your-credentials-out-of-the-seats-reach) names
  `SSH_AUTH_SOCK` as one of the ways a seat reaches a credential of yours). On the host, set
  `AllowAgentForwarding no` in a file under `/etc/ssh/sshd_config.d/` and reload `ssh`.
- **Swap off.** A tmpfs is memory, and the kernel can write memory to swap, which is on a disk. Check
  with `swapon --show`; if it prints anything, run `sudo swapoff -a` and remove the swap line from
  `/etc/fstab`.
- **Core dumps off.** A core dump writes a process's memory, a credential in it included, to disk.
  - First disable Ubuntu's crash reporter, apport, where it is installed:
    `sudo systemctl disable --now apport.service`. At each start
    it sets `kernel.core_pattern` to its own pipe, after the files in `/etc/sysctl.d/` are applied. A
    package install that restarts it does the same, and it then writes crash reports to `/var/crash` on
    the boot disk.
  - Then set `kernel.core_pattern = |/bin/false` in a file whose name sorts last, such as
    `/etc/sysctl.d/99-no-core.conf` (a later file wins), and run `sudo sysctl --system`.
  - A hard `core` limit of `0` in `/etc/security/limits.conf` covers a dump to a file, not one to a
    pipe: the kernel ignores the limit for a pipe (core(5)). So the pattern is the setting that counts.
    Check it after the package installs, before signing in ([Starting a period](#starting-a-period)).
- **An encrypted persistent volume.** Format it with LUKS (`cryptsetup luksFormat`), and unlock it
  each period with a passphrase you type, never one stored on the host or the volume. The volume holds
  the main checkout, the worktrees, the progress notes and the message log, which outlive the machine,
  and may be snapshotted by the provider. A provider's own encryption at rest protects against a lost
  disk, not against the provider or a snapshot someone else can attach. If you rely on it instead,
  write down why.

The rules fabrikito writes guard against accidents, not against a seat that sets out to read a file its
OS user can read: see [Safety](safety.md). Report a vulnerability as [SECURITY.md](../SECURITY.md) says.
