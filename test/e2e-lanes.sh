#!/usr/bin/env bash
# Test of test/e2e.sh's lanes (#146): E2E_JOBS=<n> runs the areas in n lanes at once, counts each area's lines in
# the lane that owns it only, and fails the run for a lane that ends without a RESULT line.
#
#   test/e2e-lanes.sh [e2e.sh]     the file to test; test/e2e.sh next to this one if not given
#
# It runs the file under test from a scratch tree where every area is a stub that makes one case of its own, with
# stand-ins that record and run nothing: a tmux first on PATH (behind the tree's tmux guard), the tree's
# test/live-env.sh, and its fabrikito, which records each call and runs the command of a run-exclusive one. The
# tree has the two scanners a narrowed run calls (#760), so every lane, a narrowed run itself, passes when its
# stubs do. So it starts no tmux server and can run alone, on old code too:
#   git show <base>:test/e2e.sh > "$TMPDIR/old-e2e.sh" && test/e2e-lanes.sh "$TMPDIR/old-e2e.sh"
# Each run is E2E_NO_LOCK=1: the stub tree's fabrikito runs nothing, and a run of a few seconds needs no place in
# the host's queue.
set -u
SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
UNDER=${1:-$SRC/test/e2e.sh}
[ $# -le 1 ] && [ -f "$UNDER" ] || { echo "usage: test/e2e-lanes.sh [e2e.sh]   ($UNDER is not a file)" >&2; exit 64; }
areas=$(sed -n 's/^AREAS="\(.*\)"$/\1/p' "$UNDER")
[ -n "$areas" ] || { echo "no AREAS=\"...\" line in $UNDER" >&2; exit 2; }
el_tmp=${TMPDIR:-/tmp}; el_tmp=${el_tmp%/}
X=$(mktemp -d "$el_tmp/e2e-lanes.XXXXXX") || { echo "cannot make a scratch folder under $el_tmp" >&2; exit 2; }
trap 'rm -rf "$X"' EXIT
mkdir -p "$X/bin" "$X/src/test/e2e" "$X/vol"
cp "$UNDER" "$X/src/test/e2e.sh" || exit 2
cp "$SRC/test/e2e/fake-claude.c" "$X/src/test/e2e/fake-claude.c" || exit 2
cp "$SRC/test/e2e-removes.sh" "$SRC/test/e2e-pid-names.sh" "$X/src/test/" || exit 2
mkdir "$X/src/test/guard" && cp "$SRC/test/guard/tmux" "$X/src/test/guard/tmux" && chmod +x "$X/src/test/guard/tmux" || exit 2
# stubs [<area> <its text>]: every area a stub making the one case "stub <area>", but the one named, which is that text.
stubs() {
  local a
  echo "e2e_end=lib" > "$X/src/test/e2e/lib.sh"
  for a in $areas; do printf 'ok "stub %s"\ne2e_end=%s\n' "$a" "$a" > "$X/src/test/e2e/$a.sh"; done
  # One stub also checks that INT reaches a child of its run, as the hooks area's own cases need: a non-interactive
  # shell starts its background jobs with INT ignored, which a lane, started in the background, must not inherit.
  local h=${areas##* }
  printf 'el_rc=0; sh -c %s || el_rc=$?\n[ "$el_rc" = 130 ] && ok "stub %s: INT reaches a child of the run" || bad "stub %s: INT does not reach a child of the run (exit $el_rc)"\ne2e_end=%s\n' "'kill -INT \$\$; exit 0'" "$h" "$h" "$h" > "$X/src/test/e2e/$h.sh"
  [ $# -eq 0 ] || printf '%s\ne2e_end=%s\n' "$2" "$1" > "$X/src/test/e2e/$1.sh"
}
printf '#!/bin/sh\nexit 1\n' > "$X/bin/tmux"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/fabrikito.calls"\n[ "$1" = run-exclusive ] && [ "$2" = -- ] && { shift 2; exec "$@"; }\nexit 0\n' "$X" > "$X/src/fabrikito"
printf '#!/bin/sh\nexit 0\n' > "$X/src/test/live-env.sh"
chmod +x "$X/bin/tmux" "$X/src/fabrikito" "$X/src/test/live-env.sh"
el_path=$X/bin:$PATH
got=$(env PATH="$el_path" /bin/sh -c 'command -v tmux')
[ "$got" = "$X/bin/tmux" ] || { echo "refusing to run: tmux would be '$got', not the stand-in $X/bin/tmux" >&2; exit 2; }

n=0; f=0
check() { n=$((n+1)); if [ "$2" = 0 ]; then echo "ok   $1"; else f=$((f+1)); echo "FAIL $1"; fi; }
# run [NAME=value ...]: the file under test from the stub tree, with these variables; sets out and rc.
run() { out=$(env -u LIVE_D -u TD -u E2E_JOBS -u E2E_AREAS PATH="$el_path" TEST_VOLUME="$X/vol" E2E_NO_LOCK=1 ${1+"$@"} "$BASH" "$X/src/test/e2e.sh" 2>&1); rc=$?; }
result() { printf '%s\n' "$out" | grep '^RESULT ' | tail -1; }
passes() { printf '%s\n' "$out" | grep '^PASS ' | LC_ALL=C sort; }
count() { printf '%s\n' "$1" | sed -n 's/^RESULT pass=\([0-9]*\) .*/\1/p'; }
show() { echo "  --- its output (last 15 lines)"; printf '%s\n' "$out" | tail -15 | sed 's/^/  /'; }

echo "--- a whole run, then the same run in three lanes"
stubs
run; r1=$rc; seq_result=$(result); seq_passes=$(passes)
check "the whole stub run passes, one area after another (exit $r1)" "$([ "$r1" = 0 ] && [ -n "$seq_result" ] && echo 0 || echo 1)"
[ "$r1" = 0 ] || show
run E2E_JOBS=3; r2=$rc; lane_result=$(result); lane_passes=$(passes)
[ "$r2" = 0 ] && printf '%s\n' "$lane_result" | grep -q '(E2E_JOBS=3: 3 lanes)$'; st=$?; check "E2E_JOBS=3 runs in three lanes and passes, and its RESULT line says so ($lane_result)" $st
[ "$r2" = 0 ] || show
[ "$(printf '%s\n' "$out" | grep -cE '^=== lane [0-9] of 3 \(owns: [^;]+; exit 0\)$')" = 3 ]; st=$?; check "each of the three lanes exits 0 and owns an area" $st
[ -n "$seq_passes" ] && [ "$lane_passes" = "$seq_passes" ]; st=$?; check "the laned run prints the same sorted set of PASS lines as the whole run" $st
[ -n "$(count "$seq_result")" ] && [ "$(count "$lane_result")" = "$(count "$seq_result")" ]; st=$?; check "the laned run counts as many passes as the whole run ($(count "$lane_result") and $(count "$seq_result"))" $st
# An area many need (launch: say, settings and the areas they lead to) runs in more than one lane, and counts once.
[ "$(printf '%s\n' "$lane_passes" | grep -cxF 'PASS stub launch')" = 1 ] && [ "$(printf '%s\n' "$out" | grep -c '^=== lane ')" = 3 ]; st=$?; check "an area that lanes run only as needed is counted once, in the lane that owns it" $st
[ "$(printf '%s\n' "$lane_passes" | grep -cxF 'PASS nothing in this run called osascript, so no iTerm window was opened')" = 1 ]; st=$?; check "the closing checks every lane makes are counted once" $st # portable-ok: the text of the closing check every lane makes, not a call

echo "--- a narrowed run in lanes"
stubs
run E2E_AREAS="guard view"; n_result=$(result); n_passes=$(passes)
run E2E_AREAS="guard view" E2E_JOBS=2; r3=$rc
[ "$r3" = 0 ] && [ -n "$n_passes" ] && [ "$(passes)" = "$n_passes" ] && [ "$(count "$(result)")" = "$(count "$n_result")" ] \
  && [ "$(printf '%s\n' "$out" | grep -c '^PASS a narrowed run scans test/e2e.sh and every area file')" = 2 ]; st=$?
check "a narrowed run in two lanes counts the two scans of a narrowed run once, as one shell does ($(result); one shell: $n_result)" $st
[ "$st" = 0 ] || show
run E2E_AREAS=watcher E2E_JOBS=5; w_out=$out
run E2E_AREAS=watcher; w_one=$(passes); out=$w_out
[ -n "$w_one" ] && [ "$(passes)" = "$w_one" ] && ! printf '%s\n' "$out" | grep -qE '^  lane [0-9]+ owns: *($| \()' \
  && ! printf '%s\n' "$out" | grep -q '(owns: ;'; st=$?
check "a lane the split would leave with no area is not started, so it cannot run the whole suite ($(result))" $st
[ "$st" = 0 ] || show

echo "--- failures a lane reports"
stubs ownserver 'bad "stub ownserver fails"'
run E2E_JOBS=3
[ "$rc" != 0 ] && printf '%s\n' "$(result)" | grep -q ' fail=1 ' && [ "$(printf '%s\n' "$out" | grep -cxF 'FAIL stub ownserver fails')" = 1 ]; st=$?
check "a FAIL in an area a lane owns is shown and counted once ($(result))" $st
# launch fails where it runs only as needed: its own lane passes it, the lanes that need it do not.
stubs launch 'case " $e2e_asked " in "  " | *" launch "*) ok "stub launch" ;; *) bad "stub launch, run as needed" ;; esac'
run E2E_JOBS=3
[ "$rc" != 0 ] && printf '%s\n' "$out" | grep -q '^FAIL lane [0-9] (owns: .*) counts fail=1 in its RESULT line, 1 of them in what this run does not count' \
  && printf '%s\n' "$(result)" | grep -q ' fail=[1-9]'; st=$?
check "a FAIL in an area a lane runs only as needed fails the laned run ($(result))" $st
[ "$st" = 0 ] || show
stubs
cp "$X/src/test/e2e-pid-names.sh" "$X/pid-names.keep" && printf '#!/bin/sh\necho "a planted finding"\nexit 1\n' > "$X/src/test/e2e-pid-names.sh"
run E2E_JOBS=3
[ "$rc" != 0 ] && printf '%s\n' "$out" | grep -q '^FAIL lane [0-9] (owns: .*) counts fail=1 in its RESULT line' && printf '%s\n' "$(result)" | grep -q ' fail=[1-9]'; st=$?
check "a FAIL in the scans of a narrowed run, which a whole laned run does not count from its lanes, fails it ($(result))" $st
[ "$st" = 0 ] || show
mv "$X/pid-names.keep" "$X/src/test/e2e-pid-names.sh"
# ownserver and config, the two heaviest areas, go to two lanes.
stubs ownserver 'ok "stub one name in two lanes"'; printf 'ok "stub one name in two lanes"\ne2e_end=config\n' > "$X/src/test/e2e/config.sh"
run E2E_JOBS=3
[ "$rc" != 0 ] && printf '%s\n' "$out" | grep -qxF 'FAIL two or more lanes print this name (give each its own, or a PASS-line diff cannot tell them apart): stub one name in two lanes'; st=$?
check "a name two lanes print fails the laned run" $st

echo "--- the run lock"
stubs
: > "$X/fabrikito.calls"
run E2E_NO_LOCK= E2E_JOBS=3
[ "$rc" = 0 ] && [ "$(grep -c '^run-exclusive ' "$X/fabrikito.calls")" = 1 ] && printf '%s\n' "$(result)" | grep -q '(E2E_JOBS=3: 3 lanes)$'; st=$?
check "a laned run takes the run lock once, and its lanes none ($(grep -c '^run-exclusive ' "$X/fabrikito.calls") call(s))" $st
[ "$st" = 0 ] || show

echo "--- a lane that ends without a RESULT line"
stubs ownserver 'echo "stub ownserver stops the run"; exit 3'
run E2E_JOBS=3
[ "$rc" != 0 ] && printf '%s\n' "$out" | grep -q '^FAIL lane [0-9] (owns: [^)]*ownserver[^)]*) ended without a RESULT line (exit 3): not every case ran$' \
  && printf '%s\n' "$(result)" | grep -q ' fail=[1-9]'; st=$?; check "a lane that ends without a RESULT line fails the laned run, and is counted as a failure ($(result))" $st
[ "$rc" != 0 ] || show

echo "--- a laned run stopped from outside"
# watcher's stub waits, in a sleep, until the test stops the run; every other lane ends first. The driver must
# still show what each lane ran and where the stopped one was, then say it was stopped, with no RESULT line.
# What is left is judged by pids the run itself records in its own test volume: the stopped lane's shell and
# the stub's sleep, both written there by the stub, and the driver's. Never by a pattern over the host's
# processes: up to seven e2e runs share a host (the live area runs this file), and one run must neither count
# nor stop another's.
el_alive() { local n=0 p; for p in "$@"; do [ -n "$p" ] && kill -0 "$p" 2>/dev/null && n=$((n + 1)); done; echo $n; }
el_stop() { # el_stop <group|driver>: start the run in a process group of its own, stop it, and set out and rc
  rm -f "$X/vol/watcher.waiting" "$X/vol/watcher.lane" "$X/vol/watcher.sleep"
  env -u LIVE_D -u TD -u E2E_AREAS PATH="$el_path" TEST_VOLUME="$X/vol" E2E_NO_LOCK=1 E2E_JOBS=3 /usr/bin/perl -e 'setpgrp(0, 0); exec @ARGV or exit 127' "$BASH" "$X/src/test/e2e.sh" > "$X/stopped.out" 2>&1 &
  el_pid=$!
  for i in $(seq 1 120); do [ -e "$X/vol/watcher.waiting" ] && break; sleep 0.5; done
  sleep 3 # the other lanes end in under a second
  el_lane=$(cat "$X/vol/watcher.lane" 2>/dev/null); el_sleep=$(cat "$X/vol/watcher.sleep" 2>/dev/null)
  # The group is the run's own (setpgrp above), so its TERM reaches nothing of another run.
  if [ "$1" = group ]; then kill -TERM -- "-$el_pid" 2>/dev/null; else kill -TERM "$el_pid" 2>/dev/null; fi
  rc=0; wait "$el_pid" || rc=$?
  out=$(cat "$X/stopped.out")
}
stubs watcher 'ok "stub watcher started"; echo $$ > "$TEST_VOLUME/watcher.lane"; sleep 120 & echo $! > "$TEST_VOLUME/watcher.sleep"; : > "$TEST_VOLUME/watcher.waiting"; wait $!; ok "stub watcher ran to its end"'
# A TERM to the run's whole process group, as CI's timeout(1) sends at its limit.
el_stop group
[ "$rc" = 143 ] && ! printf '%s\n' "$out" | grep -q '^RESULT ' && printf '%s\n' "$out" | grep -q '^ABORTED: the laned run was stopped'; st=$?
check "a laned run stopped by a TERM to its process group exits 143, says it was stopped, and prints no RESULT line (exit $rc)" $st
printf '%s\n' "$out" | grep -qxF 'PASS stub platform' && printf '%s\n' "$out" | grep -qxF 'PASS stub watcher started' \
  && ! printf '%s\n' "$out" | grep -qF 'stub watcher ran to its end' \
  && printf '%s\n' "$out" | grep -qE '^=== lane [0-9] of 3 \(owns: [^)]*watcher[^)]*; stopped in area watcher\)$' \
  && ! printf '%s\n' "$out" | grep -q '^FAIL lane '; st=$?
check "a stopped laned run shows the lines each lane printed, and the area the stopped lane was in, with no FAIL for it" $st
[ "$st" = 0 ] || show
n_left=$(el_alive "$el_pid" "$el_lane" "$el_sleep")
[ -n "$el_lane" ] && [ -n "$el_sleep" ] && [ "$n_left" = 0 ]; st=$?
check "a laned run stopped by a TERM to its process group leaves no process: not the driver, the stopped lane or the sleep of its case ($n_left left of the pids the run recorded)" $st
# A TERM to the driver alone stops each lane's shell, as a TERM to a run in one shell stops that shell; what a
# case started in the background is the group's to stop (the driver's comment says why).
el_stop driver
n_lanes=$(el_alive "$el_lane"); n_sleep=$(el_alive "$el_sleep")
[ "$rc" = 143 ] && [ -n "$el_lane" ] && [ "$n_lanes" = 0 ] && [ "$n_sleep" = 1 ] && printf '%s\n' "$out" | grep -qE '^=== lane [0-9] of 3 \(owns: [^)]*watcher[^)]*; stopped in area watcher\)$'; st=$?
check "a TERM to the laned run's driver alone stops the stopped lane's shell, shows where it was, and leaves the sleep of its case, which the count sees ($n_lanes lane, $n_sleep sleep)" $st
[ "$st" = 0 ] || show
# That sleep is this run's, by the pid it recorded: stop it, and nothing else.
[ -n "$el_sleep" ] && kill -TERM "$el_sleep" 2>/dev/null

echo "--- E2E_JOBS refused"
stubs
for v in 0 x 2a; do
  run E2E_JOBS=$v
  [ "$rc" = 64 ] && printf '%s\n' "$out" | grep -qF "E2E_JOBS must be a whole number of 1 or more, not '$v'"; st=$?; check "E2E_JOBS=$v is refused before anything runs" $st
done
run E2E_JOBS=1
[ "$rc" = 0 ] && [ "$(result)" = "$seq_result" ]; st=$?; check "E2E_JOBS=1 is the run as it always was" $st

echo "e2e-lanes: $n checks, $f failed"
[ "$f" = 0 ]
