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
echo "$out" | grep -qF "watcher: running, pid $wp" && ok "status shows the watcher running, with its pid" || { bad "status's watcher line"; echo "$out" | tail -3; }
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
sleep 1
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
    && ok "a server stopped behind the launcher's back is recorded as unexpected, with the time, the interval, the socket, its pid and start time, how long it ran and the team file" || { bad "the record of a kill-server"; cat "$rec"; }
  [ "$(fs_mode "$rec")" = 600 ] && ok "the record is owner-only" || bad "the record's mode: $(fs_mode "$rec")"
else
  bad "no record of a kill-server within 10 s"; ls -la $wd $wd/stops 2>&1 | head
fi
ww_wait ww_gone $wd && [ ! -s $T/ow.log ] && ok "the watcher ends once it has written the record, having made no tmux call" || { bad "the watcher after the record (running: $(ww_running $wd), tmux calls: $(grep -c . $T/ow.log))"; head -3 $T/ow.log; }
owr $T/ww $S -c $T/ww.yaml status
echo "$out" | grep -qF "NOTICE the team's tmux server stopped unexpectedly at $(sed -n 's/^stopped: //p' "$rec" 2>/dev/null)" && echo "$out" | grep -qF "record: $rec" && echo "$out" | grep -qF "watcher: not running" \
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
  && ok "a server killed outright (KILL to its pid) is recorded as unexpected, and the watcher ends" || { bad "the record of a KILL (server $srv)"; cat "$rec" 2>/dev/null; }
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
  && ok "a stop by down is recorded as expected, with who ran it, and the watcher ends" || { bad "the record of down"; cat "$rec" 2>/dev/null; }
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
ow_yaml $T/wd.yaml wd wd
mkdir -p $T/wdtmux
wds=$OWT/wdtmux/tmux-$(id -u)/default; wdd=$T/wd/watch
out=$(env -u TMUX TMUX_TMPDIR=$T/wdtmux TEAM_STATE_DIR=$T/wd TEAM_VIEW=0 $S -c $T/wd.yaml up --no-view 2>&1); rc=$?
wdp=$(ww_wp $wdd)
[ $rc = 0 ] && [ -n "$wdp" ] && grep -qx "pid: $(ww_srv "$wds")" $wdd/server 2>/dev/null && grep -qx 'mode: default' $wdd/server && ok "on the default server too, up starts a watcher of that server's pid" || { bad "the watcher in default mode (rc=$rc, watcher $wdp)"; echo "$out" | tail -3; }
tmux -S "$wds" new-session -d -s wd-other 'sleep 600'
out=$(env -u TMUX TMUX_TMPDIR=$T/wdtmux TEAM_STATE_DIR=$T/wd TEAM_VIEW=0 $S -c $T/wd.yaml down --yes 2>&1)
ww_wait ww_gone $wdd && [ "$(ww_n $wdd)" = 0 ] && tmux -S "$wds" has-session -t '=wd-other' 2>/dev/null \
  && ok "in default mode, down's mark ends the watcher while the server serves others, with nothing recorded" || bad "default mode after down: watcher $(ww_running $wdd), records $(ww_n $wdd)"
[ -S "$wds" ] && tmux -S "$wds" kill-server 2>/dev/null

# No watcher of this area is left running (test/e2e.sh's cleanup checks the whole run).
for d in $wd $wdd; do ww_gone "$d" || { bad "a watcher is left on $d"; kill -TERM "$(ww_running "$d")"; }; done
e2e_end=watcher # the last line: test/e2e.sh checks that the file ran to here
