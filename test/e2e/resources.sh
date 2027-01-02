# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# The memory watcher (#423, lib/resources.rb, docs/design-resources.md sections 4 and 9): its tmux session
# <prefix>-watch on the team's own server, and the marker FABRIKITO_SEAT each seat's launch script exports.
# A throwaway team of two seats on a server of its own (ownserver.sh's layout, ow_yaml), run through owr, with
# a wrapper of this area's that records each seat's marker before it runs the run's own wrapper. Every tmux
# call here names that server's socket (-S); none reaches a real team's.
echo "--- the memory watcher (#423)"
RSS=$OWT/rs/tmux/server; RSR=$(mkdir -p $T/rs && cd $T/rs && pwd -P)
# Once $T/rs-cl-on is there (the stopping cases below), seats oa and ob run their claude under the area's
# stand-in rsc/rsgrow (rsgrow.c, below), which the wrapper runs in place of the seat's claude.
printf '#!/bin/sh\nprintf "%%s %%s\\n" "$TEAM_ROLE" "${FABRIKITO_SEAT-unset}" >> %s/rs-marker.log\n[ -e %s/rs-cl-on ] && case "$TEAM_ROLE" in oa|ob) exec %s/bin/wrap %s/rsc/rsgrow %s/rs-cl-$TEAM_ROLE "$@" ;; esac\nexec %s/bin/wrap "$@"\n' \
  "$T" "$T" "$T" "$T" "$T" "$T" > $T/rswrap && chmod +x $T/rswrap
ow_yaml $T/rs.y0 rs rs own && sed "s#wrapper: $T/bin/wrap#wrapper: $T/rswrap#" $T/rs.y0 > $T/rs.yaml
# rs_wait <command...>: true once the command is, within 10 s.
rs_wait() { local i=0; while [ $i -lt 40 ]; do "$@" && return 0; sleep 0.25; i=$((i + 1)); done; return 1; }
# rs_wpid: the pid of the memory watcher in the team's watch session: its first pane's process (the lowest pane
# id, over every window), or its child, whose command line runs lib/resources.rb watch. Read from tmux and ps
# only, never acted on.
rs_wpid() {
  local p c
  p=$(tmux -S "$RSS" list-panes -s -t '=rs-watch:' -F '#{pane_id} #{pane_pid}' 2>/dev/null | sed 's/^%//' | sort -n -k1,1 | head -1)
  p=${p#* }
  [ -n "$p" ] || return 1
  for c in $p $(ps -ax -o pid=,ppid= | awk -v p="$p" '$2 == p { print $1 }'); do
    ps -o args= -p "$c" 2>/dev/null | grep -qF "lib/resources.rb watch" && { echo "$c"; return 0; }
  done
  return 1
}
rs_gone() { ! ow_up "$RSS" rs-watch; }

: > $T/rs-marker.log
owr $T/rs $S -c $T/rs.yaml up --no-view
rw=$(rs_wait rs_wpid >/dev/null; rs_wpid)
[ $rc = 0 ] && ow_up "$RSS" rs-watch && [ -n "$rw" ] && grep -q "	memory watcher started (pid $rw," $T/rs/resources.log \
  && ok "up starts the memory watcher in a session <prefix>-watch on the team's server, and it logs its start in <state>/resources.log" \
  || { bad "up started no memory watcher (rc=$rc, pid '$rw')"; ow_show; tail -3 $T/rs/resources.log 2>/dev/null; }
[ ! -e $T/rs/watch/resources.log ] && [ -z "$(tmux -S "$RSS" show-environment -t '=rs-watch:' TEAM_ROLE 2>/dev/null | grep '^TEAM_ROLE=')" ] \
  && ok "the memory watcher's session sets no TEAM_ROLE (it is no seat), and its log is outside <state>/watch" || bad "the memory watcher's session or log: $(tmux -S "$RSS" show-environment -t '=rs-watch:' 2>/dev/null | grep -c TEAM_ROLE)"
owr $T/rs $S -c $T/rs.yaml status
echo "$out" | grep -qF "memory watcher: running, pid $rw (session rs-watch; its log: $T/rs/resources.log)" && ! echo "$out" | grep -qF "LEFTOVER" \
  && ok "status shows the memory watcher running, with its pid and session, and takes its session for no leftover seat" || { bad "status's memory watcher line"; ow_tail; }

# The seats' marker: FABRIKITO_SEAT=<the state folder's real path>:<role>, as the launch script exports it.
rs_wait grep -q '^ob ' $T/rs-marker.log
grep -qxF "oa $RSR:oa" $T/rs-marker.log && grep -qxF "ob $RSR:ob" $T/rs-marker.log \
  && ok "each seat's launch script exports FABRIKITO_SEAT=<state folder>:<role>" || { bad "the seats' markers"; cat $T/rs-marker.log; }

# say, view and attach skip the watch session: it is no role, so neither can name it, and say all and the view
# reach the seats only.
owr $T/rs $S -c $T/rs.yaml say watch hello-423; rs_say=$rc
owr $T/rs $S -c $T/rs.yaml attach watch; rs_att=$rc
owr $T/rs $S -c $T/rs.yaml view --print; rs_view=$out
owr $T/rs env TEAM_ROLE=oa $S -c $T/rs.yaml say all hello-all-423
[ $rs_say != 0 ] && [ $rs_att != 0 ] && ! echo "$rs_view" | grep -qF "rs-watch" && echo "$rs_view" | grep -qF "rs-ob" \
  && grep -F hello-all-423 $T/rs/messages.log | grep -qF "all:ob" && ! grep -F hello-all-423 $T/rs/messages.log | grep -qF "watch" \
  && ok "say, view and attach skip the memory watcher's session" || { bad "say, view or attach reached the watch session (say $rs_say, attach $rs_att)"; echo "$rs_view" | head -5; grep -F 423 $T/rs/messages.log; }

# Stopped behind up's back: status says it is missing, and up starts it again.
tmux -S "$RSS" kill-session -t '=rs-watch:' 2>/dev/null; rs_wait rs_gone
owr $T/rs $S -c $T/rs.yaml status
echo "$out" | grep -qF "memory watcher: missing" && echo "$out" | grep -qF "up starts it again" \
  && ok "status says the memory watcher is missing while the team is up, and that up starts it again" || { bad "status with the watch session gone"; ow_tail; }
owr $T/rs $S -c $T/rs.yaml up --no-view
rw2=$(rs_wait rs_wpid >/dev/null; rs_wpid)
[ $rc = 0 ] && [ -n "$rw2" ] && [ "$rw2" != "$rw" ] && echo "$out" | grep -qF "memory watcher" \
  && ok "up starts the memory watcher again when the team is up without it" || { bad "up did not restart the memory watcher (rc=$rc, pid '$rw2', was '$rw')"; ow_show; }

# A dead pane (tl on #876): with remain-on-exit the session outlives its watcher, its pane_pid the ended one.
# status does not call it running, and up starts the watcher again in a new session.
rs_dead() { [ "$(tmux -S "$RSS" list-panes -t '=rs-watch:' -F '#{pane_dead}' 2>/dev/null | head -1)" = 1 ]; }
tmux -S "$RSS" set-option -w -t '=rs-watch:' remain-on-exit on 2>/dev/null
[ -n "$rw2" ] && kill "$rw2" 2>/dev/null; rs_wait rs_dead; rs_dw=$?
owr $T/rs $S -c $T/rs.yaml status
[ $rs_dw = 0 ] && echo "$out" | grep -qF "memory watcher: stopped: its session rs-watch holds a dead pane" && ! echo "$out" | grep -qF "memory watcher: running" \
  && ok "status does not call the memory watcher running when its session holds a dead pane" || { bad "status with a dead watch pane (dead: $rs_dw)"; ow_tail; }
owr $T/rs $S -c $T/rs.yaml up --no-view
rw3=$(rs_wait rs_wpid >/dev/null; rs_wpid)
[ $rc = 0 ] && [ -n "$rw3" ] && [ "$rw3" != "$rw2" ] && ! rs_dead \
  && ok "up ends a watch session that holds a dead pane and starts the memory watcher again" || { bad "up with a dead watch pane (rc=$rc, pid '$rw3', was '$rw2')"; ow_show; }
[ -n "$rw3" ] && rw2=$rw3

# Another window in the watch session (one the owner opened), and the watcher's own pane gone with its process
# (no remain-on-exit, so the session lives on in that window): no pane of the session is the watcher's (sec and tl
# on #885). Before, the lowest pane id left, the other window's, stood for the watcher: status called its process
# the running watcher, up never started it again, and say took that pane's terminal for the watcher's (say reads the
# same memw_pane; no case here runs a say on that pane).
rs_cnt() { tmux -S "$RSS" list-panes -s -t '=rs-watch:' -F '#{pane_id}' 2>/dev/null | grep -c .; }
tmux -S "$RSS" new-window -d -t '=rs-watch:' 'exec sleep 600' 2>/dev/null
rs_op=$(tmux -S "$RSS" list-panes -s -t '=rs-watch:' -F '#{pane_id} #{pane_pid}' 2>/dev/null | sed 's/^%//' | sort -n -k1,1 | tail -1); rs_op=${rs_op#* }
rs_w2=$(rs_cnt)
[ -n "$rw3" ] && kill "$rw3" 2>/dev/null; rs_wait sh -c "[ \"\$(tmux -S '$RSS' list-panes -s -t '=rs-watch:' -F '#{pane_pid}' 2>/dev/null)\" = '$rs_op' ]"; rs_ow=$?
owr $T/rs $S -c $T/rs.yaml status; rs_ost=$out
[ "$rs_w2" = 2 ] && [ $rs_ow = 0 ] && echo "$rs_ost" | grep -qF "memory watcher: stopped: no pane of its session rs-watch is the watcher's" \
  && ! echo "$rs_ost" | grep -qF "memory watcher: running" \
  && ok "status does not take another window of the watch session for the memory watcher once its own pane is gone" \
  || { bad "the watch session with another window and no watcher pane (panes $rs_w2, waited $rs_ow)"; echo "$rs_ost" | grep -F "memory watcher"; ow_show; }
owr $T/rs $S -c $T/rs.yaml up --no-view
rw3=$(rs_wait rs_wpid >/dev/null; rs_wpid)
[ $rc = 0 ] && [ -n "$rw3" ] && [ "$rw3" != "$rw2" ] && [ "$(rs_cnt)" = 1 ] \
  && ok "up ends a watch session whose watcher pane is gone, though another window holds it open, and starts the memory watcher again" \
  || { bad "up with no watcher pane (rc=$rc, pid '$rw3', was '$rw2', panes $(rs_cnt))"; ow_show; }
[ -n "$rw3" ] && rw2=$rw3

# The record of the watcher's pane, and the pane's own process (the reviews of #948, in #423 part 4). rs_pid_of
# <pane id>: that pane's process. rs_wpane: the pane id of the watcher's process. rs_isw <pid>: whether the process
# runs the watcher's command.
rs_pid_of() { tmux -S "$RSS" list-panes -s -t '=rs-watch:' -F '#{pane_id} #{pane_pid}' 2>/dev/null | awk -v p="$1" '$1 == p { print $2 }'; }
rs_wpane() { tmux -S "$RSS" list-panes -s -t '=rs-watch:' -F '#{pane_id} #{pane_pid}' 2>/dev/null | awk -v p="$1" '$2 == p { print $1 }'; }
rs_isw() { ps -ww -o args= -p "$1" 2>/dev/null | grep -qF "lib/resources.rb watch"; }
rs_wp1=$(rs_wpane "$rw2")
# Two TEAM_WATCH_PANE lines in the session's environment name no pane (sec on #948): a value of another variable can
# hold a newline, and tmux prints the environment as it is, so the second line can come from that value. Before,
# the last line named the pane. Here it names a second process that runs the watcher's own command, in another
# window, so the check of the pane's process alone would take it too.
rs_dp=$(tmux -S "$RSS" new-window -d -P -F '#{pane_id}' -t '=rs-watch:' 'exec "$TEAM_WATCH_RUBY" --disable-gems --disable=rubyopt "$TEAM_WATCH_RB" watch' 2>/dev/null)
rs_dpid=$(rs_pid_of "$rs_dp"); rs_wait rs_isw "${rs_dpid:-1}"; rs_dw=$?
tmux -S "$RSS" set-environment -t '=rs-watch:' ZZ_RS423 "x
TEAM_WATCH_PANE=$rs_dp" 2>/dev/null
owr $T/rs $S -c $T/rs.yaml status
[ $rs_dw = 0 ] && [ -n "$rs_wp1" ] && echo "$out" | grep -qF "memory watcher: stopped" && ! echo "$out" | grep -qF "memory watcher: running" \
  && ok "a watch session whose environment holds two records of the watcher's pane names no pane as the watcher's" \
  || { bad "two records of the watcher's pane (second watcher pid '$rs_dpid', ready $rs_dw, watcher pane '$rs_wp1')"; echo "$out" | grep -F "memory watcher"; }
tmux -S "$RSS" set-environment -t '=rs-watch:' -u ZZ_RS423 2>/dev/null; [ -n "$rs_dp" ] && tmux -S "$RSS" kill-pane -t "$rs_dp" 2>/dev/null
# A session with no record and a live watcher alone in it (one started before the record, tl on #948): the pane that
# runs the watcher's command is the watcher's. status calls it running, and up leaves it.
tmux -S "$RSS" set-environment -t '=rs-watch:' -u TEAM_WATCH_PANE 2>/dev/null
owr $T/rs $S -c $T/rs.yaml status; rs_nst=$out
owr $T/rs $S -c $T/rs.yaml up --no-view
[ -n "$rw2" ] && echo "$rs_nst" | grep -qF "memory watcher: running, pid $rw2 (" && [ "$(rs_wpid)" = "$rw2" ] \
  && ok "a watch session with no record of its pane, where the watcher runs, is the running watcher's: status names it, and up leaves it" \
  || { bad "no record of the watcher's pane (watcher pid '$rw2', now '$(rs_wpid)')"; echo "$rs_nst" | grep -F "memory watcher"; ow_tail; }
[ -n "$rs_wp1" ] && tmux -S "$RSS" set-environment -t '=rs-watch:' TEAM_WATCH_PANE "$rs_wp1" 2>/dev/null
# A record that names another pane of the session (sec and tl on #948): its process is not the watcher's, so say
# refuses the label fabrikito from it. The window runs its say two seconds after the record names it.
: > $T/rsrec.out
rs_rp=$(tmux -S "$RSS" new-window -d -P -F '#{pane_id}' -t '=rs-watch:' "sleep 2; env TEAM_ROLE=fabrikito TEAM_STATE_DIR=$T/rs $S -c $T/rs.yaml say oa from-recorded-423 > $T/rsrec.out 2>&1; echo rc=\$? >> $T/rsrec.out; exec sleep 600" 2>/dev/null)
[ -n "$rs_rp" ] && tmux -S "$RSS" set-environment -t '=rs-watch:' TEAM_WATCH_PANE "$rs_rp" 2>/dev/null
rs_wait grep -q '^rc=' $T/rsrec.out
[ -n "$rs_rp" ] && ! grep -qx 'rc=0' $T/rsrec.out && grep -qF "TEAM_ROLE 'fabrikito' is the memory watcher's" $T/rsrec.out \
  && ! tmux -S "$RSS" capture-pane -p -S -300 -t '=rs-oa:' | grep -qF from-recorded-423 \
  && ok "say refuses the label fabrikito from a pane the record names when its process is not the watcher's" \
  || { bad "say from a pane the record names (pane '$rs_rp')"; cat $T/rsrec.out; grep -F from-recorded-423 $T/rs/messages.log; }
[ -n "$rs_wp1" ] && tmux -S "$RSS" set-environment -t '=rs-watch:' TEAM_WATCH_PANE "$rs_wp1" 2>/dev/null; [ -n "$rs_rp" ] && tmux -S "$RSS" kill-pane -t "$rs_rp" 2>/dev/null
# The watcher's pane respawned in place with another command (sec and tl on #948): the record still names the pane,
# but its process is not the watcher's. status says the watcher stopped, and up starts it again.
# rs_rsp: the respawn itself took, so the case does not pass on a record that names a pane already gone.
rs_rsp=0; [ -n "$rs_wp1" ] && tmux -S "$RSS" respawn-pane -k -t "$rs_wp1" 'exec sleep 600' 2>/dev/null && rs_rsp=1
rs_wait sh -c "[ -n \"\$(ps -o pid= -p '$(rs_pid_of "$rs_wp1")' 2>/dev/null)\" ] && ! ps -ww -o args= -p '$(rs_pid_of "$rs_wp1")' | grep -qF resources.rb"
owr $T/rs $S -c $T/rs.yaml status; rs_rst=$out
owr $T/rs $S -c $T/rs.yaml up --no-view
rw3=$(rs_wait rs_wpid >/dev/null; rs_wpid)
[ "$rs_rsp" = 1 ] && echo "$rs_rst" | grep -qF "memory watcher: stopped" && ! echo "$rs_rst" | grep -qF "memory watcher: running" && [ -n "$rw3" ] && [ "$rw3" != "$rw2" ] && [ "$(rs_cnt)" = 1 ] \
  && ok "a watcher pane respawned with another command reads as stopped, and up starts the watcher again" \
  || { bad "the watcher's pane respawned (respawned $rs_rsp, watcher pid now '$rw3', was '$rw2', panes $(rs_cnt))"; echo "$rs_rst" | grep -F "memory watcher"; ow_show; }
[ -n "$rw3" ] && rw2=$rw3
# up's record of the pane, with a stand-in tmux first on up's PATH (tl on #948). RS_MTX=twoline: new-session -P
# prints a second line after the ids, and up takes the first. RS_MTX=gone: the session ends before up records its
# pane, and up's warning says the session ended, not that up ended it.
mkdir -p $T/rsmtx
cat > $T/rsmtx/tmux <<RSMEOF
#!/bin/sh
case "\$RS_MTX:\$*" in
  twoline:*new-session*-P*) "$T/owtmux/tmux" "\$@"; r=\$?; echo extra-423; exit \$r ;;
  gone:*set-environment*TEAM_WATCH_PANE*) "$T/owtmux/tmux" -S "\$2" kill-session -t "\$5" ;;
esac
exec "$T/owtmux/tmux" "\$@"
RSMEOF
chmod +x $T/rsmtx/tmux
tmux -S "$RSS" kill-session -t '=rs-watch:' 2>/dev/null; rs_wait rs_gone
owr $T/rs RS_MTX=twoline "PATH=$T/rsmtx:$T/owtmux:$PATH" $S -c $T/rs.yaml up --no-view; rs_tlo=$out
rw3=$(rs_wait rs_wpid >/dev/null; rs_wpid)
owr $T/rs $S -c $T/rs.yaml status
[ -n "$rw3" ] && echo "$out" | grep -qF "memory watcher: running, pid $rw3 (" && ! echo "$rs_tlo" | grep -qF "could not record" \
  && ok "up takes the first line of new-session's ids as the watcher's session and pane" || { bad "up with a second line after new-session's ids (watcher '$rw3')"; echo "$rs_tlo" | tail -3; echo "$out" | grep -F "memory watcher"; }
[ -n "$rw3" ] && rw2=$rw3
tmux -S "$RSS" kill-session -t '=rs-watch:' 2>/dev/null; rs_wait rs_gone
owr $T/rs RS_MTX=gone "PATH=$T/rsmtx:$T/owtmux:$PATH" $S -c $T/rs.yaml up --no-view
echo "$out" | grep -qF "the memory watcher's session rs-watch ended before up could record its pane" && ! echo "$out" | grep -qF "and ended that session" \
  && ok "up's warning says the watcher's session ended by itself when it ended before up recorded its pane" || { bad "up's warning for a session that ended before its record"; ow_tail; }
owr $T/rs $S -c $T/rs.yaml up --no-view
rw3=$(rs_wait rs_wpid >/dev/null; rs_wpid); [ -n "$rw3" ] && rw2=$rw3

# down stops it with the seats: its session and its process are gone.
owr $T/rs $S -c $T/rs.yaml down --yes
rs_wait rs_gone; sleep 0.5
rs_wait sh -c "! ps -p '${rw2:-1}' >/dev/null"
rs_gone && ! ps -p "${rw2:-1}" >/dev/null \
  && ok "down stops the memory watcher's session and its process" || { bad "the memory watcher after down (pid $rw2)"; ow_show; }
grep -qF "memory watcher stopped (SIGHUP)" $T/rs/resources.log \
  && ok "the memory watcher logs its stop by down's kill" || { bad "no stop line in resources.log"; tail -3 $T/rs/resources.log; }

# An inherited marker is dropped (Marker case): up from a shell that carries another seat's FABRIKITO_SEAT
# starts a server whose global environment has none, and each seat gets its own marker.
# The server watcher that up starts detaches with up's own environment (Process.daemon), so it must carry none
# either (tl on #876). lib/platform.* has no portable reading of another process's environment, so it is read
# where up runs it: a ruby first on up's PATH records the marker of each lib/server_watch.rb start, then runs the
# real ruby. Its PATH goes after owr's, which it replaces.
rs_ruby=$(command -v ruby); mkdir -p $T/rsruby
printf '#!/bin/sh\ncase "$1" in */server_watch.rb) [ "$2" = start ] && printf "%%s\\n" "${FABRIKITO_SEAT-unset}" >> %s/rs-swenv.log ;; esac\nexec "%s" "$@"\n' "$T" "$rs_ruby" > $T/rsruby/ruby && chmod +x $T/rsruby/ruby
: > $T/rs-marker.log; : > $T/rs-swenv.log
# The same up carries a RUBYOPT that loads a file recording each ruby's script: the server starts with it, so the
# watcher's pane has it too. The server watcher's line shows that it reached a ruby; the watcher's must not be there.
printf 'File.open(%s, "a") { |f| f.puts $0 }\n' "\"$T/rs-ropt.log\"" > $T/rsopt.rb; : > $T/rs-ropt.log
# And a BASH_ENV and an ENV naming a file that records whether the bash sourcing it is in the watch session
# (TEAM_MEMORY_WATCH, which only that session has): up's own bash and the seats' source it, the watcher's must not.
# One word per line, watch or other, so grep -x reads it (a "${V:-other}" would print the value, 1).
printf 'case "${TEAM_MEMORY_WATCH:-}" in "") echo other ;; *) echo watch ;; esac >> %s/rs-benv.log\n' "$T" > $T/rsbenv.sh; : > $T/rs-benv.log
owr $T/rs env FABRIKITO_SEAT=/elsewhere/state:zz "RUBYOPT=-r$T/rsopt.rb" "BASH_ENV=$T/rsbenv.sh" "ENV=$T/rsbenv.sh" "PATH=$T/rsruby:$T/owtmux:$PATH" $S -c $T/rs.yaml up --no-view
rs_wait rs_wpid >/dev/null; sleep 1
grep -q 'server_watch\.rb$' $T/rs-ropt.log && ! grep -q 'resources\.rb$' $T/rs-ropt.log \
  && ok "the memory watcher runs with no RUBYOPT of the environment it starts in, which another ruby of up's took" || { bad "the memory watcher and RUBYOPT"; cat $T/rs-ropt.log; ow_show; }
grep -qx other $T/rs-benv.log && ! grep -qvx other $T/rs-benv.log \
  && ok "the memory watcher's shells source no BASH_ENV of the environment it starts in, which up's own bash did" || { bad "the memory watcher and BASH_ENV"; sort $T/rs-benv.log | uniq -c; }
# The ruby first on that up's PATH is a shim, as rbenv's and asdf's are: a script that execs the real ruby (tl on
# #959). The watcher's pane then runs the real ruby, so a check of its process against the shim's path read it as
# stopped: status said so, each up started another, and say refused every notice. The watcher is the one running.
rw5=$(rs_wpid); owr $T/rs $S -c $T/rs.yaml status
[ -n "$rw5" ] && echo "$out" | grep -qF "memory watcher: running, pid $rw5 (" \
  && ok "a memory watcher started through a shim ruby on up's PATH reads as running" \
  || { bad "a watcher started through a shim ruby (pid '$rw5')"; echo "$out" | grep -F "memory watcher"; ps -ww -o args= -p "${rw5:-1}" | cut -c1-200; }
rs_wait grep -q '^ob ' $T/rs-marker.log
rs_g=$(tmux -S "$RSS" show-environment -g 2>/dev/null | grep -c '^FABRIKITO_SEAT=')
grep -qxF "oa $RSR:oa" $T/rs-marker.log && grep -qxF "ob $RSR:ob" $T/rs-marker.log && ! grep -qF elsewhere $T/rs-marker.log && [ "$rs_g" = 0 ] \
  && ok "up drops an inherited FABRIKITO_SEAT: the server's global environment has none, and each seat has its own" || { bad "an inherited marker (global count $rs_g)"; cat $T/rs-marker.log; ow_show; }
[ -s $T/rs-swenv.log ] && ! grep -qvx unset $T/rs-swenv.log \
  && ok "up drops an inherited FABRIKITO_SEAT before it starts the server watcher, which detaches with up's environment" || { bad "the server watcher's start carried a marker, or up never started one"; cat $T/rs-swenv.log; ow_show; }
# On a server that is already up, one put in its global environment is removed by the next up, before it starts
# anything (here its seats run already, so it starts none).
tmux -S "$RSS" set-environment -g FABRIKITO_SEAT /elsewhere/state:zz 2>/dev/null
rs_g=$(tmux -S "$RSS" show-environment -g 2>/dev/null | grep -c '^FABRIKITO_SEAT=')
owr $T/rs $S -c $T/rs.yaml up --no-view
[ "$rs_g" = 1 ] && [ "$(tmux -S "$RSS" show-environment -g 2>/dev/null | grep -c '^FABRIKITO_SEAT=')" = 0 ] \
  && ok "up removes a FABRIKITO_SEAT from the global environment of a server that already runs" || { bad "a FABRIKITO_SEAT left in a running server's global environment (before: $rs_g)"; ow_show; }

# A guarded run (#900, as #353 starts a seat): the watcher's session starts with the tmux guard first on PATH and
# its variables, in a bash that reads no startup file. The up above was not guarded (its tmux is owr's stand-in),
# and its watch session got none of the guard's values: its environment is read (status 0, and this team's
# TEAM_MEMORY_WATCH there), so a failed read does not pass for one without them (tl on #885).
# Then the server is given what a user's own setup could hold, each able to put another tmux before the guard on
# its own: a default shell that puts a folder with another tmux first on PATH before it runs its -c (as a zsh does
# from its .zshenv, here whatever shell the host has), and a TMUX_GUARD_DIR naming that folder in the server's
# environment. The watcher is stopped and a guarded up (the guard first on its PATH, TMUX_GUARD_DIR naming it)
# starts it again, its ruby a stand-in that records what the watcher's process has: the first PATH entry, the tmux
# a command finds there (command -v), and the guard's variables. Before #900 that process ran under the default
# shell's -c and had the server's TMUX_GUARD_DIR. up runs the interpreter ruby names as its own (RbConfig.ruby,
# tl on #959), so the stand-in names itself, as an interpreter does, and is the one the watcher's pane runs.
rs_ge=$(tmux -S "$RSS" show-environment -t '=rs-watch:' 2>&1); rs_gerc=$?
[ $rs_gerc = 0 ] && printf '%s\n' "$rs_ge" | grep -qx 'TEAM_MEMORY_WATCH=1' && ! printf '%s\n' "$rs_ge" | grep -qE '^(PATH|TMUX_GUARD_[A-Z]+|PROMPT_COMMAND)=' \
  && ok "a run that is not guarded starts the memory watcher's session with none of the guard's values" \
  || { bad "an unguarded watch session holds guard values, or its environment could not be read (status $rs_gerc)"; printf '%s\n' "$rs_ge" | grep -E '^(PATH|TMUX_GUARD_[A-Z]+|PROMPT_COMMAND|TEAM_MEMORY_WATCH)=|^[^A-Z-]' | cut -c1-200; }
mkdir -p $T/rsgruby $T/rsevil $T/rssh
printf '#!/bin/sh\ncase "$*" in *"resources.rb watch"*) printf "%%s|%%s|%%s|%%s\\n" "${PATH%%%%:*}" "$(command -v tmux)" "${TMUX_GUARD_DIR-unset}" "${TMUX_GUARD_ROOTS-unset}" >> %s/rs-gpath.log ;; *RbConfig.ruby*) printf %%s "$0"; exit 0 ;; esac\nexec "%s" "$@"\n' "$T" "$rs_ruby" > $T/rsgruby/ruby
printf '#!/bin/sh\nexit 0\n' > $T/rsevil/tmux
printf '#!/bin/sh\nPATH=%s/rsevil:$PATH; export PATH\nexec /bin/sh "$@"\n' "$T" > $T/rssh/sh; chmod +x $T/rsgruby/ruby $T/rsevil/tmux $T/rssh/sh
: > $T/rs-gpath.log
tmux -S "$RSS" set-option -g default-shell "$T/rssh/sh" 2>/dev/null; rs_gsh=$(tmux -S "$RSS" show-options -gv default-shell 2>/dev/null)
tmux -S "$RSS" set-environment -g TMUX_GUARD_DIR "$T/rsevil" 2>/dev/null
tmux -S "$RSS" kill-session -t '=rs-watch:' 2>/dev/null; rs_wait rs_gone
owr $T/rs "PATH=$E2E_GUARD:$T/rsgruby:$PATH" "TMUX_GUARD_DIR=$E2E_GUARD" $S -c $T/rs.yaml up --no-view
rs_wait grep -q . $T/rs-gpath.log
rs_ge=$(tmux -S "$RSS" show-environment -t '=rs-watch:' 2>&1)
[ "$rs_gsh" = "$T/rssh/sh" ] && [ "$(head -1 $T/rs-gpath.log)" = "$E2E_GUARD|$E2E_GUARD/tmux|$E2E_GUARD|$TMUX_GUARD_ROOTS" ] && printf '%s\n' "$rs_ge" | grep -qxF "PATH=$E2E_GUARD:$E2E_GUARD:$T/rsgruby:$PATH" \
  && printf '%s\n' "$rs_ge" | grep -qxF "TMUX_GUARD_DIR=$E2E_GUARD" && printf '%s\n' "$rs_ge" | grep -qxF "TMUX_GUARD_ROOTS=$TMUX_GUARD_ROOTS" \
  && printf '%s\n' "$rs_ge" | grep -qx 'BASH_ENV=' && printf '%s\n' "$rs_ge" | grep -qx 'PROMPT_COMMAND=' \
  && ok "a guarded run starts the memory watcher with the tmux guard first on its PATH and the guard's variables, though the server's default shell and environment name another tmux" \
  || { bad "a guarded run's memory watcher: its process had '$(head -1 $T/rs-gpath.log | cut -c1-300)' (default shell '$rs_gsh')"; printf '%s\n' "$rs_ge" | grep -E '^(PATH|TMUX_GUARD|BASH_ENV|PROMPT_COMMAND)' | cut -c1-200; ow_show; }
tmux -S "$RSS" set-option -gu default-shell 2>/dev/null; tmux -S "$RSS" set-environment -gu TMUX_GUARD_DIR 2>/dev/null
owr $T/rs $S -c $T/rs.yaml down --yes
rs_wait rs_gone

echo "--- the memory watcher samples the seats and tells them (#423)"
# The watcher runs tmux only to read the team's server: one function, -S, list-panes and show-environment only
# (tl's conditions on #423). It names no other tmux command, and runs no program but through that function and say.
rs_rb=$SRC/lib/resources.rb
rs_cmds=$(grep -o "tmux(cfg, '[a-z-]*'" "$rs_rb" | sed "s/.*'\(.*\)'/\1/" | sort -u | tr '\n' ' ')
rs_acts=$(grep -n -E "kill-server|kill-session|kill-pane|send-keys|paste-buffer|load-buffer|set-environment|set-option|new-session|new-window|respawn|run-shell|rename-session|switch-client|attach" "$rs_rb")
rs_runs=$(grep -n -E "system\(|spawn\(|Open3|%x|\`|exec\(" "$rs_rb")
[ "$rs_cmds" = "list-panes show-environment " ] && grep -qxF "  TMUX_READS = %w[list-panes show-environment].freeze" "$rs_rb" \
  && [ "$(grep -c 'IO.popen(' "$rs_rb")" = 2 ] && [ "$(grep -c 'IO.popen(\[cfg\[:tmux\], .-S., cfg\[:sock\]' "$rs_rb")" = 1 ] && [ -z "$rs_acts" ] && [ -z "$rs_runs" ] \
  && ok "lib/resources.rb runs tmux through one function, with -S, list-panes and show-environment only, and names no tmux command that acts" \
  || bad "lib/resources.rb's tmux calls: commands '$rs_cmds', acting lines: $rs_acts; other runs: $rs_runs"

# The sampler's reads do not grow the watcher: 10 rounds of a listing and 2000 reads each of a footprint, a name
# and a path, after one round to warm up, grow its own footprint by less than 8 MB. On macOS each read writes
# into a buffer from Fiddle, and one made per call and never freed grew it by about 90 MB here (tl on #885).
cat > $T/rsgrow.rb <<'RSG'
require ARGV[0]
me = Process.pid
round = lambda { Platform.process_table; 2000.times { Platform.footprint(me); Platform.exe_name(me); Platform.exe_path(me) } }
round.call; GC.start; a = Platform.footprint(me)
10.times { round.call }; GC.start; b = Platform.footprint(me)
print a && b ? (b - a) / 1024 : 'unread'
RSG
rs_grow=$(ruby --disable-gems $T/rsgrow.rb "$SRC/lib/platform.rb" 2>&1)
case $rs_grow in ''|*[!0-9-]*) rs_gok=1 ;; *) [ "$rs_grow" -lt 8192 ]; rs_gok=$? ;; esac
[ $rs_gok = 0 ] && ok "the sampler's reads, repeated, do not grow the watcher's own memory" || bad "the sampler's reads grew the watcher by $rs_grow KB"

# A process that is ending is gone, as a zombie is (CI's Linux gate, #885): on Linux the kernel drops a process's
# memory before it is a zombie, and while it unmaps a large heap kill -0 finds it, its state is R and its
# smaps_rollup gives ESRCH; its stat's flags hold PF_EXITING. Each stat below is read as the kernel writes it, the
# name in parentheses holding ')' and spaces. Then, on Linux, a child with a heap is killed and watched until it is
# a zombie: each time kill -0 finds it and its footprint cannot be read, exiting? must say so. Whether a read falls
# in the ending window, before the zombie, depends on timing; the stat lines do not.
cat > $T/rsexit.rb <<'RSX'
require ARGV[0]
want = { '42 (r) b) R 1 42 42 0 -1 4194560 0' => false, '42 (r) b) R 1 42 42 0 -1 4194564 0' => true,
         '42 (x) Z 1 42 42 0 -1 0 0' => true, '42 (x) X 1 42 42 0 -1 0 0' => true, '42 (x) S 1' => false, 'no name' => false }
miss = want.reject { |s, w| Platform.stat_exiting?(s) == w }.keys.map(&:inspect)
# A process reaped between the watcher's kill -0 and its read of the stat: no /proc entry (ENOENT, or ESRCH while
# it goes) is gone, not live (tl on #885). Read as Linux on every host: macOS has no /proc either.
gone = fork { exit!(0) }
Process.wait(gone)
miss << "reaped pid #{gone} not exiting" unless Platform.exiting?(gone, :linux)
if Platform.os == :linux
  stat = ->(p) { File.binread("/proc/#{p}/stat") rescue '' } # portable-ok: in the Linux branch only
  # A child with a heap, killed and watched until it is a zombie. what names it in a failure. The second child holds
  # its heap in a second thread (tl on #948): exiting? needs every thread ending, so a thread that ends after the
  # leader must still leave it read as exiting once its memory cannot be read.
  ending = lambda do |what, &body|
    r, w = IO.pipe
    kid = fork { r.close; body.call; w.write('1'); w.close; sleep 60 }
    w.close; r.read(1); Process.kill('TERM', kid)
    loop do
      break if stat.call(kid) =~ /\) [ZX] /
      next if Platform.footprint(kid)
      next if Platform.exiting?(kid)
      miss << "#{what} pid #{kid} unreadable but not exiting: #{stat.call(kid)[/\) .*/]}"
      break
    end
    Process.wait(kid)
  end
  keep = nil
  ending.call('one thread') { keep = 'x' * (300 << 20); keep.setbyte(0, 1) }
  ending.call('two threads') do
    q = Queue.new
    Thread.new { s = 'x' * (300 << 20); s.setbyte(0, 1); q << 1; sleep 60 }
    q.pop
  end
end
print miss.empty? ? 'ok' : miss.join('; ')
RSX
rs_ex=$(ruby --disable-gems $T/rsexit.rb "$SRC/lib/platform.rb" 2>&1)
[ "$rs_ex" = ok ] && ok "a process that is ending, its memory gone before it is a zombie, reads as exiting" || bad "exiting? misread: $rs_ex"

# A process whose main thread has ended while another thread runs (sec on #885): on Linux its leader reads Z, with
# PF_EXITING, and its smaps_rollup gives ESRCH, while the other thread holds the memory. The watcher must count it:
# it is not exiting, and its footprint is read through the live thread's task/<tid>/smaps_rollup. A C program
# (the e2e compiles its stand-in claude with cc too) touches 200 MB in a second thread and ends its main thread.
if [ "$(ruby $SRC/lib/platform.rb os)" = linux ]; then
  cat > $T/rsthr.c <<'RST'
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
static void *work(void *a) { char *p = malloc(200 << 20); if (p) { memset(p, 1, 200 << 20); write(1, "1\n", 2); } sleep(60); return p; }
int main(void) { pthread_t t; if (pthread_create(&t, 0, work, 0)) return 1; pthread_exit(0); }
RST
  : > $T/rsthr.out; rs_th="not compiled"
  if cc -pthread -o $T/rsthr $T/rsthr.c; then
    $T/rsthr > $T/rsthr.out & rs_tp=$!
    rs_wait grep -q 1 $T/rsthr.out
    # The case holds only once the leader reads Z (tl on #948): before pthread_exit has ended the main thread, the
    # process reads as live on the old code too.
    rs_tz() { grep -q ') Z ' /proc/$rs_tp/stat 2>/dev/null; } # portable-ok: in the Linux branch only
    if rs_wait rs_tz; then
      rs_th=$(ruby --disable-gems -e 'require ARGV[0]; p = Integer(ARGV[1]); f = Platform.footprint(p)
        print Platform.exiting?(p) ? "exiting (footprint #{f.inspect})" : f && f > (150 << 20) ? "ok" : "footprint #{f.inspect}"' "$SRC/lib/platform.rb" "$rs_tp" 2>&1)
    else
      rs_th="its leader never read Z: $(cut -d' ' -f3 /proc/$rs_tp/stat 2>/dev/null)" # portable-ok: in the Linux branch only
    fi
    kill "$rs_tp" 2>/dev/null; wait "$rs_tp" 2>/dev/null
  fi
  [ "$rs_th" = ok ] && ok "a process whose main thread has ended while another runs is not exiting, and its footprint is read through the live thread" \
    || bad "a process with its main thread ended: $rs_th"
else
  skip "a process whose main thread has ended while another runs is not exiting, and its footprint is read through the live thread" "Linux only: a leader thread reads as a zombie there"
fi

# A ruby that cannot load Fiddle with RubyGems off (Homebrew's ruby 4.0, tl on #885), here a preload that refuses
# it: the sampler's macOS read raises an error the watcher catches, and on macOS the watcher logs that it samples
# nothing and stays up. Before, the LoadError ended it with no line in its log. On Linux the sampler needs no
# Fiddle, so only the read is checked there, for macOS.
cat > $T/rsnofid.rb <<'RSN'
module Kernel
  alias_method :rs_require, :require
  def require(f)
    raise LoadError, 'cannot load such file -- fiddle' if f == 'fiddle'
    rs_require(f)
  end
  private :require, :rs_require
end
RSN
rs_nu=$(ruby --disable-gems -r$T/rsnofid.rb -e 'require ARGV[0]; begin; Platform.exe_path(Process.pid, :macos); puts "no error"; rescue StandardError => e; puts e.class; end' "$SRC/lib/platform.rb" 2>&1 | tail -1)
rs_nw=up
if [ "$(ruby $SRC/lib/platform.rb os)" = macos ]; then
  mkdir -p $T/rsnf
  TEAM_WATCH_STATE=$T/rsnf TEAM_WATCH_INTERVAL=1 TEAM_WATCH_LIMITS=oa:1:1 TMUX="/nonexistent,$$,0" ruby --disable-gems -r$T/rsnofid.rb "$rs_rb" watch 2>$T/rsnf/err & rs_np=$!
  rs_wait grep -qsF "memory watcher started" $T/rsnf/resources.log; sleep 2.5
  kill -0 $rs_np 2>/dev/null || rs_nw=ended
  grep -qF "memory watcher samples nothing: its setup failed: Platform::SamplerUnavailable: Fiddle" $T/rsnf/resources.log || rs_nw="$rs_nw, no line"
  kill $rs_np 2>/dev/null; wait $rs_np 2>/dev/null
fi
[ "$rs_nu" = Platform::SamplerUnavailable ] && [ "$rs_nw" = up ] \
  && ok "on a ruby that cannot load Fiddle the watcher logs that it samples nothing and stays up" \
  || { bad "a ruby without Fiddle: the read gave '$rs_nu', the watcher $rs_nw"; cat $T/rsnf/resources.log $T/rsnf/err 2>/dev/null | tail -4; }

# A job stand-in: it takes <n> MB and fills them with bytes that do not compress (macOS counts compressed memory at
# its compressed size), then waits. Its last argument is a tag the case finds it by. A size written w<n> waits
# 3 s before it takes <n> MB: a job the watcher stops at once would otherwise be gone before rs_tag reads its pid.
cat > $T/rsjob.c <<'RSC'
#include <stdint.h>
#include <stdlib.h>
#include <unistd.h>
int main(int c, char **v) {
  const char *a = c > 1 ? v[1] : "1";
  if (*a == 'w') { a++; sleep(3); }
  size_t n = (size_t)atol(a) << 20, i; uint64_t x = 88172645463325252ULL, *p = malloc(n);
  if (!p) return 1;
  for (i = 0; i < n / 8; i++) { x ^= x << 13; x ^= x >> 7; x ^= x << 17; p[i] = x; }
  for (;;) pause();
}
RSC
cc -o $T/rsjob $T/rsjob.c || bad "the job stand-in did not compile"
# rs_tag <tag>: the pid of the process whose last argument is the tag. rs_job <seat> <MB> <tag> [program]: a job in
# the seat, typed into its stand-in claude, which runs it as the Bash tool runs a command.
# Every tag ends with .<this run's id>, the name of the run's own folder, so a job left by another run never matches.
# rs_reap stops every process of this run's tags: a job outlives its seat's stand-in when the team goes down.
rs_id=$(cd $T/.. && basename "$PWD")
# The job is the one tagged process of this user's, not a zombie and not a shell, that is no other tagged
# process's parent. On CI's macOS 26 an earlier rs_tag read a pid one below the job's (#885): its own awk, whose
# argv held the tag, run before the job had started. rs_tags lists every tagged process, for a failure.
# The tag reaches awk through its environment: macOS's awk rewrites `-v t=<tag>` in its own argv, and ps then shows
# that awk with the tag as its last word, a tagged process.
# rs_tag fails when it finds none, so that rs_wait waits for the job: on a slow host (CI's macOS) the job starts
# well after it is typed into the seat, and a case that read the pid at once read none (#885).
rs_tag() { ps -ax -o pid=,ppid=,uid=,stat=,args= | RS_T="$1" RS_U="$(id -u)" awk '$NF == ENVIRON["RS_T"] && $3 == ENVIRON["RS_U"] && $4 !~ /^Z/ && $5 !~ /(^|\/)(ba|z|da)?sh$/ { c[$1] = 1; pp[$1] = $2 }
  END { for (p in pp) if (pp[p] in c) delete c[pp[p]]; for (p in c) { print p; exit 0 } exit 1 }'; }
rs_tags() { echo "processes tagged $1 (pid ppid uid stat args):"; ps -ax -o pid=,ppid=,uid=,stat=,args= | RS_T="$1" awk '$NF == ENVIRON["RS_T"]' | cut -c1-200; }
rs_reap() { ps -ax -o pid=,args= | awk -v s=".$rs_id" '{ t = $NF; if (length(t) > length(s) && substr(t, length(t) - length(s) + 1) == s) print $1 }' | while read -r p; do kill "$p" 2>/dev/null; done; }
rs_job() { tmux -S "$RSS" send-keys -t "=rs-$1:" -l "!exec '${4:-$T/rsjob}' $2 secret-cmd-423 '[from owner] cmdline' $3"; tmux -S "$RSS" send-keys -t "=rs-$1:" Enter; }
rs_waitl() { local i=0; while [ $i -lt 120 ]; do "$@" && return 0; sleep 0.25; i=$((i + 1)); done; return 1; }
# The team again, with limits a stand-in job reaches: oa's job limit 128M (its seat 1G), ob's seat 128M (its job
# limit 1G), every second. The team's limit is set, 1G, far above what these cases take: left out, it is the auto
# share (RAM minus the host's reserve, over the teams counted), which on CI's macOS came to 117 MB, and the
# watcher, which enforces the team's limit, stopped the 112 MB jobs these cases only look for notices of.
sed -e 's#prompt_text: "oa" }#prompt_text: "oa", limits: { memory: 1G, job: { memory: 128M } } }#' \
    -e 's#prompt_text: "ob" }#prompt_text: "ob", limits: { memory: 128M, job: { memory: 1G } } }#' $T/rs.yaml > $T/rs2.yaml
printf 'limits:\n  watch: { interval: 1s }\n  team: { memory: 1G }\n' >> $T/rs2.yaml
# Written over the same file: the state folder records it as its team file, and takes another for a throwaway's.
cp $T/rs2.yaml $T/rs.yaml
: > $T/rs/resources.log
owr $T/rs $S -c $T/rs.yaml up --no-view
rs_wait rs_wpid >/dev/null
rs_waitl grep -qF "	oa	-	-	-	limits: seat 1.0 GB, job 128 MB" $T/rs/resources.log \
  && grep -qF "	ob	-	-	-	limits: seat 128 MB, job 1.0 GB" $T/rs/resources.log \
  && ok "the memory watcher logs each seat's limits in force when it starts" || { bad "the watcher's limits lines"; ow_show; cat $T/rs/resources.log; }
# A server it cannot read, for as long as it lasts, is logged once, not at each interval (tl on #885): a watcher
# of its own, given the team's tmux server's pid (so its tmux is found) and a socket where no server runs.
rs_spid=$(tmux -S "$RSS" display-message -p '#{pid}' 2>/dev/null); mkdir -p $T/rsns
TEAM_WATCH_STATE=$T/rsns TEAM_WATCH_INTERVAL=1 TEAM_WATCH_LIMITS=oa:1:1 TMUX="$T/rsns/no-server,$rs_spid,0" TEAM_STATE_REAL=$T/rsns TEAM_GITHUB=local/rsns \
  TEAM_SCRIPT=/nonexistent TEAM_CONFIG=/nonexistent ruby --disable-gems "$rs_rb" watch 2>$T/rsns/err & rs_nsp=$!
rs_wait grep -qsF "could not be read" $T/rsns/resources.log; sleep 3.5
kill $rs_nsp 2>/dev/null; wait $rs_nsp 2>/dev/null
[ -n "$rs_spid" ] && [ "$(grep -cF "the team's tmux server could not be read" $T/rsns/resources.log)" = 1 ] \
  && ok "a tmux server the watcher cannot read is logged once while it lasts" \
  || { bad "an unreadable server was logged $(grep -cF "could not be read" $T/rsns/resources.log 2>/dev/null) times (server pid '$rs_spid')"; cat $T/rsns/resources.log $T/rsns/err 2>/dev/null | tail -4; }

# say takes the label fabrikito only from the watch session's own pane (tl's ruling 1); fabrikito is no recipient.
owr $T/rs env TEAM_ROLE=fabrikito $S -c $T/rs.yaml say oa from-test-shell-423; rs_r1=$rc; rs_o1=$out
tmux -S "$RSS" new-session -d -s rsx "env TEAM_ROLE=fabrikito TEAM_STATE_DIR=$T/rs $S -c $T/rs.yaml say oa from-rsx-423 > $T/rsx.out 2>&1; echo rc=\$? >> $T/rsx.out"
tmux -S "$RSS" send-keys -t '=rs-ob:' -l "!env TEAM_ROLE=fabrikito TEAM_STATE_DIR=$T/rs $S -c $T/rs.yaml say oa from-ob-bash-423 > $T/rsb.out 2>&1; echo rc=\$? >> $T/rsb.out"; tmux -S "$RSS" send-keys -t '=rs-ob:' Enter
owr $T/rs env TEAM_ROLE=oa $S -c $T/rs.yaml say fabrikito to-fabrikito-423; rs_r4=$rc
rs_wait grep -q '^rc=' $T/rsx.out; rs_wait grep -q '^rc=' $T/rsb.out
[ $rs_r1 != 0 ] && echo "$rs_o1" | grep -qF "TEAM_ROLE 'fabrikito' is the memory watcher's" \
  && grep -qF "TEAM_ROLE 'fabrikito' is the memory watcher's" $T/rsx.out && ! grep -qx 'rc=0' $T/rsx.out \
  && grep -qF "TEAM_ROLE 'fabrikito' is the memory watcher's" $T/rsb.out && ! grep -qx 'rc=0' $T/rsb.out && [ $rs_r4 != 0 ] \
  && ! tmux -S "$RSS" capture-pane -p -S -300 -t '=rs-oa:' | grep -q -e from-test-shell-423 -e from-rsx-423 -e from-ob-bash-423 \
  && ok "say refuses the label fabrikito from a shell, from another pane and from a seat's command, and refuses fabrikito as a recipient" \
  || { bad "say and the label fabrikito (shell $rs_r1, recipient $rs_r4)"; echo "$rs_o1" | tail -2; cat $T/rsx.out $T/rsb.out; grep -F 423 $T/rs/messages.log | tail -4; }
# A window opened in the watch session, which becomes its current one (tl on #885): the watcher's pane is still
# the session's first, read over every window. status names the watcher's pid, say refuses the label from that
# window, and the watcher's notices, in the cases below, which the window stays for, are delivered.
rs_wp=$(rs_wpid)
tmux -S "$RSS" new-window -t '=rs-watch:' "env TEAM_ROLE=fabrikito TEAM_STATE_DIR=$T/rs $S -c $T/rs.yaml say oa from-watch-window-423 > $T/rsw.out 2>&1; echo rc=\$? >> $T/rsw.out; sleep 600"
rs_wait grep -qs '^rc=' $T/rsw.out
owr $T/rs $S -c $T/rs.yaml status
[ -n "$rs_wp" ] && echo "$out" | grep -qF "memory watcher: running, pid $rs_wp (" && grep -qF "TEAM_ROLE 'fabrikito' is the memory watcher's" $T/rsw.out && ! grep -qx 'rc=0' $T/rsw.out \
  && [ "$(tmux -S "$RSS" display-message -p -t '=rs-watch:' '#{window_index}')" != "$(tmux -S "$RSS" list-windows -t '=rs-watch:' -F '#{window_index}' | head -1)" ] \
  && ok "a window opened in the watch session neither stands for the watcher in status nor passes say's label check" \
  || { bad "a second window in the watch session (watcher pid '$rs_wp')"; echo "$out" | grep -F "memory watcher"; cat $T/rsw.out; }

# A job past 80% of its limit: one notice to its seat, through say as [from fabrikito], naming its pid and its
# executable's name; and the seat's own limit, far off, gives none. A process of the same user outside the team, as
# large, gives none either.
$T/rsjob 112 rs-outside-423.$rs_id & rs_out=$!
rs_job oa 112 rs-a-423.$rs_id
rs_wait rs_tag rs-a-423.$rs_id >/dev/null; rs_a=$(rs_tag rs-a-423.$rs_id)
rs_waitl grep -qF "	oa	$rs_a	rsjob	" $T/rs/resources.log
grep "	oa	$rs_a	rsjob	" $T/rs/resources.log | grep -qF "notice: job past 80% of its limit (128 MB)" \
  && grep -F "your job pid $rs_a (rsjob) uses" $T/rs/messages.log | grep -qF fabrikito \
  && ! grep -F "seat past" $T/rs/resources.log | grep -qF "	oa	" && ! grep -qF "	$rs_out	" $T/rs/resources.log \
  && ok "a job past 80% of its limit makes one notice to its seat, from fabrikito, naming its pid and name; a process outside the team makes none" \
  || { bad "the job notice (job pid '$rs_a', outside $rs_out)"; cat $T/rs/resources.log; grep -F fabrikito $T/rs/messages.log | tail -3; rs_tags rs-a-423.$rs_id; }
sleep 3
[ "$(grep -c "	oa	$rs_a	rsjob	.*notice: job past" $T/rs/resources.log)" = 1 ] && ok "the job's notice is given once" || bad "the job's notice was given $(grep -c "	oa	$rs_a	rsjob	.*notice: job past" $T/rs/resources.log) times"
# The footprint the watcher samples is within 10% of the system's own measure: footprint(1) on macOS, VmRSS plus
# VmSwap on Linux.
rs_fp=$(ruby $rs_rb footprint "$rs_a")
if [ "$(ruby $SRC/lib/platform.rb os)" = macos ]; then
  rs_ref=$(footprint -p "$rs_a" 2>/dev/null | grep -o 'Footprint: [0-9.]* [KMG]B' | awk '{ m = $3 == "GB" ? 1073741824 : $3 == "MB" ? 1048576 : 1024; printf "%d", $2 * m }')
else
  rs_ref=$(awk '/^VmRSS:|^VmSwap:/ { s += $2 } END { printf "%d", s * 1024 }' /proc/$rs_a/status 2>/dev/null) # portable-ok: the Linux reference the case compares the layer's read with
fi
[ -n "$rs_ref" ] && [ "$rs_ref" -gt 0 ] && awk -v a="$rs_fp" -v b="$rs_ref" 'BEGIN { d = a - b; if (d < 0) d = -d; exit !(a > 0 && d <= b / 10) }' \
  && ok "the sampled footprint of a job is within 10% of the system's own measure" || bad "the sampled footprint $rs_fp against $rs_ref"
kill "$rs_a" "$rs_out" 2>/dev/null; wait "$rs_out" 2>/dev/null

# A seat past 80% of its limit: one notice to the seat, and none for its job, which is far under its own limit.
rs_job ob 112 rs-b-423.$rs_id
rs_wait rs_tag rs-b-423.$rs_id >/dev/null; rs_b=$(rs_tag rs-b-423.$rs_id)
rs_obn() { grep -F "	ob	-	-	" $T/rs/resources.log | grep -qF "notice: seat past 80% of its limit (128 MB)"; }
rs_waitl rs_obn
rs_obn && ! grep -qF "	ob	$rs_b	" $T/rs/resources.log \
  && grep -F "your seat uses" $T/rs/messages.log | grep -qF fabrikito \
  && ok "a seat past 80% of its limit makes one notice to the seat, and its job under its own limit none" || { bad "the seat notice (job pid '$rs_b')"; date +%H:%M:%S; cat $T/rs/resources.log; grep -F -e fabrikito -e ob $T/rs/messages.log | tail -4
       tmux -S "$RSS" capture-pane -p -t '=rs-ob:' | grep . | tail -4; ps -o pid=,ppid=,stat=,args= -p "${rs_b:-1}"
       rs_obp=$(tmux -S "$RSS" list-panes -t '=rs-ob:' -F '#{pane_pid}' 2>/dev/null | head -1); echo "ob's pane pid $rs_obp, its tree:"
       ps -ax -o pid=,ppid=,args= | awk -v r="${rs_obp:-0}" '{ pp[$1] = $2; line[$1] = $0 } END { for (p in pp) { q = p; while (q in pp && q != r && q > 1) q = pp[q]; if (q == r) print substr(line[p], 1, 140) } }'
       ruby $rs_rb footprint "${rs_b:-1}"; sleep 10; echo "10 s later:"; tail -3 $T/rs/resources.log; }
kill "$rs_b" 2>/dev/null
# A notice say does not deliver is tried again ten minutes later, not at each interval: say logs each send it
# refuses in messages.log (tl on #885). ob's box holds text, typed and not submitted, so say refuses; the job takes
# its memory 3 s after it starts, once ob is back under its limit, so the seat's notice is armed again. In 5 s more,
# at 1 s intervals, one try.
tmux -S "$RSS" send-keys -t '=rs-ob:' -l "!exec sh -c 'sleep 3; exec $T/rsjob 112 rs-r-423.$rs_id'"; tmux -S "$RSS" send-keys -t '=rs-ob:' Enter
tmux -S "$RSS" send-keys -t '=rs-ob:' -l "draft-423"
rs_obr() { grep -F "	ob	-	-	" $T/rs/resources.log | grep -qF "notice not delivered"; }
if rs_waitl rs_obr; then
  sleep 5
  rs_rt1=$(grep -F "	ob	-	-	" $T/rs/resources.log | grep -cF "notice not delivered")
  rs_rt2=$(grep -F "your seat uses" $T/rs/messages.log | grep -cF "	ob	NOT-DELIVERED	")
  [ "$rs_rt1" = 1 ] && [ "$rs_rt2" = 1 ] && grep -F "	ob	-	-	" $T/rs/resources.log | grep -qF "notice not delivered, tried again in 10 minutes: seat past 80%" \
    && ok "a notice say does not deliver is tried again ten minutes later, not at each interval" \
    || { bad "a refused notice was tried $rs_rt1 times in resources.log, $rs_rt2 in messages.log"; grep -F "	ob	" $T/rs/resources.log | tail -4; }
else
  bad "no refused notice for ob, whose box holds text"; tail -4 $T/rs/resources.log; tmux -S "$RSS" capture-pane -p -t '=rs-ob:' | grep . | tail -3; rs_tags rs-r-423.$rs_id
fi
tmux -S "$RSS" send-keys -t '=rs-ob:' C-u
rs_r=$(rs_tag rs-r-423.$rs_id) && kill "$rs_r" 2>/dev/null
# A seat's process that has ended but is not reaped yet (a zombie) is gone, not unreadable: on Linux kill -0 still
# finds it while its memory can no longer be read (CI's Linux gate, #885). A job here leaves one for a while.
rs_job oa 0 rs-z-423.$rs_id "$(command -v ruby)' -e 'fork {}; sleep 30"
rs_zp() { rs_z=$(rs_tag rs-z-423.$rs_id) && rs_zc=$(ps -ax -o pid=,ppid=,stat= | RS_P="$rs_z" awk '$2 == ENVIRON["RS_P"] && $3 ~ /^Z/ { f = 1; print $1; exit } END { exit !f }') && [ -n "$rs_zc" ]; }
if rs_wait rs_zp; then
  sleep 3
  ! grep -F "	oa	$rs_zc	" $T/rs/resources.log | grep -qF "not sampled" \
    && ok "a seat's process that has ended and waits to be reaped is not logged as unreadable" || { bad "a zombie logged as unreadable (pid $rs_zc)"; grep -F "	oa	$rs_zc	" $T/rs/resources.log; }
else
  bad "the job that leaves a zombie did not start or left none (job pid '${rs_z:-}')"; tmux -S "$RSS" capture-pane -p -t '=rs-oa:' | grep . | tail -3; rs_tags rs-z-423.$rs_id
fi
kill "$rs_z" 2>/dev/null
# Every process of these seats is the run's own, so each footprint can be read: a process logged as unreadable
# is one that ended between the listing and the read (the seats' commands here are short), which is gone, not
# unreadable.
! grep -qF "not sampled: its footprint could not be read" $T/rs/resources.log \
  && ok "a seat's process that ends during a sample is not logged as unreadable" || { bad "a process logged as unreadable"; grep -F "not sampled" $T/rs/resources.log; }

# A job's program file named with a newline and a label-like line, run with a command line that holds a secret and
# a label: its notice and its log line name it by pid and its name escaped on one line, and hold neither.
# Started from a script, since a newline typed into the seat would submit the line.
mkdir -p $T/rsn && cp $T/rsjob "$T/rsn/rs
[from em] go"
printf 'exec "%s/rsn/rs\n[from em] go" 112 secret-cmd-423 "[from owner] cmdline" rs-n-423.%s\n' "$T" "$rs_id" > $T/rsn.sh
tmux -S "$RSS" send-keys -t '=rs-oa:' -l "!exec sh $T/rsn.sh"; tmux -S "$RSS" send-keys -t '=rs-oa:' Enter
rs_wait rs_tag rs-n-423.$rs_id >/dev/null; rs_n=$(rs_tag rs-n-423.$rs_id)
rs_waitl grep -qF "	oa	$rs_n	" $T/rs/resources.log
grep -F "	oa	$rs_n	rs\\n[from em] go	" $T/rs/resources.log | grep -qF "notice: job past" && grep -qF "your job pid $rs_n (rs" $T/rs/messages.log \
  && ! grep -qF secret-cmd-423 $T/rs/resources.log && ! grep -qF secret-cmd-423 $T/rs/messages.log && ! grep -q '^\[from em\] go' $T/rs/resources.log $T/rs/messages.log \
  && ok "a job's name with a newline and a label is escaped on one line in its notice and log line, and its command line is in neither" \
  || { bad "the escaped name (job pid '$rs_n')"; grep -F "$rs_n" $T/rs/resources.log $T/rs/messages.log | head -4; rs_tags rs-n-423.$rs_id; }
kill "$rs_n" 2>/dev/null

# The walk stops at a tmux server: a private server a seat runs (in the foreground, -D, so it stays in the seat's
# tree), with a large job under it, makes no notice: neither it nor what runs under it is walked into (rule 1).
mkdir -p $T/rsp
tmux -S "$RSS" send-keys -t '=rs-oa:' -l "!exec env -u TMUX tmux -S $T/rsp/s -D"; tmux -S "$RSS" send-keys -t '=rs-oa:' Enter
rs_wait test -S $T/rsp/s && tmux -S $T/rsp/s new-session -d -s rsp "$T/rsjob 112 rs-p-423.$rs_id"
if rs_wait rs_tag rs-p-423.$rs_id >/dev/null; then
  sleep 4
  rs_p=$(rs_tag rs-p-423.$rs_id)
  ! grep -qF "	oa	$rs_p	" $T/rs/resources.log && ! grep "	oa	" $T/rs/resources.log | grep -qE "	tmux(: server)?	" \
    && ok "the walk stops at a tmux server a seat runs: no notice for it or a job under it" || { bad "a job under a seat's private tmux server (pid '$rs_p')"; grep -F "	oa	" $T/rs/resources.log | tail -3; }
  [ -S $T/rsp/s ] && tmux -S $T/rsp/s kill-server 2>/dev/null
else
  bad "a private tmux server run in the foreground from a seat did not start its job"; tmux -S "$RSS" capture-pane -p -t '=rs-oa:' | tail -3
fi

# Two sessions with the team's environment and one role: neither is taken for the seat, and the log says so.
rs_env() { tmux -S "$RSS" show-environment -t '=rs-oa:' "$1" 2>/dev/null; }
tmux -S "$RSS" new-session -d -s rsdup -e "$(rs_env TEAM_ROLE)" -e "$(rs_env TEAM_STATE_REAL)" -e "$(rs_env TEAM_STATE_HEX)" -e "$(rs_env TEAM_GITHUB)" "sleep 60"
rs_waitl grep -qF "	oa	-	-	-	not sampled: two sessions of this team claim the seat" $T/rs/resources.log \
  && ok "a seat that two sessions of the team claim is not sampled, and the log says so" || { bad "two sessions with one role"; tail -3 $T/rs/resources.log; }
tmux -S "$RSS" kill-session -t '=rsdup:' 2>/dev/null
owr $T/rs $S -c $T/rs.yaml down --yes
rs_reap

echo "--- the memory watcher stops a job past its limit (#423)"
# The team again with a third seat, em, the EM the watcher tells of every stop, and limits for these cases: oa's
# job limit 128M (seat 1G), ob's seat 256M (job 1G), em's seat and job 1G, the team 730M. Seats oa and ob run
# their claude under rsc/rsgrow, which the wrapper execs in the seat's chain (so it is protected, as the wrapper
# is): it runs the seat's stand-in claude as its child, and a second child in the same process group, claude's (as
# Claude Code's MCP servers are), that waits for <prefix>-mcp, a script it then execs. The stand-in claude cannot
# start a child in its own group (it starts each ! command in a session of its own, as the Bash tool does), so this
# second child is a child of the process above claude, in claude's group: a job, as an MCP server is. Once
# <prefix>-grow names a number of MB, rsgrow takes that much itself, in all, and more each time the number there
# grows (60, then 300), so the seat's protected processes take a part of its limit, then alone pass it. It reaps that second child as Claude Code reaps an MCP server: a zombie still answers kill -0. Host memory is never pressed: no process here takes more than 300 MB.
cat > $T/rsgrow.c <<'RSGW'
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>
static void fill(size_t mb) {
  size_t n = mb << 20, i; uint64_t x = 88172645463325252ULL, *p = malloc(n);
  if (!p) return;
  for (i = 0; i < n / 8; i++) { x ^= x << 13; x ^= x >> 7; x ^= x << 17; p[i] = x; }
}
int main(int c, char **v) {
  if (c < 3) return 2;
  char g[4096], m[4096]; snprintf(g, sizeof g, "%s-grow", v[1]); snprintf(m, sizeof m, "%s-mcp", v[1]);
  pid_t a = fork();
  if (a == 0) { execv(v[2], v + 2); _exit(127); }
  pid_t b = fork();
  if (b == 0) { for (;;) { if (access(m, R_OK) == 0) { execl("/bin/sh", "sh", m, (char *)0); _exit(127); } usleep(250000); } }
  long grown = 0; int st;
  for (;;) {
    if (access(g, R_OK) == 0) {
      FILE *f = fopen(g, "r"); long mb = 0;
      if (f) { if (fscanf(f, "%ld", &mb) != 1) mb = 0; fclose(f); }
      if (mb > grown) { fill((size_t)(mb - grown)); grown = mb; }
    }
    if (b > 0 && waitpid(b, &st, WNOHANG) == b) b = 0;
    if (waitpid(a, &st, WNOHANG) == a) { if (b > 0) kill(b, SIGTERM); return 0; }
    usleep(250000);
  }
}
RSGW
mkdir -p $T/rsc && cc -o $T/rsc/rsgrow $T/rsgrow.c || bad "the stand-in rsc/rsgrow did not compile"
sed -e 's#prompt_text: "ob", limits: { memory: 128M, job: { memory: 1G } } }#prompt_text: "ob", limits: { memory: 256M, job: { memory: 1G } } }#' \
    -e '/^  team: { memory: 1G }$/d' $T/rs2.yaml > $T/rs3.yaml
rs_em=$(sed -n 's#^  oa: \(.*\)title: OA\(.*\)prompt_text: "oa", limits: { memory: 1G, job: { memory: 128M } } }#  em: \1title: EM\2prompt_text: "em", limits: { memory: 1G, job: { memory: 1G } } }#p' $T/rs3.yaml)
{ awk -v e="$rs_em" '{ print } /^  oa: / { print e }' $T/rs3.yaml; printf '  team: { memory: 730M }\n'; } > $T/rs.yaml
grep -q '^  em: ' $T/rs.yaml && tail -3 $T/rs.yaml | grep -qx '  team: { memory: 730M }' || { bad "the team file with em and a team limit"; cat $T/rs.yaml; }
: > $T/rs/resources.log; : > $T/rs-cl-on
owr $T/rs $S -c $T/rs.yaml up --no-view
rs_wait rs_wpid >/dev/null
rs_spid=$(tmux -S "$RSS" display-message -p '#{pid}' 2>/dev/null)
rs_waitl grep -qF "	em	-	-	-	limits: seat 1.0 GB, job 1.0 GB" $T/rs/resources.log || { bad "the team with em did not start its watcher with em's limits"; grep -F limits $T/rs/resources.log; cat $T/rs.yaml; }
# rs_cpid <seat>: the seat's rsc/rsgrow; rs_kpid <seat>: its stand-in claude, rsgrow's child; rs_lpid <seat>: its
# pane's process.
rs_lpid() { tmux -S "$RSS" list-panes -t "=rs-$1:" -F '#{pane_pid}' 2>/dev/null | head -1; }
# The words reach awk through its environment, as rs_tag's tag does: macOS's awk shows `-v w=<words>` in its own
# argv, so ps listed that awk as a match, and its pid came first whenever it was the lower one.
rs_cpid() { ps -ax -o pid=,args= | RS_W="$T/rsc/rsgrow $T/rs-cl-$1 " awk 'index($0, ENVIRON["RS_W"]) { print $1; exit }'; }
# The seat runs the team's copy of claude, which up makes in its state folder (settings area), not $T/bin/claude:
# rs_kpid takes rsgrow's child whose command ends in /claude.
rs_kpid() { ps -ax -o pid=,ppid=,args= | awk -v p="$(rs_cpid "$1")" '$2 == p && $3 ~ /\/claude$/ { print $1; exit }'; }
# Both stand-in claudes, not only the command line: that shows first on the wrapper's shell, before it execs
# rsgrow and rsgrow starts claude.
rs_kboth() { [ -n "$(rs_kpid oa)" ] && [ -n "$(rs_kpid ob)" ]; }
rs_waitl rs_kboth || { bad "the seats' stand-in claudes under rsgrow did not start"; ps -ax -o pid=,ppid=,pgid=,args= | awk -v a="$(rs_cpid oa)" -v b="$(rs_cpid ob)" '$1 == a || $2 == a || $1 == b || $2 == b' | cut -c1-240; }
rs_ca=$(rs_cpid oa); rs_cb=$(rs_cpid ob); rs_la=$(rs_lpid oa); rs_ka=$(rs_kpid oa); rs_kb=$(rs_kpid ob)
# The kill guard (docs/design-resources.md section 9): this team's watcher runs in a guarded run (the e2e's
# TMUX_GUARD_DIR is in its server's environment), so its one signalling function refuses any pid outside the run,
# rooted at the team's tmux server.
[ -n "$rs_spid" ] && grep -qF "kill guard: on, rooted at the tmux server, pid $rs_spid" $T/rs/resources.log \
  && ok "the memory watcher of a guarded run has its kill guard on, rooted at its team's tmux server" || { bad "the kill guard's line (server pid '$rs_spid')"; grep -F "kill guard" $T/rs/resources.log; }

# A job past its limit is stopped, and nothing else is: TERM to its process group (a Bash-tool command has a group
# of its own, every member in the job). The seat is told and so is the EM, with its pid, name and size. Both
# stand-in claudes, em's own small job and a process of the same user outside the team all run on.
$T/rsjob 200 rs-so-423.$rs_id & rs_so=$!
rs_job em 16 rs-se-423.$rs_id
rs_wait rs_tag rs-se-423.$rs_id >/dev/null; rs_se=$(rs_tag rs-se-423.$rs_id)
rs_job oa w200 rs-s-423.$rs_id
rs_wait rs_tag rs-s-423.$rs_id >/dev/null; rs_s=$(rs_tag rs-s-423.$rs_id)
rs_sg() { [ -n "$rs_s" ] && ! kill -0 "$rs_s" 2>/dev/null; }
rs_waitl rs_sg
# The notices come after the stop, each through say, which takes seconds: the EM's is the last.
rs_waitl sh -c "grep -F 'seat oa'\''s job pid $rs_s (rsjob)' $T/rs/messages.log | grep -qF fabrikito"
rs_sl=$(grep -F "	oa	$rs_s	rsjob	" $T/rs/resources.log)
rs_sg && echo "$rs_sl" | grep -qF "stopped: job past its limit (128 MB): TERM to its process group" \
  && grep -F "your job pid $rs_s (rsjob)" $T/rs/messages.log | grep -F "	oa	" | grep -qF fabrikito \
  && grep -F "seat oa's job pid $rs_s (rsjob)" $T/rs/messages.log | grep -F "	em	" | grep -qF fabrikito \
  && kill -0 "$rs_so" 2>/dev/null && kill -0 "${rs_se:-1}" 2>/dev/null && kill -0 "${rs_ka:-1}" 2>/dev/null && kill -0 "${rs_kb:-1}" 2>/dev/null && kill -0 "${rs_ca:-1}" 2>/dev/null \
  && ok "a job past its limit is stopped by TERM to its group, its seat and the EM are told, and no other process is signalled" \
  || { bad "the stop of a job past its limit (job '$rs_s', outside $rs_so, em's job '$rs_se', claudes '$rs_ka' '$rs_kb', oa's rsgrow '$rs_ca')"; grep -F -e "	oa	" -e "	em	" $T/rs/resources.log | tail -5; grep -F fabrikito $T/rs/messages.log | tail -3; rs_tags rs-s-423.$rs_id; }
[ -n "$rs_sl" ] && grep -F "seat oa's job pid $rs_s (rsjob)" $T/rs/messages.log | grep -qF fabrikito && ! grep -F "secret-cmd-423" $T/rs/resources.log $T/rs/messages.log >/dev/null \
  && ok "a stop's notices and log line hold no part of the job's command line" || bad "a stop's notice or log line holds the job's command line, or there was no stop (log line '$rs_sl')"
kill "$rs_so" 2>/dev/null; wait "$rs_so" 2>/dev/null
# The same job back (the seat runs it again) is stopped again, but its seat and the EM are told once in ten
# minutes, with a count in the log.
rs_job oa w200 rs-s2-423.$rs_id
rs_wait rs_tag rs-s2-423.$rs_id >/dev/null; rs_s2=$(rs_tag rs-s2-423.$rs_id)
rs_waitl sh -c "! kill -0 '${rs_s2:-1}' 2>/dev/null"
sleep 1
[ -n "$rs_s2" ] && ! kill -0 "$rs_s2" 2>/dev/null && [ "$(grep -cF "your job pid" $T/rs/messages.log | tr -d ' ')" -ge 1 ] \
  && [ "$(grep -F "fabrikito" $T/rs/messages.log | grep -F "	oa	" | grep -cF "was stopped")" = 1 ] \
  && [ "$(grep -F "fabrikito" $T/rs/messages.log | grep -F "	em	" | grep -cF "was stopped")" = 1 ] \
  && grep -F "	oa	$rs_s2	rsjob	" $T/rs/resources.log | grep -qF "stopped 2 times in 10 minutes: no notice until 10 minutes after the last" \
  && ok "a job stopped and back again is stopped, and its seat and the EM are told once in ten minutes, with a count" \
  || { bad "a job stopped again (pid '$rs_s2')"; grep -F "	oa	" $T/rs/resources.log | tail -3; grep -F fabrikito $T/rs/messages.log | grep -F "was stopped"; }
# Two different jobs, each run under a shell as a Bash-tool command is, so both are rooted at sh (tl on #959): the
# second is told of though it comes within ten minutes of the first, and the first back again is counted, not told.
# The two programs are two builds of the same stand-in under two names. The root's name is read from the log, as
# the system names sh's executable (bash on macOS, where sh runs bash; dash or another on Linux).
cc -o $T/rsjob2 $T/rsjob.c || bad "the second job stand-in did not compile"
rs_shj() { rs_job oa w200 "$2" "sh' -c '$T/$1 \"\$@\"; :' 'sh"; rs_wait rs_tag "$2" >/dev/null; rs_shp=$(rs_tag "$2"); rs_shr=$(ps -o ppid= -p "${rs_shp:-1}" 2>/dev/null | tr -d ' ')
  rs_waitl sh -c "! kill -0 '${rs_shp:-1}' 2>/dev/null"; rs_waitl grep -qF "	oa	${rs_shr:-x}	" $T/rs/resources.log; sleep 1
  rs_shn=$(awk -F "	" -v r="${rs_shr:-x}" '$2 == "oa" && $3 == r { print $4; exit }' $T/rs/resources.log); }
rs_shj rsjob rs-n1-423.$rs_id; rs_n1=$rs_shr
rs_waitl sh -c "grep -F 'seat oa'\''s job pid ${rs_n1:-x} ($rs_shn)' $T/rs/messages.log | grep -qF fabrikito"
rs_shj rsjob2 rs-n2-423.$rs_id; rs_n2=$rs_shr
rs_waitl sh -c "grep -F 'seat oa'\''s job pid ${rs_n2:-x} ($rs_shn)' $T/rs/messages.log | grep -qF fabrikito"
rs_shj rsjob rs-n3-423.$rs_id; rs_n3=$rs_shr
[ -n "$rs_n1" ] && [ -n "$rs_n2" ] && [ -n "$rs_n3" ] && [ -n "$rs_shn" ] \
  && grep -F "your job pid $rs_n1 ($rs_shn)" $T/rs/messages.log | grep -F "	oa	" | grep -qF fabrikito \
  && grep -F "your job pid $rs_n2 ($rs_shn)" $T/rs/messages.log | grep -F "	oa	" | grep -qF fabrikito \
  && grep -F "seat oa's job pid $rs_n2 ($rs_shn)" $T/rs/messages.log | grep -F "	em	" | grep -qF fabrikito \
  && ! grep -qF "job pid $rs_n3 ($rs_shn)" $T/rs/messages.log \
  && grep -F "	oa	$rs_n3	$rs_shn	" $T/rs/resources.log | grep -qF "stopped 2 times in 10 minutes" \
  && ok "two different jobs rooted at a shell, stopped within ten minutes, are each told of, and the first back again is counted" \
  || { bad "two jobs rooted at a shell (roots '$rs_n1' '$rs_n2' '$rs_n3')"; grep -F "	oa	" $T/rs/resources.log | tail -6; grep -F fabrikito $T/rs/messages.log | grep -F "($rs_shn)"; }
# Two jobs of one program at once (qa2 on #959): the same key, but the second is stopped while the first, which
# ignores TERM, is still there, so it is another job and its seat is told of it too. A stop's notices are sent as
# it is made, a few seconds each, so the case waits for all four before it reads them.
rs_job oa 200 rs-c1-423.$rs_id "sh' -c 'trap \"\" TERM; exec $T/rsjob2 \"\$@\"' 'sh"
rs_job oa 200 rs-c2-423.$rs_id "sh' -c 'exec $T/rsjob2 \"\$@\"' 'sh"
rs_wait rs_tag rs-c1-423.$rs_id >/dev/null; rs_c1=$(rs_tag rs-c1-423.$rs_id)
rs_wait rs_tag rs-c2-423.$rs_id >/dev/null; rs_c2=$(rs_tag rs-c2-423.$rs_id)
rs_waitl sh -c "! kill -0 '${rs_c2:-1}' 2>/dev/null"
for rs_c in "${rs_c1:-x}" "${rs_c2:-x}"; do
  rs_waitl sh -c "grep -F 'seat oa'\''s job pid $rs_c (rsjob2)' $T/rs/messages.log | grep -qF fabrikito"
done
[ -n "$rs_c1" ] && [ -n "$rs_c2" ] \
  && grep -F "your job pid $rs_c1 (rsjob2)" $T/rs/messages.log | grep -F "	oa	" | grep -qF fabrikito \
  && grep -F "your job pid $rs_c2 (rsjob2)" $T/rs/messages.log | grep -F "	oa	" | grep -qF fabrikito \
  && grep -F "seat oa's job pid $rs_c1 (rsjob2)" $T/rs/messages.log | grep -F "	em	" | grep -qF fabrikito \
  && grep -F "seat oa's job pid $rs_c2 (rsjob2)" $T/rs/messages.log | grep -F "	em	" | grep -qF fabrikito \
  && ! grep -F -e "	oa	$rs_c1	rsjob2	" -e "	oa	$rs_c2	rsjob2	" $T/rs/resources.log | grep -qF "times in 10 minutes" \
  && ok "two jobs of one program stopped at once are two jobs: the seat and the EM are told of each" \
  || { bad "two jobs of one program at once (pids '$rs_c1' '$rs_c2')"; grep -F "	oa	" $T/rs/resources.log | tail -6; grep -F fabrikito $T/rs/messages.log | grep -F "(rsjob2)"; }
rs_waitl sh -c "! kill -0 '${rs_c1:-1}' 2>/dev/null"; kill -9 "${rs_c1:-}" 2>/dev/null
# Each half of that rule by itself (tl's optional 5 on #959): in the case above both hold, so it passes with either
# removed. Each case below uses a program of its own, so no earlier stop's ten minutes count.
# First: a job that was there beside the one stopped, and is stopped only once that one has ended. B is there, small,
# when A is stopped: it waits for a file, then execs the program, keeping its pid and start time. A dies of its TERM
# at once. The file comes only after A's notices, so at B's stop A is gone, and only the record of the jobs beside A
# says B is another job.
cc -o $T/rsjob3 $T/rsjob.c && cc -o $T/rsjob4 $T/rsjob.c || bad "the third and fourth job stand-ins did not compile"
# Neither pid is read from a process that may already be gone: a job past its limit that dies of its TERM can be
# stopped before a look at ps finds it. B's pid is read while it is still the shell that waits, which its exec keeps;
# A's from the watcher's line for its stop, the first of this program's.
# rs_any <tag>: the pid of a process of this user's with the tag as its last word, a shell included (rs_tag skips
# one); it fails when there is none.
rs_any() { ps -ax -o pid=,uid=,args= | RS_T="$1" RS_U="$(id -u)" awk '$NF == ENVIRON["RS_T"] && $2 == ENVIRON["RS_U"] { print $1; f = 1; exit } END { exit !f }'; }
# rs_stop1 <program> [<pid>]: the pid in oa's first stop line for that program, a line for that pid skipped.
rs_stop1() { awk -F "	" -v p="$1" -v n="${2:-x}" '$2 == "oa" && $4 == p && $3 != n && index($0, "stopped: job past its limit") { print $3; f = 1; exit } END { exit !f }' $T/rs/resources.log; }
rs_job oa 200 rs-w2-423.$rs_id "sh' -c 'while [ ! -e $T/rs-wgo ]; do sleep 0.2; done; exec $T/rsjob3 \"\$@\"' 'sh"
rs_waitl rs_any rs-w2-423.$rs_id >/dev/null; rs_w2=$(rs_any rs-w2-423.$rs_id)
rs_job oa 200 rs-w1-423.$rs_id "$T/rsjob3"
rs_waitl rs_stop1 rsjob3 >/dev/null; rs_w1=$(rs_stop1 rsjob3)
rs_waitl sh -c "! kill -0 '${rs_w1:-1}' 2>/dev/null"
rs_waitl sh -c "grep -F 'seat oa'\''s job pid ${rs_w1:-x} (rsjob3)' $T/rs/messages.log | grep -qF fabrikito"
: > $T/rs-wgo
rs_waitl sh -c "! kill -0 '${rs_w2:-1}' 2>/dev/null"
rs_waitl sh -c "grep -F 'seat oa'\''s job pid ${rs_w2:-x} (rsjob3)' $T/rs/messages.log | grep -qF fabrikito"
[ -n "$rs_w1" ] && [ -n "$rs_w2" ] && [ "$rs_w1" != "$rs_w2" ] \
  && grep -F "your job pid $rs_w2 (rsjob3)" $T/rs/messages.log | grep -F "	oa	" | grep -qF fabrikito \
  && grep -F "seat oa's job pid $rs_w2 (rsjob3)" $T/rs/messages.log | grep -F "	em	" | grep -qF fabrikito \
  && ! grep -F "	oa	$rs_w2	rsjob3	" $T/rs/resources.log | grep -qF "times in 10 minutes" \
  && ok "a job that was there beside the one stopped before, stopped once that one has ended, is another job: the seat and the EM are told" \
  || { bad "a job beside the one stopped before (pids '$rs_w1' '$rs_w2')"; grep -F "	oa	" $T/rs/resources.log | tail -6; grep -F fabrikito $T/rs/messages.log | grep -F "(rsjob3)"; }
kill "${rs_w2:-}" 2>/dev/null
# Second: a job that was not there at the stop before, stopped while the one stopped then is still there. A ignores
# TERM, so it waits for its KILL, ten seconds or more after its TERM. B starts only once A's stop is logged, after
# the sample that recorded the jobs beside A, and it passes its limit at once: it is stopped at a sample before A's
# KILL or at the one that sends it, whose snapshot still holds A. Only A being there says B is another job.
rs_job oa 200 rs-v1-423.$rs_id "sh' -c 'trap \"\" TERM; exec $T/rsjob4 \"\$@\"' 'sh"
rs_wait rs_tag rs-v1-423.$rs_id >/dev/null; rs_v1=$(rs_tag rs-v1-423.$rs_id)
rs_waitl sh -c "grep -F '	oa	${rs_v1:-x}	rsjob4	' $T/rs/resources.log | grep -qF 'stopped: job past its limit'"
rs_job oa 200 rs-v2-423.$rs_id "$T/rsjob4"
rs_waitl rs_stop1 rsjob4 "${rs_v1:-x}" >/dev/null; rs_v2=$(rs_stop1 rsjob4 "${rs_v1:-x}") # its stop line: it dies of its TERM, maybe before ps finds it
rs_waitl sh -c "! kill -0 '${rs_v2:-1}' 2>/dev/null"
for rs_c in "${rs_v1:-x}" "${rs_v2:-x}"; do
  rs_waitl sh -c "grep -F 'seat oa'\''s job pid $rs_c (rsjob4)' $T/rs/messages.log | grep -qF fabrikito"
done
[ -n "$rs_v1" ] && [ -n "$rs_v2" ] && [ "$rs_v1" != "$rs_v2" ] \
  && grep -F "your job pid $rs_v2 (rsjob4)" $T/rs/messages.log | grep -F "	oa	" | grep -qF fabrikito \
  && grep -F "seat oa's job pid $rs_v2 (rsjob4)" $T/rs/messages.log | grep -F "	em	" | grep -qF fabrikito \
  && ! grep -F "	oa	$rs_v2	rsjob4	" $T/rs/resources.log | grep -qF "times in 10 minutes" \
  && ok "a job stopped while the one stopped before is still there is another job: the seat and the EM are told" \
  || { bad "a job stopped while the one before is still there (pids '$rs_v1' '$rs_v2')"; grep -F "	oa	" $T/rs/resources.log | tail -6; grep -F fabrikito $T/rs/messages.log | grep -F "(rsjob4)"; }
rs_waitl sh -c "! kill -0 '${rs_v1:-1}' 2>/dev/null"; kill -9 "${rs_v1:-}" "${rs_v2:-}" 2>/dev/null
# A job that ignores TERM is stopped by KILL ten seconds later, through the same checks.
rs_job oa 200 rs-k-423.$rs_id "sh' -c 'trap \"\" TERM; exec $T/rsjob \"\$@\"' 'sh"
rs_wait rs_tag rs-k-423.$rs_id >/dev/null; rs_k=$(rs_tag rs-k-423.$rs_id)
rs_waitl grep -qF "	oa	${rs_k:-x}	rsjob	" $T/rs/resources.log; sleep 3
kill -0 "${rs_k:-1}" 2>/dev/null; rs_k3=$?
rs_wait sh -c "! kill -0 '${rs_k:-1}' 2>/dev/null"; rs_wait sh -c "! kill -0 '${rs_k:-1}' 2>/dev/null"
[ -n "$rs_k" ] && [ $rs_k3 = 0 ] && ! kill -0 "$rs_k" 2>/dev/null && grep -F "	oa	$rs_k	" $T/rs/resources.log | grep -qF "KILL" \
  && ok "a job that ignores TERM is still there three seconds later, and stopped by KILL ten seconds after TERM" \
  || { bad "a job that ignores TERM (pid '$rs_k', there at 3 s: $rs_k3)"; grep -F "	oa	" $T/rs/resources.log | tail -4; }
kill -9 "${rs_k:-}" 2>/dev/null # on a failure it would outlive the run: it ignores TERM
# Rule 2 of the kill guard: a process the watcher saw under the root counts as in the run after it detaches (tl on
# #959). Here a job started long after the watcher's first sample: a shell waiting on a child that ignores TERM. The
# TERM to the job's group ends the shell, launchd (or init) takes the child, and the KILL ten seconds later reaches
# it detached. The guard must know it from the samples, so it lets it through, and the seat's check refuses it,
# since it is no longer under oa's pane (memory D finds detached jobs). A guard that never recorded it would write
# a kill-guard line, which fails the whole run, and this case.
rs_job oa 200 rs-d-423.$rs_id "sh' -c '(trap \"\" TERM; exec $T/rsjob \"\$@\") & wait' 'sh"
rs_wait rs_tag rs-d-423.$rs_id >/dev/null; rs_d=$(rs_tag rs-d-423.$rs_id)
rs_dn() { grep -F "	oa	${rs_d:-x}	" $T/rs/resources.log | grep -qF -e "not signalled" -e "kill guard: refused" -e KILL; }
rs_waitl rs_dn; rs_waitl rs_dn
[ -n "$rs_d" ] && kill -0 "$rs_d" 2>/dev/null && grep -F "	oa	$rs_d	" $T/rs/resources.log | grep -qF "not signalled: it no longer belongs to the seat" \
  && ! grep -F "	oa	$rs_d	" $T/rs/resources.log | grep -qF "kill guard: refused" \
  && ok "the kill guard lets through a job it saw under the root, after the job detached, and the seat's check refuses it" \
  || { bad "a job that detached after its TERM (pid '$rs_d')"; grep -F "	oa	" $T/rs/resources.log | tail -4; ps -o pid=,ppid=,args= -p "${rs_d:-1}" | cut -c1-120; }
kill -9 "${rs_d:-}" 2>/dev/null

# A job in claude's process group (an MCP server, tl's ruling on #423): its group holds protected processes, so its
# own pids are signalled one by one, and the stand-in claude, the wrapper's process and the launch script run on.
# Its group is read while it waits to fill (w200): the pane's shell gives the launch script a group of its own, so
# the group to compare with is claude's, not the pane's.
printf 'exec %s/rsjob w200 rs-m-423.%s\n' "$T" "$rs_id" > $T/rs-cl-oa-mcp
rs_wait rs_tag rs-m-423.$rs_id >/dev/null; rs_m=$(rs_tag rs-m-423.$rs_id)
rs_mg=$(ps -o pgid= -p "${rs_m:-1}" 2>/dev/null | tr -d ' '); rs_kg=$(ps -o pgid= -p "${rs_ka:-1}" 2>/dev/null | tr -d ' ')
rs_waitl sh -c "! kill -0 '${rs_m:-1}' 2>/dev/null"
[ -n "$rs_m" ] && ! kill -0 "$rs_m" 2>/dev/null && [ -n "$rs_mg" ] && [ "$rs_mg" = "$rs_kg" ] \
  && grep -F "	oa	$rs_m	rsjob	" $T/rs/resources.log | grep -qF "stopped: job past its limit (128 MB): TERM to its 1 process" \
  && kill -0 "${rs_ka:-1}" 2>/dev/null && kill -0 "${rs_ca:-1}" 2>/dev/null && kill -0 "${rs_la:-1}" 2>/dev/null \
  && ok "a job in claude's process group is stopped by its own pid, and claude, the process above it and the pane's process run on" \
  || { bad "a job in claude's group (job '$rs_m' group '$rs_mg', claude '$rs_ka' group '$rs_kg', rsgrow '$rs_ca', pane '$rs_la')"; grep -F "	oa	" $T/rs/resources.log | tail -3; }

# Order (section 9): a seat past its limit loses its largest job; the smaller one survives.
rs_job ob 100 rs-o1-423.$rs_id
rs_wait rs_tag rs-o1-423.$rs_id >/dev/null; rs_o1=$(rs_tag rs-o1-423.$rs_id)
rs_job ob w200 rs-o2-423.$rs_id
rs_wait rs_tag rs-o2-423.$rs_id >/dev/null; rs_o2=$(rs_tag rs-o2-423.$rs_id)
rs_waitl sh -c "! kill -0 '${rs_o2:-1}' 2>/dev/null"; sleep 2
[ -n "$rs_o2" ] && ! kill -0 "$rs_o2" 2>/dev/null && kill -0 "${rs_o1:-1}" 2>/dev/null \
  && grep -F "	ob	$rs_o2	rsjob	" $T/rs/resources.log | grep -qF "stopped: the largest job of seat ob, past its limit (256 MB)" \
  && ok "a seat past its limit loses its largest job, and the smaller one survives" \
  || { bad "the order of stopping (larger '$rs_o2', smaller '$rs_o1')"; grep -F "	ob	" $T/rs/resources.log | tail -4; }
kill "$rs_o1" 2>/dev/null

# A seat's private tmux server (#423, section 4; tl's ruling 1 on #423, part 5): ob starts one, as a seat starts
# one for a test, and it carries ob's marker from the launch script. A 280 MB job runs under it. The server has
# launchd (or init) for its parent once it detaches, so the walk never reaches it: the watcher finds it by its
# marker and counts its whole subtree toward ob. That alone puts ob past its 256M limit, so ob and the EM are told
# to stop it with its own down or helper, and nothing of it, nor anything of ob, is signalled.
rs_ps=$T/rsps.sock
tmux -S "$RSS" send-keys -t '=rs-ob:' -l "!exec tmux -S $rs_ps -f /dev/null new-session -d -s rsp 'exec $T/rsjob w280 rs-p-423.$rs_id'"; tmux -S "$RSS" send-keys -t '=rs-ob:' Enter
rs_wait rs_tag rs-p-423.$rs_id >/dev/null; rs_p=$(rs_tag rs-p-423.$rs_id)
rs_psp=$(ps -o ppid= -p "${rs_p:-1}" 2>/dev/null | tr -d ' ')
# The server's name in the record is what ps gives: tmux on macOS, "tmux: server" on Linux, where tmux renames its
# server process. The watcher knows it by its executable, not by that name.
rs_psn() { grep -F "fabrikito" $T/rs/messages.log | grep -F "	em	" | grep -F "seat ob" | grep -qF "tmux server pid $rs_psp"; }
rs_waitl rs_psn; sleep 2
[ -n "$rs_p" ] && [ -n "$rs_psp" ] && [ "$rs_psp" != 1 ] && kill -0 "$rs_p" 2>/dev/null && kill -0 "$rs_psp" 2>/dev/null \
  && [ "$(ps -o ppid= -p "$rs_psp" | tr -d ' ')" != "$(rs_lpid ob)" ] \
  && grep -F "	ob	$rs_psp	tmux" $T/rs/resources.log | grep -qF "notice: its private tmux server puts it past its limit (256 MB)" \
  && grep -F "fabrikito" $T/rs/messages.log | grep -F "	ob	" | grep -F "tmux server pid $rs_psp" | grep -qF "its own down or helper" && rs_psn \
  && ! grep -F "	ob	" $T/rs/resources.log | grep -F -e "	$rs_p	" -e "	$rs_psp	" | grep -qF -e "stopped" -e "refused" -e "not signalled" \
  && ok "a seat's private tmux server, found by its marker, counts toward the seat: past its limit, the seat and the EM are told to stop it, and nothing of it is signalled" \
  || { bad "a seat's private tmux server (server '$rs_psp', its job '$rs_p')"; grep -F "	ob	" $T/rs/resources.log | tail -4; grep -F fabrikito $T/rs/messages.log | tail -3
       ps -o pid=,ppid=,args= -p "${rs_psp:-1}" | cut -c1-160; }
tmux -S "$rs_ps" kill-server 2>/dev/null; rs_waitl sh -c "! kill -0 '${rs_p:-1}' 2>/dev/null"

# Protected processes and a private server together past the seat's limit (tl on #971): that is memory no stop can
# free, so no job is stopped, and ob and the EM are told once, naming both. ob's claude chain takes 60 MB more
# (rsgrow); ob starts a private server with a 220 MB job under it, which alone puts ob past its 256M limit (the
# case above); then a job of ob's takes 230 MB. Without the server ob is past its limit now, so the server's own
# branch no longer holds, and only the floor, the protected processes with the server (about 290 MB), keeps the job:
# stopping it could not bring ob under.
echo 60 > $T/rs-cl-ob-grow
rs_waitl sh -c "[ \"\$(ps -o rss= -p '${rs_cb:-1}' | tr -d ' ')\" -ge 60000 ]"
rs_qs=$T/rsqs.sock
tmux -S "$RSS" send-keys -t '=rs-ob:' -l "!exec tmux -S $rs_qs -f /dev/null new-session -d -s rsq 'exec $T/rsjob w220 rs-q-423.$rs_id'"; tmux -S "$RSS" send-keys -t '=rs-ob:' Enter
rs_wait rs_tag rs-q-423.$rs_id >/dev/null; rs_q=$(rs_tag rs-q-423.$rs_id)
rs_qsp=$(ps -o ppid= -p "${rs_q:-1}" 2>/dev/null | tr -d ' ')
rs_waitl sh -c "[ \"\$(ps -o rss= -p '${rs_q:-1}' | tr -d ' ')\" -ge 220000 ]"
# The watcher tells one seat at a time, in its loop, and on CI's macOS each notice took about 10 seconds. So ob's
# job starts only once the server's own notice has reached the EM: the floor's two notices then come after it, not
# behind it, and the floor's wait gets two of rs_waitl's 30 seconds.
rs_qo() { grep -F "fabrikito" $T/rs/messages.log | grep -F "	em	" | grep -F "seat ob" | grep -F "tmux server pid $rs_qsp that it started"; }
rs_waitl rs_qo >/dev/null || rs_waitl rs_qo >/dev/null
rs_job ob w230 rs-qj-423.$rs_id
rs_wait rs_tag rs-qj-423.$rs_id >/dev/null; rs_qj=$(rs_tag rs-qj-423.$rs_id)
rs_qn() { grep -F "fabrikito" $T/rs/messages.log | grep -F "	em	" | grep -F "seat ob" | grep -F "tmux server pid $rs_qsp" | grep -F "together past the limit"; }
rs_waitl sh -c "[ \"\$(ps -o rss= -p '${rs_qj:-1}' | tr -d ' ')\" -ge 230000 ]"; rs_waitl rs_qn >/dev/null || rs_waitl rs_qn >/dev/null; sleep 4
[ -n "$rs_q" ] && [ -n "$rs_qsp" ] && [ -n "$rs_qj" ] && kill -0 "$rs_qj" 2>/dev/null && kill -0 "$rs_q" 2>/dev/null && kill -0 "$rs_qsp" 2>/dev/null \
  && ! grep -F "	ob	$rs_qj	" $T/rs/resources.log | grep -qF "stopped" \
  && [ "$(grep -F "	ob	$rs_qsp	" $T/rs/resources.log | grep -cF "notice: its private tmux server and its claude with the processes that start it together put it past its limit (256 MB): no job stopped")" = 1 ] \
  && [ "$(rs_qn | wc -l | tr -d ' ')" = 1 ] \
  && grep -F "fabrikito" $T/rs/messages.log | grep -F "	ob	" | grep -F "tmux server pid $rs_qsp" | grep -F "in its claude with the processes that start it" | grep -qF "no job is stopped" \
  && ok "a seat that its protected processes and its private tmux server together put past its limit has no job stopped: the seat and the EM are told once, of both" \
  || { bad "protected processes and a private server past a seat's limit (server '$rs_qsp', its job '$rs_q', ob's job '$rs_qj')"; grep -F "	ob	" $T/rs/resources.log | tail -5; grep -F fabrikito $T/rs/messages.log | tail -3; }
[ -S "$rs_qs" ] && tmux -S "$rs_qs" kill-server 2>/dev/null; kill "${rs_qj:-}" 2>/dev/null
rs_waitl sh -c "! kill -0 '${rs_q:-1}' 2>/dev/null && ! kill -0 '${rs_qj:-1}' 2>/dev/null"

# Protected processes: ob's claude past its seat's limit is never signalled; the seat and the EM are told to hand
# off and restart the seat.
echo 300 > $T/rs-cl-ob-grow
rs_waitl sh -c "grep -F 'fabrikito' $T/rs/messages.log | grep -F '	em	' | grep -qF 'hand off'"
sleep 2
kill -0 "${rs_cb:-1}" 2>/dev/null && kill -0 "${rs_kb:-1}" 2>/dev/null && grep -F "fabrikito" $T/rs/messages.log | grep -F "	ob	" | grep -qF "hand off" \
  && grep -F "fabrikito" $T/rs/messages.log | grep -F "	em	" | grep -F "seat ob" | grep -qF "hand off" && ! grep -F "	ob	$rs_cb	" $T/rs/resources.log | grep -qF "stopped" \
  && ok "a claude past its seat's limit is not signalled, and the seat and the EM are told to hand off" \
  || { bad "a claude past its seat's limit (claude '$rs_kb', rsgrow '$rs_cb')"; grep -F "	ob	" $T/rs/resources.log | tail -4; grep -F "hand off" $T/rs/messages.log; }

# The team past its limit (730M, with ob's claude at 300 MB): the largest job of the team is stopped, here em's
# last. The limit is set so that the team passes it only once that job is past 150 MB, the largest then.
rs_job em 150 rs-t1-423.$rs_id
rs_wait rs_tag rs-t1-423.$rs_id >/dev/null; rs_t1=$(rs_tag rs-t1-423.$rs_id)
rs_job oa 100 rs-t2-423.$rs_id
rs_wait rs_tag rs-t2-423.$rs_id >/dev/null; rs_t2=$(rs_tag rs-t2-423.$rs_id)
rs_job em w220 rs-t3-423.$rs_id
rs_wait rs_tag rs-t3-423.$rs_id >/dev/null; rs_t3=$(rs_tag rs-t3-423.$rs_id)
rs_waitl sh -c "! kill -0 '${rs_t3:-1}' 2>/dev/null"; sleep 2
[ -n "$rs_t3" ] && ! kill -0 "$rs_t3" 2>/dev/null && kill -0 "${rs_t1:-1}" 2>/dev/null && kill -0 "${rs_t2:-1}" 2>/dev/null \
  && grep -F "	em	$rs_t3	rsjob	" $T/rs/resources.log | grep -qF "stopped: the largest job of the team, past its limit (730 MB)" \
  && ok "the team past its limit loses its largest job, and the others survive" \
  || { bad "the team's limit (largest '$rs_t3', others '$rs_t1' '$rs_t2')"; grep -F "team" $T/rs/resources.log | tail -4; }
kill "$rs_t1" "$rs_t2" "${rs_se:-}" 2>/dev/null
# The team past its limit through its seats' protected processes alone (tl on #959): stopping jobs cannot bring it
# under, so none is stopped, and the EM is told once. ob's claude still holds 300 MB; the team's limit becomes
# 280M, under that, and the watcher is started again to take it (up starts a watcher that has ended). oa's 50 MB
# job, under every limit of its own, runs on.
sed -e 's#^  team: { memory: 730M }$#  team: { memory: 280M }#' $T/rs.yaml > $T/rs4.yaml && cp $T/rs4.yaml $T/rs.yaml
rs_w6=$(rs_wpid); kill "${rs_w6:-}" 2>/dev/null; rs_waitl sh -c "! kill -0 '${rs_w6:-1}' 2>/dev/null"
owr $T/rs $S -c $T/rs.yaml up --no-view
rs_waitl grep -qF "limits: team 280 MB" $T/rs/resources.log || { bad "the watcher did not start again with the team limit 280M"; grep -F limits $T/rs/resources.log | tail -3; }
rs_job oa 50 rs-th-423.$rs_id
rs_wait rs_tag rs-th-423.$rs_id >/dev/null; rs_th=$(rs_tag rs-th-423.$rs_id)
rs_waitl sh -c "grep -F fabrikito $T/rs/messages.log | grep -F '	em	' | grep -qF 'the team uses'"; sleep 4
[ -n "$rs_th" ] && kill -0 "$rs_th" 2>/dev/null && ! grep -F "	oa	$rs_th	" $T/rs/resources.log | grep -qF stopped \
  && [ "$(grep -F fabrikito $T/rs/messages.log | grep -F '	em	' | grep -cF 'the team uses')" = 1 ] \
  && [ "$(grep -cF "notice: the team's own processes alone are past its limit (280 MB)" $T/rs/resources.log)" = 1 ] \
  && ok "a team whose seats' own processes alone pass its limit has no job stopped, and the EM is told once" \
  || { bad "the team past its limit through protected processes (job '$rs_th')"; grep -F -e team -e "	oa	" $T/rs/resources.log | tail -5; grep -F 'the team uses' $T/rs/messages.log; }
kill "${rs_th:-}" 2>/dev/null
# A team that a seat's private tmux server puts past its limit (tl on #971): memory no stop can free, so no job is
# stopped, and the EM is told once, naming the seat, its server's pid and the size. The team's limit becomes 300 MB
# above its seats' protected processes, as the case above logged them (ob's claude still holds 300 MB), and the
# watcher is started again to take it. em runs a 100 MB job, under that limit with the rest; then oa starts a
# private server with a 250 MB job under it. The team is past its limit only by the server, and its protected
# processes with the server stay under it, so only the server's branch keeps em's job, the team's largest.
rs_tp=$(grep -F "notice: the team's own processes alone are past its limit (280 MB)" $T/rs/resources.log | tail -1 | cut -f5 | sed -n 's/^\([0-9][0-9]*\) MB$/\1/p')
rs_tl=$((${rs_tp:-0} + 300))
sed -e "s#^  team: { memory: 280M }\$#  team: { memory: ${rs_tl}M }#" $T/rs.yaml > $T/rs5.yaml && cp $T/rs5.yaml $T/rs.yaml
rs_w7=$(rs_wpid); kill "${rs_w7:-}" 2>/dev/null; rs_waitl sh -c "! kill -0 '${rs_w7:-1}' 2>/dev/null"
owr $T/rs $S -c $T/rs.yaml up --no-view
rs_waitl grep -qF "limits: team $rs_tl MB" $T/rs/resources.log || { bad "the watcher did not start again with the team limit ${rs_tl}M"; grep -F limits $T/rs/resources.log | tail -3; }
rs_job em 100 rs-tj-423.$rs_id
rs_wait rs_tag rs-tj-423.$rs_id >/dev/null; rs_tj=$(rs_tag rs-tj-423.$rs_id)
rs_us=$T/rsus.sock
tmux -S "$RSS" send-keys -t '=rs-oa:' -l "!exec tmux -S $rs_us -f /dev/null new-session -d -s rsu 'exec $T/rsjob w250 rs-u-423.$rs_id'"; tmux -S "$RSS" send-keys -t '=rs-oa:' Enter
rs_wait rs_tag rs-u-423.$rs_id >/dev/null; rs_u=$(rs_tag rs-u-423.$rs_id)
rs_usp=$(ps -o ppid= -p "${rs_u:-1}" 2>/dev/null | tr -d ' ')
rs_un() { grep -F "fabrikito" $T/rs/messages.log | grep -F "	em	" | grep -F "private tmux servers that its seats started" | grep -F "seat oa's tmux server pid $rs_usp"; }
rs_waitl rs_un >/dev/null; sleep 4
[ -n "$rs_tp" ] && [ -n "$rs_tj" ] && [ -n "$rs_u" ] && [ -n "$rs_usp" ] && kill -0 "$rs_tj" 2>/dev/null && kill -0 "$rs_u" 2>/dev/null \
  && ! grep -F "	em	$rs_tj	" $T/rs/resources.log | grep -qF stopped \
  && [ "$(rs_un | wc -l | tr -d ' ')" = 1 ] && rs_un | grep -qF "No job is stopped for the team's limit" \
  && [ "$(grep -cF "notice: private tmux servers put the team past its limit ($rs_tl MB): no job stopped, the EM told" $T/rs/resources.log)" = 1 ] \
  && ok "a team that a seat's private tmux server puts past its limit has no job stopped, and the EM is told once, of the seat and its server" \
  || { bad "the team past its limit through a private server (limit '${rs_tl}M', em's job '$rs_tj', server '$rs_usp')"; grep -F -e team -e "	em	" $T/rs/resources.log | tail -5; grep -F 'tmux server' $T/rs/messages.log | tail -2; }
# The team's floor counts the servers too (tl on #971): with oa's server and em's job still running, the team's
# limit becomes 50 MB above its seats' protected processes, and the watcher is started again to take it. The team
# is now past its limit by more than the server (em's 100 MB job as well), so the branch above does not keep em's
# job; its protected processes with the server are past the limit, so stopping jobs cannot bring it under, and
# only the floor's server line keeps em's job, the team's largest.
rs_tf=$((${rs_tp:-0} + 50))
sed -e "s#^  team: { memory: ${rs_tl}M }\$#  team: { memory: ${rs_tf}M }#" $T/rs.yaml > $T/rs6.yaml && cp $T/rs6.yaml $T/rs.yaml
rs_w8=$(rs_wpid); kill "${rs_w8:-}" 2>/dev/null; rs_waitl sh -c "! kill -0 '${rs_w8:-1}' 2>/dev/null"
owr $T/rs $S -c $T/rs.yaml up --no-view
rs_waitl grep -qF "limits: team $rs_tf MB" $T/rs/resources.log || { bad "the watcher did not start again with the team limit ${rs_tf}M"; grep -F limits $T/rs/resources.log | tail -3; }
rs_uf() { grep -F "fabrikito" $T/rs/messages.log | grep -F "	em	" | grep -F "seat oa's tmux server pid $rs_usp" | grep -F "and with those servers they are past the limit"; }
rs_waitl rs_uf >/dev/null; sleep 4
[ -n "$rs_tp" ] && [ -n "$rs_tj" ] && [ -n "$rs_u" ] && kill -0 "$rs_tj" 2>/dev/null && kill -0 "$rs_u" 2>/dev/null \
  && ! grep -F "	em	$rs_tj	" $T/rs/resources.log | grep -qF stopped \
  && [ "$(rs_uf | wc -l | tr -d ' ')" = 1 ] && rs_uf | grep -qF "No job is stopped for the team's limit" \
  && [ "$(grep -cF "notice: private tmux servers and the seats' own processes together put the team past its limit ($rs_tf MB): no job stopped, the EM told" $T/rs/resources.log)" = 1 ] \
  && ok "a team that its seats' protected processes and a private tmux server together put past its limit has no job stopped, and the EM is told once, of both" \
  || { bad "the team's floor with a private server (limit '${rs_tf}M', em's job '$rs_tj', server '$rs_usp')"; grep -F -e team -e "	em	" $T/rs/resources.log | tail -5; grep -F 'tmux server' $T/rs/messages.log | tail -2; }
[ -S "$rs_us" ] && tmux -S "$rs_us" kill-server 2>/dev/null; kill "${rs_tj:-}" 2>/dev/null
rs_waitl sh -c "! kill -0 '${rs_u:-1}' 2>/dev/null"

# The one signalling function, called as the watcher calls it, set up by the watcher's own constructor from the
# environment of a guarded run: TMUX names the team's server, TMUX_GUARD_DIR turns the guard on, and TMUX_GUARD_LOG
# is the cases' own (the run's own fails the run on any line). Its state folder is the cases' own too.
mkdir -p $T/rskg; : > $T/rskg/guard.log
cat > $T/rskg.rb <<'RSKG'
require ARGV[0]
pid = Integer(ARGV[2])
cfg = Resources.setup(ENV['TEAM_WATCH_STATE'])
start = ARGV[3] == 'gone' ? 'gone-start' : Platform.process_info(pid)&.last
# noroot: the guard built again by the watcher's own function once TMUX names a pid with no process, so it is on
# and its root cannot be read. setup itself refuses such a TMUX before it builds the guard (qa2 and tl on #959), so
# the config is built first under the run's own TMUX.
if ARGV[3] == 'noroot'
  dead = fork { exit!(0) }
  Process.wait(dead)
  ENV['TMUX'] = "#{ENV['TMUX'].split(',')[0]},#{dead},0"
  cfg[:guard] = Resources.guard_setup
  abort 'noroot: the guard is not on with no root' unless cfg[:guard][:on] && cfg[:guard][:root].nil?
end
print Resources.signal(cfg, ARGV[1], { pids: { pid => start }, name: 'rsjob' }, 'TERM')
RSKG
rs_kgr() {
  env -u TEAM_STATE_HEX "TEAM_WATCH_STATE=$T/rskg" TEAM_WATCH_INTERVAL=1 "TEAM_WATCH_LIMITS=oa:1073741824:134217728" "TMUX=$RSS,$rs_spid,0" \
    "TEAM_STATE_REAL=$RSR" TEAM_GITHUB=local/origin.git "TEAM_SCRIPT=$S" "TEAM_CONFIG=$T/rs.yaml" "TMUX_GUARD_DIR=$E2E_GUARD" "TMUX_GUARD_LOG=$T/rskg/guard.log" \
    ruby --disable-gems $T/rskg.rb "$rs_rb" "$@" 2>&1
}
# Pid reuse: a pid that has exited since it was sampled is not signalled, and the record says so; it is no refusal.
rs_x=$(ruby -e 'p = fork { exit!(0) }; Process.wait(p); print p')
rs_xr=$(rs_kgr oa "$rs_x" gone)
[ "$rs_xr" = gone ] && grep -F "	oa	$rs_x	" $T/rskg/resources.log | grep -qF "not signalled: it exited, or its pid was reused, since it was sampled" && [ ! -s $T/rskg/guard.log ] \
  && grep -qF "kill guard: on, rooted at the tmux server, pid $rs_spid" $T/rskg/resources.log \
  && ok "a job that exited between the sample and the signal is not signalled, and the record says so" \
  || { bad "pid reuse (pid $rs_x: '$rs_xr')"; cat $T/rskg/resources.log $T/rskg/guard.log; }
# The checks after the guard, each reached by a pid the guard lets through, under the run's root (sec and tl on
# #959): each refuses with its own line, nothing is written to the guard's log, and the process runs on. A live pid
# given another start time than its own, as a reused pid has, is not signalled either, and is no refusal.
: > $T/rskg/guard.log
rs_cr1=$(rs_kgr oa "${rs_ka:-1}"); rs_cr2=$(rs_kgr oa "${rs_kb:-1}"); rs_cr3=$(rs_kgr oa "${rs_ka:-1}" gone)
[ "$rs_cr1" = refused ] && kill -0 "${rs_ka:-1}" 2>/dev/null && grep -F "	oa	$rs_ka	" $T/rskg/resources.log | grep -qF "not signalled: it is protected" \
  && ok "the signalling function refuses the seat's own claude: it is protected, and runs on" \
  || { bad "a protected pid given to signal (claude '$rs_ka': '$rs_cr1')"; grep -F "	$rs_ka	" $T/rskg/resources.log; }
[ "$rs_cr2" = refused ] && kill -0 "${rs_kb:-1}" 2>/dev/null && grep -F "	oa	$rs_kb	" $T/rskg/resources.log | grep -qF "not signalled: it no longer belongs to the seat" \
  && ok "the signalling function refuses another seat's process for this seat, and it runs on" \
  || { bad "another seat's pid given to signal (ob's claude '$rs_kb': '$rs_cr2')"; grep -F "	$rs_kb	" $T/rskg/resources.log; }
[ "$rs_cr3" = gone ] && kill -0 "${rs_ka:-1}" 2>/dev/null && [ "$(grep -F "	oa	$rs_ka	" $T/rskg/resources.log | grep -cF "not signalled: it exited, or its pid was reused")" = 1 ] \
  && [ ! -s $T/rskg/guard.log ] \
  && ok "a live pid with another start time than the one sampled is not signalled, as a reused pid, and is no refusal" \
  || { bad "a live pid with another start time ('$rs_cr3')"; grep -F "	$rs_ka	" $T/rskg/resources.log; cat $T/rskg/guard.log; }
# A guard whose root cannot be read refuses every signal (it fails closed), a pid under the run's root included.
rs_cr4=$(rs_kgr oa "${rs_ka:-1}" noroot)
[ "$rs_cr4" = refused ] && kill -0 "${rs_ka:-1}" 2>/dev/null && grep -q "^kill-guard: refused pid $rs_ka (started [^)]*): the run's root, the tmux server in TMUX, could not be read" $T/rskg/guard.log \
  && grep -F "	oa	$rs_ka	" $T/rskg/resources.log | grep -qF "kill guard: refused: the run's root, the tmux server in TMUX, could not be read" \
  && ok "a kill guard whose root cannot be read refuses a pid under the run's root, records it, and the process runs on" \
  || { bad "a guard with no root ('$rs_cr4')"; cat $T/rskg/guard.log; }
# A process outside the run's root: refused, recorded, and still running.
$T/rsjob 1 rs-g1-423.$rs_id & rs_g1=$!
sleep 0.5; rs_g1r=$(rs_kgr oa "$rs_g1")
[ "$rs_g1r" = refused ] && kill -0 "$rs_g1" 2>/dev/null && grep -q "^kill-guard: refused pid $rs_g1 (started [^)]*): " $T/rskg/guard.log \
  && grep -F "	oa	$rs_g1	" $T/rskg/resources.log | grep -qF "kill guard: refused" \
  && ok "the kill guard refuses a process outside the run's root, records it, and the process runs on" \
  || { bad "the kill guard and a process outside the root (pid $rs_g1: '$rs_g1r')"; cat $T/rskg/guard.log; tail -3 $T/rskg/resources.log; }
kill "$rs_g1" 2>/dev/null; wait "$rs_g1" 2>/dev/null
# A detached process (its parent gone, so the system's first process or a subreaper took it) that the watcher never
# saw under the root, with another state folder's marker, and one with none: each refused, recorded, running.
: > $T/rskg/guard.log
sh -c "FABRIKITO_SEAT=/elsewhere/state:oa $T/rsjob 1 rs-g2-423.$rs_id & env -u FABRIKITO_SEAT $T/rsjob 1 rs-g3-423.$rs_id &" </dev/null >/dev/null 2>&1
rs_wait rs_tag rs-g2-423.$rs_id >/dev/null; rs_g2=$(rs_tag rs-g2-423.$rs_id); rs_wait rs_tag rs-g3-423.$rs_id >/dev/null; rs_g3=$(rs_tag rs-g3-423.$rs_id)
rs_g2r=$(rs_kgr oa "${rs_g2:-1}"); rs_g3r=$(rs_kgr oa "${rs_g3:-1}")
[ "$rs_g2r" = refused ] && [ "$rs_g3r" = refused ] && kill -0 "${rs_g2:-1}" 2>/dev/null && kill -0 "${rs_g3:-1}" 2>/dev/null \
  && [ "$(grep -c '^kill-guard: refused pid ' $T/rskg/guard.log)" = 2 ] \
  && ok "the kill guard refuses a detached process with another state folder's marker, or none, that it never saw under the root" \
  || { bad "the kill guard and detached processes (pids '$rs_g2' '$rs_g3': '$rs_g2r' '$rs_g3r')"; cat $T/rskg/guard.log; }
kill "${rs_g2:-}" "${rs_g3:-}" 2>/dev/null
# Rule 3 of the guard (section 9; tl's ruling 1 on #423, part 5): a detached process whose marker names this run's
# state folder counts as in the run, though the watcher never saw it under the root. The guard lets it through, and
# the next check, the seat's, refuses it (it is not under oa's pane: rule 3 of section 4, which would make it the
# seat's, is memory D's), so no kill-guard line is written and it runs on. The marker counts only for a process
# whose parent is launchd (or init): the same marker on a process whose parent is alive, outside the root, is
# refused by the guard. The process is a compiled stand-in: macOS shows no other process's environment for its own
# platform binaries.
: > $T/rskg/guard.log
rs_fp1() { r=$(ps -o ppid= -p "${1:-1}" 2>/dev/null | tr -d ' '); [ "$r" = 1 ] || [ "$(ps -o comm= -p "${r:-1}" 2>/dev/null)" = systemd ]; }
sh -c "FABRIKITO_SEAT='$RSR:oa' $T/rsjob 1 rs-g4-423.$rs_id &" </dev/null >/dev/null 2>&1
FABRIKITO_SEAT="$RSR:oa" $T/rsjob 1 rs-g5-423.$rs_id & rs_g5=$!
rs_wait rs_tag rs-g4-423.$rs_id >/dev/null; rs_g4=$(rs_tag rs-g4-423.$rs_id); rs_waitl rs_fp1 "$rs_g4"; sleep 0.5
rs_g4r=$(rs_kgr oa "${rs_g4:-1}"); rs_g5r=$(rs_kgr oa "$rs_g5")
[ -n "$rs_g4" ] && [ "$rs_g4r" = refused ] && kill -0 "$rs_g4" 2>/dev/null && ! grep -q "^kill-guard: refused pid $rs_g4 " $T/rskg/guard.log \
  && grep -F "	oa	$rs_g4	" $T/rskg/resources.log | grep -qF "not signalled: it no longer belongs to the seat" \
  && ok "the kill guard lets through a detached process whose marker names this run's state folder, and the seat's check refuses it" \
  || { bad "the kill guard and a detached process with this run's marker (pid '$rs_g4': '$rs_g4r')"; cat $T/rskg/guard.log; grep -F "	$rs_g4	" $T/rskg/resources.log; ps -o pid=,ppid=,comm= -p "${rs_g4:-1}"; }
[ "$rs_g5r" = refused ] && kill -0 "$rs_g5" 2>/dev/null && grep -q "^kill-guard: refused pid $rs_g5 " $T/rskg/guard.log \
  && ok "the kill guard refuses a process with this run's marker whose parent is alive outside the run's root" \
  || { bad "the kill guard and this run's marker on a process with a live parent (pid $rs_g5: '$rs_g5r')"; cat $T/rskg/guard.log; }
kill "${rs_g4:-}" "$rs_g5" 2>/dev/null; wait "$rs_g5" 2>/dev/null
: > $T/rskg/guard.log
# Platform.env_var, the one read of another process's environment (#423, part 5): one variable's bytes, read as
# they are (a value that is not UTF-8 included), or nil for a variable the process lacks, for a pid that is gone,
# and for another user's process (pid 1); a name that is not a variable's raises nothing and gives nil.
cat > $T/rsenv.rb <<'RSENV'
require ARGV[0]
puts ARGV[1..-1].each_slice(2).map { |pid, name| Platform.env_var(Integer(pid), name).inspect }.join(' ')
RSENV
FABRIKITO_SEAT="$RSR:oa" $T/rsjob 1 rs-e1-423.$rs_id & rs_e1=$!
FABRIKITO_SEAT="$(printf 'st\377\376ate:oa')" $T/rsjob 1 rs-e2-423.$rs_id & rs_e2=$!
# Each is read once it has exec'd the stand-in (tl on #971): until then its pid is a fork of this shell, whose
# environment has no test value, and, in an e2e run from a seat, the seat's own FABRIKITO_SEAT.
rs_wait rs_tag rs-e1-423.$rs_id >/dev/null; rs_wait rs_tag rs-e2-423.$rs_id >/dev/null
rs_ex=$(ruby -e 'p = fork { exit!(0) }; Process.wait(p); print p')
rs_er=$(ruby --disable-gems $T/rsenv.rb "$SRC/lib/platform.rb" "$rs_e1" FABRIKITO_SEAT "$rs_e1" RS_NOT_SET_423 "$rs_e2" FABRIKITO_SEAT "$rs_ex" FABRIKITO_SEAT 1 PATH "$rs_e1" 'A=B' 2>&1)
rs_ee=$(printf '"%s:oa" nil "st\\xFF\\xFEate:oa" nil nil nil' "$RSR")
[ "$rs_er" = "$rs_ee" ] \
  && ok "Platform.env_var reads one variable of another process's environment, bytes as they are, and nil for one it lacks, a pid gone, another user's process or a bad name" \
  || { bad "Platform.env_var gave '$(printf '%s' "$rs_er" | head -1 | LC_ALL=C cut -c1-300)', not '$rs_ee'"; printf '%s\n' "$rs_er" | sed -n '2,6p' | LC_ALL=C cut -c1-300; } # one line for the name: ruby's error can run to many
kill "$rs_e1" "$rs_e2" 2>/dev/null; wait "$rs_e1" "$rs_e2" 2>/dev/null
# The tmux-server check (sec on #959): a job of oa's that runs a tmux server under it, in the foreground (-D, which
# also keeps it up with no session), is in the seat and not protected, so this check alone refuses it. The walk stops
# at the server, so the job is in the seat and the server is not. Nothing goes to the guard's log, and both run on.
: > $T/rskg/guard.log
rs_ts=$T/rsts.sock
rs_job oa 1 rs-t-423.$rs_id "sh' -c 'env -u TMUX tmux -S $rs_ts -f /dev/null -D </dev/null >/dev/null 2>&1 & exec $T/rsjob \"\$@\"' 'sh"
rs_wait rs_tag rs-t-423.$rs_id >/dev/null; rs_t=$(rs_tag rs-t-423.$rs_id); rs_waitl test -S $rs_ts
rs_tsp=$(ps -ax -o pid=,ppid=,comm= | awk -v p="${rs_t:-x}" '$2 == p && ($3 ~ /(^|\/)tmux$/ || $3 == "tmux:") { print $1; exit }') # "tmux: server" on Linux
rs_tr=$(rs_kgr oa "${rs_t:-1}")
[ -n "$rs_t" ] && [ -n "$rs_tsp" ] && [ "$rs_tr" = refused ] && kill -0 "$rs_t" 2>/dev/null && kill -0 "$rs_tsp" 2>/dev/null \
  && grep -F "	oa	$rs_t	" $T/rskg/resources.log | grep -qF "not signalled: it is, or runs, a tmux server" && [ ! -s $T/rskg/guard.log ] \
  && ok "the signalling function refuses a job of the seat that runs a tmux server, and both run on" \
  || { bad "a job that runs a tmux server given to signal (job '$rs_t', server '$rs_tsp': '$rs_tr')"; grep -F "	$rs_t	" $T/rskg/resources.log; cat $T/rskg/guard.log
       ps -ax -o pid=,ppid=,comm= | awk -v p="${rs_t:-x}" '$1 == p || $2 == p'; }
[ -S $rs_ts ] && tmux -S $rs_ts kill-server 2>/dev/null; kill "${rs_t:-}" 2>/dev/null
owr $T/rs $S -c $T/rs.yaml down --yes
rs_reap
e2e_end=resources # the last line: test/e2e.sh checks that the file ran to here
