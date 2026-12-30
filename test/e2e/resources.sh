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
# shell's -c and had the server's TMUX_GUARD_DIR.
rs_ge=$(tmux -S "$RSS" show-environment -t '=rs-watch:' 2>&1); rs_gerc=$?
[ $rs_gerc = 0 ] && printf '%s\n' "$rs_ge" | grep -qx 'TEAM_MEMORY_WATCH=1' && ! printf '%s\n' "$rs_ge" | grep -qE '^(PATH|TMUX_GUARD_[A-Z]+|PROMPT_COMMAND)=' \
  && ok "a run that is not guarded starts the memory watcher's session with none of the guard's values" \
  || { bad "an unguarded watch session holds guard values, or its environment could not be read (status $rs_gerc)"; printf '%s\n' "$rs_ge" | grep -E '^(PATH|TMUX_GUARD_[A-Z]+|PROMPT_COMMAND|TEAM_MEMORY_WATCH)=|^[^A-Z-]' | cut -c1-200; }
mkdir -p $T/rsgruby $T/rsevil $T/rssh
printf '#!/bin/sh\ncase "$*" in *"resources.rb watch"*) printf "%%s|%%s|%%s|%%s\\n" "${PATH%%%%:*}" "$(command -v tmux)" "${TMUX_GUARD_DIR-unset}" "${TMUX_GUARD_ROOTS-unset}" >> %s/rs-gpath.log ;; esac\nexec "%s" "$@"\n' "$T" "$rs_ruby" > $T/rsgruby/ruby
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
  r, w = IO.pipe
  kid = fork { r.close; s = 'x' * (300 << 20); s.setbyte(0, 1); w.write('1'); w.close; sleep 60 }
  w.close; r.read(1); Process.kill('TERM', kid)
  stat = ->(p) { File.binread("/proc/#{p}/stat") rescue '' } # portable-ok: in the Linux branch only
  loop do
    break if stat.call(kid) =~ /\) [ZX] /
    next if Platform.footprint(kid)
    next if Platform.exiting?(kid)
    miss << "pid #{kid} unreadable but not exiting: #{stat.call(kid)[/\) .*/]}"
    break
  end
  Process.wait(kid)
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
    rs_th=$(ruby --disable-gems -e 'require ARGV[0]; p = Integer(ARGV[1]); f = Platform.footprint(p)
      print Platform.exiting?(p) ? "exiting (footprint #{f.inspect})" : f && f > (150 << 20) ? "ok" : "footprint #{f.inspect}"' "$SRC/lib/platform.rb" "$rs_tp" 2>&1)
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
# its compressed size), then waits. Its last argument is a tag the case finds it by.
cat > $T/rsjob.c <<'RSC'
#include <stdint.h>
#include <stdlib.h>
#include <unistd.h>
int main(int c, char **v) {
  size_t n = (size_t)atol(c > 1 ? v[1] : "1") << 20, i; uint64_t x = 88172645463325252ULL, *p = malloc(n);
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
# limit 1G), every second.
sed -e 's#prompt_text: "oa" }#prompt_text: "oa", limits: { memory: 1G, job: { memory: 128M } } }#' \
    -e 's#prompt_text: "ob" }#prompt_text: "ob", limits: { memory: 128M, job: { memory: 1G } } }#' $T/rs.yaml > $T/rs2.yaml
printf 'limits:\n  watch: { interval: 1s }\n' >> $T/rs2.yaml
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
  ! grep -qF "	oa	$rs_p	" $T/rs/resources.log && ! grep "	oa	" $T/rs/resources.log | grep -qF "	tmux	" \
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
e2e_end=resources # the last line: test/e2e.sh checks that the file ran to here
