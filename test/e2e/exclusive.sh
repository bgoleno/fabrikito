# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# run-exclusive (#214): one heavy run at a time on the host. Every case uses the run's own lock
# (FABRIKITO_RUN_LOCK and its old name, both set by test/e2e.sh), never the real one: the probe below stops
# the run if the lib under test would, and the guard below sends any start of the library that loses its
# lock's name to a stand-in home, where the last case of the area finds it. Ordering is checked only from
# marks the commands record, never from how long anything took: these runs are meant for a loaded machine.
echo "--- run-exclusive: one heavy run at a time (#214)"
# The folders this area makes with a plain mkdir hold locks, and a lock folder open to its group is refused
# (#392): under a login's umask of 0002 (Ubuntu's) every one of them would be. So the area runs under 0022,
# set back at its end; the cases that are about a umask of 0002 set it themselves.
rx_umask=$(umask); umask 0022
rx=$T/rx; mkdir -p $rx
# Waits for a condition, up to 30s (a limit for a run that went wrong, not a timing check).
rx_until() { local i=0; until eval "$1"; do i=$((i + 1)); [ $i -ge 150 ] && return 1; sleep 0.2; done; }
# Waits for a background run and returns its status. If nesting or the lock's release regressed, a plain
# wait would hang the whole e2e, and every run on the host behind it, instead of failing a case (tl on
# #240). After about a minute the run is killed, and the case fails on its status (137).
rx_wait() { local i=0; while kill -0 $1 2>/dev/null; do i=$((i + 1)); [ $i -ge 300 ] && { kill -KILL $1 2>/dev/null; break; }; sleep 0.2; done; wait $1; }
# The same limit for a run in the foreground: it dies of the alarm (142).
rx_bound() { perl -e 'alarm 60; exec @ARGV' "$@"; }
# Runs a run_exclusive.rb with the user database's home replaced by the folder FAKE_HOME names, so its
# default lock is under that folder and not the real one: ruby $rx/shim.rb <run_exclusive.rb> -- <command>.
# As in guard.rb below, the user's name stays the real one.
printf 'require "etc"\nmodule Etc; class << self; alias_method :rx_shim_real_getpwuid, :getpwuid; end; def self.getpwuid(*a) Struct.new(:dir, :name).new(ENV["FAKE_HOME"], rx_shim_real_getpwuid(*a).name) end; end\nload ARGV.shift\n' > $rx/shim.rb
# rx_sup <home>: the folder that holds the default lock's folder under that home (#378, Platform.lock_dir):
# <home>/Library/Application Support on macOS, <home>/.local/state on Linux. A stand-in home has it made
# first, so that a default lock made there is the only thing in it.
rx_sup() { dirname "$(ruby $SRC/lib/platform.rb lock-dir "$1")"; }
# No start of the library in this area may reach the host's real lock, whatever helper or variable it
# comes through (tl on #361: a helper that named its lock under the new variable only sent a library
# from before the rename to its default, the real lock). So every ruby this area starts loads guard.rb
# first: when the program is a run_exclusive.rb, this checkout's or an older one, started directly or
# by the launcher, the user database's home is the guard folder, and a default lock is under it. A
# start through the shim replaces the home again, with its case's own folder. The guard folder must be
# empty when the area ends. Not covered: a library started in a tmux pane (the server's environment has
# no RUBYOPT; those cases name their lock, and test/e2e.sh gives the server both names), and a library
# that finds its default some other way than the user database.
rx_gh=$rx/guard-home; rx_ghs=$(rx_sup $rx_gh); mkdir -p "$rx_ghs"
# Only the home is replaced: the user's name stays the real one, which the ACL checks compare entries
# with (#405).
printf 'if File.basename($0) == "run_exclusive.rb"\n  require "etc"\n  module Etc; class << self; alias_method :rx_guard_real_getpwuid, :getpwuid; end; def self.getpwuid(*a) Struct.new(:dir, :name).new(ENV["RX_GUARD_HOME"], rx_guard_real_getpwuid(*a).name) end; end\nend\n' > $rx/guard.rb
rx_rubyopt=${RUBYOPT-}; [ -n "${RUBYOPT+x}" ] && rx_rubyopt_set=1 || rx_rubyopt_set=0
export RX_GUARD_HOME=$rx_gh RUBYOPT="-r$rx/guard.rb${RUBYOPT:+ $RUBYOPT}"
# A holder (a script: run-exclusive runs a program) that records its start, then waits for a go file
# before it records its end: hold <name> <marks> <go file>.
printf '#!/bin/sh\necho "$1 start" >> "$2"\nuntil [ -e "$3" ]; do sleep 0.1; done\necho "$1 end" >> "$2"\n' > $rx/hold; chmod +x $rx/hold
real=$(ruby $SRC/lib/platform.rb lock-dir "$(ruby -retc -e 'print Etc.getpwuid(Process.uid).dir')"); [ -e "$real" ] && real_was=1 || real_was=0
# The old folder is macOS's only (#378): no Linux host ever had a lock there.
real_old="${real%/fabrikito}/software-factory"; [ -e "$real_old" ] && real_old_was=1 || real_old_was=0

# Before any case: the lib under test must use the run's own lock (#273). The e2e clears the variables of
# the run-exclusive it runs under, so a lib that does not know the name test/e2e.sh gives the run's lock
# falls back to the default, the host's real lock, is not seen as nested, and waits there behind the very
# run it is part of, with every run on the host behind both. That happened with these tests on a lib from
# before the rename. So the lib runs once here with a stand-in home: a miss lands in that folder, and the
# run stops before a case can reach the real queue.
rx_ph=$rx/probe-home; rx_phs=$(rx_sup $rx_ph); mkdir -p "$rx_phs"
HOME=$rx_ph FAKE_HOME=$rx_ph rx_bound ruby $rx/shim.rb $SRC/lib/run_exclusive.rb -- true >$rx/probe.out 2>&1; rc=$?
if [ $rc = 0 ] && [ -e "$FABRIKITO_RUN_LOCK" ] && [ -z "$(ls -A "$rx_phs")" ]; then
  ok "run-exclusive: the lib under test uses the run's own lock, so no case can reach the real one"
else
  echo "test/e2e/exclusive.sh: $SRC/lib/run_exclusive.rb did not use the run's own lock ($FABRIKITO_RUN_LOCK; rc=$rc, in the stand-in home: $(ls -A "$rx_phs" | tr '\n' ' ')). Its cases would wait on the host's real lock, so the run stops here." >&2
  cat $rx/probe.out >&2
  exit 2
fi
# And the guard must hold for it: started with no lock named at all, as a helper gone wrong would start
# it, its default lock is under the folder RX_GUARD_HOME names. This one start gets a folder of its own
# for that, and for HOME too, so that a miss of the guard itself lands there and not in the real home.
rx_gp=$rx/guard-probe; rx_gps=$(rx_sup $rx_gp); mkdir -p "$rx_gps"
HOME=$rx_gp RX_GUARD_HOME=$rx_gp rx_bound env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD ruby $SRC/lib/run_exclusive.rb -- true >$rx/guard-probe.out 2>&1; rc=$?
if [ $rc = 0 ] && [ -n "$(ls -A "$rx_gps")" ]; then
  ok "run-exclusive: a start of the lib under test that names no lock uses a default under the area's guard folder, not the real one"
else
  echo "test/e2e/exclusive.sh: the guard does not hold for $SRC/lib/run_exclusive.rb (rc=$rc; under the guard folder: $(ls -A "$rx_gps" | tr '\n' ' ')). A case that lost its lock's name could reach the host's real lock, so the run stops here." >&2
  cat $rx/guard-probe.out >&2
  exit 2
fi

out=$($S run-exclusive -- sh -c 'echo ran; exit 7' 2>&1); rc=$?
[ $rc = 7 ] && [ "$out" = ran ] && ok "run-exclusive runs the command and exits with its status" || { bad "run-exclusive status (rc=$rc)"; echo "$out" | tail -2; }
out=$(TEAM_CONFIG=$T/no-such-team.yaml $S run-exclusive -- true 2>&1); rc=$?
[ $rc = 0 ] && [ -z "$out" ] && ok "run-exclusive needs no team file, and prints nothing when the lock is free" || { bad "run-exclusive without a team file (rc=$rc)"; echo "$out" | tail -2; }
out=$($S run-exclusive -- 'echo not a shell' 2>&1); rc=$?
[ $rc = 127 ] && ok "run-exclusive runs an argument list, never a shell string" || { bad "run-exclusive ran a shell string (rc=$rc)"; echo "$out" | tail -2; }

# Two runs wait while a third holds the lock; each says who holds it and since when; none overlaps.
m=$rx/marks; rm -f "$rx/go"
TEAM_ROLE=hx $S run-exclusive -- $rx/hold H $m $rx/go 2>$rx/h.err &
h=$!
rx_until "grep -q 'H start' $m 2>/dev/null"
for w in W1 W2; do
  TEAM_ROLE=$w $S run-exclusive -- sh -c 'echo "$0 start" >> "$1"; echo "$0 end" >> "$1"' $w $m 2>$rx/$w.err &
  eval "p$w=\$!"
done
rx_until "grep -q 'waiting for the lock' $rx/W1.err && grep -q 'waiting for the lock' $rx/W2.err"; waiting=$?
before=$(cat $m 2>/dev/null)
touch $rx/go; rx_wait $h; hrc=$?; rx_wait $pW1; w1rc=$?; rx_wait $pW2; w2rc=$?
# Each start is followed at once by its own end, H's first.
pairs=$(awk '{ if (NR % 2) { r = $1; if ($2 != "start") bad = 1 } else if ($1 != r || $2 != "end") bad = 1 } END { print (bad || NR != 6) ? "overlap" : "ok" }' $m 2>/dev/null)
[ $waiting = 0 ] && [ "$before" = "H start" ] && [ $hrc = 0 ] && [ $w1rc = 0 ] && [ $w2rc = 0 ] && [ "$pairs" = ok ] && [ "$(head -n 1 $m)" = "H start" ] \
  && ok "run-exclusive: two runs wait for the holder, then run one at a time, none overlapping" || { bad "run-exclusive: two waiting runs (waiting=$waiting h=$hrc w1=$w1rc w2=$w2rc)"; cat $m; cat $rx/W1.err $rx/W2.err; }
grep -q "held by hx[^(]* (pid [0-9]*, in .*), holding since [0-9-]*T[0-9:]*: $rx/hold H" $rx/W1.err && grep -q 'got the lock after' $rx/W1.err && ! grep -q -e 'not started' -e 'old-name' $rx/W1.err \
  && ok "run-exclusive: a waiting run says who holds the lock, since when, and when it got it" || { bad "run-exclusive: the waiting message"; cat $rx/W1.err; }

# A killed holder: TERM ends its command too, and releases the lock.
rm -f "$rx/go" "$rx/k.pid"
$S run-exclusive -- sh -c 'echo $$ > "$0"; while :; do sleep 0.2; done' $rx/k.pid 2>/dev/null &
h=$!
rx_until "[ -s $rx/k.pid ]"
$S run-exclusive -- sh -c 'echo ran > "$0"' $rx/k.ran 2>$rx/k.err &
w=$!
rx_until "grep -q 'waiting for the lock' $rx/k.err"; waiting=$?
kill -TERM $h; rx_wait $h; hrc=$?; rx_wait $w; wrc=$?
rx_until "! kill -0 $(cat $rx/k.pid) 2>/dev/null"; gone=$?
[ $waiting = 0 ] && [ $hrc = 143 ] && [ $wrc = 0 ] && [ "$(cat $rx/k.ran 2>/dev/null)" = ran ] && [ $gone = 0 ] \
  && ok "run-exclusive: TERM to the holder ends its command and releases the lock to the waiting run" || { bad "run-exclusive: TERM to the holder (waiting=$waiting h=$hrc w=$wrc gone=$gone)"; cat $rx/k.err; }
# SIGKILL to the run alone: the kernel drops the lock, so the waiting run starts. (The killed run's
# command is orphaned and may still run: documented. It is ended here by hand.)
rm -f "$rx/k.pid" "$rx/k.ran"
$S run-exclusive -- sh -c 'echo $$ > "$0"; while :; do sleep 0.2; done' $rx/k.pid 2>/dev/null &
h=$!
rx_until "[ -s $rx/k.pid ]"
$S run-exclusive -- sh -c 'echo ran > "$0"' $rx/k.ran 2>$rx/k.err &
w=$!
rx_until "grep -q 'waiting for the lock' $rx/k.err"; waiting=$?
kill -KILL $h; wait $h 2>/dev/null; rx_wait $w; wrc=$?
kill $(cat $rx/k.pid) 2>/dev/null
[ $waiting = 0 ] && [ $wrc = 0 ] && [ "$(cat $rx/k.ran 2>/dev/null)" = ran ] \
  && ok "run-exclusive: a holder killed with SIGKILL releases the lock to the waiting run" || { bad "run-exclusive: SIGKILL to the holder (waiting=$waiting w=$wrc)"; cat $rx/k.err; }
# A kill of the caller's process group, as the stop gate's time limit does: TERM, then KILL. The command
# ignores TERM. It must die with the run: in a group of its own it would run on without the lock, and
# the next run's start would fall between its start and its end (tl on #240).
rm -f "$rx/g.pid" "$rx/g.marks" "$rx/g.go"
perl -e 'setpgrp(0, 0); exec @ARGV' $S run-exclusive -- sh -c 'trap "" TERM; echo $$ > "$0"; echo "A start" >> "$1"; until [ -e "$2" ]; do sleep 0.1; done; echo "A end" >> "$1"' $rx/g.pid $rx/g.marks $rx/g.go 2>/dev/null &
g=$!
rx_until "[ -s $rx/g.pid ]"
gc=$(cat $rx/g.pid)
kill -TERM -- -$g; kill -0 $gc 2>/dev/null; survived=$?
kill -KILL -- -$g; wait $g 2>/dev/null
rx_until "! kill -0 $gc 2>/dev/null"; gone=$?
rx_bound $S run-exclusive -- sh -c 'echo "B start" >> "$0"' $rx/g.marks 2>/dev/null; brc=$?
# A command that ran on would record its end now.
touch $rx/g.go; sleep 0.5; kill -KILL $gc 2>/dev/null
marks=$(tr '\n' ' ' < $rx/g.marks)
[ $survived = 0 ] && [ $gone = 0 ] && [ $brc = 0 ] && [ "$marks" = "A start B start " ] \
  && ok "run-exclusive: TERM then KILL to the caller's group ends the command too, and the next run starts after it" || bad "run-exclusive: a kill of the group (survived=$survived gone=$gone next=$brc marks=$marks)"
# A stopped command acts on no signal until it is continued, so TERM to the run must continue it, or the
# lock stays held for the whole host (qa on #240: a background job that touched the terminal). The command
# handles TERM, as git does: on this system a stopped command with the default action dies of TERM anyway,
# so one without a handler would pass this case with or without the CONT.
rm -f "$rx/st.pid"
$S run-exclusive -- sh -c 'trap "exit 7" TERM; echo $$ > "$0"; kill -STOP $$; sleep 60' $rx/st.pid >/dev/null 2>&1 &
h=$!
rx_until '[ -s $rx/st.pid ] && ps -o stat= -p "$(cat $rx/st.pid)" | grep -q T'; stopped=$?
kill -TERM $h; rx_wait $h; hrc=$?
sc=$(cat $rx/st.pid 2>/dev/null); [ -n "$sc" ] && kill -KILL $sc 2>/dev/null
[ $stopped = 0 ] && [ $hrc = 7 ] && ok "run-exclusive: TERM to the run ends a stopped command and releases the lock" || bad "run-exclusive: a stopped command (stopped=$stopped run=$hrc)"
# In a terminal, the command stays in the foreground group: it can use the terminal instead of stopping
# there with the lock held, and Ctrl-C ends it (qa on #240). A pane of an interactive shell, as a person's.
rt=$rx/tty; mkdir -p $rt
tmux new-session -d -s rx-tty -x 120 -y 30 "env -u FABRIKITO_RUN_EXCLUSIVE_HELD FABRIKITO_RUN_LOCK=$rt/lock bash --norc --noprofile -i"
tmux send-keys -t "=rx-tty:" "$S run-exclusive -- sh -c 'stty -echo; echo set > $rt/set; sleep 60'; echo \$? > $rt/rc" Enter
rx_until "[ -e $rt/set ]"; used=$?
tmux send-keys -t "=rx-tty:" C-c
rx_until "[ -s $rt/rc ]"; ended=$?
trc=$(cat $rt/rc 2>/dev/null)
# Only a failure leaves a run here, stopped: ended by its exact pid from the record, or it would outlive the test.
rp=$(ruby -rjson -e 'print JSON.parse(File.read(ARGV[0]))["pid"]' $rt/lock.holder 2>/dev/null)
[ -n "$rp" ] && { pkill -KILL -P $rp 2>/dev/null; kill -KILL $rp 2>/dev/null; }
tmux kill-session -t "=rx-tty:" 2>/dev/null
[ $used = 0 ] && [ $ended = 0 ] && [ "$trc" = 130 ] && ok "run-exclusive: in a terminal the command can use it, and Ctrl-C ends the run with 130" || bad "run-exclusive: in a terminal (used=$used ended=$ended rc=$trc)"
# A background job that reads the terminal: the system stops its whole group, this run too, as any shell
# job, so fg still works. From another shell, TERM and then CONT to the run must end both, though CONT
# reaches only the run, and the lock must come free (the command handles TERM, as in the case above).
rt=$rx/ttybg; mkdir -p $rt
tmux new-session -d -s rx-ttybg -x 120 -y 30 "env -u FABRIKITO_RUN_EXCLUSIVE_HELD FABRIKITO_RUN_LOCK=$rt/lock bash --norc --noprofile -i"
tmux send-keys -t "=rx-ttybg:" "$S run-exclusive -- bash -c 'trap \"exit 5\" TERM; echo \$\$ > $rt/pid; read x' &" Enter
rx_until '[ -s $rt/pid ] && ps -o stat= -p "$(cat $rt/pid)" | grep -q T'; stopped=$?
rp=$(ruby -rjson -e 'print JSON.parse(File.read(ARGV[0]))["pid"]' $rt/lock.holder 2>/dev/null)
[ -n "$rp" ] && { kill -TERM $rp; kill -CONT $rp; }
rx_until "! kill -0 ${rp:-0} 2>/dev/null"; gone=$?
# Only a failure leaves these, stopped: ended by their exact pids, or they would outlive the test.
[ -n "$rp" ] && kill -KILL $rp 2>/dev/null; bc=$(cat $rt/pid 2>/dev/null); [ -n "$bc" ] && kill -KILL $bc 2>/dev/null
tmux kill-session -t "=rx-ttybg:" 2>/dev/null
[ $stopped = 0 ] && [ $gone = 0 ] && [ -n "$rp" ] && ok "run-exclusive: TERM then CONT to a background run stopped on the terminal ends it and its command" || bad "run-exclusive: a background run stopped on the terminal (stopped=$stopped gone=$gone run=$rp)"

# A holder record whose pid is gone (a SIGKILLed run leaves its record) names no one.
rm -f "$rx/go"
$S run-exclusive -- $rx/hold U $rx/u.marks $rx/go 2>/dev/null &
h=$!
rx_until "grep -q 'U start' $rx/u.marks 2>/dev/null"
sh -c 'exit 0' & dead=$!; wait $dead
printf '{"pid":%s,"who":"gone","since":"2000-01-01T00:00:00","cwd":"/","cmd":"x"}' $dead > $FABRIKITO_RUN_LOCK.holder
$S run-exclusive -- true 2>$rx/u.err &
w=$!
rx_until "grep -q 'waiting for the lock' $rx/u.err"
touch $rx/go; rx_wait $h; rx_wait $w
grep -q 'held by an unknown holder' $rx/u.err && ! grep -q 'gone' $rx/u.err \
  && ok "run-exclusive: a holder record whose pid is gone shows an unknown holder" || { bad "run-exclusive: a dead holder record"; cat $rx/u.err; }
# A holder record from another host (#704: a lock a team keeps in its state folder, carried with it) names a
# pid of that host, which may be a live one here: it names no one either. This host's id is lib/platform.rb's
# (exit 1: none can be read, and then no record can be told from another host's).
if [ "$(ruby $SRC/lib/platform.rb host-id >/dev/null 2>&1; echo $?)" = 1 ]; then
  skip "run-exclusive: a holder record from another host shows an unknown holder (#704)" "this host has no id that can be read"
else
  rm -f "$rx/go"
  $S run-exclusive -- $rx/hold H $rx/hh.marks $rx/go 2>/dev/null &
  h=$!
  rx_until "grep -q 'H start' $rx/hh.marks 2>/dev/null"
  printf '{"pid":%s,"host":"0000other0000","who":"elsewhere","since":"2000-01-01T00:00:00","cwd":"/","cmd":"x"}' $h > $FABRIKITO_RUN_LOCK.holder
  $S run-exclusive -- true 2>$rx/hh.err &
  w=$!
  rx_until "grep -q 'waiting for the lock' $rx/hh.err"
  touch $rx/go; rx_wait $h; rx_wait $w
  grep -q 'held by an unknown holder' $rx/hh.err && ! grep -q 'elsewhere' $rx/hh.err \
    && ok "run-exclusive: a holder record from another host shows an unknown holder (#704)" || { bad "run-exclusive: a holder record from another host"; cat $rx/hh.err; }
fi
# The record's fields come from another run: control characters are shown escaped, never sent to the
# terminal that reads the waiting message (sec on #240).
rm -f "$rx/go"
$S run-exclusive -- $rx/hold C $rx/c.marks $rx/go 2>/dev/null &
h=$!
rx_until "grep -q 'C start' $rx/c.marks 2>/dev/null"
printf '{"pid":%s,"who":"a\\u001b[31mb","since":"x","cwd":"/","cmd":"y"}' $h > $FABRIKITO_RUN_LOCK.holder
$S run-exclusive -- true 2>$rx/c.err &
w=$!
rx_until "grep -q 'waiting for the lock' $rx/c.err"
touch $rx/go; rx_wait $h; rx_wait $w
grep -qF 'a\x1B[31mb' $rx/c.err && ! LC_ALL=C grep -q "$(printf '\033')" $rx/c.err \
  && ok "run-exclusive: control characters in a holder record are shown escaped" || { bad "run-exclusive: control characters in a holder record"; cat -v $rx/c.err; }
# Unicode's format characters (bidi controls, zero-width ones) and its line and paragraph separators
# would reorder or split the waiting line: they are shown escaped too, as bytes, and ordinary text
# (é, ✓, CJK) is shown as it is (#443).
rm -f "$rx/go"
$S run-exclusive -- $rx/hold F $rx/f.marks $rx/go 2>/dev/null &
h=$!
rx_until "grep -q 'F start' $rx/f.marks 2>/dev/null"
printf '{"pid":%s,"who":"a\\u202eb\\u2066c","since":"x","cwd":"/d\\u200be\\u200ef","cmd":"g\\u2028h\\u2029i \\u00e9 \\u2713 \\u6f22\\u5b57"}' $h > $FABRIKITO_RUN_LOCK.holder
$S run-exclusive -- true 2>$rx/f.err &
w=$!
rx_until "grep -q 'waiting for the lock' $rx/f.err"
touch $rx/go; rx_wait $h; rx_wait $w
f_line=$(grep 'waiting for the lock' $rx/f.err)
f_raw=0
for f_c in '\342\200\256' '\342\201\246' '\342\200\213' '\342\200\216' '\342\200\250' '\342\200\251'; do
  LC_ALL=C grep -q "$(printf "$f_c")" $rx/f.err && f_raw=1
done
case $f_line in
  *'a\xE2\x80\xAEb\xE2\x81\xA6c'*'/d\xE2\x80\x8Be\xE2\x80\x8Ef'*'g\xE2\x80\xA8h\xE2\x80\xA9i é ✓ 漢字'*) f_esc=0 ;;
  *) f_esc=1 ;;
esac
[ $f_raw = 0 ] && [ $f_esc = 0 ] \
  && ok "run-exclusive: Unicode format characters and line separators in a holder record are shown escaped, on one line" \
  || { bad "run-exclusive: Unicode format characters in a holder record (raw=$f_raw escaped=$f_esc)"; LC_ALL=C cat -v $rx/f.err; }

# Nesting: a run-exclusive inside the command of another runs at once, instead of waiting for itself.
out=$(rx_bound $S run-exclusive -- $S run-exclusive -- sh -c 'echo nested' 2>&1); rc=$?
[ $rc = 0 ] && [ "$out" = nested ] && ok "run-exclusive inside run-exclusive runs at once (no wait for itself)" || { bad "nested run-exclusive (rc=$rc)"; echo "$out" | tail -2; }
# A stale variable (left in a tmux server started under the lock) whose pid is gone still waits.
rm -f "$rx/go" "$rx/s.ran"
$S run-exclusive -- $rx/hold S $rx/s.marks $rx/go 2>/dev/null &
h=$!
rx_until "grep -q 'S start' $rx/s.marks 2>/dev/null"
FABRIKITO_RUN_EXCLUSIVE_HELD=$FABRIKITO_RUN_LOCK:$dead $S run-exclusive -- sh -c 'echo ran > "$0"' $rx/s.ran 2>$rx/s.err &
w=$!
rx_until "grep -q 'waiting for the lock' $rx/s.err"; waiting=$?
early=$(cat $rx/s.ran 2>/dev/null)
touch $rx/go; rx_wait $h; rx_wait $w
[ $waiting = 0 ] && [ -z "$early" ] && [ "$(cat $rx/s.ran 2>/dev/null)" = ran ] \
  && ok "run-exclusive: a stale FABRIKITO_RUN_EXCLUSIVE_HELD whose holder is gone does not skip the lock" || { bad "run-exclusive: stale held variable (waiting=$waiting early=$early)"; cat $rx/s.err; }
# The same, when the record names the same dead pid as the variable: only the pid's being alive tells.
rm -f "$rx/go" "$rx/d.ran"
$S run-exclusive -- $rx/hold D $rx/d.marks $rx/go 2>/dev/null &
h=$!
rx_until "grep -q 'D start' $rx/d.marks 2>/dev/null"
printf '{"pid":%s,"who":"gone","since":"2000-01-01T00:00:00","cwd":"/","cmd":"x"}' $dead > $FABRIKITO_RUN_LOCK.holder
FABRIKITO_RUN_EXCLUSIVE_HELD=$FABRIKITO_RUN_LOCK:$dead $S run-exclusive -- sh -c 'echo ran > "$0"' $rx/d.ran 2>$rx/d.err &
w=$!
rx_until "grep -q 'waiting for the lock' $rx/d.err"; waiting=$?
early=$(cat $rx/d.ran 2>/dev/null)
touch $rx/go; rx_wait $h; rx_wait $w
[ $waiting = 0 ] && [ -z "$early" ] && [ "$(cat $rx/d.ran 2>/dev/null)" = ran ] \
  && ok "run-exclusive: a held variable and a record that name the same dead pid do not skip the lock" || { bad "run-exclusive: a dead pid in the variable and the record (waiting=$waiting early=$early)"; cat $rx/d.err; }
# No record means a nested call cannot see its parent holds the lock, and it would wait for itself with
# every other run behind it. So nothing runs, even the outer command (tl on #240).
mkdir -p $rx/nr/lock.holder
out=$(rx_bound env FABRIKITO_RUN_LOCK=$rx/nr/lock $S run-exclusive -- $S run-exclusive -- sh -c 'echo SHOULD-NOT-RUN' 2>&1); rc=$?
left=$(ls -A $rx/nr | grep -v -x -e lock -e lock.holder)
rmdir "$rx/nr/lock.holder"
after=$(rx_bound env FABRIKITO_RUN_LOCK=$rx/nr/lock $S run-exclusive -- sh -c 'echo ran' 2>&1); arc=$?
[ $rc = 1 ] && echo "$out" | grep -q 'could not write the holder record' && ! echo "$out" | grep -q SHOULD-NOT-RUN && [ -z "$left" ] && [ $arc = 0 ] && [ "$after" = ran ] \
  && ok "run-exclusive: a holder record it cannot write runs nothing, leaves no temporary file and frees the lock" || { bad "run-exclusive: an unwritable holder record (rc=$rc left=$left after=$arc)"; echo "$out" | tail -2; }
# Bytes that are not valid text (under LC_ALL=C, any that are not ASCII) reach the record, the waiting
# message and the nesting check. None may end the run in a stack trace.
out=$(rx_bound $S run-exclusive -- sh -c 'echo ran' "$(printf '\377')" 2>&1); rc=$?
[ $rc = 0 ] && [ "$out" = ran ] && ok "run-exclusive runs a command with an argument that is not valid UTF-8" || { bad "run-exclusive: an argument that is not valid UTF-8 (rc=$rc)"; echo "$out" | tail -2; }
out=$(FABRIKITO_RUN_EXCLUSIVE_HELD="$(printf '\377'):1" rx_bound $S run-exclusive -- sh -c 'echo ran' 2>&1); rc=$?
[ $rc = 0 ] && [ "$out" = ran ] && ok "run-exclusive takes the lock when the held variable is not valid UTF-8" || { bad "run-exclusive: a held variable that is not valid UTF-8 (rc=$rc)"; echo "$out" | tail -2; }
# Under LC_ALL=C, in a folder and with a lock whose names are not ASCII: a run, a nested run and a waiter.
rb=$rx/$(printf 'd\303\251'); mkdir -p $rb/w; rm -f "$rx/go"
out=$(cd $rb/w && LC_ALL=C FABRIKITO_RUN_LOCK=$rb/lock rx_bound $S run-exclusive -- $S run-exclusive -- sh -c 'echo nested' 2>&1); rc=$?
[ $rc = 0 ] && [ "$out" = nested ] && ok "run-exclusive under LC_ALL=C runs and nests in a folder whose name is not ASCII" || { bad "run-exclusive: LC_ALL=C and a name that is not ASCII (rc=$rc)"; echo "$out" | tail -2; }
(cd $rb/w && exec env FABRIKITO_RUN_LOCK=$rb/lock $S run-exclusive -- $rx/hold E $rx/e.marks $rx/go) 2>/dev/null &
h=$!
rx_until "grep -q 'E start' $rx/e.marks 2>/dev/null"
LC_ALL=C FABRIKITO_RUN_LOCK=$rb/lock $S run-exclusive -- true 2>$rx/e.err &
w=$!
rx_until "grep -q 'waiting for the lock' $rx/e.err"; waiting=$?
touch $rx/go; rx_wait $h; rx_wait $w; wrc=$?
[ $waiting = 0 ] && [ $wrc = 0 ] && ! grep -q 'Error\|\.rb:' $rx/e.err \
  && ok "run-exclusive under LC_ALL=C waits for a holder whose folder name is not ASCII" || { bad "run-exclusive: a waiter under LC_ALL=C (waiting=$waiting w=$wrc)"; cat $rx/e.err; }

# The lock is never taken through a link (#194's checks).
mkdir -p $rx/ln && ln -s $rx/ln-target $rx/ln/lock
out=$(FABRIKITO_RUN_LOCK=$rx/ln/lock $S run-exclusive -- sh -c 'echo SHOULD-NOT-RUN' 2>&1); rc=$?
[ $rc = 1 ] && echo "$out" | grep -qF "$rx/ln/lock is a symlink" && ! echo "$out" | grep -q SHOULD-NOT-RUN && [ ! -e $rx/ln-target ] \
  && ok "run-exclusive refuses a lock file that is a symlink, and runs nothing" || { bad "run-exclusive through a symlink (rc=$rc)"; echo "$out" | tail -2; }
: > $rx/hl-other; mkdir -p $rx/hl && ln $rx/hl-other $rx/hl/lock
out=$(FABRIKITO_RUN_LOCK=$rx/hl/lock $S run-exclusive -- sh -c 'echo SHOULD-NOT-RUN' 2>&1); rc=$?
[ $rc = 1 ] && echo "$out" | grep -qF "$rx/hl/lock is a symlink, a hard link" && echo "$out" | grep -qF "Do not delete this file: it may be the real one, with a second name made elsewhere. Remove the other name, or move this file aside" && ! echo "$out" | grep -qF "exact path" && ! echo "$out" | grep -q SHOULD-NOT-RUN \
  && ok "run-exclusive refuses a lock file that is a hard link, and runs nothing" || { bad "run-exclusive through a hard link (rc=$rc)"; echo "$out" | tail -2; }
mkdir -p $rx/ld-target && ln -s $rx/ld-target $rx/ld
out=$(FABRIKITO_RUN_LOCK=$rx/ld/lock $S run-exclusive -- sh -c 'echo SHOULD-NOT-RUN' 2>&1); rc=$?
[ $rc = 1 ] && echo "$out" | grep -qF "$rx/ld is a symlink or not a folder" && ! echo "$out" | grep -q SHOULD-NOT-RUN && [ -z "$(ls -A $rx/ld-target)" ] \
  && ok "run-exclusive refuses a lock folder that is a symlink, and makes nothing in it" || { bad "run-exclusive through a symlinked folder (rc=$rc)"; echo "$out" | tail -2; }
out=$(cd $rx && FABRIKITO_RUN_LOCK=rel/lock $S run-exclusive -- sh -c 'echo SHOULD-NOT-RUN' 2>&1); rc=$?
[ $rc = 64 ] && echo "$out" | grep -q 'must be an absolute path' && ! echo "$out" | grep -q SHOULD-NOT-RUN && [ ! -e $rx/rel ] \
  && ok "run-exclusive refuses a relative FABRIKITO_RUN_LOCK: it would name a different lock in each folder" || { bad "run-exclusive with a relative lock (rc=$rc)"; echo "$out" | tail -2; }
[ "$(fs_mode $(dirname $FABRIKITO_RUN_LOCK))" = 700 ] && ok "run-exclusive makes the lock's folder owner-only (700)" || bad "run-exclusive lock folder mode ($(fs_mode $(dirname $FABRIKITO_RUN_LOCK)))"
# Waiting runs get the lock in the order they arrived (#283). D holds it; W1..W4 start one after the other,
# each only once the one before it is waiting (a run's place is taken before it says it waits), and they
# must run in that order. Checked from the marks the commands record, never from timing.
qd=$FABRIKITO_RUN_LOCK.queue; rm -f "$rx/go" "$rx/ord.marks"
$S run-exclusive -- $rx/hold D $rx/ord.d $rx/go 2>/dev/null &
h=$!
rx_until "grep -q 'D start' $rx/ord.d 2>/dev/null"
for w in W1 W2 W3 W4; do
  $S run-exclusive -- sh -c 'echo "$0" >> "$1"' $w $rx/ord.marks 2>$rx/ord-$w.err &
  eval "p$w=\$!"
  rx_until "grep -q 'waiting for the lock' $rx/ord-$w.err"
  sleep 1.2 # runs that poll the lock every 2s would then be at different points of their cycle: first come, first served is not luck
done
nq=$(ls $qd 2>/dev/null | wc -l | tr -d " ")
touch $rx/go; rx_wait $h; rx_wait $pW1; r1=$?; rx_wait $pW2; r2=$?; rx_wait $pW3; r3=$?; rx_wait $pW4; r4=$?
[ "$(tr '\n' ' ' < $rx/ord.marks)" = "W1 W2 W3 W4 " ] && [ $r1 = 0 ] && [ $r2 = 0 ] && [ $r3 = 0 ] && [ $r4 = 0 ] && [ "$nq" = 4 ] \
  && ok "run-exclusive: four waiting runs get the lock in the order they arrived" || { bad "run-exclusive: arrival order (marks: $(tr '\n' ' ' < $rx/ord.marks), tickets=$nq, rc $r1 $r2 $r3 $r4)"; cat $rx/ord-W3.err; }
grep -q '2 earlier runs are waiting ahead of this one' $rx/ord-W3.err && ! grep -q 'earlier run' $rx/ord-W1.err && [ ! -e $qd ] \
  && ok "run-exclusive: a waiting run says how many are ahead of it, and the queue folder is gone when the last has run" || { bad "run-exclusive: the queue message or folder"; cat $rx/ord-W3.err $rx/ord-W1.err; ls -A $qd 2>&1; }
# A waiter that is killed gives up its place: TERM at once (its own exit removes the ticket), SIGKILL as soon as
# the next poll finds the ticket's lock dropped. The others still run in order, nothing blocks a later run,
# and no ticket is left. W1 (first in line) gets TERM, W2 SIGKILL; W3 and W4 must run, in that order.
rm -f "$rx/go" "$rx/kq.marks"
$S run-exclusive -- $rx/hold D $rx/kq.d $rx/go 2>/dev/null &
h=$!
rx_until "grep -q 'D start' $rx/kq.d 2>/dev/null"
for w in W1 W2 W3 W4; do
  $S run-exclusive -- sh -c 'echo "$0" >> "$1"' $w $rx/kq.marks 2>$rx/kq-$w.err &
  eval "p$w=\$!"
  rx_until "grep -q 'waiting for the lock' $rx/kq-$w.err"
  sleep 1.2 # runs that poll the lock every 2s would then be at different points of their cycle: first come, first served is not luck
done
kill -TERM $pW1; rx_wait $pW1; k1=$?
t1=$(ls $qd | wc -l | tr -d " ")
kill -KILL $pW2; wait $pW2 2>/dev/null
rx_until "[ \"\$(ls $qd | wc -l | tr -d ' ')\" = 2 ]"; t2=$?
touch $rx/go; rx_wait $h; rx_wait $pW3; k3=$?; rx_wait $pW4; k4=$?
after=$(rx_bound $S run-exclusive -- sh -c 'echo ran' 2>&1); arc=$?
[ $k1 = 143 ] && [ "$t1" = 3 ] && [ $t2 = 0 ] && [ "$(tr '\n' ' ' < $rx/kq.marks)" = "W3 W4 " ] && [ $k3 = 0 ] && [ $k4 = 0 ] && [ ! -e $qd ] && [ $arc = 0 ] && [ "$after" = ran ] \
  && ok "run-exclusive: a waiter killed by TERM or SIGKILL gives up its place, the others still run in order, nothing is left behind" || { bad "run-exclusive: killed waiters (k1=$k1 tickets after TERM=$t1, after KILL wait=$t2, marks: $(tr '\n' ' ' < $rx/kq.marks), k3=$k3 k4=$k4, after=$arc/$after)"; ls -A $qd 2>&1; }
# A waiter that is stopped (Ctrl-Z, kill -STOP) still holds its flock, so it must not hold up the line (tl on
# #284): each waiting run touches its ticket every poll, and one untouched for TICKET_STALE seconds is dropped.
# W1 is stopped at the front while D holds; D ends; W2 must run without W1 being continued. Then W1 is
# continued: it finds its ticket gone, takes a new place, and runs.
rm -f "$rx/go" "$rx/st.marks"
$S run-exclusive -- $rx/hold D $rx/st.d $rx/go 2>/dev/null &
h=$!
rx_until "grep -q 'D start' $rx/st.d 2>/dev/null"
for w in W1 W2; do
  $S run-exclusive -- sh -c 'echo "$0" >> "$1"' $w $rx/st.marks 2>$rx/st-$w.err &
  eval "p$w=\$!"
  rx_until "grep -q 'waiting for the lock' $rx/st-$w.err"
  sleep 1.2
done
t1=$(ls $qd | sort | head -1); rpid=${t1##*-}
kill -STOP $rpid
touch $rx/go; rx_wait $h
rx_wait $pW2; s2=$?
m2=$(tr '\n' ' ' < $rx/st.marks)
kill -CONT $rpid; rx_wait $pW1; s1=$?
[ $s2 = 0 ] && [ "$m2" = "W2 " ] && [ $s1 = 0 ] && [ "$(tr '\n' ' ' < $rx/st.marks)" = "W2 W1 " ] && [ ! -e $qd ] \
  && ok "run-exclusive: a stopped waiter at the front does not hold up the runs behind it, and runs after it is continued" || { bad "run-exclusive: stopped waiter (W2 rc=$s2 marks then: $m2, W1 rc=$s1, marks now: $(tr '\n' ' ' < $rx/st.marks))"; cat $rx/st-W1.err $rx/st-W2.err; ls -A $qd 2>&1; }
# A ticket whose run is gone, and things that are not tickets, never hold a run up; only names are removed.
# The queue is made owner-only, as the library makes it: under a umask of 0002 (Ubuntu's login default) a
# plain mkdir leaves it group-writable, the run refuses it, and the cases after this one meet that queue (#378).
mkdir -m 700 $qd; : > $qd/00000000000000000001-1; ln -s $rx/ord.marks $qd/00000000000000000002-2; mkdir $qd/00000000000000000003-3; : > $qd/.tmp-99; touch -t 202001010000 $qd/.tmp-99 # a .tmp younger than 5s may be a run about to lock it
before=$(cat $rx/ord.marks | wc -l)
out=$(rx_bound $S run-exclusive -- sh -c 'echo ran' 2>&1); rc=$?
[ $rc = 0 ] && [ "$out" = ran ] && [ ! -e $qd/00000000000000000001-1 ] && [ ! -e $qd/.tmp-99 ] && [ ! -L $qd/00000000000000000002-2 ] && [ -d $qd/00000000000000000003-3 ] && [ "$(cat $rx/ord.marks | wc -l)" = "$before" ] \
  && ok "run-exclusive: a stale ticket is not waited for and is removed, and a link or folder in the queue is never followed" || { bad "run-exclusive: stale tickets (rc=$rc)"; echo "$out" | tail -2; ls -A $qd; }
rmdir "$qd/00000000000000000003-3"; rmdir "$qd" 2>/dev/null
# The old names (#273): FACTORY_RUN_LOCK and FACTORY_RUN_EXCLUSIVE_HELD, and the folder software-factory/,
# still work in 0.4.0 (the release after 0.4.0 is to remove them), so a checkout from before the rename
# and this one exclude each other and nest.
# The old variables name the same file the new ones do.
echo "--- run-exclusive: the old names, for one release (#273)"
rm -f "$rx/go"; mkdir -p $rx/ol
FABRIKITO_RUN_LOCK=$rx/ol/lock $S run-exclusive -- $rx/hold H $rx/ol.marks $rx/go 2>/dev/null &
h=$!
rx_until "grep -q 'H start' $rx/ol.marks 2>/dev/null"
env -u FABRIKITO_RUN_LOCK FACTORY_RUN_LOCK=$rx/ol/lock $S run-exclusive -- sh -c 'echo "$0" >> "$1"' O $rx/ol.marks 2>$rx/ol.err &
po=$!
rx_until "grep -q 'waiting for the lock' $rx/ol.err"
FABRIKITO_RUN_LOCK=$rx/ol/lock FACTORY_RUN_LOCK=$rx/ol-other/lock $S run-exclusive -- sh -c 'echo "$0" >> "$1"' N $rx/ol.marks 2>$rx/ol-new.err &
pn=$!
rx_until "grep -q 'waiting for the lock' $rx/ol-new.err"
touch $rx/go; rx_wait $h; rx_wait $po; ro=$?; rx_wait $pn; rn=$?
grep -q "waiting for the lock ($rx/ol/lock)" $rx/ol.err && [ $ro = 0 ] && [ $rn = 0 ] && grep -qx O $rx/ol.marks && grep -qx N $rx/ol.marks \
  && ok "run-exclusive: the old FACTORY_RUN_LOCK names the lock when the new variable is not set" || { bad "run-exclusive: old lock variable (rc $ro $rn)"; cat $rx/ol.err; }
grep -q "waiting for the lock ($rx/ol/lock)" $rx/ol-new.err && [ ! -e $rx/ol-other ] \
  && ok "run-exclusive: when both are set the new FABRIKITO_RUN_LOCK wins, and the old one's file is never made" || { bad "run-exclusive: new variable wins"; cat $rx/ol-new.err; ls -A $rx/ol-other 2>&1; }
out=$(cd $rx && env -u FABRIKITO_RUN_LOCK FACTORY_RUN_LOCK=rel/lock $S run-exclusive -- true 2>&1); rc=$?
[ $rc = 64 ] && echo "$out" | grep -qF "FACTORY_RUN_LOCK must be an absolute path" \
  && ok "run-exclusive: a refusal of a relative old variable names the variable that was set" || { bad "run-exclusive: relative old variable (rc=$rc)"; echo "$out"; }
# The value is read into h first (#378): POSIX leaves the order of a command's prefix assignments open, and
# dash (Ubuntu's sh) empties the new variable before it expands the old one's value, so the inner run saw no parent.
out=$(FABRIKITO_RUN_LOCK=$rx/ol/lock rx_bound $S run-exclusive -- sh -c 'h=$FABRIKITO_RUN_EXCLUSIVE_HELD; FABRIKITO_RUN_EXCLUSIVE_HELD= FACTORY_RUN_EXCLUSIVE_HELD=$h '"$S"' run-exclusive -- echo inner' 2>&1); rc=$?
[ $rc = 0 ] && [ "$out" = inner ] && ok "run-exclusive: the old FACTORY_RUN_EXCLUSIVE_HELD of the parent run lets a run inside it start" || { bad "run-exclusive: old held variable (rc=$rc)"; echo "$out" | tail -2; }

# The default lock on each platform (#378): Platform.lock_dir under the home folder of the user database
# (the shim's stand-in), never $HOME, which names another folder here. A home that has none of the folders
# on the way to it (a new Linux user has no .local) gets them made owner-only, and the run goes on. The
# old place (software-factory/) is macOS's only: no Linux host ever had a lock there. Under a umask of
# 0002, a login's default on Ubuntu, the run still makes its folder and its queue owner-only and accepts
# them, and still refuses a queue that is open to its group.
echo "--- run-exclusive: the default lock on this platform (#378)"
fe=$rx/fe; mkdir -p $fe/home $fe/env-home
fe_ld=$(ruby $SRC/lib/platform.rb lock-dir $fe/home); fe_lock=$fe_ld/run-exclusive.lock
[ "$FAB_OS" = macos ] && fe_old="${fe_ld%/fabrikito}/software-factory/run-exclusive.lock" || fe_old=$fe_lock
rx_fe() { (umask 0002; HOME=$fe/env-home FAKE_HOME=$fe/home exec env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD ruby $rx/shim.rb $SRC/lib/run_exclusive.rb -- "$@"); }
out=$(rx_fe sh -c 'echo "$FABRIKITO_RUN_EXCLUSIVE_HELD"; echo "$FACTORY_RUN_EXCLUSIVE_HELD"' 2>&1); rc=$?
pid=$(echo "$out" | sed -n 1p); pid=${pid##*:}
fe_modes=; fe_open=0; d=$fe_ld; while [ "$d" != $fe/home ] && [ "$d" != / ]; do fm=$(fs_mode "$d"); fe_modes="$fe_modes ${d#$fe/home/}:$fm"; [ "$fm" = 700 ] || fe_open=1; d=$(dirname "$d"); done
[ $rc = 0 ] && [ "$(echo "$out" | sed -n 1p)" = "$fe_lock:$pid" ] && [ "$(echo "$out" | sed -n 2p)" = "$fe_old:$pid" ] && [ $fe_open = 0 ] && [ -z "$(ls -A $fe/env-home)" ] \
  && ok "run-exclusive: on the default lock, under a home with none of its folders, the run makes them owner-only and runs its command (lock $fe_lock, old name $fe_old)" \
  || { bad "run-exclusive: the default lock under a bare home (rc=$rc modes:$fe_modes)"; echo "$out" | tail -3; ls -A $fe/env-home; }
[ "$FAB_OS" = macos ] || [ ! -e "$(dirname "$fe_ld")/software-factory" ] \
  && ok "run-exclusive: the old folder (software-factory/) is made on macOS only" || bad "run-exclusive: the old folder was made on $FAB_OS"
# Two runs on that default lock exclude each other, in the order they came, and the waiting one's queue is owner-only.
m=$rx/fe.marks; rm -f "$rx/go" "$m"
rx_fe $rx/hold H $m $rx/go 2>/dev/null &
ph=$!
rx_until "grep -q 'H start' $m 2>/dev/null"
rx_fe $rx/hold W $m $rx/go 2>$rx/fe-w.err &
pw=$!
rx_until "grep -qF 'waiting for the lock ($fe_lock)' $rx/fe-w.err"; waiting=$?
qmode=$(fs_mode "$fe_lock.queue")
touch $rx/go; rx_wait $ph; rh=$?; rx_wait $pw; rw=$?
[ $waiting = 0 ] && [ "$qmode" = 700 ] && [ $rh = 0 ] && [ $rw = 0 ] && [ "$(tr '\n' ' ' < $m)" = "H start H end W start W end " ] && [ ! -e "$fe_lock.queue" ] \
  && ok "run-exclusive: two runs on the default lock exclude each other under a umask of 0002, with the queue owner-only" || { bad "run-exclusive: two runs on the default lock (waiting=$waiting queue mode=$qmode rc $rh $rw marks: $(tr '\n' ' ' < $m 2>/dev/null))"; cat $rx/fe-w.err; }
# A queue open to its group is still refused, under that umask as under any other. Made with an explicit
# mode, which the umask does not narrow.
mkdir -p $rx/gw && mkdir -m 770 $rx/gw/lock.queue
out=$(umask 0002; FABRIKITO_RUN_LOCK=$rx/gw/lock rx_bound $S run-exclusive -- sh -c 'echo SHOULD-NOT-RUN' 2>&1); rc=$?
[ "$(fs_mode $rx/gw/lock.queue)" = 770 ] && [ $rc = 1 ] && echo "$out" | grep -qF "$rx/gw/lock.queue is owned by another user or open to others" && ! echo "$out" | grep -q SHOULD-NOT-RUN \
  && ok "run-exclusive: under a umask of 0002, a queue open to its group is refused and nothing runs" || { bad "run-exclusive: a group-writable queue (rc=$rc mode $(fs_mode $rx/gw/lock.queue))"; echo "$out" | tail -2; }
# Only the default lock gets its folders made: a lock named by the variable whose folder's parent is
# missing is refused as before, since a typo there would otherwise make a lock nobody else finds.
out=$(FABRIKITO_RUN_LOCK=$rx/np/a/lock rx_bound $S run-exclusive -- sh -c 'echo SHOULD-NOT-RUN' 2>&1); rc=$?
[ $rc = 1 ] && echo "$out" | grep -qF "cannot make $rx/np/a" && ! echo "$out" | grep -q SHOULD-NOT-RUN && [ ! -e $rx/np ] \
  && ok "run-exclusive: a named lock whose folder's parent is missing is refused, and nothing is made" || { bad "run-exclusive: a named lock under a missing folder (rc=$rc)"; echo "$out" | tail -2; }

# The lock folder must be the user's own and closed to others (#392), as the queue already is: whoever
# can write in it can replace the lock file, and two runs would then hold two different locks. Checked
# for every lock folder: one named by the variable, the default one and the old-name one. Each case
# counts the runs whose command started: none on a refusal, one on a pass.
echo "--- run-exclusive: the lock folder is the user's own and closed to others (#392)"
lo=$rx/lo; mkdir -m 700 $lo
# rx_lo <case> <lock>: runs a command that marks $lo/<case>.marks, and leaves out, rc and runs.
rx_lo() { local c=$1 l=$2; out=$(FABRIKITO_RUN_LOCK="$l" rx_bound $S run-exclusive -- sh -c 'echo ran >> "$1"' x "$lo/$c.marks" 2>&1); rc=$?; runs=$(cat "$lo/$c.marks" 2>/dev/null | wc -l | tr -d ' '); }
for lo_m in 770 703; do
  mkdir -m $lo_m $lo/m$lo_m; rx_lo m$lo_m $lo/m$lo_m/lock
  [ "$(fs_mode $lo/m$lo_m)" = $lo_m ] && [ $rc = 1 ] && [ "$runs" = 0 ] && echo "$out" | grep -qF "$lo/m$lo_m can be written by its group or by others (mode $lo_m), and the lock is never taken in it" && echo "$out" | grep -qF "chmod go-w $lo/m$lo_m" && [ ! -e $lo/m$lo_m/lock ] \
    && ok "run-exclusive: a named lock in a folder of mode $lo_m is refused, naming the folder and the fix, and no run starts" || { bad "run-exclusive: a named lock in a folder of mode $lo_m (rc=$rc runs=$runs)"; echo "$out" | tail -2; }
done
# The fix it prints is a command to paste, and macOS's default lock folder is under "Application Support":
# a folder whose name has a space is quoted in it, and the printed command, run as it is, lets the next run
# start. The name has a letter that is not ASCII too, which must come out whole: a command copied from the
# screen is what gets pasted.
lo_sp="$lo/two wörds"; mkdir -m 770 "$lo_sp"; rx_lo sp "$lo_sp/lock"
# Whole on the screen: a letter quoted byte by byte would still run here, from the captured bytes, but
# the line would not be valid UTF-8, and the screen would show replacement marks in its place.
lo_fix=$(echo "$out" | LC_ALL=C sed -n 's/.*(\(chmod go-w .*\)), or move it aside.*/\1/p'); lo_rc_sp=$rc; lo_runs_sp=$runs
lo_whole=$(printf '%s' "$lo_fix" | ruby -e 'print STDIN.read.force_encoding("UTF-8").valid_encoding?')
[ -n "$lo_fix" ] && sh -c "$lo_fix" 2>/dev/null; lo_m_sp=$(fs_mode "$lo_sp"); rx_lo sp "$lo_sp/lock"
[ $lo_rc_sp = 1 ] && [ "$lo_runs_sp" = 0 ] && [ "$lo_whole" = true ] && [ "$lo_m_sp" = 750 ] && [ $rc = 0 ] && [ "$runs" = 1 ] \
  && ok "run-exclusive: the fix printed for a refused folder whose name has a space and a letter that is not ASCII works when pasted, and the next run starts" || { bad "run-exclusive: the printed fix for a folder with a space and a letter that is not ASCII (rc1=$lo_rc_sp runs1=$lo_runs_sp fix=[$lo_fix] whole=$lo_whole mode=$lo_m_sp rc=$rc runs=$runs)"; echo "$out" | tail -2; }
# A folder whose name is not UTF-8 is refused with the message too, never a stack trace (the rule above
# utf8() in the library). Linux filesystems take such a name; APFS refuses it, and there the case is a skip.
lo_u8="$lo/u8-$(printf '\377')"
if mkdir -m 770 "$lo_u8" 2>/dev/null; then
  # With the held variable naming another lock, so the nesting check, which runs before the folder's
  # checks, compares that name with a lock path that is not UTF-8 (tl on #568).
  FABRIKITO_RUN_EXCLUSIVE_HELD="$rx/other.lock.2:$$" rx_lo u8 "$lo_u8/lock"
  [ $rc = 1 ] && [ "$runs" = 0 ] && echo "$out" | grep -aqF "can be written by its group or by others (mode 770), and the lock is never taken in it" && ! echo "$out" | grep -aqE 'Error|\.rb:[0-9]+:in ' \
    && ok "run-exclusive: a refused lock folder whose name is not UTF-8 gets the message, not a stack trace, and no run starts" || { bad "run-exclusive: a refused lock folder whose name is not UTF-8 (rc=$rc runs=$runs)"; echo "$out" | tail -3; }
else
  skip "run-exclusive: a refused lock folder whose name is not UTF-8 gets the message, not a stack trace, and no run starts" "this filesystem refuses a name that is not UTF-8"
fi
# The same on every platform, with a folder that is not there yet: the nesting check, with the held
# variable naming another lock's slot, meets a lock path that is not UTF-8 before anything is made
# (tl on #568). The run then makes the folder and runs (Linux), or is refused making it (APFS), with the
# message either way, never a stack trace.
FABRIKITO_RUN_EXCLUSIVE_HELD="$rx/other.lock.2:$$" rx_lo u8n "$lo/u8n-$(printf '\377')/lock"
! echo "$out" | grep -aqE 'Error|\.rb:[0-9]+:in ' && { { [ $rc = 0 ] && [ "$runs" = 1 ]; } || { [ $rc = 1 ] && [ "$runs" = 0 ] && echo "$out" | grep -aqF "cannot make"; }; } \
  && ok "run-exclusive: a held variable naming another lock's slot, with a lock path that is not UTF-8, gets a run or the message, never a stack trace" || { bad "run-exclusive: the nesting check with a lock path that is not UTF-8 (rc=$rc runs=$runs)"; echo "$out" | tail -3; }
# Another user's folder: one that exists everywhere and that the system owns. Where the user running the
# e2e owns it (a run as root), there is no such folder to use, and the case is a counted skip.
if [ "$(ruby -e 'print File.stat("/usr").uid == Process.uid')" = false ]; then
  rx_usr=/usr/fab-e2e-$$.lock # pid-name-ok: never made, the case checks that it is refused
  rx_lo usr $rx_usr
  [ $rc = 1 ] && [ "$runs" = 0 ] && echo "$out" | grep -qF "/usr is owned by another user, and the lock is never taken in it" && [ ! -e $rx_usr ] \
    && ok "run-exclusive: a named lock in another user's folder is refused, naming the folder and the fix, and no run starts" || { bad "run-exclusive: a named lock in another user's folder (rc=$rc runs=$runs)"; echo "$out" | tail -2; }
else
  skip "run-exclusive: a named lock in another user's folder is refused, naming the folder and the fix, and no run starts" "the e2e runs as the owner of /usr"
fi
# Passes: a folder the run makes itself (owner-only, as before) and one that exists and only its owner can
# write (755).
rx_lo made $lo/made/lock; lo_made=$(fs_mode $lo/made 2>/dev/null)
mkdir -m 755 $lo/m755; rx_lo m755 $lo/m755/lock; lo_rc755=$rc; lo_runs755=$runs
rx_lo made $lo/made/lock
[ "$lo_made" = 700 ] && [ $lo_rc755 = 0 ] && [ "$lo_runs755" = 1 ] && [ $rc = 0 ] && [ "$runs" = 2 ] \
  && ok "run-exclusive: a lock folder the run makes (700) and an existing one only its owner can write (755) are accepted, and each run starts once" || { bad "run-exclusive: accepted lock folders (made=$lo_made rc755=$lo_rc755 runs755=$lo_runs755 rc=$rc runs=$runs)"; echo "$out" | tail -2; }
# The default lock's folder, under a stand-in home.
lo_h=$rx/lo-home; lo_ld=$(ruby $SRC/lib/platform.rb lock-dir $lo_h); mkdir -p "$(dirname "$lo_ld")" && mkdir -m 770 "$lo_ld"
out=$(FAKE_HOME=$lo_h rx_bound env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD ruby $rx/shim.rb $SRC/lib/run_exclusive.rb -- sh -c 'echo ran >> "$1"' x $lo/def.marks 2>&1); rc=$?
runs=$(cat $lo/def.marks 2>/dev/null | wc -l | tr -d ' ')
[ $rc = 1 ] && [ "$runs" = 0 ] && echo "$out" | grep -qF "$lo_ld can be written by its group or by others (mode 770)" && [ ! -e "$lo_ld/run-exclusive.lock" ] \
  && ok "run-exclusive: the default lock's folder open to its group is refused, and no run starts" || { bad "run-exclusive: the default lock's folder open to its group (rc=$rc runs=$runs)"; echo "$out" | tail -2; }
# The old-name folder (macOS only, where the old lock is taken too): refused once the new lock is held, so
# the new lock's holder record goes with the run.
if [ "$FAB_OS" = macos ]; then
  lo_h=$rx/lo-old; lo_ld=$(ruby $SRC/lib/platform.rb lock-dir $lo_h); lo_old="$(dirname "$lo_ld")/software-factory"
  mkdir -p "$(dirname "$lo_ld")" && mkdir -m 770 "$lo_old"
  out=$(FAKE_HOME=$lo_h rx_bound env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD ruby $rx/shim.rb $SRC/lib/run_exclusive.rb -- sh -c 'echo ran >> "$1"' x $lo/old.marks 2>&1); rc=$?
  runs=$(cat $lo/old.marks 2>/dev/null | wc -l | tr -d ' ')
  [ $rc = 1 ] && [ "$runs" = 0 ] && echo "$out" | grep -qF "$lo_old can be written by its group or by others (mode 770)" && [ ! -e "$lo_ld/run-exclusive.lock.holder" ] && [ ! -e "$lo_old/run-exclusive.lock" ] \
    && ok "run-exclusive: the old-name lock's folder open to its group is refused, no run starts, and no holder record is left" || { bad "run-exclusive: the old-name lock's folder open to its group (rc=$rc runs=$runs)"; echo "$out" | tail -2; ls -A "$lo_ld" "$lo_old"; }
else
  skip "run-exclusive: the old-name lock's folder open to its group is refused, no run starts, and no holder record is left" "the old-name lock is macOS's only"
fi

# An ACL can let others write in a folder whose mode bits are owner-only (#405), so it is read too, through
# the platform layer: macOS's chmod +a, and Linux's setfacl, which shows in the mode's group bits as its
# mask and so was refused before, but named as a mode. The refusal names the ACL's entries and the fix
# for the platform; the fix, pasted, lets the next run start. An ACL that only lets others read, or that
# denies them, is no reason to refuse.
echo "--- run-exclusive: a lock folder that an ACL opens to others (#405)"
lo_acl_w=; lo_acl_r=
if [ "$FAB_OS" = macos ]; then
  lo_acl_w="group:everyone allow add_file,delete_child"; lo_acl_fix="chmod -R -N"
  mkdir -m 700 $lo/acw && chmod +a "$lo_acl_w" $lo/acw
  # The deny entry names another user: one for everyone would deny the owner too, and the e2e's cleanup
  # could not remove the folder.
  mkdir -m 700 $lo/acr && chmod +a "group:everyone allow list,search,readattr" $lo/acr && chmod +a "user:nobody deny delete" $lo/acr && lo_acl_r=1
elif command -v setfacl >/dev/null 2>&1 && mkdir -m 700 $lo/acw $lo/acr && setfacl -m u:nobody:rwx $lo/acw 2>/dev/null; then
  lo_acl_w="user:$(id -u nobody):rwx"; lo_acl_fix="setfacl -b"
  setfacl -m u:nobody:r-x $lo/acr && lo_acl_r=1
fi
if [ -n "$lo_acl_w" ]; then
  rx_lo acw $lo/acw/lock; lo_rc_acw=$rc; lo_runs_acw=$runs; lo_out_acw=$out
  lo_fix=$(echo "$out" | LC_ALL=C sed -n "s/.*(\($lo_acl_fix .*\)), or move it aside.*/\1/p")
  [ -n "$lo_fix" ] && sh -c "$lo_fix" 2>/dev/null; rx_lo acw $lo/acw/lock
  [ $lo_rc_acw = 1 ] && [ "$lo_runs_acw" = 0 ] && echo "$lo_out_acw" | grep -qF "$lo/acw has an ACL that lets others write in it ($lo_acl_w), and the lock is never taken in it" \
    && [ "$lo_fix" = "$lo_acl_fix $lo/acw" ] && [ $rc = 0 ] && [ "$runs" = 1 ] \
    && ok "run-exclusive: a lock folder whose ACL lets others write in it is refused, naming the entry and the fix, and the fix pasted lets the next run start" || { bad "run-exclusive: a lock folder whose ACL lets others write in it (rc1=$lo_rc_acw runs1=$lo_runs_acw fix=[$lo_fix] rc=$rc runs=$runs)"; echo "$lo_out_acw" | tail -2; echo "$out" | tail -2; }
else
  skip "run-exclusive: a lock folder whose ACL lets others write in it is refused, naming the entry and the fix, and the fix pasted lets the next run start" "this host has no setfacl, or this filesystem takes no ACL"
fi
if [ -n "$lo_acl_r" ]; then
  rx_lo acr $lo/acr/lock
  [ $rc = 0 ] && [ "$runs" = 1 ] \
    && ok "run-exclusive: a lock folder whose ACL only lets others read it, or denies them, is accepted, and the run starts" || { bad "run-exclusive: a lock folder whose ACL only lets others read (rc=$rc runs=$runs)"; echo "$out" | tail -2; }
else
  skip "run-exclusive: a lock folder whose ACL only lets others read it, or denies them, is accepted, and the run starts" "this host has no setfacl, or this filesystem takes no ACL"
fi
# On Linux an ACL's mask shows in the lock folder's own mode group bits too (#459, as #430 for its parent):
# a lock folder whose ACL gives write to its owner alone shows mode 770 and is accepted, since its group's
# own entry gives no write. Its group's own entry giving write, with a mask (a named user's entry makes
# one), and a named group's entry are refused by the ACL check, naming the entry (by number: #430 reads
# the ACL with getfacl --numeric), and with no ACL tool the mode is read as before.
if [ "$FAB_OS" = linux ] && command -v setfacl >/dev/null 2>&1 && mkdir -m 700 $lo/lself $lo/lgo $lo/lgn $lo/lsng $lo/lsngbin && setfacl -m "u:$(id -un):rwx" $lo/lself 2>/dev/null \
   && setfacl -m "g::rwx,u:$(id -un):rwx" $lo/lgo && setfacl -m "g:$(id -gn):rwx" $lo/lgn && setfacl -m "u:$(id -un):rwx" $lo/lsng; then
  printf '#!/bin/sh\nexit 1\n' > $lo/lsngbin/getfacl && chmod +x $lo/lsngbin/getfacl
  rx_lo lgo $lo/lgo/lock; lo_rc_lgo=$rc; lo_runs_lgo=$runs; lo_out_lgo=$out
  rx_lo lgn $lo/lgn/lock; lo_rc_lgn=$rc; lo_runs_lgn=$runs; lo_out_lgn=$out
  PATH=$lo/lsngbin:$PATH rx_lo lsng $lo/lsng/lock; lo_rc_lsng=$rc; lo_runs_lsng=$runs; lo_out_lsng=$out
  rx_lo lself $lo/lself/lock
  [ "$(fs_mode $lo/lself)" = 770 ] && [ $rc = 0 ] && [ "$runs" = 1 ] \
    && ok "run-exclusive: on Linux, a lock folder whose ACL gives write to its owner alone (mode 770, its mask) is accepted, and the run starts" || { bad "run-exclusive: a lock folder whose ACL gives write to its owner alone (mode $(fs_mode $lo/lself), rc=$rc runs=$runs)"; echo "$out" | tail -2; }
  [ $lo_rc_lgo = 1 ] && [ "$lo_runs_lgo" = 0 ] && echo "$lo_out_lgo" | grep -qF "$lo/lgo has an ACL that lets others write in it (group::rwx)" \
    && [ $lo_rc_lgn = 1 ] && [ "$lo_runs_lgn" = 0 ] && echo "$lo_out_lgn" | grep -qF "$lo/lgn has an ACL that lets others write in it (group:$(id -g):rwx)" \
    && [ $lo_rc_lsng = 1 ] && [ "$lo_runs_lsng" = 0 ] && echo "$lo_out_lsng" | grep -qF "$lo/lsng can be written by its group or by others (mode 770)" && echo "$lo_out_lsng" | grep -qF "its ACL was not read (getfacl failed)" \
    && ok "run-exclusive: on Linux, a lock folder whose ACL gives write to its own group or a named group is still refused, and with a failing ACL tool its mode is read as before" || { bad "run-exclusive: a lock folder whose ACL gives a group write, or a failing ACL tool (group:: rc=$lo_rc_lgo; named rc=$lo_rc_lgn; no tool rc=$lo_rc_lsng)"; echo "$lo_out_lgo" | tail -1; echo "$lo_out_lgn" | tail -1; echo "$lo_out_lsng" | tail -1; }
else
  skip "run-exclusive: on Linux, a lock folder whose ACL gives write to its owner alone (mode 770, its mask) is accepted, and the run starts" "Linux only, with setfacl and a filesystem that takes an ACL"
  skip "run-exclusive: on Linux, a lock folder whose ACL gives write to its own group or a named group is still refused, and with a failing ACL tool its mode is read as before" "Linux only, with setfacl and a filesystem that takes an ACL"
fi
# Each platform's reading of an ACL, on either platform (the cases above see only this host's): the text
# its tool prints, given as a file. Only allow entries that let someone else add, remove or rename an
# entry, or change the ACL or the owner, count; the owner's own entries do not.
printf '%s\n' "drwx------+ 2 me  staff  64 Dec  7 07:24 /x/a" " 0: user:me allow add_file,delete_child" " 1: group:everyone deny delete" \
  " 2: group:staff allow list,search,readattr" " 3: FFFFEEEE-DDDD-CCCC-BBBB-AAAAFFFFFFFE allow add_subdirectory,file_inherit,directory_inherit" \
  " 4: group:everyone allow readattr,writesecurity" > $lo/acl-mac.txt
printf '%s\n' "user::rwx" "user:me:rwx" "user:nobody:rwx" "group::r-x" "group:adm:rwx	#effective:r-x" "mask::r-x" "other::---" > $lo/acl-lin-masked.txt
printf '%s\n' "user::rwx" "user:nobody:rwx" "group::---" "group:adm:-wx" "mask::rwx" "other::---" > $lo/acl-lin.txt
lo_pm=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-mac.txt macos me 2>&1 | tr '\n' '|')
lo_plm=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-lin-masked.txt linux me 2>&1 | tr '\n' '|')
lo_pl=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-lin.txt linux me 2>&1 | tr '\n' '|')
[ "$lo_pm" = "FFFFEEEE-DDDD-CCCC-BBBB-AAAAFFFFFFFE allow add_subdirectory,file_inherit,directory_inherit|group:everyone allow readattr,writesecurity|" ] && [ "$lo_plm" = "" ] && [ "$lo_pl" = "user:nobody:rwx|group:adm:-wx|" ] \
  && ok "platform: an ACL's entries that let others write are read from macOS's ls -le and Linux's getfacl, on either platform" || bad "platform: reading an ACL's entries (mac=[$lo_pm] linux-masked=[$lo_plm] linux=[$lo_pl])"
# For the folder the lock folder is in, what counts is adding or removing a folder: add_file alone does not.
lo_pp=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-mac.txt macos me parent 2>&1 | tr '\n' '|')
printf '%s\n' " 0: group:everyone allow list,add_file" " 1: group:staff allow delete_child" > $lo/acl-mac-p.txt
lo_pp2=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-mac-p.txt macos me parent 2>&1 | tr '\n' '|')
[ "$lo_pp" = "FFFFEEEE-DDDD-CCCC-BBBB-AAAAFFFFFFFE allow add_subdirectory,file_inherit,directory_inherit|group:everyone allow readattr,writesecurity|" ] && [ "$lo_pp2" = "group:staff allow delete_child|" ] \
  && ok "platform: for the folder a lock folder is in, an ACL counts when it lets others add or remove a folder, not a file" || bad "platform: reading a parent folder's ACL (pp=[$lo_pp] pp2=[$lo_pp2])"
# macOS prints an entry a folder inherited with "inherited" after its name: the owner's own inherited entry
# is still the owner's, so a lock folder made in a folder whose ACL the owner gave inheritable rights is no
# reason to refuse. A lock file's own ACL counts when it lets others remove the file, or change its ACL or
# owner (macOS's delete right on a file needs no write on its folder). On Linux only the folder's w lets
# a user remove a file, and the folder is read above, so a file's ACL there counts for nothing.
printf '%s\n' " 0: user:me inherited allow add_file,delete_child,file_inherit,directory_inherit" " 1: group:staff inherited allow add_file" > $lo/acl-mac-i.txt
printf '%s\n' "-rw-------+ 1 me  staff  0 Dec  7 07:24 /x/a/lock" " 0: user:me allow delete" " 1: group:everyone allow read,write,append" \
  " 2: group:staff inherited allow delete" " 3: user:nobody allow writesecurity" " 4: group:everyone deny chown" > $lo/acl-mac-f.txt
lo_pi=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-mac-i.txt macos me 2>&1 | tr '\n' '|')
lo_pf=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-mac-f.txt macos me file 2>&1 | tr '\n' '|')
lo_plf=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-lin.txt linux me file 2>&1 | tr '\n' '|')
[ "$lo_pi" = "group:staff inherited allow add_file|" ] && [ "$lo_pf" = "group:staff inherited allow delete|user:nobody allow writesecurity|" ] && [ "$lo_plf" = "" ] \
  && ok "platform: the owner's own inherited ACL entry is the owner's, and a lock file's ACL counts when it lets others remove it or change its ACL or owner" || bad "platform: inherited entries and a lock file's ACL (inherited=[$lo_pi] file=[$lo_pf] linux-file=[$lo_plf])"
# The parent is read with two names that do not count: its owner and the user who runs the lock, who is
# no threat to it. A root-owned folder whose ACL gives that user rights (as Finder's Sharing & Permissions
# does) is no reason to refuse; the same entry for anyone else is. The owner's inherited entry is the
# owner's there too.
printf '%s\n' " 0: user:me allow list,add_file,search,delete,add_subdirectory,delete_child,file_inherit,directory_inherit" " 1: group:staff allow delete_child" > $lo/acl-mac-r.txt
printf '%s\n' "user::rwx" "user:me:rwx" "group::r-x" "mask::rwx" "other::r-x" > $lo/acl-lin-r.txt
lo_prm=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-mac-r.txt macos root,me parent 2>&1 | tr '\n' '|')
lo_prm0=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-mac-r.txt macos root parent 2>&1 | tr '\n' '|')
lo_prl=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-lin-r.txt linux root,me parent 2>&1 | tr '\n' '|')
lo_prl0=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-lin-r.txt linux root parent 2>&1 | tr '\n' '|')
lo_pip=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-mac-i.txt macos me parent 2>&1 | tr '\n' '|')
[ "$lo_prm" = "group:staff allow delete_child|" ] && [ "$lo_prm0" = "user:me allow list,add_file,search,delete,add_subdirectory,delete_child,file_inherit,directory_inherit|group:staff allow delete_child|" ] \
  && [ "$lo_prl" = "" ] && [ "$lo_prl0" = "user:me:rwx|" ] && [ "$lo_pip" = "" ] \
  && ok "platform: a parent's ACL entry for the user who runs the lock, or the owner's inherited one, does not count; the same entry for another user does" || bad "platform: a parent's ACL with the user's own entries (mac=[$lo_prm] mac-root-only=[$lo_prm0] linux=[$lo_prl] linux-root-only=[$lo_prl0] inherited=[$lo_pip])"
# Linux's ACL is read by number (getfacl --numeric), and the owners are compared by uid. A name could hold
# a '#', which getfacl does not escape, so only a '#' at a line's start or after whitespace starts a
# comment. With a mask, a line of no known form makes the ACL count as not read (exit 2 here), so the mode
# decides, as without an ACL tool.
printf '%s\n' "user::rwx" "user:a#b:rwx" "group::r-x" "group:c#d:rwx	#effective:rwx" "mask::rwx" "other::---" > $lo/acl-lin-hash.txt
printf '%s\n' "user::rwx" "user:x" "group::r-x" "mask::rwx" "other::---" > $lo/acl-lin-odd.txt
printf '%s\n' "user::rwx" "user:1000:rwx" "user:1001:rwx" "group::r-x" "mask::rwx" "other::---" > $lo/acl-lin-num.txt
lo_ph=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-lin-hash.txt linux me parent 2>&1 | tr '\n' '|')
ruby $SRC/lib/platform.rb parse-acl $lo/acl-lin-odd.txt linux me parent >/dev/null 2>&1; lo_po=$?
lo_pn=$(ruby $SRC/lib/platform.rb parse-acl $lo/acl-lin-num.txt linux 1000 parent 2>&1 | tr '\n' '|')
[ "$lo_ph" = "user:a#b:rwx|group:c#d:rwx|" ] && [ $lo_po = 2 ] && [ "$lo_pn" = "user:1001:rwx|" ] \
  && ok "platform: a Linux ACL entry whose name holds '#' is read whole, a line of no known form with a mask counts as unread, and the owners are compared by number" || bad "platform: names with '#', an unknown line, numeric owners (hash=[$lo_ph] odd rc=$lo_po num=[$lo_pn])"
# On Linux a folder with an ACL shows the ACL's mask in its mode's group bits, not its group's own rights
# (#430). The group's rights are its group:: entry, as the mask lets them through: none to give where the
# ACL has no mask (the mode's group bits are then the group's own), and none on macOS.
printf '%s\n' "user::rwx" "group::rwx" "mask::r-x" "other::---" > $lo/acl-lin-g.txt
printf '%s\n' "user::rwx" "group::rwx" "other::---" > $lo/acl-lin-min.txt
lo_g1=$(ruby $SRC/lib/platform.rb acl-group $lo/acl-lin-r.txt linux 2>&1); lo_g2=$(ruby $SRC/lib/platform.rb acl-group $lo/acl-lin.txt linux 2>&1)
lo_g3=$(ruby $SRC/lib/platform.rb acl-group $lo/acl-lin-g.txt linux 2>&1)
ruby $SRC/lib/platform.rb acl-group $lo/acl-lin-min.txt linux >/dev/null 2>&1; lo_g4=$?
ruby $SRC/lib/platform.rb acl-group $lo/acl-mac-r.txt macos >/dev/null 2>&1; lo_g5=$?
[ "$lo_g1" = r-x ] && [ "$lo_g2" = --- ] && [ "$lo_g3" = r-x ] && [ $lo_g4 = 1 ] && [ $lo_g5 = 1 ] \
  && ok "platform: on Linux a folder's group rights are its group:: entry through the ACL's mask, not the mask; none without a mask, and none on macOS" || bad "platform: the group's own rights under an ACL (r=[$lo_g1] lin=[$lo_g2] masked=[$lo_g3] no-mask rc=$lo_g4 mac rc=$lo_g5)"
if [ "$FAB_OS" = macos ]; then
  # A lock folder made in a folder whose ACL gives its owner inheritable rights gets the owner's entry,
  # marked inherited, and runs. The listing shows the case did make such an entry.
  mkdir -m 700 $lo/inh && chmod +a "user:$(id -un) allow list,search,add_file,add_subdirectory,delete_child,file_inherit,directory_inherit" $lo/inh
  rx_lo inh $lo/inh/d/lock
  [ $rc = 0 ] && [ "$runs" = 1 ] && /bin/ls -lde $lo/inh/d | grep -qF "user:$(id -un) inherited allow" \
    && ok "run-exclusive: a lock folder with the owner's own inherited ACL entry is accepted, and the run starts" || { bad "run-exclusive: a lock folder with the owner's own inherited ACL entry (rc=$rc runs=$runs)"; echo "$out" | tail -2; /bin/ls -lde $lo/inh/d; }
  # A lock file whose ACL lets others remove it is refused, naming the file, the entry and the fix for
  # its folder, which clears the file's ACL too; the fix, pasted, lets the next run start.
  mkdir -m 700 $lo/acf && : > $lo/acf/lock && chmod 600 $lo/acf/lock && chmod +a "group:everyone allow delete" $lo/acf/lock
  rx_lo acf $lo/acf/lock; lo_rc_acf=$rc; lo_runs_acf=$runs; lo_out_acf=$out
  lo_fix=$(echo "$out" | LC_ALL=C sed -n "s/.*(\(chmod -R -N .*\)), or move it aside.*/\1/p")
  [ -n "$lo_fix" ] && sh -c "$lo_fix" 2>/dev/null; rx_lo acf $lo/acf/lock
  [ $lo_rc_acf = 1 ] && [ "$lo_runs_acf" = 0 ] && echo "$lo_out_acf" | grep -qF "$lo/acf/lock has an ACL that lets others remove or replace it (group:everyone allow delete), and the lock is never taken through it" \
    && [ "$lo_fix" = "chmod -R -N $lo/acf" ] && [ $rc = 0 ] && [ "$runs" = 1 ] \
    && ok "run-exclusive: a lock file whose ACL lets others remove it is refused, naming the file, the entry and the fix, and the fix pasted lets the next run start" || { bad "run-exclusive: a lock file whose ACL lets others remove it (rc1=$lo_rc_acf runs1=$lo_runs_acf fix=[$lo_fix] rc=$rc runs=$runs)"; echo "$lo_out_acf" | tail -2; echo "$out" | tail -2; }
else
  skip "run-exclusive: a lock folder with the owner's own inherited ACL entry is accepted, and the run starts" "macOS only: Linux prints no inherited entry"
  skip "run-exclusive: a lock file whose ACL lets others remove it is refused, naming the file, the entry and the fix, and the fix pasted lets the next run start" "macOS only: on Linux a file's ACL does not let others remove it"
fi
# A lock file another user owns is refused: its owner can always change its ACL, and so give itself the
# right to remove it. Making such a file needs root, and a volume mounted noowners shows every file as the
# user's own, so a stand-in File.lstat (loaded as guard.rb is) reports another uid for that one file; the
# same file, seen as the user's own, then runs.
printf 'class << File\n  alias_method :rx_real_lstat, :lstat\n  def lstat(p) st = rx_real_lstat(p); st.define_singleton_method(:uid) { Process.uid + 1 } if File.expand_path(p.to_s) == File.expand_path(ENV["RX_OTHER_OWNER"].to_s); st end\nend\n' > $rx/other-owner.rb
mkdir -m 700 $lo/own && : > $lo/own/lock && chmod 600 $lo/own/lock
lo_ro=$RUBYOPT; export RX_OTHER_OWNER=$lo/own/lock RUBYOPT="$RUBYOPT -r$rx/other-owner.rb"
rx_lo own $lo/own/lock; lo_rc_own=$rc; lo_runs_own=$runs; lo_out_own=$out
export RUBYOPT=$lo_ro; unset RX_OTHER_OWNER
rx_lo own $lo/own/lock
[ $lo_rc_own = 1 ] && [ "$lo_runs_own" = 0 ] && echo "$lo_out_own" | grep -qF "$lo/own/lock is owned by another user, and the lock is never taken through it" && [ $rc = 0 ] && [ "$runs" = 1 ] \
  && ok "run-exclusive: a lock file another user owns is refused, naming the file, and no run starts" || { bad "run-exclusive: a lock file another user owns (rc1=$lo_rc_own runs1=$lo_runs_own rc=$rc runs=$runs)"; echo "$lo_out_own" | tail -2; echo "$out" | tail -2; }

# The folder the lock folder is in (#405): whoever can add or remove a folder there can move the lock folder
# aside and put another in its place. Refused when its group or others can write it without the sticky bit
# (which keeps each entry to its owner), or when its ACL lets others add or remove a folder. Only that one
# folder is read, not the ones above it.
echo "--- run-exclusive: the folder the lock folder is in (#405)"
mkdir -m 777 $lo/p777 && mkdir -m 700 $lo/p777/d; rx_lo p777 $lo/p777/d/lock
[ "$(fs_mode $lo/p777)" = 777 ] && [ $rc = 1 ] && [ "$runs" = 0 ] && echo "$out" | grep -qF "$lo/p777/d is in $lo/p777, which its group or others can write (mode 777) without the sticky bit, and the lock is never taken there" \
  && echo "$out" | grep -qF "chmod go-w $lo/p777" && echo "$out" | grep -qF "chmod +t $lo/p777" && [ ! -e $lo/p777/d/lock ] \
  && ok "run-exclusive: a lock folder in a folder others can write without the sticky bit is refused, naming that folder and the fix, and no run starts" || { bad "run-exclusive: a lock folder in a folder others can write (rc=$rc runs=$runs)"; echo "$out" | tail -2; }
mkdir -m 777 $lo/p1777 && chmod 1777 $lo/p1777 && mkdir -m 700 $lo/p1777/d; rx_lo p1777 $lo/p1777/d/lock
[ $rc = 0 ] && [ "$runs" = 1 ] \
  && ok "run-exclusive: a lock folder in a folder others can write with the sticky bit set (as /tmp) is accepted, and the run starts" || { bad "run-exclusive: a lock folder in a sticky folder (rc=$rc runs=$runs)"; echo "$out" | tail -2; }
lo_pacl=
if [ "$FAB_OS" = macos ]; then
  mkdir -m 700 $lo/pacl $lo/paclr && chmod +a "group:everyone allow delete_child" $lo/pacl && chmod +a "group:everyone allow list,add_file" $lo/paclr && lo_pacl="group:everyone allow delete_child"
elif command -v setfacl >/dev/null 2>&1 && mkdir -m 700 $lo/pacl $lo/paclr && setfacl -m u:nobody:rwx $lo/pacl 2>/dev/null && setfacl -m u:nobody:r-x $lo/paclr; then
  lo_pacl="user:$(id -u nobody):rwx"
fi
if [ -n "$lo_pacl" ]; then
  mkdir -m 700 $lo/pacl/d $lo/paclr/d; rx_lo pacl $lo/pacl/d/lock; lo_rc_pacl=$rc; lo_runs_pacl=$runs; lo_out_pacl=$out
  rx_lo paclr $lo/paclr/d/lock
  [ $lo_rc_pacl = 1 ] && [ "$lo_runs_pacl" = 0 ] && echo "$lo_out_pacl" | grep -qF "$lo/pacl/d is in $lo/pacl, whose ACL lets others add or remove a folder there ($lo_pacl), and the lock is never taken there" && [ ! -e $lo/pacl/d/lock ] \
    && [ $rc = 0 ] && [ "$runs" = 1 ] \
    && ok "run-exclusive: a lock folder in a folder whose ACL lets others add or remove a folder is refused, naming the entry, and one whose ACL only lets them read or add a file is accepted" || { bad "run-exclusive: a lock folder in a folder with an ACL (rc1=$lo_rc_pacl runs1=$lo_runs_pacl rc=$rc runs=$runs)"; echo "$lo_out_pacl" | tail -2; echo "$out" | tail -2; }
else
  skip "run-exclusive: a lock folder in a folder whose ACL lets others add or remove a folder is refused, naming the entry, and one whose ACL only lets them read or add a file is accepted" "this host has no setfacl, or this filesystem takes no ACL"
fi
# On Linux an ACL's mask shows in the mode's group bits (#430): a folder whose ACL gives write to the user
# who runs the lock alone shows mode 770, and is accepted, since its group's own entry gives no write. Its
# group's own entry giving write, under a mask (an entry for the user makes one), is still refused by the
# ACL check, and a named group's entry too.
if [ "$FAB_OS" = linux ] && command -v setfacl >/dev/null 2>&1 && mkdir -m 700 $lo/pself $lo/pgo $lo/pgn && setfacl -m "u:$(id -un):rwx" $lo/pself 2>/dev/null \
   && setfacl -m "g::rwx,u:$(id -un):rwx" $lo/pgo && setfacl -m "g:$(id -gn):rwx" $lo/pgn; then
  mkdir -m 700 $lo/pself/d $lo/pgo/d $lo/pgn/d
  rx_lo pgo $lo/pgo/d/lock; lo_rc_pgo=$rc; lo_runs_pgo=$runs; lo_out_pgo=$out
  rx_lo pgn $lo/pgn/d/lock; lo_rc_pgn=$rc; lo_runs_pgn=$runs; lo_out_pgn=$out
  rx_lo pself $lo/pself/d/lock
  [ "$(fs_mode $lo/pself)" = 770 ] && [ $rc = 0 ] && [ "$runs" = 1 ] \
    && ok "run-exclusive: on Linux, a lock folder in a folder whose ACL gives write to the user alone (mode 770, its mask) is accepted, and the run starts" || { bad "run-exclusive: a lock folder in a folder whose ACL gives write to the user alone (mode $(fs_mode $lo/pself), rc=$rc runs=$runs)"; echo "$out" | tail -2; }
  [ $lo_rc_pgo = 1 ] && [ "$lo_runs_pgo" = 0 ] && echo "$lo_out_pgo" | grep -qF "$lo/pgo/d is in $lo/pgo, whose ACL lets others add or remove a folder there (group::rwx)" && [ ! -e $lo/pgo/d/lock ] \
    && [ $lo_rc_pgn = 1 ] && [ "$lo_runs_pgn" = 0 ] && echo "$lo_out_pgn" | grep -qF "$lo/pgn/d is in $lo/pgn, whose ACL lets others add or remove a folder there (group:$(id -g):rwx)" && [ ! -e $lo/pgn/d/lock ] \
    && ok "run-exclusive: on Linux, a lock folder in a folder whose ACL gives write to its own group, or to a named group, is still refused" || { bad "run-exclusive: a lock folder in a folder whose ACL gives a group write (group:: rc=$lo_rc_pgo runs=$lo_runs_pgo; named rc=$lo_rc_pgn runs=$lo_runs_pgn)"; echo "$lo_out_pgo" | tail -2; echo "$lo_out_pgn" | tail -2; }
else
  skip "run-exclusive: on Linux, a lock folder in a folder whose ACL gives write to the user alone (mode 770, its mask) is accepted, and the run starts" "Linux only, with setfacl and a filesystem that takes an ACL"
  skip "run-exclusive: on Linux, a lock folder in a folder whose ACL gives write to its own group, or to a named group, is still refused" "Linux only, with setfacl and a filesystem that takes an ACL"
fi
# An ACL tool that is missing or fails (Linux's getfacl is a package a minimal host may lack) leaves the
# other checks in force, and a refusal says the ACL was not read. macOS's tool is /bin/ls, by its full path,
# which a case cannot replace: there this is a counted skip.
if [ "$FAB_OS" = linux ]; then
  mkdir -m 700 $lo/nogf $lo/nogf700 && mkdir -m 770 $lo/nogf770 && printf '#!/bin/sh\nexit 1\n' > $lo/nogf/getfacl && chmod +x $lo/nogf/getfacl
  PATH=$lo/nogf:$PATH rx_lo nogf770 $lo/nogf770/lock; lo_rc_ng=$rc; lo_runs_ng=$runs; lo_out_ng=$out
  PATH=$lo/nogf:$PATH rx_lo nogf700 $lo/nogf700/lock
  [ $lo_rc_ng = 1 ] && [ "$lo_runs_ng" = 0 ] && echo "$lo_out_ng" | grep -qF "$lo/nogf770 can be written by its group or by others (mode 770)" && echo "$lo_out_ng" | grep -qF "its ACL was not read (getfacl failed)" \
    && [ $rc = 0 ] && [ "$runs" = 1 ] \
    && ok "run-exclusive: when the ACL tool fails, a folder open by its mode is still refused, saying the ACL was not read, and an owner-only one runs" || { bad "run-exclusive: a failing ACL tool (rc1=$lo_rc_ng runs1=$lo_runs_ng rc=$rc runs=$runs)"; echo "$lo_out_ng" | tail -2; echo "$out" | tail -2; }
else
  skip "run-exclusive: when the ACL tool fails, a folder open by its mode is still refused, saying the ACL was not read, and an owner-only one runs" "macOS's ACL tool is /bin/ls, which a case cannot replace"
fi

# What getfacl prints decides, through the same reading (a stand-in prints it, as a directory service's
# name would come back): a parent whose ACL gives write to a user or group whose name holds '#' is refused,
# naming the entry, and one whose ACL holds a line of no known form is read by its mode, which shows the
# mask (770), so it is refused too, saying the ACL was not read.
if [ "$FAB_OS" = linux ]; then
  mkdir -m 700 $lo/gfh $lo/gfo && mkdir -m 770 $lo/phash $lo/podd && mkdir -m 700 $lo/phash/d $lo/podd/d
  # Each stand-in prints its ACL for the parent only: the lock folder (.../d), whose ACL is read first, gets
  # one with no entry beyond the mode's, so the parent's check is the one that answers.
  cat > $lo/gfh/getfacl <<'EOF'
#!/bin/sh
for a; do p=$a; done
case $p in */d) printf '%s\n' "user::rwx" "group::---" "other::---"; exit 0 ;; esac
printf '%s\n' "# file: x" "user::rwx" "user:a#b:rwx" "group::r-x" "group:c#d:rwx" "mask::rwx" "other::---"
EOF
  cat > $lo/gfo/getfacl <<'EOF'
#!/bin/sh
for a; do p=$a; done
case $p in */d) printf '%s\n' "user::rwx" "group::---" "other::---"; exit 0 ;; esac
printf '%s\n' "user::rwx" "user:x" "group::r-x" "mask::rwx" "other::---"
EOF
  chmod +x $lo/gfh/getfacl $lo/gfo/getfacl
  PATH=$lo/gfh:$PATH rx_lo phash $lo/phash/d/lock; lo_rc_ph=$rc; lo_runs_ph=$runs; lo_out_ph=$out
  PATH=$lo/gfo:$PATH rx_lo podd $lo/podd/d/lock
  [ $lo_rc_ph = 1 ] && [ "$lo_runs_ph" = 0 ] && echo "$lo_out_ph" | grep -qF "$lo/phash/d is in $lo/phash, whose ACL lets others add or remove a folder there (user:a#b:rwx; group:c#d:rwx)" \
    && [ $rc = 1 ] && [ "$runs" = 0 ] && echo "$out" | grep -qF "$lo/podd/d is in $lo/podd, which its group or others can write (mode 770)" && echo "$out" | grep -qF "its ACL was not read" \
    && ok "run-exclusive: on Linux, a parent whose ACL gives write to a name holding '#' is refused naming it, and one whose ACL has a line of no known form is refused by its mode" || { bad "run-exclusive: a parent ACL with '#' names or an unknown line (hash rc=$lo_rc_ph runs=$lo_runs_ph; odd rc=$rc runs=$runs)"; echo "$lo_out_ph" | tail -1; echo "$out" | tail -1; }
else
  skip "run-exclusive: on Linux, a parent whose ACL gives write to a name holding '#' is refused naming it, and one whose ACL has a line of no known form is refused by its mode" "macOS's ACL tool is /bin/ls, which a case cannot replace"
fi

# On the default lock the lock is also taken at the old place. The e2e must not touch the real folders, so
# run_exclusive.rb runs here with the user database's home replaced by a folder of its own.
fh=$rx/fh; fh_sup=$(rx_sup $fh); legacy="$fh_sup/software-factory/run-exclusive.lock"; newlock="$fh_sup/fabrikito/run-exclusive.lock"
mkdir -p "$fh_sup"
rx_def() { env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD FAKE_HOME=$fh ruby $rx/shim.rb $SRC/lib/run_exclusive.rb -- "$@"; }
# What a checkout from before the rename does: flock the old file, write the old holder record, hold; and a probe.
cat > $rx/oldhold.rb <<'R'
require "json"
lock, marks, go = ARGV
f = File.open(lock, File::RDWR | File::CREAT, 0o600); f.flock(File::LOCK_EX)
File.write(lock + ".holder", JSON.generate({ "pid" => Process.pid, "who" => "old", "since" => "2000-01-01T00:00:00", "cwd" => "/", "cmd" => "old" }))
File.open(marks, "a") { |m| m.puts "old start" }
sleep 0.1 until File.exist?(go)
File.open(marks, "a") { |m| m.puts "old end" }
File.unlink(lock + ".holder")
R
printf 'f = File.open(ARGV[0], File::RDWR | File::CREAT, 0o600)\nputs(f.flock(File::LOCK_EX | File::LOCK_NB) ? "free" : "busy")\n' > $rx/oldtry.rb
# The old default lock is macOS's only (#378): on Linux these cases are skipped, each counted. The block is
# not indented, so that the cases read as they did before.
rx_mac='macOS only: the old default lock, which no Linux host ever had (#378)'
if [ "$FAB_OS" = macos ]; then
out=$(rx_def sh -c 'echo "$FABRIKITO_RUN_EXCLUSIVE_HELD"; echo "$FACTORY_RUN_EXCLUSIVE_HELD"; cat "$1.holder"; echo; cat "$2.holder"; echo; ruby "$3" "$2"' x "$newlock" "$legacy" $rx/oldtry.rb 2>&1); rc=$?
nh=$(echo "$out" | sed -n 1p); oh=$(echo "$out" | sed -n 2p); pid=${nh##*:}
[ $rc = 0 ] && [ "$nh" = "$newlock:$pid" ] && [ "$oh" = "$legacy:$pid" ] && [ "$(echo "$out" | sed -n 3p | grep -c "\"pid\":$pid")" = 1 ] && [ "$(echo "$out" | sed -n 4p | grep -c "\"pid\":$pid")" = 1 ] && [ "$(echo "$out" | sed -n 5p)" = busy ] \
  && ok "run-exclusive: on the default lock a run holds the new file and the old one, with a holder record and a variable at each name" || { bad "run-exclusive: default lock at both names (rc=$rc)"; echo "$out"; }
[ -d "$fh_sup/fabrikito" ] && [ ! -e "$newlock.holder" ] && [ ! -e "$legacy.holder" ] && [ "$(fs_mode "$(dirname "$legacy")")" = 700 ] && [ "$(ruby $rx/oldtry.rb "$legacy")" = free ] \
  && ok "run-exclusive: both holder records are gone and the old lock is free again after the run, in a folder that is owner-only" || { bad "run-exclusive: after a run on the default lock"; ls -A "$fh_sup/"*; }
# A run of the old version holds; a run of this one waits for it, and goes once it has ended.
m=$rx/leg.marks; rm -f "$rx/go" "$m"
ruby $rx/oldhold.rb "$legacy" $m $rx/go 2>/dev/null &
oh=$!
rx_until "grep -q 'old start' $m 2>/dev/null"
rx_def $rx/hold N $m $rx/go 2>$rx/leg.err &
nh=$!
rx_until "grep -q 'old-name lock' $rx/leg.err"
sleep 0.5; early=$(grep -c 'N start' $m)
touch $rx/go; rx_wait $oh; rx_wait $nh; rc=$?
[ "$early" = 0 ] && [ $rc = 0 ] && [ "$(tr '\n' ' ' < $m)" = "old start old end N start N end " ] \
  && ok "run-exclusive: a run holding the old-name lock keeps a run of this version waiting until it ends" || { bad "run-exclusive: waiting for the old-name lock (early=$early rc=$rc marks: $(tr '\n' ' ' < $m))"; cat $rx/leg.err; }
# And the other way round: while a run of this version holds, the old file is busy for an old-name run.
m=$rx/leg2.marks; rm -f "$rx/go" "$m"
rx_def $rx/hold N $m $rx/go 2>/dev/null &
nh=$!
rx_until "grep -q 'N start' $m 2>/dev/null"
busy=$(ruby $rx/oldtry.rb "$legacy")
touch $rx/go; rx_wait $nh
[ "$busy" = busy ] && [ "$(ruby $rx/oldtry.rb "$legacy")" = free ] \
  && ok "run-exclusive: while a run of this version holds, the old-name lock is busy, and free when it ends" || { bad "run-exclusive: old-name lock while a run holds (during: $busy)"; }
# A run of the old version holds, and its command runs this one: the old variable, and the old record, say it is the parent.
m=$rx/leg3.marks; rm -f "$rx/go" "$m"
ruby $rx/oldhold.rb "$legacy" $m $rx/go 2>/dev/null &
oh=$!
rx_until "grep -q 'old start' $m 2>/dev/null"
out=$(FACTORY_RUN_EXCLUSIVE_HELD="$legacy:$oh" FAKE_HOME=$fh rx_bound env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD ruby $rx/shim.rb $SRC/lib/run_exclusive.rb -- echo inner 2>&1); rc=$?
touch $rx/go; rx_wait $oh
[ $rc = 0 ] && [ "$out" = inner ] && ok "run-exclusive: a run inside a run of the old version, which holds the old lock, starts without waiting for its parent" || { bad "run-exclusive: nested in an old-name run (rc=$rc)"; echo "$out" | tail -2; }
else
  skip "run-exclusive: on the default lock a run holds the new file and the old one, with a holder record and a variable at each name" "$rx_mac"
  skip "run-exclusive: both holder records are gone and the old lock is free again after the run, in a folder that is owner-only" "$rx_mac"
  skip "run-exclusive: a run holding the old-name lock keeps a run of this version waiting until it ends" "$rx_mac"
  skip "run-exclusive: while a run of this version holds, the old-name lock is busy, and free when it ends" "$rx_mac"
  skip "run-exclusive: a run inside a run of the old version, which holds the old lock, starts without waiting for its parent" "$rx_mac"
fi
# --try (#236): the lock now or not at all, for a caller that must not wait (the stop gate). Free, it runs the
# command as any run does; busy, it runs nothing and exits 75 (EX_TEMPFAIL), naming the holder and since when.
out=$($S run-exclusive --try -- sh -c 'echo ran; exit 7' 2>&1); rc=$?
[ $rc = 7 ] && [ "$out" = ran ] && [ ! -e "$FABRIKITO_RUN_LOCK.holder" ] && [ ! -e "$FABRIKITO_RUN_LOCK.queue" ] \
  && ok "run-exclusive --try: with the lock free it runs the command and exits with its status, leaving no record or queue" || { bad "run-exclusive --try with the lock free (rc=$rc)"; echo "$out" | tail -2; }
m=$rx/try.marks; rm -f "$rx/go" "$m" "$rx/try.ran"
TEAM_ROLE=tx $S run-exclusive -- $rx/hold T $m $rx/go 2>/dev/null &
h=$!
rx_until "grep -q 'T start' $m 2>/dev/null"
out=$(TEAM_ROLE=ty rx_bound $S run-exclusive --try -- sh -c 'echo ran >> "$0"' $rx/try.ran 2>&1); rc=$?
held=$(sed -n 's/.*"pid":\([0-9]*\).*/\1/p' "$FABRIKITO_RUN_LOCK.holder" 2>/dev/null)
touch $rx/go; rx_wait $h; hrc=$?
[ $rc = 75 ] && [ ! -e $rx/try.ran ] && [ "$held" = "$h" ] && [ ! -e "$FABRIKITO_RUN_LOCK.queue" ] && [ $hrc = 0 ] \
  && echo "$out" | grep -qF "run-exclusive: busy: the lock ($FABRIKITO_RUN_LOCK) is not free now: held by tx" && echo "$out" | grep -q "held by tx[^(]* (pid $h, in .*), holding since [0-9-]*T[0-9:]*: $rx/hold T .*\. The command was not run$" \
  && ok "run-exclusive --try: with the lock held it runs nothing, exits 75 at once naming the holder and since when, and takes no place in the queue" || { bad "run-exclusive --try with the lock held (rc=$rc, holder record pid: $held, holder $h rc $hrc)"; echo "$out"; }
# Nested: the outer run holds the lock, so only the nesting check lets the inner --try run.
inner=$(rx_bound $S run-exclusive -- sh -c '"$0" run-exclusive --try -- echo inner' $S 2>&1)
[ "$inner" = inner ] && ok "run-exclusive --try inside the command of the run that holds the lock runs at once" || { bad "run-exclusive --try nested in its holder"; echo "$inner"; }
# A run waiting in the queue is never passed, even while the lock is free between its polls: a live ticket
# there (stood in for by a process that flocks one and touches it, as a waiting run does) makes --try busy.
cat > $rx/ticket.rb <<'R'
lock, up, go = ARGV
q = lock + ".queue"
begin; Dir.mkdir(q, 0o700); rescue Errno::EEXIST; end
t = File.join(q, format("%020d-%d", Process.clock_gettime(Process::CLOCK_REALTIME, :nanosecond), Process.pid))
f = File.open(t, File::WRONLY | File::CREAT | File::EXCL, 0o600); f.flock(File::LOCK_EX)
File.write(up, "")
until File.exist?(go); File.utime(nil, nil, t); sleep 0.2; end
File.unlink(t); (Dir.rmdir(q) rescue nil)
R
rm -f "$rx/go" "$rx/tk.up" "$rx/try.ran"
ruby $rx/ticket.rb "$FABRIKITO_RUN_LOCK" $rx/tk.up $rx/go &
tk=$!
rx_until "[ -e $rx/tk.up ]"
free=$(ruby $rx/oldtry.rb "$FABRIKITO_RUN_LOCK")
out=$(rx_bound $S run-exclusive --try -- sh -c 'echo ran >> "$0"' $rx/try.ran 2>&1); rc=$?
touch $rx/go; rx_wait $tk
out2=$(rx_bound $S run-exclusive --try -- sh -c 'echo ran >> "$0"' $rx/try.ran 2>&1); rc2=$?
[ "$free" = free ] && [ $rc = 75 ] && echo "$out" | grep -qF "is not free now: 1 run is waiting for it" && [ $rc2 = 0 ] && [ "$(cat $rx/try.ran 2>/dev/null)" = ran ] \
  && ok "run-exclusive --try: a live ticket in the queue makes it busy even with the lock free, and once that run is gone it runs" || { bad "run-exclusive --try and a queued run (lock $free, rc $rc then $rc2)"; echo "$out"; echo "$out2"; }
# On the default lock it takes the old-name lock too (#273), also now or not at all: a run of an older
# checkout that holds it makes --try busy, and the new lock is let go with no record left.
if [ "$FAB_OS" = macos ]; then
m=$rx/try-old.marks; rm -f "$rx/go" "$m" "$rx/try.ran"
ruby $rx/oldhold.rb "$legacy" $m $rx/go 2>/dev/null &
oh=$!
rx_until "grep -q 'old start' $m 2>/dev/null"
out=$(FAKE_HOME=$fh rx_bound env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD ruby $rx/shim.rb $SRC/lib/run_exclusive.rb --try -- sh -c 'echo ran >> "$0"' $rx/try.ran 2>&1); rc=$?
newfree=$(ruby $rx/oldtry.rb "$newlock")
touch $rx/go; rx_wait $oh
out2=$(FAKE_HOME=$fh rx_bound env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD ruby $rx/shim.rb $SRC/lib/run_exclusive.rb --try -- sh -c 'echo ran >> "$0"' $rx/try.ran 2>&1); rc2=$?
[ $rc = 75 ] && echo "$out" | grep -qF "busy: the old-name lock ($legacy) is not free now: held by old" && [ "$newfree" = free ] && [ ! -e "$newlock.holder" ] \
  && [ $rc2 = 0 ] && [ "$(cat $rx/try.ran 2>/dev/null)" = ran ] && [ ! -e "$legacy.holder" ] && [ "$(ruby $rx/oldtry.rb "$legacy")" = free ] \
  && ok "run-exclusive --try on the default lock: an old-name run holding the old lock makes it busy, the new lock is let go with no record, and once that run ends it runs" || { bad "run-exclusive --try and the old-name lock (rc $rc then $rc2, new lock while busy: $newfree)"; echo "$out"; echo "$out2"; }
else
  skip "run-exclusive --try on the default lock: an old-name run holding the old lock makes it busy, the new lock is let go with no record, and once that run ends it runs" "$rx_mac"
fi
# The old lock has a queue of its own (#283), and a run of this version takes a place in it once it holds
# the new lock, so it passes no run of an older checkout and none passes it (tl on #273). An older
# checkout's run is stood in for by this version's code with the old file named as its lock: the same
# code on the same file, queue folder and holder record.
# It names that file under both variables, so a library of either age takes it (a library from before
# the rename reads only the old one), and it starts through the shim like rx_def, so that even a
# library that read neither would fall back inside the case's own folder.
rx_old() { env -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD FABRIKITO_RUN_LOCK="$legacy" FACTORY_RUN_LOCK="$legacy" FAKE_HOME=$fh ruby $rx/shim.rb $SRC/lib/run_exclusive.rb -- "$@"; }
# Each helper once before a case uses it, and this file read for the mistake itself: a line that takes
# the old variable away from a start of the library must send that start through the shim, or a library
# from before the rename goes to its default lock. (The guard's own probe above is the one such line: it
# names a guard folder of its own.)
rx_old true 2>$rx/helper-old.err; rc_o=$?; rx_def true 2>$rx/helper-def.err; rc_d=$?
rx_lint=$(grep -n -E -e '(-u |unset [^;|&]*)FACTORY_RUN[_]LOCK' -e 'FACTORY_RUN[_]LOCK=( |$)' "$E2E_DIR/exclusive.sh" | grep -v -F -e 'shim.rb' -e 'RX_GUARD_HOME=$rx_gp ' | grep -v -E '^[0-9]+:#')
[ $rc_o = 0 ] && [ $rc_d = 0 ] && [ -z "$rx_lint" ] && [ -z "$(ls -A "$rx_ghs")" ] \
  && ok "run-exclusive: each helper of the old-names cases starts the library on a lock in its case's own folder, and no line takes the old lock variable away without the stand-in home" \
  || { bad "run-exclusive: a helper or a line of test/e2e/exclusive.sh can send an older library to its default lock (rc $rc_o $rc_d; under the guard folder: $(ls -A "$rx_ghs" | tr '\n' ' '))"; echo "$rx_lint"; cat $rx/helper-old.err $rx/helper-def.err; }
rx_tickets() { ls "$1.queue" 2>/dev/null | grep -c -E '^[0-9]{20}-[0-9]+$'; }
if [ "$FAB_OS" = macos ]; then # the old lock's own queue: macOS only, as above (#378)
# An older run that was already waiting when this version's run came goes first.
m=$rx/leg4.marks; rm -f "$rx/go" "$m"
rx_old $rx/hold H $m $rx/go 2>/dev/null &
ph=$!
rx_until "grep -q 'H start' $m 2>/dev/null"
rx_old $rx/hold O $m $rx/go 2>$rx/leg4-o.err &
po=$!
rx_until "grep -q 'waiting for the lock' $rx/leg4-o.err"
rx_def $rx/hold N $m $rx/go 2>$rx/leg4-n.err &
pn=$!
rx_until "grep -q 'old-name lock' $rx/leg4-n.err"; waiting=$?
tickets=$(rx_tickets "$legacy")
touch $rx/go; rx_wait $ph; rx_wait $po; ro=$?; rx_wait $pn; rn=$?
[ $waiting = 0 ] && [ "$tickets" = 2 ] && grep -qF "waiting for the old-name lock ($legacy)" $rx/leg4-n.err && grep -q "old-name lock .*; 1 earlier run is waiting ahead of this one" $rx/leg4-n.err && [ $ro = 0 ] && [ $rn = 0 ] \
  && [ "$(tr '\n' ' ' < $m)" = "H start H end O start O end N start N end " ] \
  && ok "run-exclusive: a run of this version takes a place in the old lock's queue, behind an older run that was already waiting" || { bad "run-exclusive: place in the old queue (waiting=$waiting tickets=$tickets rc $ro $rn marks: $(tr '\n' ' ' < $m))"; cat $rx/leg4-n.err; }
[ ! -e "$legacy.queue" ] && [ ! -e "$newlock.queue" ] && [ ! -e "$legacy.holder" ] \
  && ok "run-exclusive: both queues are empty and removed once those runs have ended" || { bad "run-exclusive: queues left behind"; ls -A "$legacy.queue" "$newlock.queue" 2>&1; }
# An older run that comes after this version's run has its place waits behind it.
m=$rx/leg5.marks; rm -f "$rx/go" "$m"
rx_old $rx/hold H $m $rx/go 2>/dev/null &
ph=$!
rx_until "grep -q 'H start' $m 2>/dev/null"
rx_def $rx/hold N $m $rx/go 2>$rx/leg5-n.err &
pn=$!
rx_until "grep -q 'old-name lock' $rx/leg5-n.err"
rx_old $rx/hold O $m $rx/go 2>$rx/leg5-o.err &
po=$!
rx_until "grep -q 'waiting for the lock' $rx/leg5-o.err"; waiting=$?
touch $rx/go; rx_wait $ph; rx_wait $pn; rn=$?; rx_wait $po; ro=$?
[ $waiting = 0 ] && grep -q "; 1 earlier run is waiting ahead of this one" $rx/leg5-o.err && [ $ro = 0 ] && [ $rn = 0 ] && [ "$(tr '\n' ' ' < $m)" = "H start H end N start N end O start O end " ] \
  && ok "run-exclusive: an older run that comes after this version's run has its place in the old queue waits behind it" || { bad "run-exclusive: an older run behind this version's place (waiting=$waiting rc $rn $ro marks: $(tr '\n' ' ' < $m))"; cat $rx/leg5-o.err; }
# A second run of this version, while the first holds: it waits for the new lock and has no place in
# the old queue yet. The place is taken only once the new lock is held (tl on #273): one taken on arrival
# could stand ahead of the run that holds the new lock, and the two would wait for each other for good.
m=$rx/leg6.marks; rm -f "$rx/go" "$m"
rx_def $rx/hold A $m $rx/go 2>/dev/null &
pa=$!
rx_until "grep -q 'A start' $m 2>/dev/null"
rx_def $rx/hold B $m $rx/go 2>$rx/leg6-b.err &
pb=$!
rx_until "grep -q 'waiting for the lock' $rx/leg6-b.err"; waiting=$?
tickets=$(rx_tickets "$legacy"); newtickets=$(rx_tickets "$newlock")
touch $rx/go; rx_wait $pa; ra=$?; rx_wait $pb; rb=$?
[ $waiting = 0 ] && [ "$tickets" = 0 ] && [ "$newtickets" = 1 ] && [ $ra = 0 ] && [ $rb = 0 ] && [ "$(tr '\n' ' ' < $m)" = "A start A end B start B end " ] \
  && ok "run-exclusive: a second run of this version waits for the new lock with no place in the old queue yet" || { bad "run-exclusive: a place in the old queue before the new lock is held (waiting=$waiting old tickets=$tickets new tickets=$newtickets rc $ra $rb marks: $(tr '\n' ' ' < $m))"; cat $rx/leg6-b.err; }
# The same with an older run holding the old lock: the first run of this version holds the new lock and
# waits in the old queue, the second waits for the new lock. The old queue has the first one's ticket
# only, and the second is told who holds the new lock: the record is written as soon as the new lock is
# held, not when the old one follows, which can be a whole run of the older checkout later.
m=$rx/leg7.marks; rm -f "$rx/go" "$m"
rx_old $rx/hold O $m $rx/go 2>/dev/null &
po=$!
rx_until "grep -q 'O start' $m 2>/dev/null"
rx_def $rx/hold A $m $rx/go 2>$rx/leg7-a.err &
pa=$!
rx_until "grep -q 'old-name lock' $rx/leg7-a.err"
rx_def $rx/hold B $m $rx/go 2>$rx/leg7-b.err &
pb=$!
rx_until "grep -q 'waiting for the lock' $rx/leg7-b.err"; waiting=$?
tickets=$(rx_tickets "$legacy")
touch $rx/go; rx_wait $po; rx_wait $pa; ra=$?; rx_wait $pb; rb=$?
[ $waiting = 0 ] && [ "$tickets" = 1 ] && [ $ra = 0 ] && [ $rb = 0 ] && [ "$(tr '\n' ' ' < $m)" = "O start O end A start A end B start B end " ] \
  && ok "run-exclusive: while a run of this version waits in the old queue, a second one waits for the new lock and has no place in the old queue" || { bad "run-exclusive: two runs of this version behind an older one (waiting=$waiting old tickets=$tickets rc $ra $rb marks: $(tr '\n' ' ' < $m))"; cat $rx/leg7-b.err; }
grep -qF "waiting for the lock ($newlock), held by " $rx/leg7-b.err && grep -q "), held by [^(]* (pid [0-9][0-9]*, in " $rx/leg7-b.err && ! grep -q "an unknown holder" $rx/leg7-b.err \
  && ok "run-exclusive: a run waiting for the new lock is told who holds it, also while that holder still waits for the old lock" || { bad "run-exclusive: the holder of the new lock is not named while it waits for the old one"; cat $rx/leg7-b.err; }
# What a waiting run says while that holder still waits for the old lock (#390): that the holder has not
# started its command yet, and who holds the old lock, in the first line and in each "still waiting" line;
# then, once the holder has both locks and runs its command, the holder alone, as for any holder. C starts
# through remind-shim.rb, which sets the interval of the "still waiting" lines to a second (it is 300), and
# otherwise works as the shim. Goes with the old names after 0.4.0.
printf 'REMIND = 1\nload File.join(__dir__, "shim.rb")\n' > $rx/remind-shim.rb
m=$rx/leg9.marks; rm -f "$rx/go" "$rx/go9" "$m"
TEAM_ROLE=oldseat rx_old $rx/hold O $m $rx/go 2>/dev/null &
po=$!
rx_until "grep -q 'O start' $m 2>/dev/null"
TEAM_ROLE=newseat rx_def $rx/hold A $m $rx/go9 2>$rx/leg9-a.err &
pa=$!
rx_until "grep -q 'old-name lock' $rx/leg9-a.err"
TEAM_ROLE=third env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD FAKE_HOME=$fh ruby $rx/remind-shim.rb $SRC/lib/run_exclusive.rb -- $rx/hold C $m $rx/go9 2>$rx/leg9-c.err &
pc=$!
rx_until "[ \$(grep -c 'still waiting' $rx/leg9-c.err) -ge 2 ]"; reminded=$?
c_first=$(grep -m 1 "waiting for the lock ($newlock)" $rx/leg9-c.err); c_before=$(grep 'still waiting' $rx/leg9-c.err)
touch $rx/go
rx_until "grep -q 'A start' $m 2>/dev/null"
n0=$(grep -c 'still waiting' $rx/leg9-c.err)
rx_until "[ \$(grep -c 'still waiting' $rx/leg9-c.err) -ge $((n0 + 2)) ]"; reminded_after=$?
c_after=$(grep 'still waiting' $rx/leg9-c.err | tail -n 1)
touch $rx/go9; rx_wait $po; ro=$?; rx_wait $pa; ra=$?; rx_wait $pc; rc=$?
leg9_both() { echo "$1" | grep -q " newseat[^(]* (pid [0-9][0-9]*, in .*: $rx/hold A $m $rx/go9\. It has not started its command yet: it is waiting for the old-name lock ($legacy, the lock of a checkout from before the rename), held by oldseat[^(]* (pid [0-9][0-9]*, in .*: $rx/hold O $m $rx/go$"; }
leg9_each=0; while IFS= read -r l; do leg9_both "$l" || leg9_each=1; done <<EOF
$c_before
EOF
[ $reminded = 0 ] && leg9_both "$c_first" && [ $leg9_each = 0 ] \
  && ok "run-exclusive: while the holder of the new lock waits for the old-name lock, a waiting run's first and still-waiting lines say it has not started its command and name who holds the old-name lock" \
  || { bad "run-exclusive: the waiting lines while the new lock's holder waits for the old-name lock (reminded=$reminded)"; cat $rx/leg9-c.err; }
[ $reminded_after = 0 ] && echo "$c_after" | grep -q "for newseat[^(]* (pid [0-9][0-9]*, in .*: $rx/hold A $m $rx/go9$" && ! echo "$c_after" | grep -q -e 'not started' -e oldseat -e 'old-name' \
  && [ $ro = 0 ] && [ $ra = 0 ] && [ $rc = 0 ] && [ "$(tr '\n' ' ' < $m)" = "O start O end A start A end C start C end " ] \
  && ok "run-exclusive: once the holder of the new lock has the old-name lock too and runs its command, a waiting run's still-waiting lines name it as a plain holder" \
  || { bad "run-exclusive: the still-waiting line once the holder runs (reminded=$reminded_after rc $ro $ra $rc marks: $(tr '\n' ' ' < $m))"; cat $rx/leg9-c.err; }
# The same when the old lock's holder left no record to read: the old lock is held by an unknown holder,
# and the holder of the new lock is still said not to have started its command.
printf 'f = File.open(ARGV[0], File::RDWR | File::CREAT, 0o600); f.flock(File::LOCK_EX)\nFile.open(ARGV[1], "a") { |o| o.puts "R start" }\nsleep 0.1 until File.exist?(ARGV[2])\nFile.open(ARGV[1], "a") { |o| o.puts "R end" }\n' > $rx/norecord.rb
m=$rx/leg10.marks; rm -f "$rx/go" "$m"
ruby $rx/norecord.rb "$legacy" $m $rx/go 2>/dev/null &
po=$!
rx_until "grep -q 'R start' $m 2>/dev/null"
TEAM_ROLE=newseat rx_def $rx/hold A $m $rx/go 2>$rx/leg10-a.err &
pa=$!
rx_until "grep -q 'old-name lock' $rx/leg10-a.err"
TEAM_ROLE=third rx_def $rx/hold C $m $rx/go 2>$rx/leg10-c.err &
pc=$!
rx_until "grep -q 'waiting for the lock' $rx/leg10-c.err"; waiting=$?
touch $rx/go; rx_wait $po; rx_wait $pa; ra=$?; rx_wait $pc; rc=$?
[ $waiting = 0 ] && grep -q "held by newseat[^(]* (pid [0-9][0-9]*, in .*\. It has not started its command yet: it is waiting for the old-name lock ($legacy, the lock of a checkout from before the rename), held by an unknown holder$" $rx/leg10-c.err \
  && [ $ra = 0 ] && [ $rc = 0 ] && [ "$(tr '\n' ' ' < $m)" = "R start R end A start A end C start C end " ] \
  && ok "run-exclusive: when the old-name lock's holder has no record to read, a waiting run says the new lock's holder has not started and waits for the old-name lock, held by an unknown holder" \
  || { bad "run-exclusive: the waiting line with no old-name record (waiting=$waiting rc $ra $rc marks: $(tr '\n' ' ' < $m))"; cat $rx/leg10-c.err; }
# A holder that finds the old lock free is never reported as waiting for it, not even while it checks the
# old folder before it tries that lock (tl on #441). slow-shim.rb holds the holder in that check, at the
# ACL of the old folder (the only folder named software-factory), until the case lets it go; it marks
# that it got there, and otherwise works as the shim. C queues for the new lock in that window.
cat > $rx/slow-shim.rb <<R
require File.realpath("$SRC/lib/platform.rb")
module Platform
  class << self
    alias_method :rx_slow_acl_text, :acl_text
    def acl_text(path, *rest)
      if File.basename(path.to_s) == "software-factory"
        File.write("$rx/leg11.in", "")
        sleep 0.05 until File.exist?("$rx/leg11.go")
      end
      rx_slow_acl_text(path, *rest)
    end
  end
end
load File.join(__dir__, "shim.rb")
R
m=$rx/leg11.marks; rm -f "$rx/go" "$rx/leg11.in" "$rx/leg11.go" "$m"
TEAM_ROLE=newseat env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD FAKE_HOME=$fh ruby $rx/slow-shim.rb $SRC/lib/run_exclusive.rb -- $rx/hold A $m $rx/go 2>$rx/leg11-a.err &
pa=$!
rx_until "[ -e $rx/leg11.in ]"; inwin=$?
TEAM_ROLE=third rx_def $rx/hold C $m $rx/go 2>$rx/leg11-c.err &
pc=$!
rx_until "grep -q 'waiting for the lock' $rx/leg11-c.err"; waiting=$?
c_first=$(grep -m 1 "waiting for the lock ($newlock)" $rx/leg11-c.err)
touch $rx/leg11.go
rx_until "grep -q 'A start' $m 2>/dev/null"
touch $rx/go; rx_wait $pa; ra=$?; rx_wait $pc; rc=$?
[ $inwin = 0 ] && [ $waiting = 0 ] && echo "$c_first" | grep -q "held by newseat[^(]* (pid [0-9][0-9]*, in .*: $rx/hold A $m $rx/go$" \
  && ! echo "$c_first" | grep -q -e 'not started' -e 'old-name' && ! grep -q 'old-name lock' $rx/leg11-a.err \
  && [ $ra = 0 ] && [ $rc = 0 ] && [ "$(tr '\n' ' ' < $m)" = "A start A end C start C end " ] \
  && ok "run-exclusive: a holder that finds the old-name lock free is not reported as waiting for it, even while it checks the old folder" \
  || { bad "run-exclusive: a holder that finds the old-name lock free (in window=$inwin waiting=$waiting rc $ra $rc marks: $(tr '\n' ' ' < $m))"; cat $rx/leg11-a.err $rx/leg11-c.err; }
# TERM to a run of this version while it waits in the old queue: it ends with 143 and its command never
# ran, and it leaves nothing: no place in the old queue, the new lock free, no holder record of its own.
# The older run is untouched, and a later run of this version goes ahead once it has ended. Started
# without the helper, so that the pid is the library's own.
m=$rx/leg8.marks; rm -f "$rx/go" "$m"
rx_old $rx/hold O $m $rx/go 2>/dev/null &
po=$!
rx_until "grep -q 'O start' $m 2>/dev/null"
env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD FAKE_HOME=$fh ruby $rx/shim.rb $SRC/lib/run_exclusive.rb -- $rx/hold N $m $rx/go 2>$rx/leg8-n.err &
pn=$!
rx_until "grep -q 'old-name lock' $rx/leg8-n.err"; waiting=$?
kill -TERM $pn; rx_wait $pn; rn=$?
tickets=$(rx_tickets "$legacy"); newfree=$(ruby $rx/oldtry.rb "$newlock"); oldbusy=$(ruby $rx/oldtry.rb "$legacy")
[ -e "$newlock.holder" ] && nrec=left || nrec=gone
[ -e "$legacy.holder" ] && orec=kept || orec=gone
touch $rx/go; rx_wait $po; ro=$?
out=$(FAKE_HOME=$fh rx_bound env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD ruby $rx/shim.rb $SRC/lib/run_exclusive.rb -- echo after 2>&1); rc=$?
[ $waiting = 0 ] && [ $rn = 143 ] && [ "$tickets" = 0 ] && [ "$newfree" = free ] && [ "$oldbusy" = busy ] && [ $nrec = gone ] && [ $orec = kept ] && [ $ro = 0 ] && [ $rc = 0 ] && [ "$out" = after ] \
  && [ "$(tr '\n' ' ' < $m)" = "O start O end " ] \
  && ok "run-exclusive: TERM to a run waiting in the old queue ends it with 143 and leaves no ticket, no record and a free new lock; the older run and a later run are unaffected" || { bad "run-exclusive: TERM in the old queue (waiting=$waiting rc=$rn tickets=$tickets new lock $newfree, old lock $oldbusy, its record $nrec, the older run's $orec, older rc=$ro, later rc=$rc out=$out marks: $(tr '\n' ' ' < $m))"; cat $rx/leg8-n.err; }
# An older checkout's library started inside this version's run: it reads the old variable and the old
# record the outer run wrote, finds its parent, and starts at once. The older library is stood in for by
# this version's code with only the old names: the old file as its lock, and no new variable.
out=$(FAKE_HOME=$fh rx_bound env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD ruby $rx/shim.rb $SRC/lib/run_exclusive.rb -- \
  sh -c 'env -u FABRIKITO_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD FACTORY_RUN_LOCK="$1" ruby "$2" -- echo inner' x "$legacy" $SRC/lib/run_exclusive.rb 2>&1); rc=$?
[ $rc = 0 ] && [ "$out" = inner ] && ok "run-exclusive: a run with only the old names, started inside a run of this version on the default lock, starts without waiting for its parent" || { bad "run-exclusive: an old-name run nested in this version's run (rc=$rc)"; echo "$out" | tail -2; }
# The same when the user database gives the home folder with a "." inside: the outer run names the old
# lock by its normal path, as an older library names its own, so the two still agree on which lock it is.
fh2=$rx/fh2; fh2_sup=$(rx_sup $fh2); mkdir -p "$fh2_sup"
out=$(FAKE_HOME=$rx/./fh2 rx_bound env -u FABRIKITO_RUN_LOCK -u FACTORY_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD -u FACTORY_RUN_EXCLUSIVE_HELD ruby $rx/shim.rb $SRC/lib/run_exclusive.rb -- \
  sh -c 'echo "$FACTORY_RUN_EXCLUSIVE_HELD"; env -u FABRIKITO_RUN_LOCK -u FABRIKITO_RUN_EXCLUSIVE_HELD FACTORY_RUN_LOCK="$1" ruby "$2" -- echo inner' x "$fh2_sup/software-factory/run-exclusive.lock" $SRC/lib/run_exclusive.rb 2>&1); rc=$?
[ $rc = 0 ] && [ "$(echo "$out" | sed -n 2p)" = inner ] && echo "$out" | sed -n 1p | grep -qF "$fh2_sup/software-factory/run-exclusive.lock:" \
  && ok "run-exclusive: the old lock is named by its normal path, so an old-name run nested in this version's run finds its parent when the home folder's path is not normal" || { bad "run-exclusive: the old lock's path is not normalised (rc=$rc)"; echo "$out" | tail -3; }
else
  skip "run-exclusive: a run of this version takes a place in the old lock's queue, behind an older run that was already waiting" "$rx_mac"
  skip "run-exclusive: both queues are empty and removed once those runs have ended" "$rx_mac"
  skip "run-exclusive: an older run that comes after this version's run has its place in the old queue waits behind it" "$rx_mac"
  skip "run-exclusive: a second run of this version waits for the new lock with no place in the old queue yet" "$rx_mac"
  skip "run-exclusive: while a run of this version waits in the old queue, a second one waits for the new lock and has no place in the old queue" "$rx_mac"
  skip "run-exclusive: a run waiting for the new lock is told who holds it, also while that holder still waits for the old lock" "$rx_mac"
  skip "run-exclusive: while the holder of the new lock waits for the old-name lock, a waiting run's first and still-waiting lines say it has not started its command and name who holds the old-name lock" "$rx_mac"
  skip "run-exclusive: once the holder of the new lock has the old-name lock too and runs its command, a waiting run's still-waiting lines name it as a plain holder" "$rx_mac"
  skip "run-exclusive: when the old-name lock's holder has no record to read, a waiting run says the new lock's holder has not started and waits for the old-name lock, held by an unknown holder" "$rx_mac"
  skip "run-exclusive: a holder that finds the old-name lock free is not reported as waiting for it, even while it checks the old folder" "$rx_mac"
  skip "run-exclusive: TERM to a run waiting in the old queue ends it with 143 and leaves no ticket, no record and a free new lock; the older run and a later run are unaffected" "$rx_mac"
  skip "run-exclusive: a run with only the old names, started inside a run of this version on the default lock, starts without waiting for its parent" "$rx_mac"
  skip "run-exclusive: the old lock is named by its normal path, so an old-name run nested in this version's run finds its parent when the home folder's path is not normal" "$rx_mac"
fi

# test/e2e.sh takes the lock itself (#309): it starts itself again under run-exclusive, whoever started it.
# The file runs as it is, from a scratch tree where every area is a stub and the first one is a fixture (as
# in test/e2e-exit-trap.sh), with the real fabrikito behind a link: a run takes a few seconds, starts no
# tmux server, and takes this run's lock (FABRIKITO_RUN_LOCK and its old name), never the real one. The fixture writes down
# what it finds inside the run: its arguments, what is left of the lock step's variables, whether the
# caller's lock is held and by which command, and whether the run's own lock works. With $el/wait there,
# it then waits for $el/ego. Ordering is checked from the marks, as above.
echo "--- run-exclusive: a set number of runs at once (#559)"
# A host can let more than one heavy run hold the lock at once. The number is the host file
# run-exclusive.slots in the lock's folder (1 when it is absent); FABRIKITO_RUN_SLOTS may only lower it,
# and no team file sets it (tl on #559). Slot 1 is the lock file itself, slots 2..N are <lock>.2 and so
# on, and a waiting run tries 2..N before 1. Ordering is checked from marks only, as above. Every case
# here names the run's own lock, so the old-name lock (#273), which only slot 1 of the default lock
# takes, plays no part; the last case of the area covers that.
sl=$rx/sl; mkdir -p $sl
sl_file=$(dirname "$FABRIKITO_RUN_LOCK")/run-exclusive.slots
sl_cores=$(ruby -retc -e 'print Etc.nprocessors')
sl_reset() { rm -f "$sl"/marks "$sl"/*.err "$sl"/go* "$sl"/ran "$sl_file" "$FABRIKITO_RUN_LOCK.2"; }
# With 2 in the file: two holders at once, and a third and a fourth wait, naming both holders. When the
# first ends, the earliest waiter starts; the later one waits on while two still hold.
sl_reset; echo 2 > "$sl_file"
TEAM_ROLE=sl1 $S run-exclusive -- $rx/hold A $sl/marks $sl/goA 2>$sl/A.err & sA=$!
rx_until "grep -q 'A start' $sl/marks 2>/dev/null"
TEAM_ROLE=sl2 $S run-exclusive -- $rx/hold B $sl/marks $sl/goB 2>$sl/B.err & sB=$!
rx_until "grep -q 'B start' $sl/marks 2>/dev/null"; both=$?
TEAM_ROLE=sl3 $S run-exclusive -- $rx/hold C $sl/marks $sl/goC 2>$sl/C.err & sC=$!
rx_until "grep -q 'waiting for the lock' $sl/C.err"; cw=$?
TEAM_ROLE=sl4 $S run-exclusive -- $rx/hold D $sl/marks $sl/goD 2>$sl/D.err & sD=$!
rx_until "grep -q 'waiting for the lock' $sl/D.err"; dw=$?
two=$(tr '\n' ' ' < $sl/marks)
a_slot2=$([ -f "$FABRIKITO_RUN_LOCK.2.holder" ] && grep -q '"who":"sl1' "$FABRIKITO_RUN_LOCK.2.holder" && echo yes)
touch $sl/goA; rx_wait $sA; arc=$?
rx_until "grep -q 'C start' $sl/marks"; cstart=$?
after=$(tr '\n' ' ' < $sl/marks)
touch $sl/goB; rx_wait $sB; brc=$?
rx_until "grep -q 'D start' $sl/marks"; dstart=$?
touch $sl/goC $sl/goD; rx_wait $sC; crc=$?; rx_wait $sD; drc=$?
[ $both = 0 ] && [ "$two" = "A start B start " ] && [ $cw = 0 ] && [ $dw = 0 ] && [ $arc = 0 ] && [ $brc = 0 ] && [ $crc = 0 ] && [ $drc = 0 ] \
  && ok "run-exclusive with 2 in run-exclusive.slots: two runs hold the lock at once, and a third and a fourth wait" || { bad "run-exclusive: two slots (both=$both cw=$cw dw=$dw a=$arc b=$brc c=$crc d=$drc; while two held: $two)"; cat $sl/marks; cat $sl/A.err $sl/B.err $sl/C.err; }
[ $cstart = 0 ] && [ $dstart = 0 ] && [ "$after" = "A start B start A end C start " ] \
  && ok "run-exclusive with two slots: when a holder ends, the earliest waiter starts, and the next waits until another slot is free" || { bad "run-exclusive: two slots, the order after a holder ends (c=$cstart d=$dstart; after A ended: $after)"; cat $sl/marks; }
[ "$a_slot2" = yes ] \
  && ok "run-exclusive with two slots: the first run takes slot 2 (<lock>.2) before slot 1, the slot that also waits for the old-name lock" || { bad "run-exclusive: two slots, the first run did not take slot 2"; ls "$(dirname "$FABRIKITO_RUN_LOCK")"; }
grep -q "held by .*sl1[^(]* (pid [0-9]*, in .*), holding since [0-9-]*T[0-9:]*: $rx/hold A" $sl/C.err && grep -q "sl2[^(]* (pid [0-9]*, in .*), holding since [0-9-]*T[0-9:]*: $rx/hold B" $sl/C.err \
  && ok "run-exclusive with two slots: a waiting run names who holds each slot and since when" || { bad "run-exclusive: two slots, the waiting message"; cat $sl/C.err; }
# Default 1: no file, and FABRIKITO_RUN_SLOTS=2 cannot raise it: a second run waits, and its message says
# nothing of slots.
sl_reset
$S run-exclusive -- $rx/hold A $sl/marks $sl/goA 2>/dev/null & sA=$!
rx_until "grep -q 'A start' $sl/marks 2>/dev/null"
FABRIKITO_RUN_SLOTS=2 $S run-exclusive -- sh -c 'echo "B start" >> "$0"' $sl/marks 2>$sl/B.err & sB=$!
rx_until "grep -q 'waiting for the lock' $sl/B.err"; bw=$?
early=$(tr '\n' ' ' < $sl/marks)
touch $sl/goA; rx_wait $sA; rx_wait $sB; brc=$?
[ $bw = 0 ] && [ "$early" = "A start " ] && [ $brc = 0 ] && ! grep -q -i slot $sl/B.err && [ ! -e "$FABRIKITO_RUN_LOCK.2" ] \
  && ok "run-exclusive with no run-exclusive.slots keeps one run at a time, FABRIKITO_RUN_SLOTS=2 cannot raise it, and its messages are as before" || { bad "run-exclusive: the default of one run (waiting=$bw b=$brc; before A ended: $early)"; cat $sl/B.err; }
# The environment lowers the file's value for the runs that set it: with 2 in the file and FABRIKITO_RUN_SLOTS=1 in
# both, the first takes slot 1 and the second waits. (A run lowered to 1 competes for slot 1 only, so beside
# a run that holds slot 2 it starts: the total never goes above the file's number.)
sl_reset; echo 2 > "$sl_file"
FABRIKITO_RUN_SLOTS=1 $S run-exclusive -- $rx/hold A $sl/marks $sl/goA 2>/dev/null & sA=$!
rx_until "grep -q 'A start' $sl/marks 2>/dev/null"
a_slot1=$([ -f "$FABRIKITO_RUN_LOCK.holder" ] && [ ! -e "$FABRIKITO_RUN_LOCK.2.holder" ] && echo yes)
FABRIKITO_RUN_SLOTS=1 $S run-exclusive -- sh -c 'echo "B start" >> "$0"' $sl/marks 2>$sl/B.err & sB=$!
rx_until "grep -q 'waiting for the lock' $sl/B.err"; bw=$?
early=$(tr '\n' ' ' < $sl/marks)
touch $sl/goA; rx_wait $sA; rx_wait $sB; brc=$?
[ $bw = 0 ] && [ "$early" = "A start " ] && [ $brc = 0 ] && [ "$a_slot1" = yes ] \
  && ok "run-exclusive: FABRIKITO_RUN_SLOTS=1 lowers 2 in run-exclusive.slots: a run that sets it takes slot 1 only, and a second such run waits" || { bad "run-exclusive: the variable lowering the file (waiting=$bw b=$brc slot1=$a_slot1; before A ended: $early)"; cat $sl/B.err; }
# Nesting takes no second slot, in slot 2 and in slot 1 alike: inside each holder a nested run starts at
# once, and a third outside run waits for a slot.
sl_reset; echo 2 > "$sl_file"
$S run-exclusive -- $S run-exclusive -- $rx/hold N2 $sl/marks $sl/goN 2>$sl/N2.err & sN2=$!
rx_until "grep -q 'N2 start' $sl/marks 2>/dev/null"; n2=$?
$S run-exclusive -- $S run-exclusive -- $rx/hold N1 $sl/marks $sl/goN 2>$sl/N1.err & sN1=$!
rx_until "grep -q 'N1 start' $sl/marks 2>/dev/null"; n1=$?
$S run-exclusive -- sh -c 'echo "P start" >> "$0"' $sl/marks 2>$sl/P.err & sP=$!
rx_until "grep -q 'waiting for the lock' $sl/P.err"; pw=$?
early=$(tr '\n' ' ' < $sl/marks)
touch $sl/goN; rx_wait $sN2; n2rc=$?; rx_wait $sN1; n1rc=$?; rx_wait $sP; prc=$?
[ $n2 = 0 ] && [ $n1 = 0 ] && [ $pw = 0 ] && [ $n2rc = 0 ] && [ $n1rc = 0 ] && [ $prc = 0 ] && [ "$early" = "N2 start N1 start " ] && ! grep -q 'waiting' $sl/N2.err $sl/N1.err \
  && ok "run-exclusive with two slots: a run nested in the slot-2 holder and one nested in the slot-1 holder start at once, take no slot, and a third outside run waits" || { bad "run-exclusive: nesting with two slots (n2=$n2/$n2rc n1=$n1/$n1rc p waited=$pw rc=$prc; before: $early)"; cat $sl/marks; cat $sl/N2.err $sl/N1.err $sl/P.err; }
# The old variable alone names a slot file too (tl on #568): inside the slot-2 holder, with slot 1 held by
# another run, a nested run whose only held variable is FACTORY_RUN_EXCLUSIVE_HELD=<lock>.2:<pid> starts
# at once. Were the slot file not matched under that name, it would wait for both slots.
sl_reset; echo 2 > "$sl_file"
$S run-exclusive -- sh -c 'until [ -e "$1" ]; do sleep 0.1; done; env -u FABRIKITO_RUN_EXCLUSIVE_HELD FACTORY_RUN_EXCLUSIVE_HELD="$FABRIKITO_RUN_EXCLUSIVE_HELD" "$2" run-exclusive -- sh -c "echo Q start >> \"\$0\"" "$3"' x $sl/goQ "$S" $sl/marks 2>$sl/Q.err & sQ=$!
rx_until "[ -e '$FABRIKITO_RUN_LOCK.2.holder' ]"; q2=$?
$S run-exclusive -- $rx/hold B $sl/marks $sl/goB 2>$sl/B.err & sB=$!
rx_until "grep -q 'B start' $sl/marks 2>/dev/null"; qb=$?
touch $sl/goQ; rx_until "grep -q 'Q start' $sl/marks 2>/dev/null"; qs=$?
touch $sl/goB; rx_wait $sQ; qrc=$?; rx_wait $sB; brc=$?
[ $q2 = 0 ] && [ $qb = 0 ] && [ $qs = 0 ] && [ $qrc = 0 ] && [ $brc = 0 ] && ! grep -q 'waiting' $sl/Q.err \
  && ok "run-exclusive with two slots: a run nested in the slot-2 holder with only FACTORY_RUN_EXCLUSIVE_HELD naming that slot starts at once" || { bad "run-exclusive: nesting under the old variable in slot 2 (slot2=$q2 b=$qb q started=$qs q=$qrc b=$brc)"; cat $sl/marks; cat $sl/Q.err; }
# A value that is not a whole number from 1 to the host's core count is refused before the command runs,
# naming the value and where it came from: in the file and in the environment alike. An empty variable
# counts as unset.
sl_bad=0; sl_seen=
for v in 0 abc 2.5 -1 " 2" "$((sl_cores + 1))"; do
  sl_reset
  out=$(FABRIKITO_RUN_SLOTS=$v rx_bound $S run-exclusive -- sh -c 'echo ran > "$0"' $sl/ran 2>&1); rc=$?
  [ $rc != 0 ] && [ ! -e $sl/ran ] && echo "$out" | grep -qF "FABRIKITO_RUN_SLOTS" && echo "$out" | grep -qF "'$v'" || { sl_bad=1; sl_seen="$sl_seen [env $v: rc=$rc $out]"; }
  sl_reset; printf '%s\n' "$v" > "$sl_file"
  out=$(rx_bound $S run-exclusive -- sh -c 'echo ran > "$0"' $sl/ran 2>&1); rc=$?
  [ $rc != 0 ] && [ ! -e $sl/ran ] && echo "$out" | grep -qF "$sl_file" && echo "$out" | grep -qF "'$v'" || { sl_bad=1; sl_seen="$sl_seen [file $v: rc=$rc $out]"; }
done
sl_reset
out=$(FABRIKITO_RUN_SLOTS= rx_bound $S run-exclusive -- sh -c 'echo ran > "$0"' $sl/ran 2>&1); rc=$?
[ $rc = 0 ] && [ -e $sl/ran ] || { sl_bad=1; sl_seen="$sl_seen [env empty: rc=$rc $out]"; }
[ $sl_bad = 0 ] \
  && ok "run-exclusive refuses a number of runs at once that is 0, not a whole number or above the host's $sl_cores cores, in run-exclusive.slots or FABRIKITO_RUN_SLOTS, naming it and where, and runs nothing" || { bad "run-exclusive: an invalid number of runs at once"; echo "$sl_seen" | cut -c1-800; }
# run-exclusive.slots is read only as a regular file of this user's: a link there is refused, naming it,
# so that nobody who can make a link in another's lock folder points it at a number of their choosing.
sl_reset; echo 2 > $sl/elsewhere; ln -s $sl/elsewhere "$sl_file"
out=$(rx_bound $S run-exclusive -- sh -c 'echo ran > "$0"' $sl/ran 2>&1); rc=$?
rm -f "$sl_file" "$sl"/elsewhere
[ $rc != 0 ] && [ ! -e $sl/ran ] && echo "$out" | grep -qF "$sl_file" \
  && ok "run-exclusive refuses a run-exclusive.slots that is a symlink, naming it, and runs nothing" || { bad "run-exclusive: a symlinked run-exclusive.slots (rc=$rc)"; echo "$out" | tail -2; }
sl_reset
# On the default lock only slot 1 also takes the old-name lock (#273, tl on #559): a run of an older
# checkout holding the old lock takes slot 1's place. With 2 slots, one run of this version starts in
# slot 2 beside it, holding no old lock, and the next waits for the old-name lock in slot 1. The old
# default lock is macOS's only (#378).
sl_dfile="$fh_sup/fabrikito/run-exclusive.slots"
if [ "$FAB_OS" = macos ]; then
m=$sl/def.marks; rm -f "$m" "$sl"/go* "$sl"/*.err; mkdir -p "$fh_sup/fabrikito"; echo 2 > "$sl_dfile"
ruby $rx/oldhold.rb "$legacy" $m $sl/goO 2>/dev/null & so=$!
rx_until "grep -q 'old start' $m 2>/dev/null"
rx_def sh -c 'echo "A start $FABRIKITO_RUN_EXCLUSIVE_HELD" >> "$0"; until [ -e "$1" ]; do sleep 0.1; done' $m $sl/goA 2>$sl/dA.err & sA=$!
rx_until "grep -q 'A start' $m 2>/dev/null"; astart=$?
rx_def sh -c 'echo "B start" >> "$0"' $m 2>$sl/dB.err & sB=$!
rx_until "grep -q 'old-name lock' $sl/dB.err"; bw=$?
early=$(grep -c 'B start' $m)
touch $sl/goO; rx_wait $so; rx_until "grep -q 'B start' $m"; bstart=$?
touch $sl/goA; rx_wait $sA; arc=$?; rx_wait $sB; brc=$?
rm -f "$sl_dfile"
[ $astart = 0 ] && grep -q "^A start $newlock.2:[0-9]*\$" $m && [ $bw = 0 ] && [ "$early" = 0 ] && [ $bstart = 0 ] && [ $arc = 0 ] && [ $brc = 0 ] \
  && ok "run-exclusive with two slots on the default lock: beside an older checkout's run holding the old-name lock, a run starts in slot 2, and the next waits for the old-name lock in slot 1" || { bad "run-exclusive: two slots beside an old-name run (a=$astart/$arc b waited=$bw early=$early b=$bstart/$brc)"; cat $m; cat $sl/dA.err $sl/dB.err; }
else
  skip "run-exclusive with two slots on the default lock: beside an older checkout's run holding the old-name lock, a run starts in slot 2, and the next waits for the old-name lock in slot 1" "$rx_mac"
fi

echo "--- test/e2e.sh takes the run lock itself (#309)"
el=$rx/el; mkdir -p $el/src/test/e2e $el/vol
cp $SRC/test/e2e.sh $el/src/test/e2e.sh; ln -s $SRC/fabrikito $el/src/fabrikito
# The tmux guard too (#307): test/e2e.sh starts nothing from a tree that has none, as test/e2e-exit-trap.sh's tree shows.
mkdir $el/src/test/guard && cp $SRC/test/guard/tmux $el/src/test/guard/tmux && chmod +x $el/src/test/guard/tmux
echo 'int main(void) { return 0; }' > $el/src/test/e2e/fake-claude.c
for el_a in lib $AREAS; do echo "e2e_end=$el_a" > $el/src/test/e2e/$el_a.sh; done
{ echo "el_d=$el; el_lock=$FABRIKITO_RUN_LOCK"; cat <<'EOF'
echo "$T_TOP" > $el_d/top; echo "E start" >> $el_d/marks
{ echo "args=$#:${2-}"; echo "var=${EL_VAR-unset}"
  echo "left=${E2E_LOCK_PID-unset},${E2E_NO_LOCK-unset},${FABRIKITO_RUN_EXCLUSIVE_HELD-unset},${FACTORY_RUN_EXCLUSIVE_HELD-unset}"; echo "tree=${E2E_LOCK_TREE-unset}"
  [ "$FABRIKITO_RUN_LOCK" = "$T/rx-lock/run-exclusive.lock" ] && [ "$FACTORY_RUN_LOCK" = "$T/rx-lock/run-exclusive.lock" ] && echo "own=yes" || echo "own=no"
  echo "outer=$(ruby -e 'f = (File.open(ARGV[0]) rescue exit); puts f.flock(File::LOCK_EX | File::LOCK_NB) ? "free" : "held"' "$el_lock")"
  echo "holder=$(ruby -rjson -e 'puts JSON.parse(File.read(ARGV[0]))["cmd"]' "$el_lock.holder" 2>/dev/null)"
  echo "inner=$($S run-exclusive -- sh -c 'echo ran' 2>&1)$([ -f "$T/rx-lock/run-exclusive.lock" ] && echo ", on its own lock")"
} > $el_d/seen
if [ -e $el_d/wait ]; then until [ -e $el_d/ego ]; do sleep 0.1; done; fi
echo "E end" >> $el_d/marks
EOF
  echo "e2e_end=${AREAS%% *}"; } > $el/src/test/e2e/${AREAS%% *}.sh
el_cmd="env TEST_VOLUME=$el/vol $BASH $el/src/test/e2e.sh"
el_reset() { rm -f "$el/marks" "$el/seen" "$el/top" "$el/out" "$el/wait" "$el/ego" "$el/hgo"; }
el_result() { grep -qE '^RESULT pass=[1-9][0-9]* fail=0$'; }
el_show() { echo "  marks: $(tr '\n' ' ' < $el/marks 2>/dev/null)"; sed 's/^/  seen: /' $el/seen 2>/dev/null; }

# Outside the lock, and the lock is free: the run takes it, and holds it while the cases run.
el_reset
out=$(EL_VAR=kept rx_bound $el_cmd one "two words" 2>&1); rc=$?
[ $rc = 0 ] && echo "$out" | el_result && grep -qx 'outer=held' $el/seen && grep -q "^holder=.* $el/src/test/e2e.sh one two words\$" $el/seen \
  && ok "test/e2e.sh started outside the lock takes it: the lock is held while the cases run, by this run" || { bad "test/e2e.sh outside the lock (rc=$rc)"; echo "$out" | tail -3; el_show; }
grep -qx 'left=unset,unset,unset,unset' $el/seen && grep -qx 'own=yes' $el/seen && grep -qx 'inner=ran, on its own lock' $el/seen \
  && ok "test/e2e.sh under the lock it took: none of the lock's variables is left, and the run's own lock works" || { bad "test/e2e.sh: the run's own lock and what is left of the variables"; el_show; }
grep -qx 'args=2:two words' $el/seen && grep -qx 'var=kept' $el/seen \
  && ok "test/e2e.sh: arguments and the environment reach the run it starts under the lock" || { bad "test/e2e.sh: arguments and environment after the lock step"; el_show; }
# Outside the lock while another run holds it: it waits, says so, and runs after that run.
el_reset
$S run-exclusive -- $rx/hold H $el/marks $el/hgo 2>/dev/null &
h=$!
rx_until "grep -q 'H start' $el/marks 2>/dev/null"
$el_cmd > $el/out 2>&1 &
e=$!
rx_until "grep -q 'waiting for the lock' $el/out"; waiting=$?
before=$(cat $el/marks 2>/dev/null)
touch $el/hgo; rx_wait $h; hrc=$?; rx_wait $e; erc=$?
[ $waiting = 0 ] && [ "$before" = "H start" ] && [ $hrc = 0 ] && [ $erc = 0 ] && el_result < $el/out && [ "$(tr '\n' ' ' < $el/marks)" = "H start H end E start E end " ] \
  && ok "test/e2e.sh started while another run holds the lock waits for it, says so, and runs after it" || { bad "test/e2e.sh while the lock is held (waiting=$waiting h=$hrc e=$erc)"; tail -3 $el/out; el_show; }
# Under run-exclusive already (the command the docs gave until #309): it does not wait for itself.
el_reset
out=$(rx_bound $S run-exclusive -- $el_cmd 2>&1); rc=$?
[ $rc = 0 ] && echo "$out" | el_result && ! echo "$out" | grep -q 'waiting for the lock' && grep -qx 'outer=held' $el/seen && grep -q "^holder=env TEST_VOLUME=$el/vol " $el/seen \
  && ok "test/e2e.sh under run-exclusive runs at once: it does not wait for itself, and the lock stays with the run that took it" || { bad "test/e2e.sh under run-exclusive (rc=$rc)"; echo "$out" | tail -3; el_show; }
# The explicit option: E2E_NO_LOCK=1 runs without the lock, here while another run holds it.
el_reset
$S run-exclusive -- $rx/hold H $el/marks $el/hgo 2>/dev/null &
h=$!
rx_until "grep -q 'H start' $el/marks 2>/dev/null"
out=$(E2E_NO_LOCK=1 rx_bound $el_cmd 2>&1); rc=$?
during=$(tr '\n' ' ' < $el/marks)
touch $el/hgo; rx_wait $h; hrc=$?
[ $rc = 0 ] && echo "$out" | el_result && [ "$during" = "H start E start E end " ] && [ $hrc = 0 ] && grep -q "^holder=$rx/hold H " $el/seen && grep -qx 'left=unset,unset,unset,unset' $el/seen \
  && ok "test/e2e.sh with E2E_NO_LOCK=1 runs without the lock, while another run holds it, and the option is not left for what it starts" || { bad "test/e2e.sh with E2E_NO_LOCK=1 (rc=$rc h=$hrc during: $during)"; echo "$out" | tail -3; el_show; }
# The run's own lock step follows the number of runs at once (#559): with 2 in run-exclusive.slots and
# another run holding, test/e2e.sh takes the second slot and runs at once, beside it.
el_reset; echo 2 > "$sl_file"
$S run-exclusive -- $rx/hold H $el/marks $el/hgo 2>/dev/null &
h=$!
rx_until "grep -q 'H start' $el/marks 2>/dev/null"
out=$(rx_bound $el_cmd 2>&1); rc=$?
during=$(tr '\n' ' ' < $el/marks)
touch $el/hgo; rx_wait $h; hrc=$?
rm -f "$sl_file"
[ $rc = 0 ] && echo "$out" | el_result && ! echo "$out" | grep -q 'waiting for the lock' && [ "$during" = "H start E start E end " ] && [ $hrc = 0 ] && grep -qx 'left=unset,unset,unset,unset' $el/seen \
  && ok "test/e2e.sh with 2 in run-exclusive.slots takes a free slot beside another run's and runs at once" || { bad "test/e2e.sh with two slots (rc=$rc h=$hrc during: $during)"; echo "$out" | tail -3; el_show; }
# E2E_LOCK_PID alone is not trusted: one that names another process, here the very run that holds the
# lock, does not skip the lock. Then TERM to the waiting run ends it, and nothing of the run starts.
el_reset
$S run-exclusive -- $rx/hold H $el/marks $el/hgo 2>/dev/null &
h=$!
rx_until "grep -q 'H start' $el/marks 2>/dev/null"
E2E_LOCK_PID=$h $el_cmd > $el/out 2>&1 &
e=$!
rx_until "grep -q 'waiting for the lock' $el/out"; waiting=$?
[ $waiting = 0 ] && [ "$(cat $el/marks)" = "H start" ] \
  && ok "test/e2e.sh does not trust E2E_LOCK_PID alone: one that names another process, even the lock's holder, still waits for the lock" || { bad "test/e2e.sh skipped the lock on an E2E_LOCK_PID that is not its own (waiting=$waiting)"; tail -3 $el/out; el_show; }
kill -TERM $e; rx_wait $e; erc=$?
touch $el/hgo; rx_wait $h; hrc=$?
[ $erc = 143 ] && [ $hrc = 0 ] && [ "$(tr '\n' ' ' < $el/marks)" = "H start H end " ] && [ ! -e $el/top ] && ! grep -q -e RESULT -e ABORTED $el/out \
  && ok "TERM to test/e2e.sh while it waits for the lock ends the wait (143), and nothing of the run starts" || { bad "TERM to test/e2e.sh while it waits (e=$erc h=$hrc)"; tail -3 $el/out; el_show; }
# TERM during the run goes to the pid the caller started, which is run-exclusive now: it must still reach
# the run's exit trap (#306), and the lock must come free.
el_reset; touch $el/wait
$el_cmd > $el/out 2>&1 &
e=$!
rx_until "[ -s $el/seen ]"; started=$?
kill -TERM $e; rx_wait $e; erc=$?
el_top=$(cat $el/top 2>/dev/null)
after=$(rx_bound $S run-exclusive -- sh -c 'echo ran' 2>&1)
[ $started = 0 ] && [ $erc = 143 ] && grep -q '^ABORTED before the end' $el/out && [ "$(cat $el/marks)" = "E start" ] && [ -n "$el_top" ] && [ ! -e "$el_top" ] && [ "$after" = ran ] \
  && ok "TERM to test/e2e.sh during the run reaches its exit trap through run-exclusive: the scratch folder is removed, exit 143, and the lock is free" || { bad "TERM to test/e2e.sh during the run (started=$started e=$erc after=$after)"; tail -3 $el/out; el_show; }
# Whatever the result: the fixture waits for this file, and rx_wait's limit bounds run-exclusive, not the
# run under it. If TERM did not get through, which is what the case is for, the run would loop for ever.
touch $el/ego
# Only a failure leaves that run's scratch folder: removed by the path it wrote down, if shaped like one.
case $el_top in "$e2e_tmp"/team-e2e.????) if [ -d "$el_top" ]; then rm -rf "$el_top"; fi ;; esac
# el_queued [command...]: a run queued behind a held lock. The command runs while the run waits, then the
# lock is released. Leaves waiting, hrc (the holder) and erc (the run); EL_RUN replaces the run's command.
el_queued() {
  el_reset
  $S run-exclusive -- $rx/hold H $el/marks $el/hgo 2>/dev/null &
  h=$!
  rx_until "grep -q 'H start' $el/marks 2>/dev/null"
  ${EL_RUN:-$el_cmd} > $el/out 2>&1 &
  e=$!
  rx_until "grep -q 'waiting for the lock' $el/out"; waiting=$?
  [ $# -eq 0 ] || "$@"
  touch $el/hgo; rx_wait $h; hrc=$?; rx_wait $e; erc=$?
}
el_ran() { [ $waiting = 0 ] && [ $hrc = 0 ] && [ $erc = 0 ] && el_result < $el/out && [ "$(tr '\n' ' ' < $el/marks)" = "H start H end E start E end " ]; }
el_stopped() { [ $waiting = 0 ] && [ $hrc = 0 ] && [ $erc = 64 ] && [ "$(tr '\n' ' ' < $el/marks)" = "H start H end " ] && [ ! -e $el/top ] && ! grep -q -e RESULT -e ABORTED $el/out; }
el_git() { git -C $el/src -c user.name=e2e -c user.email=e2e@example.invalid "$@"; }
# The option is 1 and nothing else (sec2 on #356): any other value takes the lock, as no value does.
EL_RUN="env E2E_NO_LOCK=0 $el_cmd" el_queued
el_ran && grep -qx 'left=unset,unset,unset,unset' $el/seen \
  && ok "test/e2e.sh with E2E_NO_LOCK=0 takes the lock like a run without the option: only 1 runs without it" || { bad "test/e2e.sh with E2E_NO_LOCK=0 (waiting=$waiting h=$hrc e=$erc)"; tail -3 $el/out; el_show; }
# A run that waited tests the tree as it is after the wait, so it stops when that is no longer the tree it
# was queued for (sec2 on #356): a seat that moves its worktree to its next task while its run queues
# would otherwise report a result for another commit. Only a tree that is itself the top of a git checkout
# is recorded and compared. The stub tree above was none, and its runs went on; one that merely sits
# inside some other checkout is not judged by that checkout's state either (tl on #356).
git init -q $el && git -C $el -c user.name=e2e -c user.email=e2e@example.invalid commit -q --allow-empty -m outer
el_queued git -C $el -c user.name=e2e -c user.email=e2e@example.invalid commit -q --allow-empty -m "outer moved"
el_ran && ok "test/e2e.sh in a tree that only sits inside another git checkout is not judged by that checkout: the run goes on after its wait" || { bad "test/e2e.sh in a tree inside another checkout (waiting=$waiting h=$hrc e=$erc)"; tail -3 $el/out; el_show; }
git init -q $el/src && el_git add -A && el_git commit -q -m tree || bad "test setup: could not make the stub tree a git checkout"
el_h1=$(el_git rev-parse HEAD)
el_queued
el_ran && grep -qx 'tree=unset' $el/seen \
  && ok "test/e2e.sh in a git checkout that did not change while the run waited runs as before, and the record of the tree is not left for what it starts" || { bad "test/e2e.sh in an unchanged checkout (waiting=$waiting h=$hrc e=$erc)"; tail -3 $el/out; el_show; }
el_queued el_git commit -q --allow-empty -m "the next task"
el_h2=$(el_git rev-parse HEAD)
el_stopped && grep -F "$el_h1" $el/out | grep -F "$el_h2" | grep -qF "export" \
  && ok "test/e2e.sh stops (64) before anything is made when HEAD moved while the run waited, naming both commits and the export" || { bad "test/e2e.sh after HEAD moved during the wait (waiting=$waiting h=$hrc e=$erc)"; tail -3 $el/out; el_show; }
el_queued touch $el/src/a-new-file
el_stopped && grep -F "$el_h2" $el/out | grep -qF "changed or new files" \
  && ok "test/e2e.sh stops (64) when the tree's changed or new files differ after the wait, at the same commit" || { bad "test/e2e.sh after a new file during the wait (waiting=$waiting h=$hrc e=$erc)"; tail -3 $el/out; el_show; }
rm -f "$el/src/a-new-file"
# git missing or failing, at either start, means no record and no check, never a new failure (tl on #356).
# Here git answers at the first start and fails at the second, with HEAD moved in between.
mkdir -p $el/nogit; printf '#!/bin/sh\nif [ -e %s/gitfails ]; then for a in "$@"; do [ "$a" = --show-toplevel ] && exit 1; done; fi\nexec %s "$@"\n' $el "$(command -v git)" > $el/nogit/git; chmod +x $el/nogit/git
el_break() { touch $el/gitfails; el_git commit -q --allow-empty -m "moved, and git fails"; }
# A script puts the stand-in first on PATH: PATH may hold a space, and EL_RUN is split into words.
printf '#!/bin/sh\nPATH=%s/nogit:$PATH exec env TEST_VOLUME=%s/vol %s %s/src/test/e2e.sh\n' $el $el "$BASH" $el > $el/nogit/run; chmod +x $el/nogit/run
EL_RUN=$el/nogit/run el_queued el_break
rm -f "$el/gitfails"
el_ran && ok "test/e2e.sh goes on when git cannot describe the tree after the wait: no check, never a new failure" || { bad "test/e2e.sh with a git that fails after the wait (waiting=$waiting h=$hrc e=$erc)"; tail -3 $el/out; el_show; }
echo "--- two runs of test/e2e.sh at once share nothing (#701)"
# Two runs from one stub tree, on one test volume, each in its own slot of 2. The tree is el's (above), with
# its own fixture as the first area. The fixture records what its run uses: its scratch folder, its folder on
# the test volume (made here as up makes it), the tmux folder, the guard's roots, the git config, the history
# file and the run's own lock. Then the run whose start mark is first waits for the second's start (or for
# $pr/go, in the control), and the other waits until the first run has ended and removed its folders, then
# records whether the first run's folders were gone and its own still there at that moment. The volume folder
# is named after the run's scratch folder and its pid (#701): see e2e_vname in test/e2e.sh.
# As the area's rule says, no wait here ends on time (tl on #712): a run setting up on a loaded host can take
# long before its start mark. Each wait ends on its event, or on $pr/stop, which the case writes as soon as
# one of the two runs has ended while the other has not (so the other's event cannot come any more). Its
# bound guards only against a hang: a wait that reaches it records "timeout", and the case fails naming it.
pr=$rx/pr; mkdir -p $pr/src/test/e2e $pr/vol $pr/src/test/guard
cp $SRC/test/e2e.sh $pr/src/test/e2e.sh; ln -s $SRC/fabrikito $pr/src/fabrikito
cp $SRC/test/guard/tmux $pr/src/test/guard/tmux && chmod +x $pr/src/test/guard/tmux
echo 'int main(void) { return 0; }' > $pr/src/test/e2e/fake-claude.c
for pr_a in lib $AREAS; do echo "e2e_end=$pr_a" > $pr/src/test/e2e/$pr_a.sh; done
{ echo "pr_d=$pr"; cat <<'EOF'
pr_n=${T_TOP##*/}; mkdir -p "$VOL/$ROOT"
{ echo "top=$T_TOP"; echo "vol=$VOL/$ROOT"; echo "pid=$$"; echo "tmux=$TMUX_TMPDIR"; echo "roots=$TMUX_GUARD_ROOTS"
  echo "git=$GIT_CONFIG_GLOBAL"; echo "hist=$HISTFILE"; echo "lock=$FABRIKITO_RUN_LOCK"; } > "$pr_d/seen-$pr_n"
echo "start $pr_n" >> "$pr_d/marks"
# pr_await <condition>: prints met when the condition holds, stop when the case wrote $pr_d/stop and the
# condition still does not hold, and timeout after 3000 turns of 0.2 s (10 minutes, a hang guard only).
pr_await() { local i=0; until eval "$1"; do
  [ -e "$pr_d/stop" ] && { if eval "$1"; then echo met; else echo stop; fi; return; }
  i=$((i + 1)); [ $i -ge 3000 ] && { echo timeout; return; }; sleep 0.2; done; echo met; }
# Which run is first is read from the marks, not from a count at one moment: two runs that write their marks
# before either reads them would both count two.
pr_f=$(sed -n 's/^start //p' "$pr_d/marks" | head -1)
if [ "$pr_f" = "$pr_n" ]; then
  echo "wait=$(pr_await '[ "$(grep -c "^start" "$pr_d/marks")" -ge 2 ] || [ -e "$pr_d/go" ]')" >> "$pr_d/seen-$pr_n"
else
  pr_ft=$(sed -n 's/^top=//p' "$pr_d/seen-$pr_f"); pr_fv=$(sed -n 's/^vol=//p' "$pr_d/seen-$pr_f")
  echo "wait=$(pr_await '[ -n "$pr_ft" ] && [ ! -e "$pr_ft" ]')" >> "$pr_d/seen-$pr_n"
  # Both read at one moment, after the wait: the first run's folders gone, this run's own still there.
  { [ -n "$pr_ft" ] && [ -n "$pr_fv" ] && [ ! -e "$pr_ft" ] && [ ! -e "$pr_fv" ] && echo "first=gone" || echo "first=there"
    [ -d "$T_TOP" ] && [ -d "$VOL/$ROOT" ] && echo "own=kept" || echo "own=gone"; } >> "$pr_d/seen-$pr_n"
fi
echo "end $pr_n" >> "$pr_d/marks"
EOF
  echo "e2e_end=${AREAS%% *}"; } > $pr/src/test/e2e/${AREAS%% *}.sh
# pr_clean: removes the scratch folder of a run that did not end well (only a failure leaves one), by the path
# its fixture wrote down, if shaped like one. Run before the records are reset, so a run of the two-slot
# phase that failed is cleaned up too (tl on #712).
pr_clean() { local f t; for f in $pr/seen-*; do [ -f "$f" ] || continue; t=$(sed -n 's/^top=//p' "$f")
  case $t in "$e2e_tmp"/team-e2e.????) if [ -d "$t" ]; then rm -rf "$t"; fi ;; esac; done; }
pr_reset() { pr_clean; rm -f "$pr"/marks "$pr"/seen-* "$pr"/A.out "$pr"/B.out "$pr"/go "$pr"/stop "$pr"/killed "$sl_file"; }
# pr_val <run's name> <key>: a value its fixture recorded.
pr_val() { sed -n "s/^$2=//p" "$pr/seen-$1"; }
pr_show() { echo "  marks: $(tr '\n' ' ' < $pr/marks 2>/dev/null)"; for f in $pr/seen-*; do [ -f "$f" ] && sed "s#^#  ${f##*/}: #" "$f"; done; tail -2 $pr/A.out $pr/B.out 2>/dev/null; }
pr_cmd="env TEST_VOLUME=$pr/vol $BASH $pr/src/test/e2e.sh"
# pr_kill <pid>: a stub run that outlived every bound. Its pid is run-exclusive's (test/e2e.sh execs into it),
# which started the stub test/e2e.sh as its child: both are killed, the child first, by pid, so nothing of
# the run is left to write marks into the next phase (tl on #712).
pr_kill() { echo "$1" >> $pr/killed; pkill -KILL -P "$1" 2>/dev/null; kill -KILL "$1" 2>/dev/null; }
# pr_live <pid>: whether that job of this shell still runs, from bash's job table (sec on #712). kill -0
# cannot tell: once bash has reaped a run that ended, its pid can belong to another process of the user's.
# The table is written to a file by the builtin itself, in this shell: no subshell has to see the jobs.
pr_live() { jobs -pr > $pr/jobs; grep -qx "$1" $pr/jobs; }
# pr_until <condition>: waits for the condition, or for run A to end (the condition can then never come).
# The bound (3000 turns of 0.2 s) guards only against a hang; it returns 1 then, as when A ended first.
pr_until() { local i=0; until eval "$1"; do pr_live $pA || { eval "$1"; return; }
  i=$((i + 1)); [ $i -ge 3000 ] && return 1; sleep 0.2; done; }
# pr_both: waits for both runs to end and sets parc and pbrc. While one has ended and the other has not, it
# writes $pr/stop, so the other's fixture stops waiting for an event that cannot come. Its bound, 4500
# turns of 0.2 s (pr_bound), is past the fixtures' own, so it guards only against a hang (rx_wait's 60 s
# would be a limit on time, tl on #712): it then kills the runs the job table listed in that turn, and
# only those, and their status is that of the kill.
pr_both() { local i=0 a b; while a=; b=; pr_live $pA && a=1; pr_live $pB && b=1; [ -n "$a$b" ]; do
  [ "$a$b" = 1 ] && : > $pr/stop
  i=$((i + 1)); [ $i -ge ${pr_bound:-4500} ] && { [ -n "$a" ] && pr_kill $pA; [ -n "$b" ] && pr_kill $pB; break; }; sleep 0.2; done
  wait $pA; parc=$?; wait $pB; pbrc=$?; }
# pr_waits: each run's wait as its fixture recorded it, for a failure's message.
pr_waits() { echo "waits: ${pr_1:-?}=$(pr_val "$pr_1" wait 2>/dev/null) ${pr_2:-?}=$(pr_val "$pr_2" wait 2>/dev/null)"; }
# With 2 in run-exclusive.slots: both runs hold a slot at once.
pr_reset; echo 2 > "$sl_file"
$pr_cmd > $pr/A.out 2>&1 & pA=$!
pr_until "grep -q '^start' $pr/marks 2>/dev/null"
$pr_cmd > $pr/B.out 2>&1 & pB=$!
pr_both
rm -f "$sl_file"
pr_1=$(sed -n 's/^start //p' $pr/marks | sed -n 1p); pr_2=$(sed -n 's/^start //p' $pr/marks | sed -n 2p)
pr_m=$(sed 's/ .*//' $pr/marks | tr '\n' ' ')
pr_slots=$(cat $pr/A.out $pr/B.out | sed -n "s#^test/e2e.sh: running under the host's run lock (\(.*\))\$#\1#p" | LC_ALL=C sort | tr '\n' ' ')
# The run names a lock under the home folder from ~ (test/e2e.sh), so the expected names are written the same way.
pr_lk=$FABRIKITO_RUN_LOCK; case $pr_lk in "$HOME"/*) pr_lk="~${pr_lk#"$HOME"}" ;; esac
[ $parc = 0 ] && [ $pbrc = 0 ] && el_result < $pr/A.out && el_result < $pr/B.out && [ "$pr_m" = "start start end end " ] \
  && [ "$(pr_val "$pr_1" wait)" = met ] && [ "$pr_slots" = "$pr_lk $pr_lk.2 " ] \
  && ok "two runs of test/e2e.sh with 2 in run-exclusive.slots run at once, each in its own slot, and both pass" || { bad "two runs of test/e2e.sh at once (a=$parc b=$pbrc marks: $pr_m slots: $pr_slots $(pr_waits))"; pr_show; }
pr_same=
for k in top vol pid tmux roots git hist lock; do
  v1=$(pr_val "$pr_1" $k); v2=$(pr_val "$pr_2" $k)
  { [ -n "$v1" ] && [ "$v1" != "$v2" ]; } || pr_same="$pr_same $k"
done
[ -n "$pr_1" ] && [ -n "$pr_2" ] && [ -z "$pr_same" ] \
  && ok "two runs of test/e2e.sh at once use a scratch folder, a test volume folder, a tmux folder, guard roots, a git config, a history file and a run lock of their own" || { bad "two runs at once share:$pr_same"; pr_show; }
[ -n "$pr_1" ] && [ -n "$(pr_val "$pr_1" pid)" ] && [ "$(pr_val "$pr_1" vol)" = "$pr/vol/Projects/_teamtest-$pr_1-$(pr_val "$pr_1" pid)" ] \
  && [ -n "$pr_2" ] && [ -n "$(pr_val "$pr_2" pid)" ] && [ "$(pr_val "$pr_2" vol)" = "$pr/vol/Projects/_teamtest-$pr_2-$(pr_val "$pr_2" pid)" ] \
  && ok "each run's folder on the test volume is named after its scratch folder and its pid, not its pid alone" || { bad "the test volume folders are not named after the runs' scratch folders and pids"; pr_show; }
[ "$(pr_val "$pr_2" wait)" = met ] && [ "$(pr_val "$pr_2" first)" = gone ] && [ "$(pr_val "$pr_2" own)" = kept ] \
  && [ ! -e "$(pr_val "$pr_1" top)" ] && [ ! -e "$(pr_val "$pr_1" vol)" ] && [ ! -e "$(pr_val "$pr_2" top)" ] && [ ! -e "$(pr_val "$pr_2" vol)" ] \
  && ok "the run that ends first removes its own folders and leaves the other run's, which that run removes when it ends" || { bad "two runs at once: what each removed ($(pr_waits))"; pr_show; }
# The control: with no run-exclusive.slots, the second run waits for the first to end.
pr_reset
$pr_cmd > $pr/A.out 2>&1 & pA=$!
pr_until "grep -q '^start' $pr/marks 2>/dev/null"
$pr_cmd > $pr/B.out 2>&1 & pB=$!
pr_until "grep -q 'waiting for the lock' $pr/B.out"; pr_w=$?
touch $pr/go; pr_both
pr_1=$(sed -n 's/^start //p' $pr/marks | sed -n 1p); pr_2=$(sed -n 's/^start //p' $pr/marks | sed -n 2p)
pr_m=$(sed 's/ .*//' $pr/marks | tr '\n' ' ')
[ $pr_w = 0 ] && [ $parc = 0 ] && [ $pbrc = 0 ] && el_result < $pr/A.out && el_result < $pr/B.out && [ "$pr_m" = "start end start end " ] \
  && [ "$(pr_val "$pr_1" wait)" = met ] && [ "$(pr_val "$pr_2" wait)" = met ] \
  && ok "two runs of test/e2e.sh with no run-exclusive.slots run one after the other: the second waits for the lock" || { bad "two runs of test/e2e.sh, one slot (waiting=$pr_w a=$parc b=$pbrc marks: $pr_m $(pr_waits))"; pr_show; }
pr_clean
# At its bound, pr_both kills only a run that was still running in that turn (sec on #712): the pid of a run
# that ended may belong to another process by then. A job that ends at once beside one that outlives a
# short bound: only the second's pid reaches pr_kill, and it dies of the KILL (137).
rm -f "$pr"/killed "$pr"/stop
true & pA=$!; sleep 60 & pB=$!
pr_bound=10; pr_both; pr_bound=
pr_k=$(tr '\n' ' ' < $pr/killed 2>/dev/null)
[ "$pr_k" = "$pB " ] && [ $parc = 0 ] && [ $pbrc = 137 ] \
  && ok "at its hang bound the two-run wait kills only the run still running, never the pid of one that ended" || bad "the two-run wait at its bound (killed: ${pr_k:-none}, a=$pA rc $parc, b=$pB rc $pbrc)"
rm -f "$pr"/killed "$pr"/stop "$pr"/jobs
# No folder a case makes outside the scratch folder may be named by the pid alone (#701, tl on #712): the stub
# runs above have empty areas, so only this sees a pid-named path come back into an area. A line that puts a
# pid into a name ends with "# pid-name-ok: <reason>". test/e2e-pid-names.sh holds the one copy of the
# pattern, which a narrowed run of test/e2e.sh runs too (#760).
pr_pid=$(cd $SRC && test/e2e-pid-names.sh test/e2e.sh test/e2e/*.sh 2>&1)
[ $? = 0 ] && [ -z "$pr_pid" ] && ok "no e2e file names a folder or file by the pid without saying why" || bad "an e2e file names something by the pid: $pr_pid"
# A scan that did not run is no pass (#763): with a grep that fails (status 2) first on its PATH, the script
# exits 2 and says the scan failed, where it passed before. Its results for grep's 0 and 1 stay as they were:
# a file with a pid-named line gives that line and 1, a file without gives nothing and 0.
mkdir -p "$T/grep763" && printf '#!/bin/sh\necho "grep: a stand-in that fails" >&2\nexit 2\n' > "$T/grep763/grep" && chmod +x "$T/grep763/grep"
pr_g=$(cd $SRC && PATH="$T/grep763:$PATH" test/e2e-pid-names.sh test/e2e.sh 2>&1); pr_grc=$?
[ "$pr_grc" = 2 ] && printf '%s\n' "$pr_g" | grep -qF "test/e2e-pid-names.sh: the scan failed" \
  && ok "test/e2e-pid-names.sh exits 2 and says the scan failed when its grep fails" || bad "test/e2e-pid-names.sh with a grep that fails (rc=$pr_grc): $pr_g"
printf 'mkdir "$T/x-$$"\n' > "$T/pid763-yes.sh"; printf 'mkdir "$T/x"\n' > "$T/pid763-no.sh" # pid-name-ok: a line for the scan to find, written to a file, not run
pr_g=$("$SRC/test/e2e-pid-names.sh" "$T/pid763-yes.sh" 2>&1); pr_grc=$?
pr_g0=$("$SRC/test/e2e-pid-names.sh" "$T/pid763-no.sh" 2>&1); pr_g0rc=$?
[ "$pr_grc" = 1 ] && [ "$pr_g" = "$T/pid763-yes.sh:1:mkdir \"\$T/x-\$\$\"" ] && [ "$pr_g0rc" = 0 ] && [ -z "$pr_g0" ] \
  && ok "test/e2e-pid-names.sh still gives a pid-named line and 1, and nothing and 0 for a file without one" || bad "test/e2e-pid-names.sh on a file with and without a pid-named line (rc=$pr_grc, $pr_g0rc): $pr_g $pr_g0"
# What this can show is that the cases of this area, which all run on the run's own lock, did not make
# the real lock's folder. It says nothing about the run as a whole: started plainly, the run's own lock
# step (#309) took the real lock before this area began, and made the folder then if it was not there.
# So it can fail only where the folder was missing when the area began: a run with E2E_NO_LOCK=1 or with
# a lock elsewhere, on a machine that has none yet. Where the folder exists it cannot tell who made it.
{ [ $real_was = 1 ] || [ ! -e "$real" ]; } && ok "this area's cases, on the run's own lock, did not make the real lock's folder ($real)" || bad "this area's cases made the real lock's folder $real"
{ [ $real_old_was = 1 ] || [ ! -e "$real_old" ]; } && ok "this area's cases, on the run's own lock, did not make the real lock's old folder ($real_old)" || bad "this area's cases made the real lock's old folder $real_old"
# The guard folder is empty: no start of the library in this area fell back to a default lock outside
# its case's own stand-in home. Then the area's RUBYOPT goes, so the areas after this one start ruby as
# before.
[ -z "$(ls -A "$rx_ghs")" ] \
  && ok "run-exclusive: no start of the library in this area fell back to a default lock outside its case's own folder" || { bad "run-exclusive: a start of the library fell back to a default lock, here under the guard folder and on the host's real lock without the guard"; ls -A "$rx_ghs/"*; }
if [ $rx_rubyopt_set = 1 ]; then export RUBYOPT=$rx_rubyopt; else unset RUBYOPT; fi; unset RX_GUARD_HOME
umask "$rx_umask"
e2e_end=exclusive # the last line: test/e2e.sh checks that the file ran to here
