#!/usr/bin/env bash
#
# A private environment for a live test: anything that starts tmux sessions or claude, such as a
# throwaway team run with fabrikito. It keeps the test off the tmux server you work in, which is
# where a real team runs (#66).
#
#   test/live-env.sh new                 make one; prints its folder (/tmp/sf-live.XXXXXX)
#   test/live-env.sh run <dir> <cmd...>  run cmd in it: TMUX_TMPDIR=<dir>/tmux, TEAM_STATE_DIR=<dir>/state
#                                        (both absolute), TEAM_VIEW=0, TEAM_ROLE=live-test; a seat's own names unset;
#                                        the tmux guard first on PATH, for <dir>; a run lock of its own
#   test/live-env.sh down <dir>          stop its tmux server and remove the folder
#
# For example:
#   d=$(test/live-env.sh new)
#   test/live-env.sh run "$d" ./fabrikito -c /path/to/throwaway.yaml up
#   test/live-env.sh run "$d" tmux ls
#   test/live-env.sh run "$d" ./fabrikito -c /path/to/throwaway.yaml down --yes
#   test/live-env.sh down "$d"
#
# Each call is checked on its own, so it works from a fresh shell each time (as a seat's tool calls
# are). run and down refuse a folder that new did not make, or whose tmux folder resolves to /tmp,
# where tmux keeps the default server. A command that sets its own TMUX, TMUX_TMPDIR, -L or -S is held
# by the tmux guard (test/guard/tmux, #307), which run puts first on PATH: a tmux call gets through only
# to a socket inside <dir>, and any other fails with a message that names it. The seats of a team started
# in <dir> are held too (#353): run names the guard's folder in TMUX_GUARD_DIR, and up then starts each
# seat's pane in a bash that reads no startup file, with the guard first on PATH, and puts it first again
# for the seat's program and its Bash tool. Outside its reach: a command that runs tmux by its full path
# or sets its own PATH; a shell a person starts by hand in a seat's pane, whose startup files build PATH
# again; and worktrees a throwaway team made on a volume (down --yes keeps them).
#
# run sets TEAM_ROLE=live-test, the driver label (#115): say run through it sends as [from live-test],
# whichever seat drives the test, and never as [from owner]. say refuses that label on the default
# tmux server. The private server inherits it from the up run under it, so say from a plain pane on
# that server (not a seat: up gives each seat its own TEAM_ROLE) also sends as [from live-test].
# That is expected, not a bug: to check the owner label from such a pane, run say with env -u TEAM_ROLE.
#
# run also gives the environment a run lock of its own (#348): FABRIKITO_RUN_LOCK, and the old name
# FACTORY_RUN_LOCK that a release from before the rename reads, and 0.4.0 when the new name is unset (#273;
# 0.5.0 does not, #911), so that such a release run inside the environment stays off the host's lock too. Both name <dir>/lock/run-exclusive.lock,
# whatever the caller had. A run-exclusive inside the environment (a throwaway seat's gate, say) then never
# takes a ticket in, or holds, the host's real lock, where it would wait behind the real team's runs.
# run-exclusive makes the lock/ folder, owner-only, in <dir>, which is the caller's alone; down removes it.
# Sessions on the environment's tmux server, a throwaway team's seats among them, have both variables too:
# the server takes them from the run that starts it.
#
# What run clears and what it passes on (#329). A seat's environment holds its identity, and the private
# server, with every session on it, takes its environment from the run that starts it. So a live test run
# from a seat would hand that seat's identity to the throwaway seats, and behave differently from the same
# test run from a terminal. run clears, before it sets its own names:
#   - every TEAM_* name (the seat's role, team file, launcher, state folder and repository: TEAM_ROLE,
#     TEAM_CONFIG, TEAM_SCRIPT, TEAM_STATE_DIR, TEAM_STATE_REAL, TEAM_GITHUB, TEAM_VIEW and any other), then
#     sets TEAM_STATE_DIR, TEAM_VIEW and TEAM_ROLE as above;
#   - every name that starts with CLAUDE: what Claude Code sets in its own process (CLAUDECODE, CLAUDE_PID,
#     CLAUDE_EFFORT, its session id, messaging socket and token), what up sets for one seat (CLAUDE_CODE_TMPDIR,
#     the auto memory switch), and any other CLAUDE_* setting. Passed on, as what a throwaway claude needs to
#     sign in and reach its service: CLAUDE_CODE_OAUTH_* (the user's claude.ai sign-in, which Claude Code's
#     docs name as the user's to set), CLAUDE_CONFIG_DIR (the folder that holds the sign-in and settings:
#     up hands it to a seat only when its own environment has it) and CLAUDE_CODE_USE_* (the provider);
#   - TMUX and TMUX_PANE (the seat's tmux server and pane), DISABLE_AUTOUPDATER (set by up for a seat), and a
#     run-exclusive holder's marker (FABRIKITO_RUN_EXCLUSIVE_HELD, FACTORY_RUN_EXCLUSIVE_HELD), which counts
#     while that pid lives, whoever carries it;
#   - what Claude Code's Bash tool sets beside its own names, only when run is called from Claude Code
#     (CLAUDECODE set): AI_AGENT, COREPACK_ENABLE_AUTO_PIN, NoDefaultCurrentDirectoryInExePath, and
#     GIT_EDITOR when it is `true`, as the tool sets it, so a user's own editor stays.
# The list follows up's own for a team started from a seat (tmux_call_fresh in fabrikito, #320), but goes
# further: up keeps the user's other CLAUDE_* settings, and run clears all but the three above, so a live
# test cannot come to rely on one a seat happens to carry. Everything else is passed on as the caller has
# it: PATH (where claude and the tools are, with the tmux guard put first), HOME (claude's settings and
# sign-in under ~/.claude), TMPDIR (where temp files go: a seat's own folder, when run from one), the
# locale, ANTHROPIC_* and every other name. Those, and the three CLAUDE names above, are what a live test
# needs from its caller (docs/testing.md, Live tests).
#
# Why the folder is checked and not just exported: tmux 3.7 uses $TMUX when it is set, and falls back to
# /tmp, silently, when TMUX_TMPDIR is empty or names a folder that does not exist. A typo then reaches
# the default server.
set -euo pipefail
# With CDPATH set, cd prints the folder it goes to, which would end up in the paths worked out below.
unset CDPATH

MARK=.live-env
die() { echo "live-env: $*" >&2; exit 1; }
usage() { sed -n '7,11p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }

# The folder this script is in holds the tmux guard, and goes into PATH (guard_on). PATH is a list
# separated by colons and nothing escapes one, so a colon in that folder's path would split it into two
# entries, the second one relative: the guard would not be first, and a live test would run without it and
# without a word. A checkout with such a path is refused here, whatever the command, before anything is made.
LE_DIR=$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || die "cannot find the folder this script is in"
case $LE_DIR in *:*) die "the path of this checkout holds a colon ($LE_DIR), so the tmux guard next to this script could not be first on PATH: run it from a checkout whose path has none" ;; esac

# Print environment $1's folder, resolved once and physically (cd -P: as the kernel and rm see it, so
# <link>/.. is the parent of where the link leads), or stop with the reason it is not a private one.
# Only that path is used from here on: its mark, its tmux/ and, in down, rm -rf. Below it nothing may
# be a link: tmux connects through links, and a linked tmux/, tmux-<uid> or socket could reach another
# server, the default one included.
env_dir() {
  local d=$1 r tmp
  [ -n "$d" ] && [ -d "$d" ] || die "$d does not exist (make one with: $0 new)"
  tmp=$(cd -P -- /tmp && pwd -P)
  r=$(cd -P -- "$d" && pwd -P) || die "$d cannot be resolved"
  # down removes the folder, so only one shaped like new's, holding its mark, is accepted
  case $r in "$tmp"/sf-live.??????) ;; *) die "$d was not made by $0 new" ;; esac
  [ -f "$r/$MARK" ] && [ ! -L "$r/$MARK" ] || die "$d was not made by $0 new"
  if [ -L "$r/tmux" ]; then
    [ "$(cd -P -- "$r/tmux" 2>/dev/null && pwd -P)" != "$tmp" ] || die "$r/tmux resolves to $tmp, where tmux keeps the default tmux server"
    die "$r/tmux is a link: refusing, as tmux would follow it to another server"
  fi
  [ -d "$r/tmux" ] || die "$r/tmux does not exist"
  [ -O "$r/tmux" ] || die "$r/tmux is not owned by you"
  own_socket_dir "$r/tmux" >/dev/null
  echo "$r"
}

# Print the socket folder tmux uses under tmux folder $1 (tmux-<uid>), or stop if it could lead
# elsewhere. The folder may not exist yet (no server started).
own_socket_dir() {
  local u=$1/tmux-$(id -u)
  if [ -L "$u" ]; then die "$u is a link: refusing, as tmux would follow it to another server"; fi
  if [ -e "$u" ]; then
    [ -d "$u" ] || die "$u is not a folder"
    [ -O "$u" ] || die "$u is not owned by you"
    [ ! -L "$u/default" ] || die "$u/default is a link: refusing, as tmux would follow it to another server"
  fi
  echo "$u"
}

# Put the tmux guard (test/guard/tmux, #307) first on PATH, for environment folder $1 and no other: from
# here on a tmux call gets through only to a socket inside that folder, whatever TMUX, TMUX_TMPDIR, -L
# or -S it comes with, and any other call fails with a message that names it. TMUX_GUARD_ROOTS is set, not
# added to: the folders of a guarded run around this one are not this environment's.
# Then it checks, as test/e2e.sh does, that the tmux a command finds here is the guard and nothing else.
# A function named tmux that the caller exported is one thing that is not: this shell (down's kill-server)
# and every bash script started from here would call it in the guard's place.
guard_on() {
  local g=$LE_DIR/guard
  [ -f "$g/tmux" ] && [ -x "$g/tmux" ] || die "the tmux guard is missing: $g/tmux"
  # TMUX_GUARD_DIR tells up where the guard is: with it, up starts each seat's pane in a bash that reads no
  # startup file, the guard first on its PATH, so the seat's tmux is the guard whatever the user's profile does (#353).
  export PATH=$g:$PATH TMUX_GUARD_ROOTS=$1 TMUX_GUARD_DIR=$g
  [ "$(command -v tmux)" = "$g/tmux" ] || die "tmux here is '$(command -v tmux)', not the guard $g/tmux (a function or an alias named tmux, or a PATH that does not start with the guard's folder): refusing to go on without the guard"
}

case ${1:-} in
  new)
    d=$(mktemp -d /tmp/sf-live.XXXXXX)
    mkdir "$d/tmux" "$d/state"
    chmod 700 "$d" "$d/tmux"
    echo "made by test/live-env.sh new; removed by test/live-env.sh down" > "$d/$MARK"
    echo "$d"
    ;;
  run)
    [ $# -ge 3 ] || usage
    d=$2; shift 2
    r=$(env_dir "$d")
    # Absolute, resolved folders: a relative one would point elsewhere once the command changes
    # directory, and tmux would then fall back to /tmp. A seat's own TEAM_CONFIG is dropped too, or
    # fabrikito without -c would name the seat's real team. That does not cover the launcher's other
    # fallback, teams/team.yaml next to it: fabrikito itself refuses up, down and migrate without -c
    # where TEAM_ROLE is set, as it is below. A seat's own role gives way to the driver label (see the top).
    s=$(cd -P -- "$r/state" && pwd -P) || die "$r/state does not exist"
    # A calling seat's own names, as the top says (#329).
    cc=${CLAUDECODE:-}
    for v in $(compgen -e); do
      case $v in
        CLAUDE_CODE_OAUTH_* | CLAUDE_CONFIG_DIR | CLAUDE_CODE_USE_*) ;;
        TEAM_* | CLAUDE* | TMUX | TMUX_PANE | DISABLE_AUTOUPDATER | FABRIKITO_RUN_EXCLUSIVE_HELD | FACTORY_RUN_EXCLUSIVE_HELD) unset "$v" ;;
        AI_AGENT | COREPACK_ENABLE_AUTO_PIN | NoDefaultCurrentDirectoryInExePath) [ -z "$cc" ] || unset "$v" ;;
        GIT_EDITOR) [ -z "$cc" ] || [ "$GIT_EDITOR" != true ] || unset GIT_EDITOR ;;
      esac
    done
    export TMUX_TMPDIR=$r/tmux TEAM_STATE_DIR=$s TEAM_VIEW=0 TEAM_ROLE=live-test
    # The environment's own run lock, under the new and the old name (see the top).
    export FABRIKITO_RUN_LOCK=$r/lock/run-exclusive.lock FACTORY_RUN_LOCK=$r/lock/run-exclusive.lock
    guard_on "$r"
    exec "$@"
    ;;
  down)
    [ $# -eq 2 ] || usage
    d=$2
    r=$(env_dir "$d")
    # Checked again right before the kill (own_socket_dir: a real folder of yours, no links), then -S
    # names that socket outright, so only this environment's own server can be reached.
    u=$(own_socket_dir "$r/tmux")
    # Through the guard too, for this folder: called from a guarded run (an e2e run), the guard on PATH
    # knows that run's folders only, and would refuse this environment's socket.
    guard_on "$r"
    if [ -S "$u/default" ]; then tmux -S "$u/default" kill-server 2>/dev/null || true; fi
    # A team with sessions.tmux_server: own (#320; the default since #323) runs on a server at <state>/tmux/server. Removing
    # the folder would leave that server running with its socket gone, out of every command's reach. So it is
    # stopped too, by -S, when its folder is a real folder of yours and the socket is no link.
    o=$r/state/tmux
    if [ -d "$o" ] && [ ! -L "$o" ] && [ -O "$o" ] && [ -S "$o/server" ] && [ ! -L "$o/server" ]; then
      tmux -S "$o/server" kill-server 2>/dev/null || true
    fi
    # The removal, tried again while something is left (#930). kill-server returns before what the server ran has
    # ended, and a program that writes as it ends can make a file in the folder while rm walks it: a team's memory
    # watcher (lib/resources.rb) writes its stop line to <state>/resources.log, opened with create, and when that
    # lands after rm has unlinked the log and before it removes state/, rm fails with "Directory not empty".
    # Neither watcher makes the folder again once it is gone, so the folder being gone is the end. At most 10 tries,
    # 0.2 seconds apart, and no wait after a try that leaves nothing; then down says what is left and fails.
    i=0
    while :; do
      out=$(rm -rf "$r" 2>&1) || true
      [ -e "$r" ] || [ -L "$r" ] || break
      i=$((i + 1))
      if [ "$i" -ge 10 ]; then
        [ -z "$out" ] || printf '%s\n' "$out" >&2
        echo "live-env: could not remove $r after $i tries. What is left (the first 20):" >&2
        find "$r" 2>/dev/null | sed -n '1,20p' >&2 || true
        exit 1
      fi
      sleep 0.2
    done
    ;;
  *) usage ;;
esac
