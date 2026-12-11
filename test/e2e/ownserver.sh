# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# sessions.tmux_server: own (#320): a team on a tmux server of its own, at a socket in its state folder.
echo "--- a tmux server per team: sessions.tmux_server: own (#320)"
mkdir -p $T/owproj $T/owtmux $T/owbare
# The real path of $T: the launcher names its socket by real path, as it does the default one (#319).
OWT=$(cd $T && pwd -P)
# A recording stand-in first on PATH: it logs each call's arguments, then runs the tmux the run has (the
# guard, which lets a call through only to a socket inside the run's folders).
owg=$(command -v tmux)
cat > $T/owtmux/tmux <<OWEOF
#!/bin/sh
{ for a in "\$@"; do printf '%s\t' "\$a"; done; printf '\n'; } >> "\$OW_LOG"
exec "$owg" "\$@"
OWEOF
chmod +x $T/owtmux/tmux
# ow_yaml <file> <team> <prefix> [<sessions.tmux_server>]: a team of two stand-in seats, oa and ob.
ow_yaml() {
  printf 'team: %s\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: %s%s, claude: { wrapper: %s/bin/wrap } }\nroles:\n  oa: { title: OA, workdir: { type: project, path: %s/owproj }, prompt_text: "oa" }\n  ob: { title: OB, workdir: { type: project, path: %s/owproj }, prompt_text: "ob" }\n' \
    "$2" $T $VOL $ROOT "$3" "${4:+, tmux_server: $4}" $T $T $T > "$1"
}
# owr <state folder> <env assignments...> <command...>: runs it through the recording stand-in with TMUX and
# TMUX_TMPDIR unset, so nothing but the team file can lead it to a server; sets out, rc and calls.
owr() { local st=$1; shift; : > $T/ow.log; out=$(env -u TMUX -u TMUX_TMPDIR OW_LOG=$T/ow.log "PATH=$T/owtmux:$PATH" TEAM_STATE_DIR=$st TEAM_VIEW=0 "$@" 2>&1 </dev/null); rc=$?; calls=$(grep -c . $T/ow.log); }
# ow_one <socket>: every recorded call but tmux -V begins with -S <socket>, and there was at least one.
ow_one() { [ "$calls" -gt 0 ] && awk -F'\t' -v s="$1" '$1 == "-V" { next } !($1 == "-S" && $2 == s) { n++ } END { exit n > 0 }' $T/ow.log; }
ow_show() { echo "rc=$rc calls=$calls"; sed 's/\t/ /g' $T/ow.log | head -5; echo "$out" | tail -4; }
# ow_up <socket> <session>: whether that session runs on the server at that socket.
ow_up() { tmux -S "$1" has-session -t "=$2" 2>/dev/null; }

# The key: own or default, nothing else.
ow_yaml $T/owbad.yaml ob ob bogus
out=$($S -c $T/owbad.yaml check 2>&1); rc=$?
[ $rc -ne 0 ] && echo "$out" | grep -qF "sessions.tmux_server must be 'own' or 'default'" && ok "check rejects a sessions.tmux_server that is neither own nor default" || { bad "check with sessions.tmux_server: bogus (rc=$rc)"; echo "$out" | tail -2; }
ow_yaml $T/owdef.yaml od od default
out=$($S -c $T/owdef.yaml check 2>&1); rc=$?
[ $rc = 0 ] && echo "$out" | grep -qF "tmux      : the default server" && ok "check accepts sessions.tmux_server: default and says the team uses the default server" || { bad "check with sessions.tmux_server: default (rc=$rc)"; echo "$out" | grep -F tmux; echo "$out" | tail -2; }

# check shows the socket and its length, and makes nothing.
ow_yaml $T/ow1.yaml o1 o1 own
s1=$OWT/ow1/tmux/server
owr $T/ow1 $S -c $T/ow1.yaml check
[ $rc = 0 ] && echo "$out" | grep -qF "tmux      : its own server, socket $s1 (${#s1} bytes" && [ ! -e $T/ow1/tmux ] \
  && ok "check shows the team's own socket, in its state folder, and its length, and makes no folder" || { bad "check's socket line in own mode (rc=$rc)"; echo "$out" | grep -F tmux; ow_show; }

# A socket path over tmux's limit is refused by check and up, before anything is made or any tmux call.
owl=$T/owl/$(printf '%0110d' 0)
owr $owl $S -c $T/ow1.yaml check
[ $rc -ne 0 ] && echo "$out" | grep -qF "too long" && echo "$out" | grep -qF "shorter" && echo "$out" | grep -qF "tmux_server: default" \
  && ok "check refuses a socket path over tmux's limit, naming a shorter state folder and the default server" || { bad "check with a socket path over the limit (rc=$rc)"; ow_show; }
owr $owl $S -c $T/ow1.yaml up --no-view
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "too long" && [ ! -e $T/owl ] \
  && ok "up refuses a socket path over tmux's limit before any tmux call, and makes nothing" || { bad "up with a socket path over the limit (rc=$rc)"; ow_show; }
# A socket folder that is a link, not a folder, or open to others is refused the same way.
mkdir -p -m 700 $T/owlk $T/owlkt && ln -s $T/owlkt $T/owlk/tmux
mkdir -p $T/owfi && : > $T/owfi/tmux
mkdir -p -m 777 $T/owop/tmux && chmod 777 $T/owop/tmux
for w in "owlk:is a link" "owfi:not a folder" "owop:open to others"; do
  owr $T/${w%%:*} $S -c $T/ow1.yaml check
  [ $rc -ne 0 ] && echo "$out" | grep -qF "${w#*:}" && echo "$out" | grep -qF "tmux_server: default" && ok "check refuses a socket folder that is $(echo "${w#*:}" | sed 's/^is //')" || { bad "check with a socket folder that is ${w#*:} (rc=$rc)"; ow_show; }
  owr $T/${w%%:*} $S -c $T/ow1.yaml up --no-view
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "${w#*:}" && ok "up refuses a socket folder that is $(echo "${w#*:}" | sed 's/^is //'), before any tmux call" || { bad "up with a socket folder that is ${w#*:} (rc=$rc)"; ow_show; }
done
[ -L $T/owlk/tmux ] && [ -z "$(ls -A $T/owlkt)" ] && ok "a linked socket folder is left as it was, and nothing is made where it leads" || bad "the linked socket folder or its target changed: $(ls -A $T/owlkt)"

# up: the team on a server at <state>/tmux/server, every tmux call naming it, none on the run's own server.
owr $T/ow1 $S -c $T/ow1.yaml up --no-view
ow_one "$s1" && ow_up "$s1" o1-oa && ow_up "$s1" o1-ob && ! tmux has-session -t '=o1-oa' 2>/dev/null \
  && ok "up with tmux_server: own: every tmux call names the socket in the state folder, with -S, and the seats run there" || { bad "up in own mode"; ow_show; }
[ -d $T/ow1/tmux ] && [ ! -L $T/ow1/tmux ] && [ "$(fs_mode $T/ow1/tmux)" = 700 ] && ok "up makes the socket folder, mode 700" || bad "the socket folder: $(ls -ld $T/ow1/tmux 2>&1)"
owpid=$(tmux -S "$s1" display-message -p '#{pid}' 2>/dev/null)
[ -n "$owpid" ] && [ "$(cat $T/ow1/tmux/server.pid 2>/dev/null)" = "$owpid" ] && ok "up records the server's pid in the state folder" || bad "the recorded pid: '$(cat $T/ow1/tmux/server.pid 2>&1)', the server's '$owpid'"
[ "$(tmux -S "$s1" show-options -s -v exit-empty 2>/dev/null)" = on ] && ok "up sets exit-empty on the team's server, so it ends with its last session" || bad "exit-empty on the team's server: '$(tmux -S "$s1" show-options -s -v exit-empty 2>&1)'"
owr $T/ow1 $S -c $T/ow1.yaml status
ow_one "$s1" && echo "$out" | grep -qF "tmux server: $s1, running, pid $owpid" && ok "status shows the socket, and that a server runs there with its pid" || { bad "status in own mode"; ow_show; }

# A second team, started from a shell that carries a seat's variables, is on a server of its own, and that
# server's environment holds none of them: the same variables as the first team's, started from a plain shell.
ow_yaml $T/ow2.yaml o2 o2 own
s2=$OWT/ow2/tmux/server
owr $T/ow2 TEAM_ROLE=sa TEAM_CONFIG=$T/sk.yaml TEAM_SCRIPT=$S CLAUDECODE=1 CLAUDE_CODE_ENTRYPOINT=cli DISABLE_AUTOUPDATER=1 TMUX_PANE=%9 FABRIKITO_LEAK=1 $S -c $T/ow2.yaml up --no-view
ow_one "$s2" && ow_up "$s2" o2-oa && ! ow_up "$s1" o2-oa && ! ow_up "$s2" o1-oa && ok "two teams with tmux_server: own run on two servers" || { bad "the second team's server"; ow_show; }
owenv() { tmux -S "$1" show-environment -g 2>/dev/null | sed -n 's/^\([^=-][^=]*\)=.*/\1/p' | sort; }
e2=$(owenv "$s2")
! echo "$e2" | grep -qE '^(TEAM_|CLAUDE|TMUX|DISABLE_AUTOUPDATER$|FABRIKITO_)' && echo "$e2" | grep -qx HOME && [ "$e2" = "$(owenv "$s1")" ] \
  && ok "a team started from a seat's shell gets the server environment a plain shell gives, with none of the seat's variables" || { bad "the second server's environment"; diff <(owenv "$s1") <(echo "$e2") | head -8; }

# Stopping one team's server leaves the other's seats, and a bare kill-server (TMUX unset) ends neither.
env -u TMUX TMUX_TMPDIR=$T/owbare tmux new-session -d -s owdummy 2>/dev/null
env -u TMUX TMUX_TMPDIR=$T/owbare tmux kill-server 2>/dev/null; sleep 0.5
ow_up "$s1" o1-oa && ow_up "$s2" o2-oa && ok "a bare tmux kill-server with TMUX unset ends no seat of a team on its own server" || bad "a bare kill-server ended seats: o1-oa $(ow_up "$s1" o1-oa && echo up || echo gone), o2-oa $(ow_up "$s2" o2-oa && echo up || echo gone)"
[ -S "$s1" ] && tmux -S "$s1" kill-server 2>/dev/null; sleep 0.5
! ow_up "$s1" o1-oa && ow_up "$s2" o2-oa && ow_up "$s2" o2-ob && ok "stopping one team's server leaves the other team's seats running" || bad "after stopping o1's server: o2-oa $(ow_up "$s2" o2-oa && echo up || echo gone)"

# down: kills the sessions by name on the team's socket and nothing else; no server is left after the last.
owr $T/ow2 $S -c $T/ow2.yaml down --yes
sleep 0.5
ow_one "$s2" && ! grep -q 'kill-server' $T/ow.log && ! tmux -S "$s2" has-session 2>/dev/null && ! kill -0 "$(cat $T/ow2/tmux/server.pid 2>/dev/null || echo 999999999)" 2>/dev/null \
  && ok "down kills the sessions by name on the team's socket, with no kill-server, and no server is left" || { bad "down in own mode"; ow_show; }
owr $T/ow2 $S -c $T/ow2.yaml status
ow_one "$s2" && echo "$out" | grep -qF "tmux server: $s2, not running" && ok "status says when no server runs at the team's socket" || { bad "status with no server"; ow_show; }

# The throwaway-team rule in own mode: a team file outside teams/ is refused unless TEAM_STATE_DIR named its
# state folder, before any tmux call and before anything is written; --default-socket overrides it.
ow_yaml $T/ow3.yaml o3 o3 own; printf 'state: %s/ow3st\n' $T >> $T/ow3.yaml
s3=$OWT/ow3st/tmux/server
owr3() { : > $T/ow.log; out=$(env -u TMUX -u TMUX_TMPDIR -u TEAM_STATE_DIR OW_LOG=$T/ow.log "PATH=$T/owtmux:$PATH" TEAM_VIEW=0 "$@" 2>&1 </dev/null); rc=$?; calls=$(grep -c . $T/ow.log); }
for c in "up --no-view" "down --yes" "say oa hi-320" "flush oa" "attach oa" "view --print" "titles"; do
  owr3 $S -c $T/ow3.yaml $c
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_STATE_DIR" && echo "$out" | grep -qF -- "--default-socket" && [ ! -e $T/ow3st ] \
    && ok "$c with tmux_server: own, a team file outside teams/ and no TEAM_STATE_DIR is refused before any tmux call or write" || { bad "$c's throwaway refusal in own mode (rc=$rc)"; ow_show; }
done
owr3 $S -c $T/ow3.yaml up --no-view --default-socket
ow_one "$s3" && ow_up "$s3" o3-oa && ok "--default-socket lets up go ahead for such a file, on the team's own server" || { bad "up --default-socket in own mode"; ow_show; }
owr3 $S -c $T/ow3.yaml down --yes --default-socket
sleep 0.5
! tmux -S "$s3" has-session 2>/dev/null && ok "down --yes --default-socket stops that team, and no server is left" || bad "o3's server is still up"

# No server is left behind by this area.
for s in "$s1" "$s2" "$s3"; do ! tmux -S "$s" has-session 2>/dev/null || bad "a server is left at $s"; done
e2e_end=ownserver # the last line: test/e2e.sh checks that the file ran to here
