#!/usr/bin/env bash
# End-to-end test of fabrikito in isolation: a private tmux server, a throwaway git repo,
# and a stand-in `claude` compiled as a real binary named claude (the launcher's process check
# looks at the process name). Worktrees go to a scratch folder on a REAL mounted volume
# (TEST_VOLUME, required, e.g. /Volumes/MyDrive) so the mount check is exercised for real; the
# folder is removed at the end. Needs: tmux, ruby, a C compiler, git.
set -u
[ -n "${TEST_VOLUME:-}" ] || { echo "set TEST_VOLUME to a mounted volume that can be written to, e.g. /Volumes/MyDrive" >&2; exit 64; } # portable-ok: names macOS's mount folder as an example
# The three paths this run takes from outside: the volume, the temp folder and the checkout it is started
# from. Each is used in commands, the last two go into PATH, and all three are written into the scripts
# and the team file the run makes. A path with whitespace or a glob character is cut or expanded wherever
# a line uses it without quotes: a remove then takes another path, a cd enters another folder, and the git
# commands after it act on the repository around that one. A colon splits a path into two PATH entries,
# so the tmux guard is no longer first. A character a shell reads as syntax changes the scripts written.
# So such a path is refused here, before anything is made (test/e2e-entry.sh). The quotes below are the
# second line of defence, not the first: this is.
e2e_plain() { # e2e_plain <what the path is> <the path>
  case $2 in *[[:space:]]*|*[]:[*?\$\`\"\'\\\;\&\|\<\>\(\)]*)
    echo "$1 may not hold whitespace, a glob character (* ? [ ]), a colon or a character a shell reads as syntax (\$ \` \" ' \\ ; & | < > ( )): $2" >&2
    echo "this test uses that path in commands, in PATH and in the scripts it writes (see docs/testing.md): give it one without those characters" >&2
    exit 64 ;;
  esac; }
# And each must be absolute. A relative one is spelled by the folder the run happens to be in, which no
# check here reads: with TMPDIR=. the scratch folder's path would run through that folder's own, odd
# characters and all (tl on the change). The checkout's path is absolute as the shell gives it; it is
# read as given and by its real path, as TMPDIR is below, since test/live-env.sh goes by the real one.
e2e_abs() { case $2 in /*) ;; *) echo "$1 must be an absolute path, not $2: a relative one would mean another folder wherever a step of this test changes folder" >&2; exit 64 ;; esac; }
e2e_abs TEST_VOLUME "$TEST_VOLUME"
e2e_plain TEST_VOLUME "$TEST_VOLUME"
SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
e2e_plain "this checkout's path" "$SRC"
e2e_plain "this checkout's path, by its real path," "$(cd -P -- "$SRC" && pwd -P)"
S=$SRC/fabrikito
# The tmux guard (#307, below): without it this run makes nothing and starts nothing.
E2E_GUARD=$SRC/test/guard
[ -f "$E2E_GUARD/tmux" ] && [ -x "$E2E_GUARD/tmux" ] || { echo "test/guard/tmux is missing or cannot be run: without the tmux guard a tmux call of this run could reach a server that is not its own (see docs/testing.md)" >&2; exit 2; }
# The scratch folder. Cases in settings.sh and skills.sh check that a rule is written for a path both as
# configured ($T) and as its real path ($RT), so the two spellings must differ wherever TMPDIR is. They
# used to differ only by luck, through the /var and /tmp symlinks on macOS, and a TMPDIR on a volume has
# none (#249). So $T always runs through a link of its own, made here: <scratch>/l -> r. Both stay under
# TMPDIR and go when the scratch folder does. Remove $T_TOP, never $T: removing $T removes only the link.
# tmux's socket is $T/tmux/tmux-<uid>/default in either spelling, and tmux 3.7b on macOS refuses a path
# over 103 characters (File name too long, measured), which shows up as failures deep in the run. So a
# TMPDIR too long for it, in either of its own spellings, is refused here, before anything is made. The teams on
# a server of their own (test/e2e/ownserver.sh, #320) have shorter sockets, <state>/tmux/server under $T.
e2e_tmp=${TMPDIR:-/tmp}; e2e_tmp=${e2e_tmp%/}
e2e_abs TMPDIR "$e2e_tmp"
e2e_plain TMPDIR "$e2e_tmp"
e2e_sock=/team-e2e.XXXX/l/tmux/tmux-$(id -u)/default; e2e_max=$((103 - ${#e2e_sock}))
e2e_real=$(cd "$e2e_tmp" && pwd -P) || { echo "TMPDIR ($e2e_tmp) is not a folder this test can enter" >&2; exit 64; }
e2e_plain "TMPDIR, by its real path," "$e2e_real"
for e2e_p in "$e2e_tmp" "$e2e_real"; do
  [ ${#e2e_p} -le $e2e_max ] || { echo "TMPDIR is too long: $e2e_p has ${#e2e_p} characters and this test takes at most $e2e_max, because tmux's socket goes $e2e_sock below it (see docs/testing.md)" >&2; exit 64; }
done
# No git command of this run acts for a GIT_* variable it inherited (test/e2e-entry.sh). A run started
# from a git child process (a hook, a bisect or rebase step, an alias) inherits the variables that name
# that process's repository, and an absolute GIT_DIR wins over both cd and -C: every commit, push and
# worktree of the run would land there and not in its throwaway repositories. All of them go, GIT_DIR and
# whatever else git reads now or later. They go here, apart from the launcher's variables further down:
# the run's first git commands are in the lock step below (e2e_tree), and the second start, which
# run-exclusive hands this environment to, must not have them either.
for v in $(compgen -e); do case $v in GIT_*) unset "$v" ;; esac; done
# A run of part of the suite (#429): E2E_AREAS="<area> ..." runs only the areas named, and the areas
# they need, which the run adds itself and names. An area relies on what the areas before it leave: a
# helper one of them defines, a seat it left running, a file in $T, a role it added to team.yaml. So what
# each area needs is stated here, in this one list, as "<area>: <the areas it needs>", and the run adds
# those, and what they need in turn, in the order of AREAS (below). An area not in the list needs only the
# setup of this file. A new area states what it needs here; the run checks that every name in the list is
# an area and that each area comes after what it needs. Run alone with what it needs, each area gives the
# cases of a whole run (docs/testing.md says how that was checked, and how to check a new one).
# The names are read here, before the lock step, so a name that is no area is refused at once, not after a
# wait in the queue. Without E2E_AREAS, or with it empty, the run is the whole suite. A narrowed run says so
# in its RESULT line, with the areas it ran, so it cannot pass for a whole one: the merge gate runs the
# whole suite.
# The areas, in the order a whole run sources them (#70). Read here, before the lock step, by the lanes of E2E_JOBS
# (#146, below) as by E2E_NEEDS's checks.
AREAS="platform launch settings say say-sender guard worktrees tmpdir view delivery boxtext config skills warnings host drift gate hooks msgtag claude-copy prompts audit exclusive live ownserver watcher resources notify pause"
E2E_NEEDS="
settings: launch
say: launch
say-sender: settings say
guard: launch say-sender
worktrees: launch settings
tmpdir: settings say
view: launch
delivery: launch settings
boxtext: settings say delivery
config: launch settings
skills: settings delivery
warnings: settings
gate: settings worktrees warnings
hooks: settings say warnings gate
msgtag: launch settings
claude-copy: settings delivery gate
prompts: settings gate
exclusive: settings worktrees delivery warnings gate
live: settings delivery
ownserver: settings delivery
watcher: settings delivery ownserver
resources: settings delivery ownserver
notify: settings delivery
"
# e2e_need <area>: the areas it needs, as the list above says (none: nothing).
e2e_need() { printf '%s\n' "$E2E_NEEDS" | sed -n "s/^$1:[[:space:]]*//p"; }
# e2e_asked keeps the names, one space apart: E2E_AREAS itself is cleared below, with the run's other
# variables. Names are lower-case letters, digits and hyphens, as the area files are: anything else is
# refused before a name is split out, so no glob character reaches the loop. The letters are written out:
# in a UTF-8 locale such as en_US.UTF-8, bash 3.2's range a-z takes upper-case letters too. A name is then
# matched against the areas' names byte for byte, not by a test for its file, which a case-insensitive
# disk (macOS's default) finds for Say as for say.
e2e_asked=$(printf '%s' "${E2E_AREAS:-}" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//') e2e_set=
e2e_names() { (cd "$SRC/test/e2e" && LC_ALL=C ls *.sh | sed 's/\.sh$//' | grep -vx lib | tr '\n' ' ' | sed 's/ $//'); }
case $e2e_asked in *[!abcdefghijklmnopqrstuvwxyz0123456789\ -]*) echo "E2E_AREAS may hold only area names (lower-case letters, digits and hyphens) and spaces, not: $e2e_asked (the areas: $(e2e_names))" >&2; exit 64 ;; esac
if [ -n "$e2e_asked" ]; then
  e2e_all=" $(e2e_names) "
  for e2e_a in $e2e_asked; do
    case $e2e_all in *" $e2e_a "*) e2e_ok=1 ;; *) e2e_ok= ;; esac
    [ -n "$e2e_ok" ] || { echo "E2E_AREAS names $e2e_a, which is not an area of test/e2e.sh (an area is a file test/e2e/<area>.sh other than lib.sh: $(e2e_names))" >&2; exit 64; }
    case " $e2e_set " in *" $e2e_a "*) ;; *) e2e_set="$e2e_set $e2e_a" ;; esac
  done
  # What they need, and what that needs in turn, until nothing more is added.
  e2e_more=1
  while [ -n "$e2e_more" ]; do e2e_more=
    for e2e_a in $e2e_set; do for e2e_n in $(e2e_need "$e2e_a"); do
      case " $e2e_set " in *" $e2e_n "*) ;; *) e2e_set="$e2e_set $e2e_n"; e2e_more=1 ;; esac
    done; done
  done
fi
# E2E_JOBS=<n> (#146): the run in n lanes at once, for the whole suite or for what E2E_AREAS names. Unset, empty or 1
# is the run as it always was: one shell, every area in AREAS order. A lane is this file again, started with
# E2E_AREAS set to the areas the lane owns, so it adds what they need (E2E_NEEDS) as any narrowed run does, and with
# its own scratch folder, throwaway repository, tmux server, state folder and volume folder (named by its scratch
# folder and pid). The lanes run under the one run lock this start took, as one heavy run: each is started with
# E2E_NO_LOCK=1 and E2E_LANE, which says which lane it is (both cleared with the launcher's variables below).
# What the driver prints and counts, so a laned run reports the PASS lines a whole run does, each once:
# - each area's lines from the lane that owns it; an area a lane runs only because an owned one needs it is not
#   counted there (a FAIL in it is shown, marked, and makes that lane one failure more, below);
# - the lines before the first area and after the last (setup and closing checks, which every lane makes) from
#   the first lane, and a FAIL among them from any lane;
# - the scans a narrowed run adds (#760) from the first lane when the laned run is narrowed too, as one shell
#   would make them; in a whole laned run, never (its own live and exclusive areas make them), and a FAIL there
#   is shown, marked, and makes that lane one failure more.
# No failure a lane reports is dropped: a lane whose RESULT line counts more failures than the driver counted from
# it is one failure more, as is one that ends without a RESULT line (a crash, an abort, a kill), one that exits
# non-zero with none of its failures counted, and a name two lanes print (#163). The lanes are filled heaviest
# first, each area into the lane where it, with what it needs, makes the least; e2e_lane_seconds gives each
# area's weight: the seconds it took in one whole run of CI's macOS job (#936: run 52144695687, 2026-12-27; pause
# holds the closing checks too). It only balances the lanes: a stale or missing number costs speed,
# never a case, as every area of AREAS is given to a lane. A lane the split leaves with no area is not started:
# an empty E2E_AREAS would make it a whole run.
e2e_jobs=${E2E_JOBS:-1}
case $e2e_jobs in *[!0-9]* | 0*) echo "E2E_JOBS must be a whole number of 1 or more, not '$e2e_jobs'" >&2; exit 64 ;; esac
e2e_lane_seconds() {
  case $1 in
    platform) echo 35 ;; launch) echo 635 ;; settings) echo 730 ;; say) echo 535 ;; say-sender) echo 180 ;; guard) echo 25 ;;
    worktrees) echo 145 ;; tmpdir) echo 550 ;; view) echo 15 ;; delivery) echo 845 ;; boxtext) echo 475 ;; config) echo 1920 ;;
    skills) echo 65 ;; warnings) echo 685 ;; host) echo 80 ;; drift) echo 335 ;; gate) echo 25 ;; hooks) echo 60 ;;
    msgtag) echo 255 ;; claude-copy) echo 790 ;; prompts) echo 95 ;; audit) echo 5 ;; exclusive) echo 205 ;; live) echo 605 ;;
    ownserver) echo 1435 ;; watcher) echo 575 ;; resources) echo 120 ;; notify) echo 175 ;; pause) echo 1350 ;;
    *) echo 120 ;;
  esac
}
# e2e_with_needs <areas...>: those areas and every area they need, in turn.
e2e_with_needs() {
  local set=" $* " more=1 a n
  while [ -n "$more" ]; do more=
    for a in $set; do for n in $(e2e_need "$a"); do case $set in *" $n "*) ;; *) set="$set$n "; more=1 ;; esac; done; done
  done
  echo $set
}
e2e_cost() { local a c=0; for a in $(e2e_with_needs "$@"); do c=$((c + $(e2e_lane_seconds "$a"))); done; echo $c; }
# e2e_fold: one lane's log, as the driver prints and counts it (above). awk, with own (its areas), first (1 for the
# first lane), narrowed (1 when the laned run is), lane, and counts and names (files it writes: "<pass> <fail>
# <skip> <1 when a RESULT line ended it> <the fail= of that line>", and the names it counted, one per line).
# The RESULT line taken is the last, and only when no area, end-of-areas or section line follows it: one a case
# echoes from a nested run, with the lane's own cases going on after it, is not the lane's end.
e2e_fold='
BEGIN { sec = "pre"; n = split(own, o, " "); for (i = 1; i <= n; i++) mine[o[i]] = 1 }
/^(=== area |=== end of areas|--- )/ { hdr = NR }
/^=== area / { a = $3; sec = (a in mine) ? "own" : "need"; if (sec == "own") print; next }
/^=== end of areas/ { sec = "post"; next }
/^--- the text of test\/e2e.sh and every area file \(a narrowed run\)$/ { sec = "scan"; if (first == 1 && narrowed == 1) print; next }
sec == "scan" && /^--- / { sec = "post" }
/^RESULT pass=[0-9]* fail=[0-9]*/ { rnr = NR; rline = $0; next }
{ k = ""; if ($0 ~ /^PASS /) k = "p"; else if ($0 ~ /^FAIL /) k = "f"; else if ($0 ~ /^skip: /) k = "s" }
function count() { if (k == "p") P++; else if (k == "f") F++; else if (k == "s") S++
  if (k == "p" || k == "f") print substr($0, 6) > names }
sec == "own" { print; count(); next }
sec == "need" { if (k == "f") print "  (lane " lane ", " a " run as needed: not counted here) " $0; next }
sec == "scan" && first == 1 && narrowed == 1 { print; count(); next }
sec == "scan" { if (k == "f") print "  (lane " lane ", the scans of a narrowed run: not counted here) " $0; next }
first == 1 { print; count(); next }
k == "f" { print; count() }
END { res = (rnr > 0 && rnr > hdr); lf = res ? rline : ""; sub(/.* fail=/, "", lf); sub(/[^0-9].*/, "", lf)
  print P + 0, F + 0, S + 0, res + 0, lf + 0 > counts }'
e2e_drive() {
  local run= nl i j a w best bc c d t0=$SECONDS p=0 f=0 s=0 rc cnt x lp lf ls lres llf note= nar=0 ns=0 stop=0 halted=
  local -a own=() pid=() halt=()
  for a in $AREAS; do case " ${e2e_set:-$AREAS} " in *" $a "*) run="$run $a" ;; esac; done
  nl=$(echo $run | wc -w | tr -d ' '); [ "$nl" -le "$e2e_jobs" ] || nl=$e2e_jobs
  for ((i = 0; i < nl; i++)); do own[i]=; done
  for a in $(for a in $run; do echo "$(e2e_lane_seconds "$a") $a"; done | LC_ALL=C sort -k1,1nr -k2,2 | cut -d' ' -f2); do
    best=0; bc=
    for ((i = 0; i < nl; i++)); do c=$(e2e_cost ${own[i]} "$a"); if [ -z "$bc" ] || [ "$c" -lt "$bc" ]; then best=$i; bc=$c; fi; done
    own[best]="${own[best]} $a"
  done
  # Each lane runs its areas in AREAS order, whatever order they were given in.
  for ((i = 0; i < nl; i++)); do x=; for a in $AREAS; do case " ${own[i]} " in *" $a "*) x="$x $a" ;; esac; done; own[i]=${x# }; done
  # A lane left with no area is not started: an empty E2E_AREAS is the whole suite. The others close up.
  j=0; for ((i = 0; i < nl; i++)); do [ -n "${own[i]}" ] || continue; own[j]=${own[i]}; j=$((j + 1)); done; nl=$j
  [ "$run" = " $AREAS" ] || { nar=1; note="; narrowed by E2E_AREAS: ran only$run"; }
  d=$(mktemp -d "$e2e_tmp/team-e2e-lanes.XXXX") || { echo "cannot make a folder for the lanes' logs under $e2e_tmp" >&2; exit 2; }
  # A stop of the driver (TERM, as CI's time limit sends, INT or HUP) sends TERM to every lane still running, found
  # by the shell's own record of its jobs (jobs -pr): the saved pid of a lane that has ended may be another
  # process's by then. Each lane's exit trap then removes what it made, as a TERM to a run in one shell does; the
  # processes a lane's cases started in the background are not the driver's to stop. CI's timeout(1) signals the
  # run's whole process group, so there they get the TERM too. (A process group per lane would let the driver stop
  # them, but timeout's KILL, two minutes later, would then no longer reach the lanes.) The driver then still shows
  # each lane's lines, and where each lane it stopped was, so a run cut off by a time limit says how far it got
  # (#936), and ends with no RESULT line. halted holds the pids of the lanes it stopped, one space apart.
  e2e_running() { case " $(jobs -pr | tr '\n' ' ') " in *" $1 "*) return 0 ;; esac; return 1; }
  trap 'stop=1; trap "" TERM INT HUP; halted=" $(jobs -pr | tr "\n" " ")"; for j in $halted; do kill "$j" 2>/dev/null; done' TERM INT HUP
  echo "test/e2e.sh: a laned run (E2E_JOBS=$e2e_jobs): $nl lanes at once, under this run's lock"
  for ((i = 0; i < nl; i++)); do
    [ "$stop" = 0 ] || break
    x=; for a in $(e2e_with_needs ${own[i]}); do case " ${own[i]} " in *" $a "*) ;; *) x="$x $a" ;; esac; done
    echo "  lane $((i + 1)) owns: ${own[i]}${x:+ (and runs, as needed:$x)}"
    : > "$d/$i.names"
    # Started in the background, a lane would inherit INT and QUIT ignored, as a non-interactive shell starts every
    # background job, and could not take them back (a signal ignored at a shell's start cannot be reset there): a case
    # that sends INT to a process it starts then finds it ignored (hooks.sh, #303). perl puts both back to their
    # defaults, by its full path, before the lane starts, and TERM and HUP too: a stop that lands while this loop
    # runs leaves them ignored in the driver, and a lane must still answer them.
    [ "$stop" = 0 ] || break
    E2E_LANE="$((i + 1)) of $nl" E2E_NO_LOCK=1 E2E_AREAS="${own[i]}" env -u E2E_JOBS /usr/bin/perl -e '$SIG{INT} = $SIG{QUIT} = $SIG{TERM} = $SIG{HUP} = "DEFAULT"; exec @ARGV or exit 127' "$BASH" "$SRC/test/e2e.sh" > "$d/$i.log" 2>&1 < /dev/null &
    pid[i]=$!; ns=$((i + 1))
  done
  # A lane started after the trap ran, in the moment between the check above and its start, is stopped here.
  if [ "$stop" = 1 ]; then for j in $(jobs -pr); do kill "$j" 2>/dev/null; halted="$halted $j"; done; fi
  : > "$d/names"
  for ((i = 0; i < ns; i++)); do
    rc=0; wait "${pid[i]}" || rc=$?
    # A stop ends that wait early, with the lane still going until the trap's TERM ends it: wait while the shell
    # lists it as running, then take its own status, which the shell keeps once it has reaped it.
    if [ "$stop" = 1 ]; then
      while e2e_running "${pid[i]}"; do wait "${pid[i]}" 2>/dev/null; done
      rc=0; wait "${pid[i]}" 2>/dev/null || rc=$?
    fi
    # Stopped: no RESULT line, and running when the trap ran or ended by a signal (a TERM to the whole group, as
    # timeout sends, can end a lane before the trap lists it). A lane that crashed before the stop is not.
    x=0; if [ "$stop" = 1 ] && ! grep -q '^RESULT pass=' "$d/$i.log"; then case "$halted " in *" ${pid[i]} "*) x=1 ;; *) [ "$rc" -le 128 ] || x=1 ;; esac; fi; halt[i]=$x
    if [ "${halt[i]}" = 1 ]; then
      x=$(grep '^=== area ' "$d/$i.log" | tail -n 1); x=${x#=== area }; x=${x%% *}
      echo "=== lane $((i + 1)) of $nl (owns: ${own[i]}; stopped in area ${x:-none yet})"
    else
      echo "=== lane $((i + 1)) of $nl (owns: ${own[i]}; exit $rc)"
    fi
    awk -v own="${own[i]}" -v first=$([ "$i" = 0 ] && echo 1 || echo 0) -v narrowed=$nar -v lane=$((i + 1)) -v counts="$d/$i.counts" -v names="$d/$i.names" "$e2e_fold" "$d/$i.log"
    # A TERM to the whole group can end awk before it writes the counts: nothing is then read for this lane.
    lp=0 lf=0 ls=0 lres=0 llf=0; read -r lp lf ls lres llf < "$d/$i.counts" 2>/dev/null || true
    p=$((p + lp)); f=$((f + lf)); s=$((s + ls)); cat "$d/$i.names" >> "$d/names"
    if [ "$lres" != 1 ] && [ "${halt[i]}" = 1 ]; then
      echo "  the last lines of lane $((i + 1)):"; tail -n 15 "$d/$i.log" | sed 's/^/  | /'
    elif [ "$lres" != 1 ]; then
      echo "  the last lines of lane $((i + 1)):"; tail -n 15 "$d/$i.log" | sed 's/^/  | /'
      echo "FAIL lane $((i + 1)) (owns: ${own[i]}) ended without a RESULT line (exit $rc): not every case ran"; f=$((f + 1))
    elif [ "$llf" -gt "$lf" ]; then
      echo "FAIL lane $((i + 1)) (owns: ${own[i]}) counts fail=$llf in its RESULT line, $((llf - lf)) of them in what this run does not count from it (an area it ran as needed, or the scans of a narrowed run, marked above)"; f=$((f + 1))
    elif [ "$rc" != 0 ] && [ "$lf" = 0 ]; then
      echo "FAIL lane $((i + 1)) (owns: ${own[i]}) exited $rc with none of its failures counted (its RESULT line says fail=$llf)"; f=$((f + 1))
    fi
  done
  trap - TERM INT HUP
  if [ "$stop" = 1 ]; then
    rm -rf "$d"
    echo "ABORTED: the laned run was stopped (its lanes were stopped too) after $((SECONDS - t0))s: pass=$p fail=$f skip=$s in the lines above" >&2
    return 143
  fi
  x=$(LC_ALL=C sort "$d/names" | LC_ALL=C uniq -d)
  if [ -n "$x" ]; then
    printf '%s\n' "$x" | sed 's/^/FAIL two or more lanes print this name (give each its own, or a PASS-line diff cannot tell them apart): /'
    f=$((f + $(printf '%s\n' "$x" | wc -l)))
  fi
  rm -rf "$d"
  echo "test/e2e.sh: the laned run took $((SECONDS - t0))s"
  echo "RESULT pass=$p fail=$f$([ "$s" -gt 0 ] && echo " skip=$s") (E2E_JOBS=$e2e_jobs: $nl lanes$note)"
  [ "$f" -eq 0 ] && [ "$p" -gt 0 ]
}
# One heavy run at a time on the host (#309): the run starts itself again under fabrikito run-exclusive,
# whoever started it and from wherever, so two runs never overlap and nobody has to remember the lock. It
# waits its turn there, and run-exclusive says who holds the lock. Started under run-exclusive already,
# the call below is a nested one, which runs at once instead of waiting for itself.
# The step comes after the refusals above (a run that would be refused must not wait in the queue first)
# and before anything is made or cleared: the clearing below removes the lock's variables and gives the
# run a lock of its own, which is what keeps its run-exclusive cases off the real lock (#214). Arguments
# and the environment go to the second start as they are, so a run of part of the cases is covered too.
# The second start knows itself by E2E_LOCK_PID, the pid of the first start. run-exclusive keeps that pid
# (the first start execs it), so it is this shell's parent, or this shell itself when the call was nested
# (run-exclusive then execs the command). The variable alone is never trusted: left in an environment by
# anything else it names some other process, and the run takes the lock again. It is cleared below with
# the launcher's variables, so nothing the run starts has it.
# E2E_NO_LOCK=1 skips the step (docs/testing.md says when that is right), and only 1 does: any other
# value takes the lock, as the docs say (sec2 on #356). The stand-in runs inside test/e2e-exit-trap.sh
# set it: their tree's fabrikito is a stand-in, and they take a few seconds.
# The second start reads this file, and the tree, again after its wait, so what runs is the tree as it is
# then. A seat that moved its worktree to the next task while its run queued would get a result for
# another commit than the one it names (sec2 on #356). So the first start hands on what the tree was
# (E2E_LOCK_TREE, from e2e_tree), and the second stops, before anything is made, when that has changed.
# Not seen: more edits to a file that was already changed when the run queued, as its status line stays
# the same. docs/testing.md says to queue a run that will wait from an export of the commit.
# e2e_tree prints "<HEAD> <a digest of git status>", or nothing where there is nothing to hold the run
# to: $SRC is not itself the top of a git checkout (a stub tree or an export inside some other repository
# must not be judged by that repository's state), there is no commit yet, or git is missing or fails.
# Nothing recorded, or nothing to compare with after the wait, means no check, never a new failure.
e2e_tree() {
  local top head st
  top=$(GIT_OPTIONAL_LOCKS=0 git -C "$SRC" rev-parse --show-toplevel 2>/dev/null) && [ -n "$top" ] || return 0
  [ "$(cd "$top" 2>/dev/null && pwd -P)" = "$(cd "$SRC" && pwd -P)" ] || return 0
  head=$(git -C "$SRC" rev-parse --verify -q HEAD 2>/dev/null) && [ -n "$head" ] || return 0
  # GIT_OPTIONAL_LOCKS=0: reading the status must not rewrite the index of a tree someone works in.
  st=$(GIT_OPTIONAL_LOCKS=0 git -C "$SRC" status --porcelain 2>/dev/null) || return 0
  st=$(printf '%s' "$st" | git hash-object --stdin 2>/dev/null) && [ -n "$st" ] || return 0
  echo "$head $st"
}
if [ "${E2E_NO_LOCK:-}" != 1 ]; then
  case ${E2E_LOCK_PID:-} in
    "$PPID" | "$$")
      e2e_now=$(e2e_tree)
      if [ -n "${E2E_LOCK_TREE:-}" ] && [ -n "$e2e_now" ] && [ "$e2e_now" != "$E2E_LOCK_TREE" ]; then
        if [ "${e2e_now%% *}" = "${E2E_LOCK_TREE%% *}" ]; then e2e_what="its changed or new files are no longer the same"; else e2e_what="it is now at ${e2e_now%% *}"; fi
        echo "test/e2e.sh: the tree changed while this run waited for the lock: it was queued at commit ${E2E_LOCK_TREE%% *}, and $e2e_what. Nothing was run, as the result would be for another tree than the one queued. Start the run again; to keep working while a run waits, queue it from an export or a separate worktree of the commit (docs/testing.md)." >&2
        exit 64
      fi
      # Said in the log, so a run's log shows it held the host's lock (#380: the Linux CI job runs with it).
      # A lock under the home folder is shown from ~, so the line names no account when quoted in public.
      # Only run-exclusive sets the variable, so the line is printed only when it holds the lock for this run.
      e2e_held=${FABRIKITO_RUN_EXCLUSIVE_HELD:-}; e2e_held=${e2e_held%:*}
      case $e2e_held in "$HOME"/*) e2e_held="~${e2e_held#"$HOME"}" ;; esac
      if [ -n "$e2e_held" ]; then echo "test/e2e.sh: running under the host's run lock ($e2e_held)"; fi ;;
    *) E2E_LOCK_PID=$$ E2E_LOCK_TREE=$(e2e_tree) exec "$S" run-exclusive -- "$BASH" "$SRC/test/e2e.sh" ${1+"$@"} ;;
  esac
else
  if [ -n "${E2E_LANE:-}" ]; then echo "test/e2e.sh: lane $E2E_LANE of a laned run (E2E_JOBS), under that run's lock"
  else echo "test/e2e.sh: running without the host's run lock (E2E_NO_LOCK=1)"; fi
fi
# A laned run's driver (#146, above) makes nothing of its own here: its lanes do, each in full.
if [ "$e2e_jobs" -gt 1 ] && [ -z "${E2E_LANE:-}" ]; then e2e_drive; exit $?; fi
T_TOP=$(mktemp -d "$e2e_tmp/team-e2e.XXXX") || { echo "cannot make a scratch folder under $e2e_tmp" >&2; exit 2; }
mkdir "$T_TOP/r" && ln -s r "$T_TOP/l" && T=$(cd "$T_TOP/l" && pwd) || { echo "cannot make the scratch link under $T_TOP" >&2; exit 2; }
T_TOP=${T%/l}
# From here on git looks for a repository no higher than the scratch folder. The areas make more
# repositories in it, some in a chain whose next line runs whether or not the repository was made: a git
# command there finds nothing then, and not a repository that TMPDIR happens to be inside. The real path,
# because that is what git compares. It also goes into the check of the first repository's git folder below.
e2e_top_real=$(cd -P -- "$T_TOP" && pwd -P) && [ -n "$e2e_top_real" ] || { echo "cannot tell the real path of the scratch folder $T_TOP" >&2; rm -rf "$T_TOP"; exit 2; }
export GIT_CEILING_DIRECTORIES=$e2e_top_real
# From here on git also reads a config of the run's own and none of the host's (#395): the file below as
# its global config, and no system config. Its identity is fixed, so the run commits on a host or runner
# with no git identity, and no global or system setting (a signing rule, a hook path, a default branch)
# changes what the cases see. Both variables are set here, after the loop above that clears every GIT_*
# name the run inherited, and never taken from the caller: test/e2e-entry.sh accepts them on a git call
# only as this pair. The lock step's reads of $SRC, above, still run under the host's config: that is the
# user's own checkout, which may need it (safe.directory on a volume with other owners).
printf '[user]\n\tname = fabrikito e2e\n\temail = e2e@example.invalid\n' > "$T_TOP/gitconfig" \
  || { echo "cannot write the run's git config in $T_TOP" >&2; rm -rf "$T_TOP"; exit 2; }
export GIT_CONFIG_GLOBAL=$e2e_top_real/gitconfig GIT_CONFIG_NOSYSTEM=1
# $T/tmux is the folder TMUX_TMPDIR names below. A run that could not make it would export a name for
# nothing, the state in which tmux takes /tmp (#307), so it stops here, before its first tmux call.
mkdir -p "$T/bin" "$T/tmux" "$T/local" || { echo "cannot make $T/bin, $T/tmux and $T/local" >&2; rm -rf "$T_TOP"; exit 2; }
# The run's name: its scratch folder's, which mktemp made unique under TMPDIR. The history check below looks
# for it. The run's folder on the test volume, and every other folder or file an area makes outside $T, is named
# e2e_vname: that name and the pid (#701). Neither alone is enough on a volume that runs share: two runs in
# separate pid namespaces (containers) can have the same pid, and seats each have their own TMPDIR, so two
# runs can draw the same 4 characters, which a case-insensitive volume also matches in another case (sec on
# #712). On one host the pid tells them apart; across hosts or containers both would have to match.
e2e_name=${T_TOP##*/}
e2e_vname=$e2e_name-$$ # pid-name-ok: with the scratch folder's name, as said above
ROOT="Projects/_teamtest-$e2e_vname"; VOL=${TEST_VOLUME:-}
# Start from a clean environment. Run from a seat, this shell inherits what the seat's launcher
# and claude set there (DISABLE_AUTOUPDATER, TEAM_*, CLAUDE* including CLAUDE_CONFIG_DIR, TMUX*), and the test's tmux server
# and everything it starts would inherit it in turn: the leak check on DISABLE_AUTOUPDATER below
# would fail only when run from a seat, and a stand-in seat could reach the real seat's tmux or
# messaging socket (#75). This is the one list of what is cleared; add any new launcher variable here.
# It runs before anything below exports a TEAM_* variable (TEAM_VIEW=0), or it would clear it.
# FABRIKITO_* and the old FACTORY_* (#273): run under run-exclusive (#214), the run inherits its lock's variables; nothing in it may
# take or skip the real lock, so the run has a lock of its own in $T. It is named under the old variable too,
# which no lib since 0.5.0 reads (#911): these tests may still be run on a lib from before the rename (a red
# run), which reads only the old name and would otherwise fall back to the real lock and wait there behind the
# run it is part of (it happened).
# E2E_LOCK_PID, E2E_LOCK_TREE and E2E_NO_LOCK (#309, above): a test/e2e.sh that a case starts must not skip
# its lock step because this run did, nor be held to this run's tree. Nor run part of its cases because this
# run does (E2E_AREAS, #429: read above, before the lock step), nor run in lanes or as one (E2E_JOBS and E2E_LANE, #146). (GIT_* is not in this list: it was
# cleared before the lock step.)
for v in $(compgen -e); do case $v in DISABLE_AUTOUPDATER|TEAM_*|CLAUDE*|TMUX*|FABRIKITO_*|FACTORY_*|E2E_LOCK_PID|E2E_LOCK_TREE|E2E_NO_LOCK|E2E_AREAS|E2E_JOBS|E2E_LANE) unset "$v" ;; esac; done
export TMUX_TMPDIR=$T/tmux TEAM_STATE_DIR=$T/state FABRIKITO_RUN_LOCK=$T/rx-lock/run-exclusive.lock FACTORY_RUN_LOCK=$T/rx-lock/run-exclusive.lock
# Nothing the run starts writes into the user's home (#400). The shells it starts keep their history in its
# own folder: the seats' login shells (the user's own shell), the panes a case starts with bash -i, and any
# other. HISTFILE names the file for bash, and for zsh where no system file names one. ZDOTDIR is the folder
# zsh reads its startup files from: an empty one of the run's, so the user's .zshrc does not run in a pane
# (nor write its completion cache in the home), and macOS's /etc/zshrc puts zsh's history there.
mkdir -p "$T/home/zdot" || { echo "cannot make $T/home/zdot" >&2; rm -rf "$T_TOP"; exit 2; }
export HISTFILE=$T/home/sh_history ZDOTDIR=$T/home/zdot
# A login bash still reads the user's .bash_profile (or .bash_login or .profile) from the home, and a
# HISTFILE set there wins over the run's: that shell then saves into the home, and the run fails. The
# failure says so, and what to change.
e2e_hist_hint='If your shell profile sets HISTFILE (for bash: .bash_profile, .bash_login or .profile, or a .bashrc one of them reads), it overrides the run'"'"'s, and a login shell of the run saves its history there: set it only when it is unset, for example HISTFILE=${HISTFILE:-$HOME/.bash_history}.'
# The home as the run found it, before the run starts a shell: for each shell history file, how many of its
# lines name the run (the scratch folder's name, which every path of the run holds), and the file's size and
# checksum; and the home's entries. Compared at the end (--- the user's home), once every shell of the run is
# stopped. Seats and terminals write the same files all the while, so a line naming the run is what tells
# the run's writes from theirs.
e2e_hist=".bash_history .zsh_history .sh_history .history"
e2e_home_hist() { local f; for f in $e2e_hist; do if [ -f "$HOME/$f" ]; then printf '%s %s %s\n' "$f" "$(grep -c -a -F -- "$e2e_name" "$HOME/$f")" "$(cksum < "$HOME/$f")"; else printf '%s absent\n' "$f"; fi; done; }
e2e_home0=$(e2e_home_hist); e2e_names0=$(ls -A "$HOME" 2>/dev/null | LC_ALL=C sort); : > "$T/home/start"
# The user's iTerm2 DynamicProfiles folder (#427). view writes a team's profile there, and iTerm2 loads what
# the folder holds, so a case that wrote into it would change the terminal of whoever runs this. The home check
# above leaves Library out, so the folder has a check of its own: the names and checksums of its entries as the
# run found them, compared at the end (--- the user's home). The cases that write a profile name a throwaway
# folder, or a throwaway home.
# e2e_dir_sums <folder>: one line for each entry (its kind, its name, and a file's checksum or a link's
# target), or "absent".
e2e_dir_sums() {
  local n
  [ -d "$1" ] || { echo absent; return 0; }
  ls -A "$1" 2>/dev/null | LC_ALL=C sort | while IFS= read -r n; do
    if [ -L "$1/$n" ]; then printf 'link %s -> %s\n' "$n" "$(readlink "$1/$n")"
    elif [ -f "$1/$n" ]; then printf 'file %s %s\n' "$n" "$(cksum < "$1/$n")"
    elif [ -d "$1/$n" ]; then printf 'folder %s\n' "$n"
    else printf 'other %s\n' "$n"
    fi
  done
}
e2e_ipd="$HOME/Library/Application Support/iTerm2/DynamicProfiles" # portable-ok: the user's own iTerm2 folder, which the run reads and never writes (#427)
e2e_ipd0=$(e2e_dir_sums "$e2e_ipd")
# The tree under test, as the run found it (#701): whether it had a .state. Two runs from one checkout share that
# tree, and a seat's checkout may be the tree, so no case writes into it; compared at the end (--- the tree under test).
if [ -e "$SRC/.state" ] || [ -L "$SRC/.state" ]; then e2e_src_state0=yes; else e2e_src_state0=no; fi
# No run may drive iTerm (#93). A stand-in osascript first on PATH records every call and does
# nothing, and the run fails at the end if it was called: `up` opens a real iTerm window unless told
# not to, every run left its windows on the user's screen, and enough of them used up every pty on
# the machine, so tmux could no longer start the test's own seats. The view is off for the whole run
# (TEAM_VIEW=0), and every up says --no-view too, so dropping either one still opens no window.
printf '#!/bin/sh\necho "osascript $*" >> %s/osascript.log\nexit 1\n' "$T" > "$T/bin/osascript"; chmod +x "$T/bin/osascript" # portable-ok: the stand-in osascript that keeps every run off iTerm (#93), and its check
# No tmux call of this run may reach a server that is not the run's own (#307). TMUX_TMPDIR above is
# configuration, not a boundary: tmux follows TMUX when it is set, and falls back to /tmp, the user's own
# server, when TMUX_TMPDIR is empty or names a folder that is not there. So the tmux first on PATH, for
# this shell, every area and the launcher under test, is the guard, test/guard/tmux: it passes a call on
# only to a socket inside this run's scratch folder, by -S, and fails any other with a message that names
# it. A stand-in seat does not get it from this PATH alone: a pane's login shell builds PATH again, with
# the system's folders first and whatever the user's startup files add. So the run says where its guard is,
# TMUX_GUARD_DIR below, and up, when the tmux it finds is that file and TMUX_GUARD_ROOTS is set, starts each
# seat's pane in a bash that reads no startup file, with the guard first on PATH, and has the seat's launch
# script put it first again (#353). Every seat of this run starts that way but the ones the launch area
# starts with TMUX_GUARD_DIR unset or naming something else, which start in the login shell as a normally
# started team's do. The stand-in claude also puts the guard first on its own PATH
# when it starts (see where it is compiled, below). It is in the tree and not
# in $T/bin on purpose: once the scratch folder is removed, a tmux in it is gone and the next on PATH is
# the real one, which is where a job this run left behind would land. With the folder gone the guard
# refuses everything. An area that puts its own stand-in tmux first builds it on `command -v tmux`, which
# is the guard, so its calls come through here too. A call that goes to another server on purpose (the
# second server of say-sender.sh) says so where it is made: test/live-env.sh run, or TMUX_GUARD_ROOTS.
# The refusals are recorded, and the run fails at the end if there is one that no case asked for.
e2e_tmux=$(command -v tmux)
if [ -n "$e2e_tmux" ] && [ ! "$e2e_tmux" -ef "$E2E_GUARD/tmux" ]; then export TMUX_GUARD_REAL=$e2e_tmux; fi
export PATH=$E2E_GUARD:$T/bin:$PATH TEAM_VIEW=0 TMUX_GUARD_ROOTS=$T_TOP TMUX_GUARD_LOG=$T/tmux-guard.log TMUX_GUARD_DIR=$E2E_GUARD
[ "$(command -v tmux)" = "$E2E_GUARD/tmux" ] || { echo "tmux on PATH is $(command -v tmux), not the guard $E2E_GUARD/tmux: refusing to run" >&2; rm -rf "$T_TOP"; exit 2; }
# The run's own tmux server, named by its socket (#306). The exit trap and the cleanup at the end stop it
# with e2e_stop_server and nothing else: never a bare `tmux kill-server`, which finds its server through
# TMUX_TMPDIR, and tmux falls back to /tmp, silently, when that folder does not exist. That is the default
# server, where a real team runs, and the folder is one this run removes. -S names the socket outright, so
# no other server can be reached, and a socket that is not there is skipped. Nothing on the way to it may
# be a link either, as tmux connects through links (test/live-env.sh down checks the same).
E2E_SOCK=$T/tmux/tmux-$(id -u)/default
e2e_own_server() { [ -S "$E2E_SOCK" ] && [ ! -L "$E2E_SOCK" ] && [ ! -L "${E2E_SOCK%/*}" ] && [ ! -L "$T/tmux" ]; }
e2e_stop_server() { e2e_own_server && tmux -S "$E2E_SOCK" kill-server 2>/dev/null; }
# Every other tmux server the run started on a socket under the scratch folder: the servers of the teams an area
# started on a server of their own (sessions.tmux_server: own, #320: <state>/tmux/server), and those the live
# area starts on sockets of its own (#345: $T/skf/tmux-<uid>/default, $T/tmux/sw-a/s and others). Each socket
# under the scratch folder is stopped the same way, by -S, skipping one whose socket or folder is a link, and
# before the folder is removed: else such a server, with its seats, would run on with its socket gone. The run's
# own server is stopped by e2e_stop_server, and skipped here. A green run leaves none (ownserver.sh and live.sh
# check that); a failed or stopped one may. find follows no link but $T itself (-H), so each socket is spelled as
# the run spells it, and only the scratch folder's own tree is searched, and every socket in it is the run's (the guard, TMUX_GUARD_ROOTS, takes the same folder). No area
# keeps a socket of another kind open there, which a tmux client could wait on.
e2e_stop_own_servers() {
  local s
  while IFS= read -r s; do
    { [ "$s" = "$E2E_SOCK" ] || [ "$s" -ef "$E2E_SOCK" ]; } && continue
    [ -S "$s" ] && [ ! -L "$s" ] && [ ! -L "${s%/*}" ] && tmux -S "$s" kill-server 2>/dev/null
  done < <(find -H "$T" -type s 2>/dev/null)
}
# The watchers this run's ups started (#324, lib/server_watch.rb): one per state folder, holding the lock
# <state>/watch/watcher.lock with its pid in it. Each ends by itself within a second of its server, so after
# the servers are stopped none should run. e2e_watchers lists "<pid> <folder>" for each lock still held under
# the scratch folder (find does not follow links), every one of them, so the check at the end counts each lock
# still held; e2e_stop_watchers sends TERM to each by that exact pid, never by a pattern, and only once
# e2e_watcher_is says the pid is still that folder's watcher: a new one writes its pid a moment after it takes
# the lock, and in that moment the lock holds the last one's (tl on #324, sec on #632).
e2e_watchers() {
  local l d p
  while IFS= read -r l; do
    d=${l%/watcher.lock}
    p=$(ruby "$SRC/lib/server_watch.rb" running "$d" 2>/dev/null) || continue
    case $p in '' | *[!0-9]*) continue ;; esac
    [ "$p" -gt 1 ] && [ "$p" != $$ ] && echo "$p $d"
  done < <(find "$T_TOP" -path "*/watch/watcher.lock" -type f 2>/dev/null)
}
# e2e_watcher_is <pid> <folder>: true when that pid runs "server_watch.rb run <the folder>". The two folders are
# compared by real path, not by spelling: find spells a folder by the scratch folder itself, a watcher by the
# folder its up was given, which is reached through the scratch link, or has a trailing or doubled slash
# (tl and sec on #632).
e2e_watcher_is() {
  local a r1 r2
  a=$(ps -o args= -p "$1" 2>/dev/null) || return 1
  case $a in *"/server_watch.rb run "*) a=${a##*/server_watch.rb run } ;; *) return 1 ;; esac
  r1=$(cd -P -- "$a" 2>/dev/null && pwd) && r2=$(cd -P -- "$2" 2>/dev/null && pwd) && [ -n "$r1" ] && [ "$r1" = "$r2" ]
}
e2e_stop_watchers() { local p d; while read -r p d; do e2e_watcher_is "$p" "$d" && kill -TERM "$p" 2>/dev/null; done < <(e2e_watchers); }
# True only in the shell that started the run. $$ is that shell's pid in every child too, and
# BASH_SUBSHELL is still 0 in the child that matters below, so this asks the kernel: the parent of a
# process that this shell starts is this shell. If /bin/sh cannot be started the answer is no, and nothing
# is cleaned up, which is the safe way to be wrong.
e2e_top() { [ "$(exec /bin/sh -c 'echo "$PPID"')" = "$$" ]; }
# Stopped early (a gate timeout kills this test's process group, a setup step exits, set -u trips):
# stop the private tmux server, which has left that group, and remove what the test made, as the
# cleanup at the end does. Not every assertion ran, so the exit status is never 0. The exit code is
# what a gate reads (repo.gate, lib/stop_gate.sh): only a run that reaches the end with fail=0 is 0.
# Invariant, here and in the cleanup at the end: the server is stopped before its folder is removed, and
# no tmux command runs once the folder is gone.
# LIVE_D (say-sender.sh), OW_LE (ownserver.sh) and TD (tmpdir.sh) are the names the trap reads that an area
# sets later. They start empty, and not exported, so a run that ends before those areas acts on nothing: with
# a value from the caller's environment the trap would stop a live-test server and remove a folder that are
# not this run's (sec on #306). The scrub above covers the launcher's variables, not these.
unset LIVE_D OW_LE TD; LIVE_D=; OW_LE=; TD=
finished=
on_exit() {
  local rc=$?
  [ -n "$finished" ] && return
  # Under run-exclusive a signal to the process group reaches this shell twice (lib/run_exclusive.rb
  # passes it on as well), and the second would run the trap below inside this cleanup and end it early.
  # This comes before e2e_top, which starts a process: a TERM while it ran would end the shell there, with
  # no cleanup at all (tl on #318). In a child it changes nothing, as the child returns on the next line.
  trap '' TERM INT
  # Only the shell that started the run cleans up (#306). bash 3.2 expands the words of a simple command
  # in the child it forked for a pipeline or for &, before that child drops this trap: an unset variable
  # there (`echo "$out" | grep -q "$unset"`) ends the child, and the child runs this function. It used to
  # stop the server and remove the scratch folder under a run that carried on, and the next one found
  # TMUX_TMPDIR gone. A child removes nothing and stops nothing, and exits with the status it had.
  e2e_top || return 0
  e2e_stop_server; e2e_stop_own_servers; e2e_stop_watchers
  [ -n "${LIVE_D:-}" ] && "$SRC/test/live-env.sh" down "$LIVE_D" 2>/dev/null
  [ -n "${OW_LE:-}" ] && "$SRC/test/live-env.sh" down "$OW_LE" 2>/dev/null
  # The live area's live-env environments (#345), each written down in $T/live-envs as live.sh made it: down stops
  # its server by its own socket, under the guard for its folder, and removes the folder. It refuses a folder that
  # live-env.sh new did not make, so a line it does not know acts on nothing.
  if [ -f "$T/live-envs" ] && [ ! -L "$T/live-envs" ]; then
    while IFS= read -r e2e_le; do [ -n "$e2e_le" ] && "$SRC/test/live-env.sh" down "$e2e_le" 2>/dev/null; done < "$T/live-envs"
  fi
  for w in "$VOL/$ROOT"/*; do [ -d "$w" ] && git -C "$T/repo" worktree remove --force "$w" 2>/dev/null; done
  [ -n "${TD:-}" ] && rm -rf "$TD"; rmdir "$VOL/$ROOT" 2>/dev/null; rm -rf "$T_TOP"
  echo "ABORTED before the end (exit $rc): pass=${pass:-0} fail=${fail:-0} skip=${skipn:-0}" >&2
  [ "$rc" -eq 0 ] && rc=1; exit "$rc"
}
trap on_exit EXIT
# The first signal ends the run, through on_exit. It ignores the next ones before it does: a second TERM a
# few milliseconds later would otherwise run `exit` again while on_exit starts, and end the shell before
# its cleanup (tl on #318).
trap 'trap "" TERM INT; exit 143' TERM INT
# Every name is kept, so the run can check, after the last assertion, that no two assertions print the
# same name (#163): a diff of the PASS lines of two runs could not tell them apart.
# An empty or whitespace-only name is a failure of its own (#169), reported at the file and line of the
# ok or bad call (BASH_SOURCE and BASH_LINENO, one level up). It is not kept: the check after the last
# assertion would miss an empty one anyway, as $(...) drops the empty line uniq -d prints.
# ok and bad still return 0, so "cond && ok x || bad x" never runs both.
pass=0; fail=0; skipn=0; e2e_names=
e2e_blank(){ case $1 in *[![:space:]]*) return 1 ;; esac
  echo "FAIL an assertion at ${BASH_SOURCE[2]#"$SRC"/}:${BASH_LINENO[1]} has an empty name: give it one"; fail=$((fail+1)); }
ok(){ echo "PASS $1"; pass=$((pass+1)); e2e_blank "$1" || e2e_names="$e2e_names$1"$'\n'; }
bad(){ echo "FAIL $1"; fail=$((fail+1)); e2e_blank "$1" || e2e_names="$e2e_names$1"$'\n'; }
# A case that does not run on this platform (#376): skip <name> "<platform> only: <why>". It prints its
# reason and is counted, so a run whose cases were all skipped cannot read as a pass. Its name is kept
# with the others, so it too may be printed only once.
skip(){ echo "skip: $1 ($2)"; skipn=$((skipn+1)); e2e_blank "$1" || e2e_names="$e2e_names$1"$'\n'; }
# The area files (#70) are sourced in the order of AREAS, in this shell, so they share the setup above,
# the count and the exit trap. Each holds a run of sections and relies on the state the areas before it
# leave. A file not listed here would never run, and sourcing a file with a syntax error runs part of it
# and carries on, so either one would lower the count without a failure: both stop the run here.
# bash -n does not catch every way a sourced file stops short: bash 3.2 passes a heredoc whose
# terminator does not match (sourced, it swallows the rest of the file and returns 0), and a top-level
# return, continue or break ends the file (continue and break also act on the loop that sources it).
# So each file's last line is e2e_end=<its name>, checked after it is sourced, and the list of files
# that got there is checked after the loop, which catches the continue and break that skip the check.
E2E_DIR=$SRC/test/e2e
for e2e_f in "$E2E_DIR"/*.sh; do e2e_a=${e2e_f##*/}; e2e_a=${e2e_a%.sh}; [ "$e2e_a" = lib ] && continue
  case " $AREAS " in *" $e2e_a "*) ;; *) echo "test/e2e/$e2e_a.sh is not in AREAS in test/e2e.sh: add it there, or it never runs" >&2; exit 2 ;; esac
done
# The list of what each area needs (E2E_NEEDS, above) names areas only, and each after what it needs, so a
# narrowed run sources its areas in the order of a whole one. Checked on every run, a whole one too, so a
# list left behind by a renamed or moved area stops the run that would show it.
e2e_pos() { local i=0 x; for x in $AREAS; do i=$((i+1)); [ "$x" = "$1" ] && { echo $i; return; }; done; echo 0; }
while read -r e2e_a e2e_ns; do
  [ -n "$e2e_a" ] || continue; e2e_a=${e2e_a%:}
  [ "$(e2e_pos "$e2e_a")" != 0 ] || { echo "E2E_NEEDS in test/e2e.sh names $e2e_a, which is not in AREAS" >&2; exit 2; }
  for e2e_n in $e2e_ns; do
    [ "$(e2e_pos "$e2e_n")" != 0 ] || { echo "E2E_NEEDS in test/e2e.sh says $e2e_a needs $e2e_n, which is not in AREAS" >&2; exit 2; }
    [ "$(e2e_pos "$e2e_n")" -lt "$(e2e_pos "$e2e_a")" ] || { echo "E2E_NEEDS in test/e2e.sh says $e2e_a needs $e2e_n, which comes after it in AREAS" >&2; exit 2; }
  done
done <<E2E_NEEDS_END
$E2E_NEEDS
E2E_NEEDS_END
# The areas this run sources: all of AREAS, or, narrowed, those of AREAS that E2E_AREAS named or that they
# need. A narrowed run that comes to every area is a whole run, and says nothing more.
E2E_RUN=
for e2e_a in $AREAS; do case " ${e2e_set:-$AREAS} " in *" $e2e_a "*) E2E_RUN="$E2E_RUN $e2e_a" ;; esac; done
E2E_RUN=${E2E_RUN# }; e2e_narrow=
if [ "$E2E_RUN" != "$AREAS" ]; then
  e2e_added=; for e2e_a in $E2E_RUN; do case " $e2e_asked " in *" $e2e_a "*) ;; *) e2e_added="$e2e_added $e2e_a" ;; esac; done
  e2e_narrow="narrowed by E2E_AREAS: ran only $E2E_RUN"
  echo "test/e2e.sh: a narrowed run (E2E_AREAS=$e2e_asked): the areas $E2E_RUN${e2e_added:+, of which$e2e_added only as needed}; not the whole suite"
fi
for e2e_a in lib $AREAS; do
  [ -f "$E2E_DIR/$e2e_a.sh" ] || { echo "test/e2e/$e2e_a.sh is missing" >&2; exit 2; }
  "$BASH" -n "$E2E_DIR/$e2e_a.sh" || { echo "test/e2e/$e2e_a.sh has a syntax error" >&2; exit 2; }
done
# throwaway repo with a "github" slug the origin URL contains. Each git command of this setup names its
# repository, with -C or as the path it makes, and none depends on the folder this shell is in. A step that
# fails stops the run here, and so does a new repository whose git folder is not inside the scratch folder:
# every later commit, push and worktree of the run goes to these two repositories (test/e2e-entry.sh).
git init -q --bare "$T/local/origin.git" || { echo "git init failed for $T/local/origin.git: the run stops here" >&2; exit 2; }
git clone -q "$T/local/origin.git" "$T/repo" 2>/dev/null || { echo "git clone failed for $T/repo: the run stops here" >&2; exit 2; }
e2e_git=$(git -C "$T/repo" rev-parse --absolute-git-dir 2>/dev/null) && e2e_git=$(cd -P -- "$e2e_git" 2>/dev/null && pwd -P) || e2e_git=
case $e2e_git/ in "$e2e_top_real"/*) ;;
  *) echo "the repository this run made at $T/repo keeps its git folder at ${e2e_git:-a place git does not tell}, which is not inside the run's scratch folder $T_TOP: the run stops here, before it commits anything" >&2; exit 2 ;;
esac
git -C "$T/repo" commit -q --allow-empty -m init && git -C "$T/repo" branch -M main && git -C "$T/repo" push -q origin main \
  || { echo "the first commit in $T/repo, its branch or its push failed: the run stops here" >&2; exit 2; }
e2e_who=$(git -C "$T/repo" log -1 --format='%an <%ae>' 2>/dev/null)
[ "$e2e_who" = "fabrikito e2e <e2e@example.invalid>" ] && ok "the run's first commit is by the run's own git identity, not the host's" || bad "the run's first commit is by '$e2e_who', not the run's own git identity"
# Git-ignored files a new worktree needs (#10): repo.copy brings them over from the main checkout,
# then repo.bootstrap (a stand-in that logs where it ran and whether the copy came first) runs there.
mkdir -p "$T/repo/conf" && echo "SECRET=1" > "$T/repo/.env.local" && echo '{"dev":true}' > "$T/repo/conf/dev.json" && printf '.env.local\nconf/\n' >> "$T/repo/.git/info/exclude"
printf '#!/bin/sh\necho "$TEAM_ROLE $(pwd -P) env=$(test -f .env.local && echo yes || echo no) repo=$TEAM_REPO" >> %s/boot.log\n' "$T" > "$T/bin/boot"; chmod +x "$T/bin/boot"
# fake claude: a real binary named claude (the process check looks at the process name). It
# draws Claude Code 2.1.316's input box as captured on 2026-10-30 (a rule naming the session from
# -n, cursor and no-break space, a plain rule, then a status line and the mode line; an empty box
# shows a dim hint) and redraws it after
# every key. Bracketed paste is on, so a pasted newline stays in the box and only a typed Enter
# submits. Every byte read goes to $FAKE_KEYLOG. Optional files per seat, named by $FAKE_FILES-*:
#   prompt  a dialog, drawn instead of the box     output  lines drawn above the box
#   mode    swallow (input never shows), below (a list under the box), prefill (text left in the box),
#           suggest (a dim suggested prompt in the empty box), sticky (that suggestion stays drawn after
#           any text), mixed (typed text and the dim suggestion), mention (the @-mention list drawn
#           above the box while its last word starts with @, no row highlighted, as after a paste),
#           mentionsel (text "sel @sr" with the list's first row highlighted: Enter completes it)
#           cut (the screen ends at the input row: no bottom rule and no footer, as a pane too
#           short for what is drawn above the box)
#           small (the tall box, with the seat's output file, the diff panel notice, drawn only
#           while the pane is under 110 columns; under it, at 13 rows or fewer, the screen ends at
#           the input row, as #95 measured), small-clean (the tall box with no notice; under 12
#           rows a paste grows the box past the bottom, so its rule and footer are gone, as qa2
#           measured on #73), small-slow (small-clean that waits 1.5s before redrawing after a
#           resize, as a busy seat might: until then the old, smaller frame stays on the screen)
# On SIGWINCH it redraws at the new size, as Claude Code does, with its rules as wide as the pane.
# A submitted line that starts with ! is run by /bin/sh the way Claude Code's Bash tool runs a
# command: in a child that leaves the pane's terminal (setsid), so the child has no tty of its own
# and only the stand-in, its parent, holds the pane's tty.
# Its source is test/e2e/fake-claude.c, copied to $T/c.c, where later sections recompile it.
# The copy begins with the folder of the tmux guard (#307), which the stand-in puts first on its PATH when
# it starts: what a seat runs then finds the guard as its tmux, whatever PATH the pane's shell gave it. In
# the source and not in a variable, so that every copy compiled from $T/c.c has it and nothing can unset it.
# Since #353 up holds the guard first in a guarded seat by itself; the stand-in's own hold stays, for the
# seats started with TMUX_GUARD_DIR unset or naming something else (the #353 cases of test/e2e/launch.sh).
{ printf '#define FAKE_GUARD_DIR "%s"\n' "$(printf '%s' "$E2E_GUARD" | sed 's/[\\"]/\\&/g')" && cat "$SRC/test/e2e/fake-claude.c"; } > "$T/c.c" || { echo "cannot copy test/e2e/fake-claude.c"; exit 2; }
cc -o "$T/bin/claude" "$T/c.c" || { echo "no compiler"; exit 2; }
printf '#!/bin/sh\necho "$TEAM_ROLE $1" >> %s/bin.log\nc=$1\nshift\necho "$TEAM_ROLE $*" >> %s/args.log\necho "$TEAM_ROLE DISABLE_AUTOUPDATER=${DISABLE_AUTOUPDATER-unset}" >> %s/env.log\necho "$TEAM_ROLE CLAUDE_CODE_DISABLE_AUTO_MEMORY=${CLAUDE_CODE_DISABLE_AUTO_MEMORY-unset}" >> %s/env.log\nexport FAKE_KEYLOG=%s/keys-$TEAM_ROLE.log FAKE_FILES=%s/fake-$TEAM_ROLE\nexec "$c" "$@"\n' "$T" "$T" "$T" "$T" "$T" "$T" > "$T/bin/wrap"; chmod +x "$T/bin/wrap"
mkdir -p "$T/proj"
cat > "$T/team.yaml" <<Y
team: tt
repo: { path: $T/repo, github: local/origin.git, base: origin/main, gate: "make check", gate_timeout: 120, gate_max_blocks: 2,
        bootstrap: "$T/bin/boot", copy: [.env.local, conf/dev.json, missing.txt] }
project: { name: TestBoard, url: "https://github.com/users/x/projects/9" }
storage: { volume: $VOL, root: $ROOT }
sessions:
  prefix: tt
  tmux_server: default
  claude: { wrapper: $T/bin/wrap, permission_mode: bypassPermissions }
permissions:
  deny: ["Read(//**/.env)", "Bash(touch tt-deny*)"]
  ask: ["Bash(gh pr merge *)"]
  allow: ["Bash(npm test)"]
prompts: { common: $SRC/roles/common.md }
roles:
  em: { title: Manager, workdir: { type: project, path: $T/proj }, prompt_text: "em prompt" }
  w1: { title: Worker One, model: sonnet, effort: low, permission_mode: default, gate_on_stop: true, workdir: { type: worktree }, prompt_text: "w1 prompt",
        permissions: { deny: ["Bash(gh pr merge *)", "Read(//**/.env)"], allow: ["Bash(make *)"] } }
  w2: { title: Worker Two, auto_memory: true, workdir: { type: worktree }, prompt_text: "w2 prompt" }
Y
# legacy worktree for w2, internal disk
git -C "$T/repo" worktree add -q --detach "$T/repo/.claude/worktrees/team-w2" origin/main
e2e_done=
for e2e_a in lib $E2E_RUN; do
  e2e_end=
  # Where each area starts, and how long into the run: what a narrowed run of an area is compared with.
  [ "$e2e_a" = lib ] || echo "=== area $e2e_a (at ${SECONDS}s)"
  . "$E2E_DIR/$e2e_a.sh"
  # An empty e2e_end means the file stopped short; any other value means its last line names another file.
  [ -n "$e2e_end" ] || { echo "test/e2e/$e2e_a.sh stopped before its last line (e2e_end=$e2e_a): a heredoc terminator that does not match, or a top-level return" >&2; exit 2; }
  [ "$e2e_end" = "$e2e_a" ] || { echo "test/e2e/$e2e_a.sh ends with the wrong marker: expected e2e_end=$e2e_a, found e2e_end=$e2e_end" >&2; exit 2; }
  e2e_done="$e2e_done $e2e_a"
done
[ "$e2e_done" = " lib $E2E_RUN" ] || { for e2e_x in lib $E2E_RUN; do case "$e2e_done " in *" $e2e_x "*) ;; *) break ;; esac; done
  echo "test/e2e/$e2e_x.sh did not run to its last line (these did:$e2e_done): a top-level continue or break" >&2; exit 2; }
# Where the areas end and the closing checks begin: a laned run's driver (#146) counts what follows once.
echo "=== end of areas (at ${SECONDS}s)"
# A narrowed run's scans of every area file (#760). A narrowed run sources only some areas, but a check of a
# test file's own text can live in an area the run leaves out: the scan for a remove of an expansion without
# quotes is test/e2e-entry.sh's, which only the live area runs, and the scan for a folder or file named by the
# pid alone is the exclusive area's (#701). A defect in a test file then showed first in the whole run. So a
# narrowed run runs both scans itself, over test/e2e.sh and every area file, each as one case, whichever
# areas it ran. A whole run adds nothing here: its live and exclusive areas scan the same files.
if [ -n "$e2e_narrow" ]; then
  echo "--- the text of test/e2e.sh and every area file (a narrowed run)"
  e2e_loose=$("$SRC/test/e2e-removes.sh" "$SRC/test/e2e.sh" "$E2E_DIR"/*.sh 2>&1) \
    && ok "a narrowed run scans test/e2e.sh and every area file: no rm, rmdir or git worktree remove takes an expansion without quotes" \
    || { bad "a narrowed run scans test/e2e.sh and every area file: no rm, rmdir or git worktree remove takes an expansion without quotes"; printf '%s\n' "$e2e_loose" | head -8 | sed 's/^/  /'; }
  e2e_pid=$(cd "$SRC" && test/e2e-pid-names.sh test/e2e.sh test/e2e/*.sh 2>&1) \
    && ok "a narrowed run scans test/e2e.sh and every area file: none names a folder or file by the pid without saying why" \
    || { bad "a narrowed run scans test/e2e.sh and every area file: none names a folder or file by the pid without saying why"; printf '%s\n' "$e2e_pid" | head -8 | sed 's/^/  /'; }
fi
# Two shells on the run's server keep their history in the run's folder (#400): test/e2e/lib.sh. Called only
# when lib.sh defined it: test/e2e-entry.sh and test/e2e-exit-trap.sh run this file with every area a stub,
# lib.sh included, and with a tmux that does nothing. In a whole run lib.sh ran to its end (checked above).
if command -v home_history_probe >/dev/null 2>&1; then home_history_probe; fi
echo "--- iTerm"
[ ! -e "$T/osascript.log" ] && ok "nothing in this run called osascript, so no iTerm window was opened" || { bad "osascript was called $(wc -l < "$T/osascript.log" | tr -d ' ') time(s)"; cut -c1-120 "$T/osascript.log" | head -5; } # portable-ok: the stand-in osascript that keeps every run off iTerm (#93), and its check
# The guard's record of this run (#307): a line there is a tmux call that would have gone to a server
# that is not the run's. The cases that ask for a refusal keep a record of their own.
echo "--- tmux guard"
[ "$(command -v tmux)" = "$E2E_GUARD/tmux" ] && [ ! -s "$T/tmux-guard.log" ] && ok "the tmux guard was first on PATH to the end, and refused no tmux call of this run but those its own cases made" || { bad "the tmux guard refused $(wc -l < "$T/tmux-guard.log" 2>/dev/null | tr -d ' ') tmux call(s) of this run that no case asked for (tmux on PATH: $(command -v tmux))"; head -8 "$T/tmux-guard.log" 2>/dev/null | cut -c1-300; }
echo "--- cleanup"
# down finds its server through TMUX_TMPDIR, so it runs only while the run's own socket is there (#306).
e2e_own_server && "$S" -c "$T/team.yaml" down --yes >/dev/null 2>&1; e2e_stop_server; e2e_stop_own_servers
# Every watcher ends by itself once its server is gone (#324): none may outlive the run. Any left is stopped.
e2e_wl=; for e2e_i in 1 2 3 4 5 6 7 8 9 10 11 12; do e2e_wl=$(e2e_watchers); [ -z "$e2e_wl" ] && break; sleep 0.25; done
[ -z "$e2e_wl" ] && ok "no watcher of a team's tmux server outlives the run: each ended with its server" || { bad "watchers still running after their servers stopped: $(echo $e2e_wl)"; e2e_stop_watchers; }
for w in team-w1 team-w2; do git -C "$T/repo" worktree remove --force "$VOL/$ROOT/$w" 2>/dev/null; git -C "$T/repo" worktree remove --force "$T/repo/.claude/worktrees/$w" 2>/dev/null; done
# The user's home after the run (#400), now that the run's server and every shell on it are stopped. A shell
# saves its history as it ends, so this waits a moment first. A history file with more lines naming the run
# than it had fails the run; a file changed with no such line was changed by another process, and is only
# reported. So is an entry of the home changed during the run; a new entry fails it, but for those other
# processes make on their own: Library (macOS's, and the host's run lock), .claude and .claude.json* (Claude
# Code sessions, the seats of a team at work among them).
echo "--- the user's home"
sleep 1
e2e_home1=$(e2e_home_hist)
e2e_hrun=$(printf '%s\n' "$e2e_home0" | while read -r f n c s; do
  n1=$(printf '%s\n' "$e2e_home1" | awk -v f="$f" '$1 == f { print $2 }')
  [ "$n" = absent ] && n=0; [ "$n1" = absent ] && n1=0
  [ "$n1" -gt "$n" ] && echo "$f: $((n1 - n)) line(s)"; done)
[ -z "$e2e_hrun" ] && ok "no shell history file in the user's home gained a line naming this run" || bad "the run wrote into the user's shell history: $(echo $e2e_hrun). $e2e_hist_hint"
e2e_hoth=$(printf '%s\n' "$e2e_home0" "$e2e_home1" | LC_ALL=C sort | LC_ALL=C uniq -u | cut -d' ' -f1 | LC_ALL=C sort -u | grep -v -x -F -f <(printf '%s\n' "$e2e_hrun" | cut -d: -f1) | tr '\n' ' ')
[ -z "$e2e_hoth" ] || echo "note: shell history files of the user's home changed during the run with no line naming it (another process): $e2e_hoth"
e2e_hnew=$(ls -A "$HOME" 2>/dev/null | LC_ALL=C sort | LC_ALL=C comm -13 <(printf '%s\n' "$e2e_names0") - | grep -v -x -E 'Library|\.claude|\.claude\.json.*')
[ -z "$e2e_hnew" ] && ok "the run made no new entry in the user's home (Library, .claude and .claude.json* aside)" || bad "new entries in the user's home after the run: $(echo $e2e_hnew)"
e2e_hchg=$(cd "$HOME" && find . -mindepth 1 -maxdepth 1 -newer "$T/home/start" 2>/dev/null | sed 's|^\./||' | LC_ALL=C sort | tr '\n' ' ')
[ -z "$e2e_hchg" ] || echo "note: entries of the user's home changed during the run, by it or another process: $e2e_hchg"
# The user's iTerm2 DynamicProfiles folder (#427): the same entries, byte for byte, as at the start. A folder
# that is not there at both ends is the same too (Linux, or no iTerm2). A change fails the run whoever made
# it: the run cannot tell its own write from another process's there, so the message names the other causes.
e2e_ipd1=$(e2e_dir_sums "$e2e_ipd")
[ "$e2e_ipd1" = "$e2e_ipd0" ] && ok "the user's iTerm2 DynamicProfiles folder holds the same entries, byte for byte, as when the run started (#427)" \
  || { bad "the user's iTerm2 DynamicProfiles folder changed during the run. If no case wrote there, a team's view or down did, or a profile was edited meanwhile (the lines below name the entries)"; diff <(printf '%s\n' "$e2e_ipd0") <(printf '%s\n' "$e2e_ipd1") | cut -d' ' -f1-3 | head -10; }
# The tree under test after the run (#701). A .state the run made fails it. One that was there may belong to a
# team that runs from this checkout, so a change in it is only reported, as for the home above.
echo "--- the tree under test"
if [ $e2e_src_state0 = no ]; then
  { [ ! -e "$SRC/.state" ] && [ ! -L "$SRC/.state" ]; } && ok "the run made no .state in the tree it tests" || bad "the run made $SRC/.state in the tree it tests: $(ls -A "$SRC/.state" 2>&1 | head -3 | tr '\n' ' ')"
else
  skip "the run made no .state in the tree it tests" "the tree had a .state before the run"
  [ -z "$(find "$SRC/.state" -maxdepth 0 -newer "$T/home/start" 2>/dev/null)" ] || echo "note: an entry of $SRC/.state was made or removed during the run, by it or another process"
fi
rmdir "$VOL/$ROOT" 2>/dev/null; [ ! -e "$VOL/$ROOT" ] && ok "test folder removed from the volume" || bad "test folder removed from the volume ($(ls -A "$VOL/$ROOT" 2>&1 | head -3))"
rm -rf "$T_TOP"; [ ! -e "$T_TOP" ] && ok "the scratch folder under TMPDIR is removed, and the link in it" || bad "the scratch folder is still there: $T_TOP"
# No two assertions may print the same name (#163). This is not an assertion itself, so the count stays
# the number of assertions; each name printed more than once is one more failure.
e2e_dup=$(printf '%s' "$e2e_names" | LC_ALL=C sort | LC_ALL=C uniq -d)
if [ -n "$e2e_dup" ]; then
  printf '%s\n' "$e2e_dup" | sed 's/^/FAIL two or more assertions print this name (give each its own, or a PASS-line diff cannot tell them apart): /'
  fail=$((fail + $(printf '%s\n' "$e2e_dup" | wc -l)))
fi
# The skip count is printed when there is one, so a run with no skip keeps the line that
# test/e2e-exit-trap.sh and the exclusive area match (`fail=0` at its end); every whole run has some.
# A narrowed run (#429) says so after the counts, with the areas it ran.
echo "RESULT pass=$pass fail=$fail$([ "$skipn" -gt 0 ] && echo " skip=$skipn")${e2e_narrow:+ ($e2e_narrow)}"
finished=1; [ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
