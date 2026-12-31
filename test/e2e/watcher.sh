# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# The watcher of a team's tmux server (#324, lib/server_watch.rb): it records when the server stopped, and
# whether down did it. Every server here is a private one, named by its socket (-S), never a real team's.
# Uses ownserver.sh's helpers: ow_yaml, owr and the recording stand-in tmux.
echo "--- the watcher of a team's tmux server (#324)"
WR=$SRC/lib/server_watch.rb
# ww_wait <command...>: true once the command is, within 10 s.
ww_wait() { local i=0; while [ $i -lt 40 ]; do "$@" && return 0; sleep 0.25; i=$((i + 1)); done; return 1; }
# ww_running <watch folder>: the pid of the watcher holding that folder's lock (exit 1: none runs).
ww_running() { ruby "$WR" running "$1" 2>/dev/null; }
# Exit 2 is a watcher that holds the lock and has not written its pid yet: running, not gone.
ww_gone() { local r=0; ww_running "$1" >/dev/null || r=$?; [ $r = 1 ]; }
# ww_wp <watch folder>: the watcher's pid, waiting for it: up returns as soon as the daemon is on its way,
# a moment before it holds the lock.
ww_wp() { ww_wait ww_running "$1" >/dev/null; ww_running "$1"; }
# ww_n <watch folder>: how many stop records it holds.
ww_n() { find "$1/stops" -name '*.txt' 2>/dev/null | grep -c .; }
ww_last() { find "$1/stops" -name '*.txt' 2>/dev/null | sort | tail -1; }
# ww_rec <record>: its lines up to its processes: line, for a failure branch to print. The lines after it are the
# host's own processes, which a run's log (CI's is public) has no need of (sec on #903).
ww_rec() { sed '/^processes/q' "$1" 2>/dev/null; }
ww_more() { [ "$(ww_n "$1")" -gt "$2" ]; }
# ww_count <watch folder>: how many watcher processes watch it (read from ps, never acted on).
ww_count() { ps -ax -o args= | awk -v d="$1" '$2 ~ /\/server_watch\.rb$/ && $3 == "run" && $4 == d' | grep -c .; }
ww_srv() { tmux -S "$1" display-message -p '#{pid}' 2>/dev/null; }

ow_yaml $T/ww.yaml ww ww own
sw=$OWT/ww/tmux/server; wd=$T/ww/watch
owr $T/ww $S -c $T/ww.yaml up --no-view
wp=$(ww_wp $wd); srv=$(ww_srv "$sw")
[ $rc = 0 ] && [ -n "$wp" ] && [ -n "$srv" ] && ok "up starts a watcher of the team's tmux server, one that holds the lock in <state>/watch" || { bad "up started no watcher (rc=$rc, watcher=$wp, server=$srv)"; ow_show; }
owr $T/ww $S -c $T/ww.yaml status
echo "$out" | grep -q "^watcher: running, pid $wp " && ok "status shows the watcher running, with its pid" || { bad "status's watcher line"; echo "$out" | tail -3; }
# test/e2e.sh's own listing of the run's watchers, which its end-of-run check and its cleanup use, finds this
# one, and knows it by its folder however that is spelt: through the scratch link (as up was given it), by its
# real path, with a trailing slash (tl and sec on #632). Another folder is not its.
# grep reads the whole listing, not grep -q: -q quits at the first match, and when another watcher is listed after
# this one, the listing's next echo writes to a closed pipe. With the run's EXIT trap set, bash 3.2's pipeline child
# then prints "echo: write error: Broken pipe" into the run's output (#762).
e2e_watchers | grep "^$wp " >/dev/null &&e2e_watcher_is "$wp" "$wd" && e2e_watcher_is "$wp" "$wd/" && e2e_watcher_is "$wp" "$(cd -P "$wd" && pwd)" && ! e2e_watcher_is "$wp" "$T" \
  && ok "test/e2e.sh's listing of the run's watchers finds a running watcher and knows it by its folder, however spelt" || bad "test/e2e.sh's listing of watchers: '$(e2e_watchers | tr "\n" " ")', watcher $wp on $wd"
# Detached: not a child of the server, nor of this shell, and in a process group of its own.
ww_pp=$(ps -o ppid= -p "${wp:-1}" | tr -d ' '); ww_pg=$(ps -o pgid= -p "${wp:-1}" | tr -d ' ')
[ -n "$wp" ] && [ "$ww_pp" != "$srv" ] && [ "$ww_pp" != $$ ] && [ "$ww_pg" != "$(ps -o pgid= -p $$ | tr -d ' ')" ] && [ "$(ww_count $wd)" = 1 ] \
  && ok "the watcher is a child of neither the server nor the shell that ran up, in a process group of its own" || bad "the watcher's place: pid=$wp ppid=$ww_pp pgid=$ww_pg server=$srv count=$(ww_count $wd)"

# A TERM to up's process group and a hangup to the session that ran up (a terminal closing) leave the
# watcher running. up runs here in a session and process group of its own, as from a terminal; the watcher
# is stopped first (by its pid, from its lock), so this up starts the one that must outlive the signals.
[ -n "$wp" ] && kill -TERM "$wp"; ww_wait ww_gone $wd
out=$(env -u TMUX -u TMUX_TMPDIR "TEAM_STATE_DIR=$T/ww" TEAM_VIEW=0 ruby -e 'pid = fork { Process.setsid; exec(*ARGV, out: File::NULL, err: File::NULL) }; Process.wait(pid); print pid' -- $S -c $T/ww.yaml up --no-view)
ww_up_pg=$out
wp2=$(ww_wp $wd)
if case $ww_up_pg in "" | *[!0-9]*) false ;; esac && [ -n "$wp2" ]; then
  kill -HUP -- "-$ww_up_pg" 2>/dev/null; kill -TERM -- "-$ww_up_pg" 2>/dev/null; sleep 1
  [ "$(ww_running $wd)" = "$wp2" ] && [ "$(ps -o pgid= -p "$wp2" | tr -d ' ')" != "$ww_up_pg" ] \
    && ok "up starts a watcher when the server runs without one, and a TERM and a hangup to up's session and process group leave it running" || bad "the watcher after signals to up's group (up's group $ww_up_pg, watcher $wp2, now $(ww_running $wd))"
else
  bad "up in a session of its own started no watcher (up's group '$ww_up_pg', watcher '$wp2')"
fi

# Two ups at once leave one watcher.
wp=$(ww_running $wd); [ -n "$wp" ] && kill -TERM "$wp"; ww_wait ww_gone $wd
owr $T/ww sh -c "'$S' -c '$T/ww.yaml' up --no-view & '$S' -c '$T/ww.yaml' up --no-view & wait"
# The watcher that loses the lock tries it for up to two seconds before it ends (run in lib/server_watch.rb),
# so the count is waited for: a second watcher still there after ten seconds fails.
ww_one() { [ "$(ww_count "$1")" = 1 ]; }
ww_wait ww_one $wd
[ -n "$(ww_running $wd)" ] && [ "$(ww_count $wd)" = 1 ] && ok "two ups at once leave one watcher" || bad "two ups at once: $(ww_count $wd) watchers"

# Stopped behind the launcher's back (kill-server on its socket): recorded within seconds, as unexpected,
# with what the record must hold; the watcher makes no tmux call (the stand-in logs none) and then ends.
srv=$(ww_srv "$sw"); n=$(ww_n $wd); : > $T/ow.log
tmux -S "$sw" kill-server 2>/dev/null
ww_wait ww_more $wd "$n"; rec=$(ww_last $wd)
if [ -n "$rec" ] && ww_more $wd "$n"; then
  grep -q '^stopped: [0-9T:Z-]*$' "$rec" && grep -q '^check interval: 1 s' "$rec" && grep -qx 'class: unexpected' "$rec" \
    && grep -qxF "socket: $sw" "$rec" && grep -qx "server pid: $srv" "$rec" && grep -q '^server started: ' "$rec" && grep -q '^ran for: [0-9]' "$rec" \
    && grep -qxF "team file: $T/ww.yaml" "$rec" && grep -q 'cannot be told apart' "$rec" \
    && ok "a server stopped behind the launcher's back is recorded as unexpected, with the time, the interval, the socket, its pid and start time, how long it ran and the team file" || { bad "the record of a kill-server"; ww_rec "$rec"; }
  [ "$(fs_mode "$rec")" = 600 ] && ok "the record is owner-only" || bad "the record's mode: $(fs_mode "$rec")"
  # The snapshot of the user's processes a moment after the stop (#325): this run's test/e2e.sh is one. The record
  # is written first and again with the snapshot, so the snapshot is waited for.
  ww_wait grep -q '^processes' "$rec"
  grep -qE '^processes: [0-9]+ of the user' "$rec" && grep -qE '^  [0-9]+ parent [0-9]+, started .*: .*e2e\.sh' "$rec" \
    && ok "the record of an unexpected stop holds a snapshot of the matching processes, this run's e2e test among them (#325)" || { bad "no process snapshot in the record of a kill-server (#325)"; ww_rec "$rec" | tail -5; }
else
  bad "no record of a kill-server within 10 s"; ls -la $wd $wd/stops 2>&1 | head
fi
ww_wait ww_gone $wd && [ ! -s $T/ow.log ] && ok "the watcher ends once it has written the record, having made no tmux call" || { bad "the watcher after the record (running: $(ww_running $wd), tmux calls: $(grep -c . $T/ow.log))"; head -3 $T/ow.log; }
owr $T/ww $S -c $T/ww.yaml status
echo "$out" | grep -qF "NOTICE the team's tmux server stopped unexpectedly at $(sed -n 's/^stopped: //p' "$rec" 2>/dev/null)" && echo "$out" | grep -qF "record: $rec" && echo "$out" | grep -qx "watcher: not running" \
  && ok "status says the server stopped unexpectedly, with the time and the record's path" || { bad "status after an unexpected stop"; echo "$out" | tail -3; }
owr $T/ww $S -c $T/ww.yaml up --no-view
echo "$out" | grep -qF "NOTICE the team's tmux server stopped unexpectedly" && echo "$out" | grep -qF "record: $rec" && [ -n "$(ww_wp $wd)" ] \
  && ok "the next up says so too, then starts the seats and a new watcher" || { bad "up after an unexpected stop"; ow_show; }
owr $T/ww $S -c $T/ww.yaml status
! echo "$out" | grep -qF "NOTICE the team's tmux server" && ok "once the team is started again, status no longer says it" || { bad "status after the restart still has the notice"; echo "$out" | tail -2; }

# Killed outright (KILL to the server's pid): unexpected too.
srv=$(ww_srv "$sw"); n=$(ww_n $wd)
# Only a tmux process is sent the KILL: its name is "tmux" on macOS, "tmux: server" on Linux (setproctitle).
case $(ps -o comm= -p "${srv:-1}" 2>/dev/null | sed "s,.*/,,") in tmux*) kill -KILL "$srv" ;; esac
ww_wait ww_more $wd "$n"; rec=$(ww_last $wd)
ww_more $wd "$n" && grep -qx 'class: unexpected' "$rec" && grep -qx "server pid: $srv" "$rec" && ww_wait ww_gone $wd \
  && ok "a server killed outright (KILL to its pid) is recorded as unexpected, and the watcher ends" || { bad "the record of a KILL (server $srv)"; ww_rec "$rec"; }
# The killed server left its socket: the next up starts a new one there.
owr $T/ww $S -c $T/ww.yaml up --no-view

# A down that leaves a seat running records nothing, and the watcher runs on.
wp=$(ww_wp $wd); n=$(ww_n $wd)
owr $T/ww TEAM_ROLE=wx $S -c $T/ww.yaml down --yes oa
sleep 2
[ -n "$wp" ] && [ "$(ww_running $wd)" = "$wp" ] && [ "$(ww_n $wd)" = "$n" ] && [ ! -e $wd/down ] && [ ! -e $wd/down.pending ] \
  && ok "a down that leaves one of the team's seats running records nothing and leaves no mark; the watcher runs on" || bad "down of one seat: watcher $wp -> $(ww_running $wd), records $n -> $(ww_n $wd)"
# down of the rest: the server ends with its last session, recorded as expected, by whom; the watcher ends.
owr $T/ww TEAM_ROLE=wx $S -c $T/ww.yaml down --yes
ww_wait ww_more $wd "$n"; rec=$(ww_last $wd)
ww_more $wd "$n" && grep -qx 'class: expected' "$rec" && grep -q '^by: down, run by role wx at ' "$rec" && ww_wait ww_gone $wd \
  && ok "a stop by down is recorded as expected, with who ran it, and the watcher ends" || { bad "the record of down"; ww_rec "$rec"; }
[ -s "$rec" ] && ! grep -q '^processes' "$rec" && ok "the record of an expected stop holds no process snapshot (#325)" || { bad "an expected stop's record and the snapshot (#325)"; tail -3 "$rec" 2>/dev/null; }
owr $T/ww $S -c $T/ww.yaml status
! echo "$out" | grep -qF NOTICE && echo "$out" | grep -qF "last stop: the team's tmux server was stopped by down" && ok "after a down, status gives the last stop with no notice" || { bad "status after down"; echo "$out" | tail -3; }
owr $T/ww $S -c $T/ww.yaml up --no-view
! echo "$out" | grep -qF "tmux server was stopped" && ok "up after a down says nothing of the stop" || { bad "up after down"; ow_show; }

# No record and the server gone: the watcher was not running, or the machine restarted after the server
# started (here a server file whose start is before this host's boot).
wp=$(ww_wp $wd); [ -n "$wp" ] && kill -TERM "$wp"; ww_wait ww_gone $wd
tmux -S "$sw" kill-server 2>/dev/null; sleep 0.5
owr $T/ww $S -c $T/ww.yaml status
echo "$out" | grep -qF "no stop was recorded: the watcher was not running" && ok "with no record and the server gone, status says the watcher was not running" || { bad "status with no record, watcher stopped"; echo "$out" | tail -2; }
sed 's/^start: .*/start: Mon Jan 05 10:00:00 2015/' $wd/server > $wd/server.new && mv $wd/server.new $wd/server
owr $T/ww $S -c $T/ww.yaml status
echo "$out" | grep -qF "no stop was recorded: the machine restarted at" && ok "with no record and a server that started before this host booted, status says the machine restarted" || { bad "status with no record, boot after the start"; echo "$out" | tail -2; }

# The default server, here the run's private one: a down leaves the server serving another session, and the
# watcher ends with nothing to record. A team in default mode watches that server's pid.
ow_yaml $T/wd.yaml wd wd default
mkdir -p $T/wdtmux
wds=$OWT/wdtmux/tmux-$(id -u)/default; wdd=$T/wd/watch
out=$(env -u TMUX TMUX_TMPDIR=$T/wdtmux TEAM_STATE_DIR=$T/wd TEAM_VIEW=0 $S -c $T/wd.yaml up --no-view 2>&1); rc=$?
wdp=$(ww_wp $wdd)
[ $rc = 0 ] && [ -n "$wdp" ] && grep -qx "pid: $(ww_srv "$wds")" $wdd/server 2>/dev/null && grep -qx 'mode: default' $wdd/server && ok "on the default server too, up starts a watcher of that server's pid" || { bad "the watcher in default mode (rc=$rc, watcher $wdp)"; echo "$out" | tail -3; }
tmux -S "$wds" new-session -d -s wd-other 'sleep 600'
out=$(env -u TMUX TMUX_TMPDIR=$T/wdtmux TEAM_STATE_DIR=$T/wd TEAM_VIEW=0 $S -c $T/wd.yaml down --yes 2>&1)
ww_wait ww_gone $wdd && [ "$(ww_n $wdd)" = 0 ] && tmux -S "$wds" has-session -t '=wd-other' 2>/dev/null \
  && ok "in default mode, down's mark ends the watcher while the server serves others, with nothing recorded" || bad "default mode after down: watcher $(ww_running $wdd), records $(ww_n $wdd)"
# After that down the server runs on: status says so, with no NOTICE that it is gone (tl on #632).
out=$(env -u TMUX TMUX_TMPDIR=$T/wdtmux TEAM_STATE_DIR=$T/wd TEAM_VIEW=0 $S -c $T/wd.yaml status 2>&1)
! echo "$out" | grep -qF NOTICE && echo "$out" | grep -qF "its tmux server runs on" && ok "after a down in default mode, status says the server runs on, with no notice that it is gone" || { bad "status after a default-mode down"; echo "$out" | tail -3; }
# A second up on the same server keeps its watcher, which records a later stop (tl and sec on #632): the first
# down's mark is not this watcher's.
out=$(env -u TMUX TMUX_TMPDIR=$T/wdtmux TEAM_STATE_DIR=$T/wd TEAM_VIEW=0 $S -c $T/wd.yaml up --no-view 2>&1); rc=$?
wdp=$(ww_wp $wdd); sleep 2.5
[ $rc = 0 ] && [ -n "$wdp" ] && [ "$(ww_running $wdd)" = "$wdp" ] && [ ! -e $wdd/down ] && ok "a second up after a default-mode down keeps its watcher, and the old mark is gone" || bad "the second up's watcher in default mode (started $wdp, now $(ww_running $wdd), mark $(ls $wdd | tr "\n" " "))"
tmux -S "$wds" kill-server 2>/dev/null
ww_wait ww_more $wdd 0 && grep -qx 'class: unexpected' "$(ww_last $wdd)" && ok "that watcher records a later stop of the default server as unexpected" || bad "no record of the default server's stop after a second up (records $(ww_n $wdd))"
[ -S "$wds" ] && tmux -S "$wds" kill-server 2>/dev/null
# wdr <command...>: fabrikito on the default-mode team, its output in out and its status in rc.
wdr() { rc=0; out=$(env -u TMUX TMUX_TMPDIR=$T/wdtmux TEAM_STATE_DIR=$T/wd TEAM_VIEW=0 "$@" 2>&1) || rc=$?; }
# A down in default mode, then the default server ends (#648): the watcher ended at down's mark with nothing to
# record, and status gives the down that stopped the team, as in own mode, with no notice that no stop was
# recorded; up prints none either.
wdr $S -c $T/wd.yaml up --no-view; ww_wp $wdd >/dev/null
tmux -S "$wds" new-session -d -s wd-other 'sleep 600'
wdr TEAM_ROLE=wx $S -c $T/wd.yaml down --yes; ww_wait ww_gone $wdd
tmux -S "$wds" kill-server 2>/dev/null; sleep 0.5
wdr $S -c $T/wd.yaml status
! echo "$out" | grep -qF NOTICE && echo "$out" | grep -qF "last stop: the team's seats were stopped by down at " && echo "$out" | grep -qF "(run by role wx); its tmux server has since ended" \
  && ok "after a down in default mode and a later end of the server, status gives the down, with no notice that no stop was recorded" || { bad "status after a default-mode down and the server's end"; echo "$out" | tail -3; }
wdr $S -c $T/wd.yaml up --no-view
[ $rc = 0 ] && ! echo "$out" | grep -qF NOTICE && ok "up after that prints no notice of the stop" || { bad "up after a default-mode down and the server's end (rc=$rc)"; echo "$out" | grep -F NOTICE; }
# down --yes followed at once by up, in default mode (#648): the watcher of the first run has not yet seen
# down's mark when up looks for one. It is held stopped (STOP) across the down to make that overlap certain.
# Resumed a second later, while start waits: start waits for it to end, then starts a watcher of its own.
# Held across the whole up: up says that no watcher runs, and why.
tmux -S "$wds" new-session -d -s wd-other 'sleep 600'
ww1=$(ww_wp $wdd); wwsp=$(ww_srv "$wds")
if [ -n "$ww1" ] && [ -n "$wwsp" ]; then
  kill -STOP "$ww1"
  wdr $S -c $T/wd.yaml down --yes
  (sleep 1; kill -CONT "$ww1") & wwc=$!
  ruby "$WR" start $wdd "$wds" "$wwsp" default $T/wd.yaml; wwrc=$?
  wait $wwc; ww2=$(ww_wp $wdd); sleep 2.5
  [ $wwrc = 0 ] && [ -n "$ww2" ] && [ "$ww2" != "$ww1" ] && [ "$(ww_running $wdd)" = "$ww2" ] && ! kill -0 "$ww1" 2>/dev/null \
    && ok "a watcher start that overlaps the end of down's watcher waits for it to end, then starts one for the new seats" || bad "start right after a default-mode down: rc=$wwrc, old watcher $ww1, new '$ww2', now '$(ww_running $wdd)'"
  wdr $S -c $T/wd.yaml down --yes; ww_wait ww_gone $wdd
  wdr $S -c $T/wd.yaml up --no-view; ww1=$(ww_wp $wdd)
  kill -STOP "$ww1"
  wdr $S -c $T/wd.yaml down --yes
  wdr $S -c $T/wd.yaml up --no-view
  kill -CONT "$ww1"; ww_wait ww_gone $wdd
  wdr2=$out
  wdr $S -c $T/wd.yaml status
  echo "$wdr2" | grep -qF "no watcher of the team's tmux server is running: the watcher of its last run (pid $ww1) had not ended" && echo "$out" | grep -qx "watcher: not running" \
    && ok "an up whose start finds down's watcher still running after its wait says that no watcher runs, and why" || { bad "up while down's watcher is held: up said"; echo "$wdr2" | grep -i watcher; echo "$out" | grep -i watcher; }
  # The seats of that up run unwatched, and down's mark stays for the held watcher, which ended at it. A later
  # end of the server is no down's (sec on #696): status says that no stop was recorded, not that down stopped
  # the seats.
  tmux -S "$wds" kill-server 2>/dev/null; sleep 0.5
  wdr $S -c $T/wd.yaml status
  ! echo "$out" | grep -qF "stopped by down" && echo "$out" | grep -qF "NOTICE the team's tmux server is gone and no stop was recorded: the watcher was not running when it stopped" \
    && ok "after an up that started no watcher, a later end of the server is not taken for the down before that up" || { bad "status after the server of an unwatched up ended"; echo "$out" | grep -E "last stop|NOTICE"; }
else
  bad "no watcher or default server to overlap (watcher '$ww1', server '$wwsp')"
fi
wdr $S -c $T/wd.yaml down --yes; ww_wait ww_gone $wdd
[ -S "$wds" ] && tmux -S "$wds" kill-server 2>/dev/null

# down's mark (tl, sec and qa on #632). A TEAM_ROLE with a line break cannot add a line of its own to the mark:
# it is escaped onto one, and the mark's own time counts.
owr $T/ww $S -c $T/ww.yaml up --no-view
wp=$(ww_wp $wd); n=$(ww_n $wd)
owr $T/ww "TEAM_ROLE=wx
time: 2099-01-01T00:00:00Z" $S -c $T/ww.yaml down --yes
ww_wait ww_more $wd "$n"; rec=$(ww_last $wd)
ww_more $wd "$n" && grep -qx 'class: expected' "$rec" && grep -qF 'by: down, run by role wx\ntime: 2099-01-01T00:00:00Z at ' "$rec" && [ "$(grep -c '^time: 2099' "$rec")" -eq 0 ] \
  && ok "a TEAM_ROLE with a line break is escaped onto one line of the mark, which keeps its own time" || { bad "down's mark with a line break in TEAM_ROLE"; ww_rec "$rec"; }
# status shows that role as the mark holds it, escaped once: its backslash is not escaped a second time (qa on #632).
owr $T/ww $S -c $T/ww.yaml status
echo "$out" | grep -qF 'stopped by down at ' && echo "$out" | grep -qF 'run by role wx\ntime: 2099-01-01T00:00:00Z at ' && ! echo "$out" | grep -qF 'wx\\n' \
  && ok "status shows a role escaped in down's mark once, not twice" || { bad "status's last stop for an escaped role"; echo "$out" | tail -2; }
# A down that fails part way (a kill-session failing, under set -e) leaves no mark behind: a later crash is
# unexpected. A stand-in tmux fails kill-session and passes every other call on.
mkdir -p $T/wwfail; printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = kill-session ] && exit 1; done\nexec %s "$@"\n' "$(command -v tmux)" > $T/wwfail/tmux; chmod +x $T/wwfail/tmux
owr $T/ww $S -c $T/ww.yaml up --no-view
wp=$(ww_wp $wd); n=$(ww_n $wd)
owr $T/ww "PATH=$T/wwfail:$PATH" $S -c $T/ww.yaml down --yes
[ $rc -ne 0 ] && [ ! -e $wd/down.pending ] && [ ! -e $wd/down ] && [ "$(ww_running $wd)" = "$wp" ] && ok "a down that fails part way removes its mark, and the watcher runs on" || bad "a failed down: rc=$rc, marks: $(ls $wd | tr "\n" " "), watcher $wp -> $(ww_running $wd)"
srv=$(ww_srv "$sw")
case $(ps -o comm= -p "${srv:-1}" 2>/dev/null | sed "s,.*/,,") in tmux*) kill -KILL "$srv" ;; esac
ww_wait ww_more $wd "$n"; rec=$(ww_last $wd)
ww_more $wd "$n" && grep -qx 'class: unexpected' "$rec" && ok "a crash after a failed down is recorded as unexpected" || { bad "the stop after a failed down"; ww_rec "$rec"; }
# A pending mark whose down is gone (killed outright, so no trap ran) counts for no stop more than 10 s after
# it: here a mark written by a process that has ended, then a stop 11 s later.
owr $T/ww $S -c $T/ww.yaml up --no-view
wp=$(ww_wp $wd); n=$(ww_n $wd); sleep 1
sh -c 'exit 0' & wwdead=$!; wait $wwdead
printf 'time: %s\nwho: role gone\npid: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$wwdead" > $wd/down.pending
sleep 11
tmux -S "$sw" kill-server 2>/dev/null
ww_wait ww_more $wd "$n"; rec=$(ww_last $wd)
ww_more $wd "$n" && grep -qx 'class: unexpected' "$rec" && ok "a pending mark whose down is gone does not make a stop more than 10 s later expected" || { bad "a stale pending mark"; ww_rec "$rec"; }
rm -f "$wd/down.pending"
# A down that dies after its last kill keeps its mark, and the stop is recorded as down's (tl on #632): as when
# the seat that runs down is the last one killed, and its down gets a hangup. A stand-in tmux passes every call
# on and, after a kill-session that leaves the server with no seat's session (none, or only the memory watcher's
# <prefix>-watch, #423), sends a HUP to the down that called it: the hangup comes with the last seat's kill, as a
# seat's own down gets it, whatever down kills after that.
wwt=$(command -v tmux); mkdir -p $T/wwhup
printf '#!/bin/sh\n"%s" "$@"; rc=$?\ncase " $* " in *" kill-session "*)\n  s=; p=; for a in "$@"; do [ "$p" = -S ] && s=$a; p=$a; done\n  [ -n "$s" ] && ! "%s" -S "$s" list-sessions -F "#{session_name}" 2>/dev/null | grep -qv -e "-watch$" && kill -HUP $PPID ;;\nesac\nexit $rc\n' "$wwt" "$wwt" > $T/wwhup/tmux; chmod +x $T/wwhup/tmux
owr $T/ww $S -c $T/ww.yaml up --no-view
wp=$(ww_wp $wd); n=$(ww_n $wd)
owr $T/ww TEAM_ROLE=wx "PATH=$T/wwhup:$PATH" $S -c $T/ww.yaml down --yes
wwrc=$rc; ww_wait ww_more $wd "$n"; rec=$(ww_last $wd)
[ $wwrc = 129 ] && ww_more $wd "$n" && grep -qx 'class: expected' "$rec" && grep -q '^by: down, run by role wx at ' "$rec" \
  && ok "a down that gets a hangup after its last kill keeps its mark: the stop is recorded as down's" || { bad "a down hung up after its last kill (rc=$wwrc)"; ww_rec "$rec"; }
# down stops the memory watcher (#423) before the seats when it will leave none (tl on #876), so a down hung up at
# its last seat's kill leaves no watch session to keep the team's own server up.
! tmux -S "$sw" has-session -t '=ww-watch:' 2>/dev/null && ! tmux -S "$sw" has-session 2>/dev/null \
  && ok "a down hung up at its last seat's kill has stopped the memory watcher already, and the server has ended" || { bad "the memory watcher or the server outlived a hung-up down"; tmux -S "$sw" list-sessions 2>&1 | head -3; }
# esc in lib/server_watch.rb (the notice lines, the mark's who) escapes what fabrikito's log_field does (tl and
# sec on #632), compared on one value: a backslash, a tab, a line break, ESC, a C1 control, U+061C, U+200B, U+200E,
# U+200F, U+FEFF, U+202E and U+2066, and from #650's class U+00AD, U+180E, U+2060, U+3164 and the tag U+E0041.
# Both must give the same text, all of it printable ASCII.
wwv=$(printf 'a\\b\tc\nd\x1be\xc2\x85f\xd8\x9cg\xe2\x80\x8bh\xe2\x80\x8ei\xe2\x80\x8fj\xef\xbb\xbfk\xe2\x80\xael\xe2\x81\xa6m\xc2\xadn\xe1\xa0\x8eo\xe2\x81\xa0p\xe3\x85\xa4q\xf3\xa0\x81\x81r')
wwe=$(ruby -e 'require ARGV.shift; print ServerWatch.esc(ARGV[0])' "$WR" "$wwv" 2>&1)
wwl=$(eval "$(sed -n '/^log_field() {/,/^}/p' "$SRC/fabrikito")"; log_field "$wwv")
[ -n "$wwl" ] && [ "$wwe" = "$wwl" ] && ! printf '%s' "$wwe" | LC_ALL=C grep -q '[^ -~]' \
  && ok "esc in lib/server_watch.rb escapes as log_field does: the same text for controls, zero-width characters and bidi marks" || bad "esc and log_field differ: esc '$(printf '%s' "$wwe" | LC_ALL=C cat -v)', log_field '$(printf '%s' "$wwl" | LC_ALL=C cat -v)'"
# A start time that cannot be read (ps cannot run: a fork refused under load) is no sign that a pid kill(0) has
# just found is gone (sec2 on #632). Called on a sleep of the run's own, at a start-time check (tick 60), with
# a PATH where no ps is found: gone says nothing and alive? takes the pid for the server. writer_alive? fails
# closed (sec and sec2 on #632): a pending mark of that pid, written a minute ago (past PENDING_FOR), counts
# while ps reads the writer's start and not once ps cannot run. The control: an ended pid is gone in each.
sleep 300 & wwz=$!
wwzs=$(ruby -e 'require ARGV.shift; print Platform.proc_start(ARGV[0].to_i)' "$SRC/lib/platform.rb" "$wwz")
mkdir -p $T/wwpm && chmod 700 $T/wwpm
# The mark with ps first, then PATH cleared, after the require: ruby's own startup runs uname.
ww_nops() {
  ruby -e 'require ARGV.shift; pid, st, dir = ARGV[0].to_i, ARGV[1], ARGV[2]
    File.write(File.join(dir, "down.pending"), "time: #{ServerWatch.utc(Time.now - 60)}\nwho: wx\npid: #{pid}\npid start: #{st}\n")
    withps = !ServerWatch.mark(dir, 0, Time.now).nil?; ENV["PATH"] = ARGV[3]
    p [ServerWatch.gone(pid, st, 60), ServerWatch.alive?("pid" => pid.to_s, "start" => st), ServerWatch.writer_alive?(pid.to_s, st),
       !ServerWatch.mark(dir, 0, Time.now).nil?, withps]' "$WR" "$1" "$2" $T/wwpm "$T/wwnops" 2>&1
}
wwnops=$(ww_nops $wwz "$wwzs")
kill $wwz; wait $wwz 2>/dev/null
wwend=$(ww_nops $wwz "$wwzs")
[ -n "$wwzs" ] && [ "$wwnops" = '[nil, true, false, false, true]' ] && [ "$wwend" = '["its pid is gone", false, false, false, false]' ] \
  && ok "a start time ps cannot read leaves a live server taken for running, and a stale pending mark of a live pid not counted; an ended pid is gone" || bad "a start time ps cannot read (start '$wwzs'): live $wwnops, ended $wwend"
# Start times across time zones (#648). A pending mark written under one TZ (UTC+14) is read under another
# (UTC-10). Its writer, the shell that ran it, is alive, so the mark counts. Its start time, as the mark holds
# it, stands for a server's start written under the first TZ: the server (that live shell) is alive at a
# start-time check, and the moment from which a mark counts is not in the future. The control: a server file in
# the older form, a local time with no zone written under the reader's TZ, is read as before.
mkdir -p $T/wwtz && chmod 700 $T/wwtz
TZ=Pacific/Kiritimati ruby "$WR" mark $T/wwtz pending wx
wwy=$(sed -n 's/^pid: //p' $T/wwtz/down.pending); wwys=$(sed -n 's/^pid start: //p' $T/wwtz/down.pending)
wwyo=$(TZ=America/Adak LC_ALL=C ps -o lstart= -p "${wwy:-1}" | tr -s ' ' | sed 's/ *$//')
wwtz=$(TZ=America/Adak ruby -e 'require ARGV.shift; pid, st, old, dir = ARGV[0].to_i, ARGV[1], ARGV[2], ARGV[3]
  srv = { "pid" => pid.to_s, "start" => st }
  p [ServerWatch.alive?(srv), ServerWatch.gone(pid, st, 60), ServerWatch.since(srv) <= Time.now.to_i, !ServerWatch.mark(dir, 0).nil?,
     ServerWatch.alive?("pid" => pid.to_s, "start" => old), ServerWatch.since("pid" => pid.to_s, "start" => old) <= Time.now.to_i]' "$WR" "$wwy" "$wwys" "$wwyo" $T/wwtz 2>&1)
[ -n "$wwys" ] && [ "$wwtz" = '[true, nil, true, true, true, true]' ] \
  && ok "a start time and a pending mark written under one TZ are read right under another, and an older local-time start under the reader's TZ still is" || bad "start times across time zones (written '$wwys', old form '$wwyo'): $wwtz"
# down's mark against the record that a run's seats started unwatched (sec on #696), for a default server
# that is gone with no record: the mark gives the last stop with no such record and when it is later than
# the record (a down of those seats), not when it is earlier (a down before them), nor when the record's
# time cannot be read.
mkdir -p -m 700 $T/wwu/stops
sleep 0 & wwud=$!; wait $wwud
wwun() { # wwun <down mark time> [<unwatched record line>]: n (notice) or d (down) for that folder
  printf 'pid: %s\nstart: Mon Jan 01 00:00:00 2024 UTC\nwatched: 2024-01-01T00:00:00Z\nsocket: x\nmode: default\nteam: x\n' $wwud > $T/wwu/server
  printf 'time: %s\nwho: role wx\n' "$1" > $T/wwu/down
  if [ $# -gt 1 ]; then printf '%s\n' "$2" > "$T/wwu/unwatched"; else rm -f "$T/wwu/unwatched"; fi
  case $(ruby "$WR" notice $T/wwu stopped) in *"stopped by down"*) printf d ;; *"no stop was recorded"*) printf n ;; *) printf '?' ;; esac
}
wwu="$(wwun 2026-01-02T00:00:00Z)$(wwun 2026-01-02T00:00:00Z 'time: 2026-01-01T00:00:00Z')$(wwun 2026-01-02T00:00:00Z 'time: 2026-01-03T00:00:00Z')$(wwun 2026-01-02T00:00:00Z 'time: 2026-01-02T00:00:00Z')$(wwun 2026-01-02T00:00:00Z 'time: x')"
[ "$wwu" = ddnnn ] && ok "down's mark gives the last stop unless seats started unwatched after it (or at once, or at a time that cannot be read)" || bad "down's mark against the unwatched record: $wwu, not ddnnn"
# A watch folder carried from another host (#704): its server file and down's mark name pids of that host, so
# they say nothing of a server or a down here. The host is the record's host: line, this host's id from
# lib/platform.rb (exit 1: this host has none that can be read, and then no record can be told from another
# host's). A record of this host's, or one with no host: line (written before #704), is read as before.
wwhid=$(ruby "$SRC/lib/platform.rb" host-id 2>/dev/null); wwhrc=$?
if [ $wwhrc = 1 ]; then
  skip "a watch folder from another host: its server file and down's mark are not this host's (#704)" "this host has no id that can be read"
else
  mkdir -p -m 700 $T/wwh/stops
  wwhn() { # wwhn <host line or nothing>: what notice says of a gone server whose file has that host line
    printf 'pid: %s\nstart: Mon Jan 01 00:00:00 2024 UTC\nwatched: 2024-01-01T00:00:00Z\nsocket: x\nmode: own\nteam: x\n%s' $wwud "$1" > $T/wwh/server
    case $(ruby "$WR" notice $T/wwh stopped) in *NOTICE*) printf N ;; '') printf - ;; *) printf '?' ;; esac
  }
  wwhm() { # wwhm <host line or nothing>: whether a pending mark of a live pid, with that host line, counts
    printf 'time: %s\nwho: role wx\npid: %s\n%s' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" $$ "$1" > $T/wwh/down.pending
    ruby -e 'require ARGV[0]; print ServerWatch.mark(ARGV[1], 0).nil? ? "-" : "M"' "$WR" $T/wwh
  }
  wwh="$(wwhn 'host: 0000other0000
')$(wwhm 'host: 0000other0000
')"
  [ "$wwh" = -- ] && ok "a watch folder from another host: status gives no notice of its server, and down's mark of a pid there does not count here (#704)" \
    || bad "a watch folder from another host: notice and mark give $wwh, not -- (a server of that host taken for one here)"
  wwh="$(wwhn "host: $wwhid
")$(wwhn '')$(wwhm "host: $wwhid
")$(wwhm '')"
  [ "$wwh" = NNMM ] && ok "a watch folder of this host's, or one from before host ids, still gives the notice and counts down's mark (#704)" \
    || bad "a watch folder of this host's: notice and mark give $wwh, not NNMM"
fi
# A named down of every seat that leaves a leftover session of the team (in own mode, the server runs on)
# writes no mark: here ob becomes a leftover once the team file names oa alone.
owr $T/ww $S -c $T/ww.yaml up --no-view
wp=$(ww_wp $wd); n=$(ww_n $wd); cp $T/ww.yaml $T/ww.yaml.full; grep -v '^  ob:' $T/ww.yaml.full > $T/ww.yaml
owr $T/ww $S -c $T/ww.yaml down --yes oa
[ ! -e $wd/down ] && [ ! -e $wd/down.pending ] && ow_up "$sw" ww-ob && [ "$(ww_running $wd)" = "$wp" ] && ok "a named down that leaves a leftover session of the team writes no mark, and the watcher runs on" || bad "a named down with a leftover: marks $(ls $wd | tr "\n" " "), ob up: $(ow_up "$sw" ww-ob && echo yes || echo no), watcher $wp -> $(ww_running $wd)"
cp $T/ww.yaml.full $T/ww.yaml
owr $T/ww $S -c $T/ww.yaml down --yes; ww_wait ww_gone $wd

# The watcher's files are opened as state files are (#194, sec on #632): a link at the lock is not written
# through, and a FIFO there or at the server file does not hang running or notice. Here the watcher watches a
# sleep of this run's, in a folder of its own, and every process is this run's.
mkdir -p -m 700 $T/wwf/w/stops; : > $T/wwf/target; ln -s $T/wwf/target $T/wwf/w/watcher.lock
sleep 30 & wwsl=$!
ruby "$WR" start $T/wwf/w $T/wwf/nosock "$wwsl" own $T/wwf/t.yaml; sleep 1.5
[ ! -s $T/wwf/target ] && ww_gone $T/wwf/w && ok "a link at the watcher's lock is not written through, and no watcher runs on it" || bad "the lock through a link: target '$(head -c 80 $T/wwf/target | tr "\n" " ")', watcher $(ww_running $T/wwf/w)"
rm -f "$T/wwf/w/watcher.lock"; mkfifo $T/wwf/w/watcher.lock; mv $T/wwf/w/server $T/wwf/server.real 2>/dev/null; mkfifo $T/wwf/w/server
# Each probe is a process of its own, so one that hangs is stopped by its own pid and outlives no run.
ruby "$WR" running $T/wwf/w >/dev/null 2>&1 & wwq1=$!
ruby "$WR" notice $T/wwf/w stopped >/dev/null 2>&1 & wwq2=$!
i=0; while { kill -0 $wwq1 || kill -0 $wwq2; } 2>/dev/null && [ $i -lt 30 ]; do sleep 0.1; i=$((i + 1)); done
if { kill -0 $wwq1 || kill -0 $wwq2; } 2>/dev/null; then
  kill $wwq1 $wwq2 2>/dev/null; bad "running or notice hung on a FIFO in the watcher's folder"
else ok "running and notice do not hang on a FIFO at the lock or the server file"; fi
wait $wwq1 $wwq2 2>/dev/null
kill $wwsl 2>/dev/null; wait $wwsl 2>/dev/null

# The process snapshot (#325), on processes of this run's own, each a shell script that sleeps, started in a
# folder of its own: a stand-in tmux with a long argument, run by sh as a stand-in is (listed, with its folder,
# its command cut); a stand-in claude whose later arguments name tmux and the socket, as a seat's prompt does
# (not listed: the match is on the command and its first arguments, never the whole line); and a process of
# another name whose first argument is the socket (listed).
mkdir -p $T/wwsn/bin $T/wwsn/seat $T/wwsn/other; wwsock=$T/wwsn/tmux/server
for n in tmux claude wwsn-other; do printf '#!/bin/sh\ntrap "kill \$! 2>/dev/null; exit 0" TERM\nsleep 60 & wait\n' > $T/wwsn/bin/$n; chmod +x $T/wwsn/bin/$n; done
wwlong=$(printf 'x%.0s' $(seq 1 400))
sh -c 'cd "$1" && shift && exec "$@"' _ $T/wwsn/seat $T/wwsn/bin/tmux -S "$wwsock" "$wwlong" & wwst=$!
sh -c 'cd "$1" && shift && exec "$@"' _ $T/wwsn/seat $T/wwsn/bin/claude --append-system-prompt "You run in tmux: reach the team with tmux -S $wwsock" & wwsc=$!
sh -c 'cd "$1" && shift && exec "$@"' _ $T/wwsn/other $T/wwsn/bin/wwsn-other "$wwsock" & wwso=$!
sleep 0.5
wwsnap=$(ruby -e 'require ARGV.shift; puts ServerWatch.snapshot(ARGV[0])' "$WR" "$wwsock" 2>&1)
wwseat=$(cd -P $T/wwsn/seat && pwd); wwoth=$(cd -P $T/wwsn/other && pwd)
wwx=""
printf '%s\n' "$wwsnap" | head -1 | grep -qE '^processes: [0-9]+ of the user' || wwx="$wwx [header]"
wwl=$(printf '%s\n' "$wwsnap" | grep "^  $wwst parent ")
case $wwl in *", in $wwseat: "*"$T/wwsn/bin/tmux -S $wwsock x"*) ;; *) wwx="$wwx [stand-in tmux: $wwl]" ;; esac
case $wwl in *"$wwlong"*) wwx="$wwx [not cut]" ;; *x...) ;; *) wwx="$wwx [no ... after the cut]" ;; esac
printf '%s\n' "$wwsnap" | grep -q "^  $wwsc parent " && wwx="$wwx [the stand-in claude is listed]"
printf '%s\n' "$wwsnap" | grep -q "^  $wwso parent .*, in $wwoth: .*wwsn-other $wwsock\$" || wwx="$wwx [the socket as first argument: $(printf '%s\n' "$wwsnap" | grep "^  $wwso " | head -1)]"
printf '%s\n' "$wwsnap" | grep -q "^  $wwst parent $$, started [A-Z][a-z][a-z] .* UTC, in " || wwx="$wwx [pid, parent and start: $wwl]"
[ -z "$wwx" ] && ok "the snapshot lists a process whose command is tmux (under sh, as a stand-in runs) with its folder and its command cut, and one whose first argument is the socket, never one whose later arguments name tmux (#325)" \
  || bad "the process snapshot's matching (#325):$wwx"
# A record whose values are binary with a byte above 127 (read_fields gives binary; here a socket and team file under
# a folder named jos<e-acute>) and a snapshot line in UTF-8 outside ASCII (a Linux working folder, stubbed here, as
# macOS's lsof escapes it): the two are joined as bytes, so the snapshot is written and the watcher does not die
# (tl on #903). Ruby would not add the one to the other.
mkdir -p $T/wwsn/we; chmod 700 $T/wwsn/we
cat > $T/wwsn/enc.rb <<'RB'
require ARGV.shift
module Platform
  def self.proc_cwds(pids, _secs, _on = nil)
    pids.map { |p| [p, "/home/josé"] }.to_h
  end
end
ServerWatch.folder!(ARGV[0])
ServerWatch.record(ARGV[0], { 'pid' => '99999', 'start' => 'Mon Jan 01 00:00:00 2024 UTC', 'socket' => "#{ARGV[1]}/josé/tmux/server".b,
                              'team' => "#{ARGV[1]}/josé/t.yaml".b, 'mode' => 'own' }, 'its pid is gone', Time.now)
RB
wwerr=$(ruby $T/wwsn/enc.rb "$WR" $T/wwsn/we $T/wwsn 2>&1); wwerc=$?; wwrec=$(find $T/wwsn/we/stops -name '*.txt' | head -1)
# The stand-in's own line, found by its pid: ps shows a script as its shell and then its path (/bin/sh .../tmux).
wwl=$(grep -a "^  $wwst parent $$, started " "$wwrec" 2>/dev/null); wwe=$(printf '\303\251')
case $wwl in *", in /home/jos$wwe: "*"$T/wwsn/bin/tmux -S "*) wwlok=1 ;; *) wwlok=0 ;; esac
[ $wwerc = 0 ] && grep -qE '^processes: [0-9]+ of the user' "$wwrec" && [ $wwlok = 1 ] \
  && ok "a record with a non-ASCII byte in its socket path gets a snapshot with a non-ASCII working folder: joined as bytes, the watcher goes on (#325)" \
  || { bad "a record with a non-ASCII byte in its socket path gets a snapshot with a non-ASCII working folder: joined as bytes, the watcher goes on (#325) (rc=$wwerc)"; printf '%s\n' "$wwerr" | tail -2; ww_rec "$wwrec"; }
# Any other error in the snapshot costs the snapshot only, with a line saying so; a ps that runs and fails is said
# to have failed, not to have matched nothing.
wwerr=$(ruby -e 'require ARGV.shift; module Platform; def self.processes(_s); raise "stand-in failure"; end; end; puts ServerWatch.snapshot(ARGV[0])' "$WR" "$wwsock" 2>&1); wwerc=$?
mkdir -p $T/wwsn/fail; printf '#!/bin/sh\nexit 1\n' > $T/wwsn/fail/ps; chmod +x $T/wwsn/fail/ps
wwfail=$(PATH="$T/wwsn/fail:$PATH" ruby -e 'require ARGV.shift; puts ServerWatch.snapshot(ARGV[0])' "$WR" "$wwsock" 2>&1)
[ $wwerc = 0 ] && [ "$wwerr" = "processes: not listed: the snapshot failed (RuntimeError)" ] && [ "$wwfail" = "processes: not listed: ps could not run or failed" ] \
  && ok "an error in the snapshot gives a line saying it failed, and a ps that fails says so, never that nothing matched (#325)" \
  || bad "an error in the snapshot gives a line saying it failed, and a ps that fails says so, never that nothing matched (#325): rc=$wwerc '$wwerr' '$wwfail'"
# The time limit: a process listing that hangs (a stand-in ps that sleeps when asked for every process) costs the
# snapshot, never the record. The record is there, whole, while the listing hangs; then the snapshot is given up
# within its limit with a line saying why, and the stand-in is stopped.
mkdir -p $T/wwsn/slow $T/wwsn/w; chmod 700 $T/wwsn/w
# The stand-in writes its pid before it becomes the sleep (exec keeps the pid), so the check for one left running
# looks at that process only, not at every sleep 40 on the host.
printf '#!/bin/sh\ncase " $* " in *" -A "*) echo $$ > %s/pid; exec sleep 40 ;; esac\nexec %s "$@"\n' "$T/wwsn/slow" "$(command -v ps)" > $T/wwsn/slow/ps; chmod +x $T/wwsn/slow/ps
wwt0=$(date +%s)
PATH="$T/wwsn/slow:$PATH" ruby -e 'require ARGV.shift; ServerWatch.folder!(ARGV[0])
  ServerWatch.record(ARGV[0], { "pid" => ARGV[1], "start" => "Mon Jan 01 00:00:00 2024 UTC", "socket" => ARGV[2], "team" => "x", "mode" => "own" }, "its pid is gone", Time.now)' \
  "$WR" $T/wwsn/w 99999 "$wwsock" 2>/dev/null & wwsr=$!
sleep 2; wwmid=$(find $T/wwsn/w/stops -name '*.txt' | head -1); wwmidc=$(cat "$wwmid" 2>/dev/null)
wait $wwsr; wwt1=$(date +%s); wwrec=$(find $T/wwsn/w/stops -name '*.txt' | head -1)
wwsp=$(cat $T/wwsn/slow/pid 2>/dev/null); wwleft=0
[ -n "$wwsp" ] && [ "$(ps -o args= -p "$wwsp" 2>/dev/null)" = "sleep 40" ] && wwleft=1
printf '%s\n' "$wwmidc" | grep -qx 'class: unexpected' && ! printf '%s\n' "$wwmidc" | grep -q '^processes' && grep -qx 'mode: own' "$wwrec" \
  && grep -qx 'processes: not listed: the process listing did not finish within 5 s' "$wwrec" && [ $((wwt1 - wwt0)) -lt 15 ] && [ "$wwleft" = 0 ] \
  && ok "a process listing that hangs costs the snapshot, never the record: the record is whole while it hangs, and gets a line saying why within the limit (#325)" \
  || bad "the snapshot's time limit (#325): $((wwt1 - wwt0)) s, $wwleft stand-in ps left, record while hanging '$(printf '%s' "$wwmidc" | tr '\n' '|')', at the end '$(tail -2 "$wwrec" 2>/dev/null | tr '\n' '|')'"
kill $wwst $wwsc $wwso 2>/dev/null; wait $wwst $wwsc $wwso 2>/dev/null

# No watcher of this area is left running (test/e2e.sh's cleanup checks the whole run).
for d in $wd $wdd; do ww_gone "$d" || { bad "a watcher is left on $d"; kill -TERM "$(ww_running "$d")"; }; done
e2e_end=watcher # the last line: test/e2e.sh checks that the file ran to here
