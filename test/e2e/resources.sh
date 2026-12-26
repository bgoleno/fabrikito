# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# The memory watcher (#423, lib/resources.rb, docs/design-resources.md sections 4 and 9): its tmux session
# <prefix>-watch on the team's own server, and the marker FABRIKITO_SEAT each seat's launch script exports.
# A throwaway team of two seats on a server of its own (ownserver.sh's layout, ow_yaml), run through owr, with
# a wrapper of this area's that records each seat's marker before it runs the run's own wrapper. Every tmux
# call here names that server's socket (-S); none reaches a real team's.
echo "--- the memory watcher (#423)"
RSS=$OWT/rs/tmux/server; RSR=$(mkdir -p $T/rs && cd $T/rs && pwd -P)
printf '#!/bin/sh\nprintf "%%s %%s\\n" "$TEAM_ROLE" "${FABRIKITO_SEAT-unset}" >> %s/rs-marker.log\nexec %s/bin/wrap "$@"\n' "$T" "$T" > $T/rswrap && chmod +x $T/rswrap
ow_yaml $T/rs.y0 rs rs own && sed "s#wrapper: $T/bin/wrap#wrapper: $T/rswrap#" $T/rs.y0 > $T/rs.yaml
# rs_wait <command...>: true once the command is, within 10 s.
rs_wait() { local i=0; while [ $i -lt 40 ]; do "$@" && return 0; sleep 0.25; i=$((i + 1)); done; return 1; }
# rs_wpid: the pid of the memory watcher in the team's watch session: the pane's process, or its child, whose
# command line runs lib/resources.rb watch. Read from tmux and ps only, never acted on.
rs_wpid() {
  local p c
  p=$(tmux -S "$RSS" list-panes -t '=rs-watch:' -F '#{pane_pid}' 2>/dev/null | head -1)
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
owr $T/rs env FABRIKITO_SEAT=/elsewhere/state:zz "PATH=$T/rsruby:$T/owtmux:$PATH" $S -c $T/rs.yaml up --no-view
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
owr $T/rs $S -c $T/rs.yaml down --yes
e2e_end=resources # the last line: test/e2e.sh checks that the file ran to here
