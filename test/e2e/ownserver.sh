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
owr() { local st=$1; shift; : > $T/ow.log; out=$(env -u TMUX -u TMUX_TMPDIR OW_LOG=$T/ow.log "PATH=$T/owtmux:$PATH" "TEAM_STATE_DIR=$st" TEAM_VIEW=0 "$@" 2>&1 </dev/null); rc=$?; calls=$(grep -c . $T/ow.log); }
# ow_one <socket>: every recorded call but tmux -V begins with -S <socket>, and there was at least one.
ow_one() { [ "$calls" -gt 0 ] && awk -F'\t' -v s="$1" '$1 == "-V" { next } !($1 == "-S" && $2 == s) { n++ } END { exit n > 0 }' $T/ow.log; }
# ow_tail: what a failed case prints of $out: every line that holds "error" (a refusal, or the write error of
# #101, which is inside the captured output and so reaches the log only from here), then its last lines. A
# filter for the lines the case looks for prints nothing when they are missing, which is when the log is
# needed (#649).
ow_tail() { echo "$out" | grep -i -F error | head -5; echo "the last lines of its output:"; echo "$out" | tail -5; }
# ow_show: for a failed case run through owr: the exit status, the first tmux calls recorded, then ow_tail.
ow_show() { echo "rc=$rc calls=$calls"; sed 's/\t/ /g' $T/ow.log | head -5; ow_tail; }
# ow_up <socket> <session>: whether that session runs on the server at that socket.
ow_up() { tmux -S "$1" has-session -t "=$2" 2>/dev/null; }

# The key: own or default, nothing else.
ow_yaml $T/owbad.yaml ob ob bogus
out=$($S -c $T/owbad.yaml check 2>&1); rc=$?
[ $rc -ne 0 ] && echo "$out" | grep -qF "sessions.tmux_server must be 'own' or 'default'" && ok "check rejects a sessions.tmux_server that is neither own nor default" || { bad "check with sessions.tmux_server: bogus (rc=$rc)"; ow_tail; }
ow_yaml $T/owdef.yaml od od default
out=$($S -c $T/owdef.yaml check 2>&1); rc=$?
[ $rc = 0 ] && echo "$out" | grep -qF "tmux      : the default server" && ok "check accepts sessions.tmux_server: default and says the team uses the default server" || { bad "check with sessions.tmux_server: default (rc=$rc)"; echo "$out" | grep -F tmux; ow_tail; }

# A team file without the key runs on its own server (#323, the last step of #305): check shows the socket in its
# state folder, up starts the seat there with every call naming that socket, and down leaves no server.
ow_yaml $T/ownk.yaml onk onk
snk=$OWT/ownk/tmux/server
owr $T/ownk $S -c $T/ownk.yaml check
[ $rc = 0 ] && echo "$out" | grep -qF "tmux      : its own server, socket $snk (" && ! grep -qF tmux_server $T/ownk.yaml \
  && [ "$(TEAM_STATE_DIR=$T/ownk ruby $SRC/lib/team_config.rb $T/ownk.yaml get sessions.tmux_server 2>&1)" = own ] \
  && ok "a team file without sessions.tmux_server is on its own server: check shows the socket in its state folder, and the key reads own (#323)" \
  || { bad "check of a team file without sessions.tmux_server (#323, rc=$rc)"; echo "$out" | grep -F tmux; ow_show; }
owr $T/ownk $S -c $T/ownk.yaml up --no-view oa
ow_one "$snk" && ow_up "$snk" onk-oa && ok "up of a team file without the key starts its seat on the team's own server, every tmux call naming that socket (#323)" || { bad "up of a team file without the key (#323)"; ow_show; }
owr $T/ownk $S -c $T/ownk.yaml down --yes
sleep 0.5
[ $rc = 0 ] && ! tmux -S "$snk" has-session 2>/dev/null && ok "down of a team file without the key stops its seat, and no server is left at its socket (#323)" || { bad "onk's server is still up after down (#323)"; ow_show; }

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
# A link where the socket belongs (it would lead every command to the server it points at) is refused too.
mkdir -p -m 700 $T/owsl/tmux && chmod 700 $T/owsl/tmux && ln -s $T/tmux/tmux-$(id -u)/default $T/owsl/tmux/server
owr $T/owsl $S -c $T/ow1.yaml up --no-view
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "link named server" && ok "up refuses a link where the team's socket belongs, before any tmux call" || { bad "up with a link at the socket's name"; ow_show; }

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
# The seat's temp folder pair (roles.<id>.tmpdir sets TMPDIR and CLAUDE_CODE_TMPDIR=<it>/claude) goes too, and
# TMPDIR is the per-user one the system gives a login (macOS; none on Linux), not the seat's nor the shared /tmp;
# a CLAUDE_* setting of the user's own (CLAUDE_OW_SETTING here) stays, and so does the user's sign-in
# (CLAUDE_CODE_OAUTH_TOKEN). A run-exclusive holder's marker goes (tl on #593): a seat would skip the host lock
# while that holder lives. So do names of the kind Claude Code gives its own process variables, one a later
# release adds included (CLAUDE_CODE_*_TOKEN, _SOCKET, _PORT, _ID and CLAUDE_CODE_SESSION*; sec on #593).
owr $T/ow2 TEAM_ROLE=sa TEAM_CONFIG=$T/sk.yaml TEAM_STATE_REAL=$T/skst TEAM_SCRIPT=$S CLAUDECODE=1 CLAUDE_CODE_ENTRYPOINT=cli CLAUDE_CODE_MESSAGING_TOKEN=x DISABLE_AUTOUPDATER=1 TMUX_PANE=%9 TMPDIR=$T/owseat CLAUDE_CODE_TMPDIR=$T/owseat/claude CLAUDE_OW_SETTING=1 \
  CLAUDE_CODE_OAUTH_TOKEN=ow-signin FABRIKITO_RUN_EXCLUSIVE_HELD=$T/owlock:1 FACTORY_RUN_EXCLUSIVE_HELD=$T/owlock:1 \
  CLAUDE_CODE_LATER_TOKEN=x CLAUDE_CODE_LATER_SOCKET=x CLAUDE_CODE_LATER_PORT=1 CLAUDE_CODE_LATER_ID=x CLAUDE_CODE_SESSION_LATER=x \
  AI_AGENT=claude-code_x GIT_EDITOR=true COREPACK_ENABLE_AUTO_PIN=0 NoDefaultCurrentDirectoryInExePath=1 $S -c $T/ow2.yaml up --no-view
ow_one "$s2" && ow_up "$s2" o2-oa && ! ow_up "$s1" o2-oa && ! ow_up "$s2" o1-oa && ok "two teams with tmux_server: own run on two servers" || { bad "the second team's server"; ow_show; }
owenv() { tmux -S "$1" show-environment -g 2>/dev/null | sed -n 's/^\([^=-][^=]*\)=.*/\1/p' | grep -vxE "CLAUDE_OW_SETTING|CLAUDE_CODE_OAUTH_TOKEN|TMPDIR|AI_AGENT|GIT_EDITOR|COREPACK_ENABLE_AUTO_PIN|NoDefaultCurrentDirectoryInExePath" | sort; }
# What Claude Code's Bash tool sets beside its own names: absent from the second server whatever the run's shell had.
ow_bash=$(tmux -S "$s2" show-environment -g 2>/dev/null | grep -E '^(AI_AGENT|GIT_EDITOR|COREPACK_ENABLE_AUTO_PIN|NoDefaultCurrentDirectoryInExePath)=')
e2=$(owenv "$s2")
! echo "$e2" | grep -qE '^(TEAM_.*|TMUX|TMUX_PANE|DISABLE_AUTOUPDATER|CLAUDECODE|CLAUDE_CODE_ENTRYPOINT|CLAUDE_CODE_MESSAGING_TOKEN|CLAUDE_CODE_TMPDIR|(FABRIKITO|FACTORY)_RUN_EXCLUSIVE_HELD|CLAUDE_CODE_LATER_.*|CLAUDE_CODE_SESSION_LATER)$' && echo "$e2" | grep -qx HOME && [ "$e2" = "$(owenv "$s1")" ] \
  && [ "$(tmux -S "$s2" show-environment -g TMPDIR 2>/dev/null)" = "$(ow_tmp=$(user_temp_dir) && echo "TMPDIR=$ow_tmp")" ] && tmux -S "$s2" show-environment -g CLAUDE_OW_SETTING >/dev/null 2>&1 \
  && [ "$(tmux -S "$s2" show-environment -g CLAUDE_CODE_OAUTH_TOKEN 2>/dev/null)" = CLAUDE_CODE_OAUTH_TOKEN=ow-signin ] && [ -z "$ow_bash" ] \
  && ok "a team started from a seat's shell gets the server environment a plain shell gives: none of the seat's variables, its TMPDIR the system's per-user one, the user's own settings kept" || { bad "the second server's environment"; diff <(owenv "$s1") <(echo "$e2") | head -8; tmux -S "$s2" show-environment -g TMPDIR; }

# A shell with CLAUDE_CODE_TMPDIR set and no TMPDIR at all: up goes on (tl on #593). Under set -u, bash 4 and
# later stop at an unset TMPDIR in the comparison of the pair; bash 3.2, macOS's, lets it through, so this case
# shows the failure on Linux only.
ow_yaml $T/ow7.yaml o7 o7 own
# The shell is a seat's: its launcher's mark TEAM_TMPDIR names the role's folder (sec and tl on #644).
owr $T/ow7 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat CLAUDE_CODE_TMPDIR=$T/owseat/claude env -u TMPDIR $S -c $T/ow7.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow7/tmux/server" o7-oa && ok "up in own mode goes on with CLAUDE_CODE_TMPDIR set and TMPDIR unset" || { bad "up with TMPDIR unset (rc=$rc)"; ow_show; }
# ow_no_cc <socket>: true when the server's global environment has no CLAUDE_CODE_TMPDIR.
ow_no_cc() { ! tmux -S "$1" show-environment -g CLAUDE_CODE_TMPDIR 2>/dev/null | grep -q '^CLAUDE_CODE_TMPDIR='; }
ow_no_cc "$OWT/ow7/tmux/server" && ok "a seat's CLAUDE_CODE_TMPDIR does not reach a new own server when the seat's TMPDIR is unset" || bad "the seat's pair with TMPDIR unset: $(tmux -S "$OWT/ow7/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"
owr $T/ow7 $S -c $T/ow7.yaml down --yes
# The same seat with its TMPDIR changed to a folder under its own (a mktemp -d, say): its CLAUDE_CODE_TMPDIR stays
# out of the new server too.
ow_yaml $T/ow9.yaml o9 o9 own; mkdir -p $T/owseat/sub
owr $T/ow9 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat CLAUDE_CODE_TMPDIR=$T/owseat/claude TMPDIR=$T/owseat/sub $S -c $T/ow9.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow9/tmux/server" o9-oa && ow_no_cc "$OWT/ow9/tmux/server" \
  && ok "a seat's CLAUDE_CODE_TMPDIR does not reach a new own server when the seat's TMPDIR was changed" || { bad "the seat's pair with TMPDIR changed (rc=$rc): $(tmux -S "$OWT/ow9/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"; ow_show; }
# ow_usr_tmp <socket>: true when the server's TMPDIR is the per-user one the system gives a login (macOS), or it
# has none where there is no such folder (Linux).
ow_usr_tmp() { [ "$(tmux -S "$1" show-environment -g TMPDIR 2>/dev/null)" = "$(ow_tmp=$(user_temp_dir) && echo "TMPDIR=$ow_tmp")" ]; }
# Nor does that TMPDIR itself, a folder under the seat's (#645): the server gets the per-user one.
ow_usr_tmp "$OWT/ow9/tmux/server" && ok "a seat's TMPDIR changed to a folder under its own does not reach a new own server, which gets the per-user one (#645)" \
  || bad "the seat's TMPDIR under its folder reached the new server: $(tmux -S "$OWT/ow9/tmux/server" show-environment -g TMPDIR 2>&1)"
owr $T/ow9 $S -c $T/ow9.yaml down --yes
# The mark and the folders with a trailing slash (#645): "at or under" goes by whole path segments, so the slash
# changes nothing. A CLAUDE_CODE_TMPDIR under the seat's folder, other than its claude/, stays out too.
ow_yaml $T/ow10.yaml o10 o10 own; mkdir -p $T/owseat/sub2 $T/owseat/cc2
owr $T/ow10 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat/ CLAUDE_CODE_TMPDIR=$T/owseat/cc2/ TMPDIR=$T/owseat/sub2/ $S -c $T/ow10.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow10/tmux/server" o10-oa && ow_usr_tmp "$OWT/ow10/tmux/server" \
  && ok "with trailing slashes on the mark and on TMPDIR, a seat's TMPDIR under its folder does not reach a new own server (#645)" || { bad "the seat's TMPDIR with trailing slashes (rc=$rc): $(tmux -S "$OWT/ow10/tmux/server" show-environment -g TMPDIR 2>&1)"; ow_show; }
ow_no_cc "$OWT/ow10/tmux/server" && ok "a seat's CLAUDE_CODE_TMPDIR under its folder, not its claude/, does not reach a new own server (#645)" \
  || bad "the seat's CLAUDE_CODE_TMPDIR under its folder reached the new server: $(tmux -S "$OWT/ow10/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"
owr $T/ow10 $S -c $T/ow10.yaml down --yes
# Controls, from the same seat (#645). A sibling whose name starts with the seat folder's name is not under it: it
# is the user's own and reaches the server, a trailing slash on the mark or on it changing nothing. So does a
# TMPDIR elsewhere.
ow_yaml $T/ow11.yaml o11 o11 own; mkdir -p $T/owseat-other
owr $T/ow11 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat/ TMPDIR=$T/owseat-other/ $S -c $T/ow11.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow11/tmux/server" o11-oa && [ "$(tmux -S "$OWT/ow11/tmux/server" show-environment -g TMPDIR 2>/dev/null)" = "TMPDIR=$T/owseat-other/" ] \
  && ok "from a seat in own mode, a TMPDIR in a sibling folder named like the seat's (<seat>-other) reaches the new server as the user's own (#645)" || { bad "the sibling TMPDIR (rc=$rc): $(tmux -S "$OWT/ow11/tmux/server" show-environment -g TMPDIR 2>&1)"; ow_show; }
owr $T/ow11 $S -c $T/ow11.yaml down --yes
ow_yaml $T/ow12.yaml o12 o12 own; mkdir -p $T/owusr2
owr $T/ow12 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat TMPDIR=$T/owusr2 $S -c $T/ow12.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow12/tmux/server" o12-oa && [ "$(tmux -S "$OWT/ow12/tmux/server" show-environment -g TMPDIR 2>/dev/null)" = "TMPDIR=$T/owusr2" ] \
  && ok "from a seat in own mode, a TMPDIR of the user's own outside the seat's folder reaches the new server (#645)" || { bad "the user's TMPDIR from a seat (rc=$rc): $(tmux -S "$OWT/ow12/tmux/server" show-environment -g TMPDIR 2>&1)"; ow_show; }
owr $T/ow12 $S -c $T/ow12.yaml down --yes
# The same rule by where the disk takes each path, not only by its text (#676). A value that reaches the seat's
# folder through a link (owlnk links to it) is the seat's, and so is one spelled with //, . or ..: neither goes to the
# new server, which gets the per-user TMPDIR.
ln -s $T/owseat $T/owlnk; mkdir -p $T/owseat/sub3 $T/owseat/cc3 $T/owseat/sub4 $T/owseat/cc4 $T/owusr4
ow_yaml $T/ow13.yaml o13 o13 own
owr $T/ow13 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat CLAUDE_CODE_TMPDIR=$T/owlnk/cc3 TMPDIR=$T/owlnk/sub3 $S -c $T/ow13.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow13/tmux/server" o13-oa && ow_usr_tmp "$OWT/ow13/tmux/server" \
  && ok "a seat's TMPDIR that reaches its folder through a link does not reach a new own server (#676)" || { bad "the seat's TMPDIR through a link (rc=$rc): $(tmux -S "$OWT/ow13/tmux/server" show-environment -g TMPDIR 2>&1)"; ow_show; }
ow_no_cc "$OWT/ow13/tmux/server" && ok "a seat's CLAUDE_CODE_TMPDIR that reaches its folder through a link does not reach a new own server (#676)" \
  || bad "the seat's CLAUDE_CODE_TMPDIR through a link reached the new server: $(tmux -S "$OWT/ow13/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"
owr $T/ow13 $S -c $T/ow13.yaml down --yes
ow_yaml $T/ow14.yaml o14 o14 own
owr $T/ow14 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat CLAUDE_CODE_TMPDIR=$T/owusr4/../owseat/cc4 TMPDIR=$T//owseat/./sub4 $S -c $T/ow14.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow14/tmux/server" o14-oa && ow_usr_tmp "$OWT/ow14/tmux/server" \
  && ok "a seat's TMPDIR spelled with // and . does not reach a new own server (#676)" || { bad "the seat's TMPDIR spelled with // and . (rc=$rc): $(tmux -S "$OWT/ow14/tmux/server" show-environment -g TMPDIR 2>&1)"; ow_show; }
ow_no_cc "$OWT/ow14/tmux/server" && ok "a seat's CLAUDE_CODE_TMPDIR spelled with .. does not reach a new own server (#676)" \
  || bad "the seat's CLAUDE_CODE_TMPDIR spelled with .. reached the new server: $(tmux -S "$OWT/ow14/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"
owr $T/ow14 $S -c $T/ow14.yaml down --yes
# The mark itself through a link, and values whose folders are not there yet: each is decided by its deepest folder
# that exists, here the seat's (#676).
ow_yaml $T/ow15.yaml o15 o15 own
owr $T/ow15 CLAUDECODE=1 TEAM_TMPDIR=$T/owlnk/ CLAUDE_CODE_TMPDIR=$T/owseat/new5/cc TMPDIR=$T/owseat/new5/deeper $S -c $T/ow15.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow15/tmux/server" o15-oa && ow_usr_tmp "$OWT/ow15/tmux/server" \
  && ok "with the mark through a link, a seat's TMPDIR not made yet under its folder is decided by its deepest existing folder and does not reach a new own server (#676)" || { bad "the seat's TMPDIR not made yet, mark through a link (rc=$rc): $(tmux -S "$OWT/ow15/tmux/server" show-environment -g TMPDIR 2>&1)"; ow_show; }
ow_no_cc "$OWT/ow15/tmux/server" && ok "with the mark through a link, a seat's CLAUDE_CODE_TMPDIR not made yet under its folder does not reach a new own server (#676)" \
  || bad "the seat's CLAUDE_CODE_TMPDIR not made yet, mark through a link, reached the new server: $(tmux -S "$OWT/ow15/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"
owr $T/ow15 $S -c $T/ow15.yaml down --yes
# Controls (#676): a link to a folder of the user's own, and a value not made yet whose deepest existing folder is
# the user's, are the user's: each reaches the server as written.
ln -s $T/owusr2 $T/owlnk2; mkdir -p $T/owusr5
ow_yaml $T/ow16.yaml o16 o16 own
owr $T/ow16 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat CLAUDE_CODE_TMPDIR=$T/owusr5/new6/cc TMPDIR=$T/owlnk2 $S -c $T/ow16.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow16/tmux/server" o16-oa && [ "$(tmux -S "$OWT/ow16/tmux/server" show-environment -g TMPDIR 2>/dev/null)" = "TMPDIR=$T/owlnk2" ] \
  && ok "from a seat in own mode, a TMPDIR that links to a folder of the user's own reaches the new server as written (#676)" || { bad "the user's TMPDIR through a link (rc=$rc): $(tmux -S "$OWT/ow16/tmux/server" show-environment -g TMPDIR 2>&1)"; ow_show; }
[ "$(tmux -S "$OWT/ow16/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>/dev/null)" = "CLAUDE_CODE_TMPDIR=$T/owusr5/new6/cc" ] \
  && ok "from a seat in own mode, a CLAUDE_CODE_TMPDIR not made yet whose deepest existing folder is the user's reaches the new server (#676)" \
  || bad "the user's CLAUDE_CODE_TMPDIR not made yet: $(tmux -S "$OWT/ow16/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"
owr $T/ow16 $S -c $T/ow16.yaml down --yes
# A .. right after a folder that is not there, leading into the seat's (tl2 and sec on #682): the disk cannot
# resolve it, but a program that joins the path as text (Node's path.join) lands in the seat's folder. The value
# with ., .. and // resolved by its text is the seat's, so neither goes to the new server (#676).
ow_yaml $T/ow17.yaml o17 o17 own
owr $T/ow17 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat CLAUDE_CODE_TMPDIR=$T/owgone/../owseat/cc7 TMPDIR=$T/owgone/../owseat/sub7 $S -c $T/ow17.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow17/tmux/server" o17-oa && ow_usr_tmp "$OWT/ow17/tmux/server" \
  && ok "a seat's TMPDIR with a .. after a folder not made yet, leading into its folder, does not reach a new own server (#676)" || { bad "the seat's TMPDIR with a .. after a missing folder (rc=$rc): $(tmux -S "$OWT/ow17/tmux/server" show-environment -g TMPDIR 2>&1)"; ow_show; }
ow_no_cc "$OWT/ow17/tmux/server" && ok "a seat's CLAUDE_CODE_TMPDIR with a .. after a folder not made yet, leading into its folder, does not reach a new own server (#676)" \
  || bad "the seat's CLAUDE_CODE_TMPDIR with a .. after a missing folder reached the new server: $(tmux -S "$OWT/ow17/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"
owr $T/ow17 $S -c $T/ow17.yaml down --yes
# A .. right after a link is taken where the disk takes it (tl2 and sec on #682): owlnkin links to a folder inside
# the seat's, so <owlnkin>/.. is the seat's folder, though its text says the folder above. Neither value goes to
# the new server (#676).
mkdir -p $T/owseat/inner; ln -s $T/owseat/inner $T/owlnkin
ow_yaml $T/ow18.yaml o18 o18 own
owr $T/ow18 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat CLAUDE_CODE_TMPDIR=$T/owlnkin/../cc8 TMPDIR=$T/owlnkin/../sub8 $S -c $T/ow18.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow18/tmux/server" o18-oa && ow_usr_tmp "$OWT/ow18/tmux/server" \
  && ok "a seat's TMPDIR with a .. right after a link into its folder does not reach a new own server (#676)" || { bad "the seat's TMPDIR with a .. after a link (rc=$rc): $(tmux -S "$OWT/ow18/tmux/server" show-environment -g TMPDIR 2>&1)"; ow_show; }
ow_no_cc "$OWT/ow18/tmux/server" && ok "a seat's CLAUDE_CODE_TMPDIR with a .. right after a link into its folder does not reach a new own server (#676)" \
  || bad "the seat's CLAUDE_CODE_TMPDIR with a .. after a link reached the new server: $(tmux -S "$OWT/ow18/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"
owr $T/ow18 $S -c $T/ow18.yaml down --yes
# A .. after a folder that is not there, leading to a link into the seat's folder: only the copy resolved by its
# text, followed on the disk, finds the seat's folder (tl2 on #682).
ow_yaml $T/ow19.yaml o19 o19 own
owr $T/ow19 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat CLAUDE_CODE_TMPDIR=$T/owgone/../owlnk/cc9 TMPDIR=$T/owgone/../owlnk/sub9 $S -c $T/ow19.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow19/tmux/server" o19-oa && ow_usr_tmp "$OWT/ow19/tmux/server" \
  && ok "a seat's TMPDIR with a .. after a folder not made yet, leading to a link into its folder, does not reach a new own server (#676)" || { bad "the seat's TMPDIR with a .. after a missing folder to a link (rc=$rc): $(tmux -S "$OWT/ow19/tmux/server" show-environment -g TMPDIR 2>&1)"; ow_show; }
ow_no_cc "$OWT/ow19/tmux/server" && ok "a seat's CLAUDE_CODE_TMPDIR with a .. after a folder not made yet, leading to a link into its folder, does not reach a new own server (#676)" \
  || bad "the seat's CLAUDE_CODE_TMPDIR with a .. after a missing folder to a link reached the new server: $(tmux -S "$OWT/ow19/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"
owr $T/ow19 $S -c $T/ow19.yaml down --yes
# The seat's folder spelled in other letter case, where the volume does not tell case apart (macOS's default):
# the same folder on the disk, so the seat's (tl2 and sec on #682). It runs only where the two spellings are one
# folder (-ef), and is a skip elsewhere (a case-sensitive volume, as Linux's usually are).
if [ $T/OWSEAT -ef $T/owseat ]; then
  ow_yaml $T/ow20.yaml o20 o20 own
  owr $T/ow20 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat CLAUDE_CODE_TMPDIR=$T/OWSEAT/cc10 TMPDIR=$T/OWSEAT/sub10 $S -c $T/ow20.yaml up --no-view
  [ $rc = 0 ] && ow_up "$OWT/ow20/tmux/server" o20-oa && ow_usr_tmp "$OWT/ow20/tmux/server" && ow_no_cc "$OWT/ow20/tmux/server" \
    && ok "on a volume that does not tell letter case apart, a seat's TMPDIR and CLAUDE_CODE_TMPDIR spelled in other case do not reach a new own server (#676)" \
    || { bad "the seat's pair spelled in other case (rc=$rc): $(tmux -S "$OWT/ow20/tmux/server" show-environment -g TMPDIR 2>&1) $(tmux -S "$OWT/ow20/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"; ow_show; }
  owr $T/ow20 $S -c $T/ow20.yaml down --yes
else
  skip "on a volume that does not tell letter case apart, a seat's TMPDIR and CLAUDE_CODE_TMPDIR spelled in other case do not reach a new own server (#676)" "this volume tells letter case apart"
fi
# As mkdir -p reads a value with a part not made yet (tl and sec on #682, #687): it makes the folders one at a
# time, so a .. climbs out of a folder it just made to where that folder really is. owlnk7 links to owusr7/deep,
# and owusr7/owin7 links to the seat's folder: <owlnk7>/new/../../owin7/x is made inside the seat's folder, while
# its deepest existing folder (owusr7/deep) and its text ($T/owin7/x) both say the user's. Neither goes to the
# new server. Control: the same shape whose last link (owout7) leads to a folder of the user's own reaches the
# server as written.
mkdir -p $T/owusr7/deep; ln -s $T/owusr7/deep $T/owlnk7; ln -s $T/owseat $T/owusr7/owin7; ln -s $T/owusr2 $T/owusr7/owout7
ow_yaml $T/ow21.yaml o21 o21 own
owr $T/ow21 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat CLAUDE_CODE_TMPDIR=$T/owlnk7/new/../../owin7/cc21 TMPDIR=$T/owlnk7/new/../../owin7/sub21 $S -c $T/ow21.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow21/tmux/server" o21-oa && ow_usr_tmp "$OWT/ow21/tmux/server" \
  && ok "a seat's TMPDIR that mkdir -p makes inside its folder, by a .. out of a part not made yet past a link, does not reach a new own server (#687)" || { bad "the seat's TMPDIR as mkdir -p reads it (rc=$rc): $(tmux -S "$OWT/ow21/tmux/server" show-environment -g TMPDIR 2>&1)"; ow_show; }
ow_no_cc "$OWT/ow21/tmux/server" && ok "a seat's CLAUDE_CODE_TMPDIR that mkdir -p makes inside its folder, by a .. out of a part not made yet past a link, does not reach a new own server (#687)" \
  || bad "the seat's CLAUDE_CODE_TMPDIR as mkdir -p reads it reached the new server: $(tmux -S "$OWT/ow21/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"
owr $T/ow21 $S -c $T/ow21.yaml down --yes
ow_yaml $T/ow22.yaml o22 o22 own
owr $T/ow22 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat CLAUDE_CODE_TMPDIR=$T/owlnk7/new/../../owout7/cc22 TMPDIR=$T/owlnk7/new/../../owout7/sub22 $S -c $T/ow22.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow22/tmux/server" o22-oa && [ "$(tmux -S "$OWT/ow22/tmux/server" show-environment -g TMPDIR 2>/dev/null)" = "TMPDIR=$T/owlnk7/new/../../owout7/sub22" ] \
  && [ "$(tmux -S "$OWT/ow22/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>/dev/null)" = "CLAUDE_CODE_TMPDIR=$T/owlnk7/new/../../owout7/cc22" ] \
  && ok "a TMPDIR and CLAUDE_CODE_TMPDIR that mkdir -p makes in a folder of the user's own, past the same links, reach the new server as written (#687)" \
  || { bad "the user's pair as mkdir -p reads it (rc=$rc): $(tmux -S "$OWT/ow22/tmux/server" show-environment -g TMPDIR 2>&1) $(tmux -S "$OWT/ow22/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"; ow_show; }
owr $T/ow22 $S -c $T/ow22.yaml down --yes
# A deepest existing folder that cannot be entered (#687): the rule takes the folder above it, where the disk has
# it, not the text alone. owlock is a folder of the seat's with no permissions: <owlnk>/owlock/sub reaches it
# through the link to the seat's folder, and owlnklk links to it. Both are the seat's. A skip where the folder can
# still be entered (run as root).
mkdir -p $T/owseat/owlock; ln -s $T/owseat/owlock $T/owlnklk; chmod 000 $T/owseat/owlock
if ! (cd $T/owseat/owlock) 2>/dev/null; then
  ow_yaml $T/ow23.yaml o23 o23 own
  owr $T/ow23 CLAUDECODE=1 TEAM_TMPDIR=$T/owseat CLAUDE_CODE_TMPDIR=$T/owlnklk/cc23 TMPDIR=$T/owlnk/owlock/sub23 $S -c $T/ow23.yaml up --no-view
  [ $rc = 0 ] && ow_up "$OWT/ow23/tmux/server" o23-oa && ow_usr_tmp "$OWT/ow23/tmux/server" \
    && ok "a seat's TMPDIR whose deepest existing folder cannot be entered is decided by the folder above it and does not reach a new own server (#687)" || { bad "the seat's TMPDIR under a folder it cannot enter (rc=$rc): $(tmux -S "$OWT/ow23/tmux/server" show-environment -g TMPDIR 2>&1)"; ow_show; }
  ow_no_cc "$OWT/ow23/tmux/server" && ok "a seat's CLAUDE_CODE_TMPDIR through a link to a folder it cannot enter does not reach a new own server (#687)" \
    || bad "the seat's CLAUDE_CODE_TMPDIR through a link to a folder it cannot enter reached the new server: $(tmux -S "$OWT/ow23/tmux/server" show-environment -g CLAUDE_CODE_TMPDIR 2>&1)"
  owr $T/ow23 $S -c $T/ow23.yaml down --yes
else
  skip "a seat's TMPDIR whose deepest existing folder cannot be entered is decided by the folder above it and does not reach a new own server (#687)" "a folder with no permissions can still be entered here"
  skip "a seat's CLAUDE_CODE_TMPDIR through a link to a folder it cannot enter does not reach a new own server (#687)" "a folder with no permissions can still be entered here"
fi
chmod 755 $T/owseat/owlock

# CLAUDE_CODE_TMPDIR of the user's own, not a role's pair (#630): one that is not <TMPDIR>/claude reaches the new
# server, and so a pane of a seat whose tmpdir is inherit (ow_yaml's seats set none), as in default mode. A role's
# pair still does not: in the second team above (TMPDIR=$T/owseat with CLAUDE_CODE_TMPDIR=$T/owseat/claude) a new
# pane of its seat has no CLAUDE_CODE_TMPDIR. ow_pane_env <socket> <session> <name>: the value a new pane of that
# session gets, read by a window that writes it to a file and ends.
ow_pane_env() {
  local f=$T/ow-pane-env.$3; rm -f "$f"
  tmux -S "$1" new-window -d -t "=$2:" "printf '%s' \"\${$3-<unset>}\" > '$f'" 2>/dev/null || return 1
  local i=0; while [ ! -s "$f" ] && [ $i -lt 20 ]; do sleep 0.1; i=$((i + 1)); done
  cat "$f" 2>/dev/null
}
ow_yaml $T/ow8.yaml o8 o8 own
s8=$OWT/ow8/tmux/server
owr $T/ow8 TMPDIR=$T/owusr CLAUDE_CODE_TMPDIR=$T/owusr-cc $S -c $T/ow8.yaml up --no-view
[ $rc = 0 ] && [ "$(tmux -S "$s8" show-environment -g CLAUDE_CODE_TMPDIR 2>/dev/null)" = "CLAUDE_CODE_TMPDIR=$T/owusr-cc" ] && [ "$(ow_pane_env "$s8" o8-oa CLAUDE_CODE_TMPDIR)" = "$T/owusr-cc" ] \
  && ok "in own mode a CLAUDE_CODE_TMPDIR of the user's own reaches the new server and a pane of an inherit seat" || { bad "a user's CLAUDE_CODE_TMPDIR in own mode (rc=$rc, server: $(tmux -S "$s8" show-environment -g CLAUDE_CODE_TMPDIR 2>&1), pane: $(ow_pane_env "$s8" o8-oa CLAUDE_CODE_TMPDIR))"; ow_show; }
owr $T/ow8 $S -c $T/ow8.yaml down --yes
[ "$(ow_pane_env "$s2" o2-oa CLAUDE_CODE_TMPDIR)" = "<unset>" ] && ok "in own mode a role's temp folder pair does not reach a pane of a seat on the new server" || bad "the role's pair in a new pane of o2-oa: $(ow_pane_env "$s2" o2-oa CLAUDE_CODE_TMPDIR)"

# Stopping one team's server leaves the other's seats, and a bare kill-server (TMUX unset) ends neither.
env -u TMUX TMUX_TMPDIR=$T/owbare tmux new-session -d -s owdummy 2>/dev/null
env -u TMUX TMUX_TMPDIR=$T/owbare tmux kill-server 2>/dev/null; sleep 0.5
ow_up "$s1" o1-oa && ow_up "$s2" o2-oa && ok "a bare tmux kill-server with TMUX unset ends no seat of a team on its own server" || bad "a bare kill-server ended seats: o1-oa $(ow_up "$s1" o1-oa && echo up || echo gone), o2-oa $(ow_up "$s2" o2-oa && echo up || echo gone)"
[ -S "$s1" ] && tmux -S "$s1" kill-server 2>/dev/null; sleep 0.5
! ow_up "$s1" o1-oa && ow_up "$s2" o2-oa && ow_up "$s2" o2-ob && ok "stopping one team's server leaves the other team's seats running" || bad "after stopping o1's server: o2-oa $(ow_up "$s2" o2-oa && echo up || echo gone)"

# The other commands find the server from the team file alone, with TMUX and TMUX_TMPDIR unset. view --print
# runs no tmux: each pane's command names the socket. migrate may make no call: any it makes names it.
for c in "titles" "say ob hello-320" "flush ob" "attach oa" "view --print" "migrate"; do
  owr $T/ow2 $S -c $T/ow2.yaml $c
  case $c in
    "view --print") [ "$calls" = 0 ] && [ "$(echo "$out" | grep -o -F "tmux -S '$s2' attach -t '=o2-o" | wc -l | tr -d ' ')" = 2 ] ;;
    migrate) awk -F'\t' -v s="$s2" '$1 == "-V" { next } !($1 == "-S" && $2 == s) { n++ } END { exit n > 0 }' $T/ow.log ;;
    *) ow_one "$s2" ;;
  esac && ok "$c with tmux_server: own and TMUX unset: every tmux call names the team's socket" || { bad "$c's tmux calls in own mode"; ow_show; }
done
# attach from a pane of another tmux server (the user's own tmux): it switches no client of the team's server,
# and stops with the command to run from a plain terminal.
owr $T/ow2 "TMUX=$T/tmux/tmux-$(id -u)/default,1,0" $S -c $T/ow2.yaml attach oa
[ $rc -ne 0 ] && ! grep -q 'switch-client' $T/ow.log && echo "$out" | grep -qF "tmux -S '$s2' attach -t '=o2-oa:'" && echo "$out" | grep -qF "plain terminal" \
  && ok "attach from a pane of another tmux server switches no client, and gives the command to run from a plain terminal" || { bad "attach from another server's pane"; ow_show; }
# The SendMessage log hook: its settings name the team's socket, and a uds: address of o2-ob's pane process
# resolves to ob through it, with TMUX unset and TMUX_TMPDIR naming no folder.
grep -qF -- "--tmux-socket=$s2" $T/ow2/settings/oa.json && ok "the seats' log hook is given the team's socket, by its real path" || { bad "the log hook's arguments in own mode"; grep -o 'log_message.sh[^]]*' $T/ow2/settings/oa.json | head -2 | grep . || echo "no log_message.sh in $T/ow2/settings/oa.json: $(ls -l $T/ow2/settings/oa.json 2>&1)"; }
owpp=$(tmux -S "$s2" display-message -p -t '=o2-ob:' '#{pane_pid}' 2>/dev/null)
: > $T/ow-msg.log
printf '%s' '{"hook_event_name":"PostToolUse","tool_name":"SendMessage","tool_input":{"to":"uds:/x/'$owpp'.sock","message":"hello-320"},"tool_response":{"success":true}}' \
  | env -u TMUX TMUX_TMPDIR=$T/no-such-dir $SRC/lib/log_message.sh "--tmux-socket=$T/ow2/tmux/server" $T/ow-msg.log oa o2-oa=oa o2-ob=ob
[ -n "$owpp" ] && [ "$(cut -f3 $T/ow-msg.log)" = ob ] && ok "log_message.sh --tmux-socket resolves a uds: address on the team's server, with TMUX unset" || bad "log_message.sh --tmux-socket: '$(cat $T/ow-msg.log)' (pane pid '$owpp')"
# The live-test label is accepted where TEAM_STATE_DIR named the state folder: the say goes through, on the
# team's socket, and is logged as from live-test.
owr $T/ow2 TEAM_ROLE=live-test $S -c $T/ow2.yaml say ob hello-label-320
ow_one "$s2" && ! echo "$out" | grep -qF "TEAM_ROLE 'live-test'" && grep -F hello-label-320 $T/ow2/messages.log | cut -f2-3 | grep -qx "live-test	ob" \
  && ok "say as live-test is let through on a team's own server when TEAM_STATE_DIR named its state folder" || { bad "say as live-test with TEAM_STATE_DIR in own mode"; ow_show; }
# say from inside a seat of the team (TMUX and TMUX_PANE of its pane): the sender is that seat.
owsrv=$(tmux -S "$s2" display-message -p -t '=o2-oa:' '#{pid}' 2>/dev/null); owpane=$(tmux -S "$s2" display-message -p -t '=o2-oa:' '#{pane_id}' 2>/dev/null)
owr $T/ow2 "TMUX=$s2,$owsrv,0" "TMUX_PANE=$owpane" TEAM_ROLE=oa $S -c $T/ow2.yaml say ob hello-from-oa-320
ow_one "$s2" && grep -F hello-from-oa-320 $T/ow2/messages.log | cut -f2-3 | grep -qx "oa	ob" && ok "say from inside a seat on the team's own server sends as that seat, on its socket" || { bad "say from inside a seat in own mode"; ow_show; tail -2 $T/ow2/messages.log; }
# say from a pane of another tmux server (#322): the owner's own tmux, here a server at a socket in this run's
# folder, O. o2's seats run on their own server, s2. say runs inside a pane of O, so O is among its ancestors, and
# TMUX names O's socket, as tmux sets it in every pane. say reads O's sessions through that socket: with no team
# seat there it sends as owner; with one, or when it cannot read them, it refuses.
owo=$OWT/owo/s; mkdir -p -m 700 $OWT/owo
env -u TEAM_ROLE tmux -S "$owo" new-session -d -s owo-base "sleep 600"
# ow322 <name> [<env argument>...]: say ob hello-<name>-322 with TEAM_ROLE unset, in a new session on O, given
# those env arguments, with OW322_PRE (a folder and a colon) put first on its PATH when set; waits up to 30s for it
# to end, and sets rc and out.
ow322() { local n=$1 i; shift; rm -f "$T/ow322.rc" "$T/ow322.out"
  tmux -S "$owo" new-session -d -s "ow322-$n" "env -u TEAM_ROLE $* PATH='${OW322_PRE:-}$PATH' TMUX_GUARD_ROOTS='$T_TOP' TEAM_STATE_DIR='$T/ow2' TEAM_VIEW=0 '$S' -c '$T/ow2.yaml' say ob 'hello-$n-322' > '$T/ow322.out' 2>&1; echo \$? > '$T/ow322.rc'"
  for i in $(seq 1 150); do [ -s "$T/ow322.rc" ] && break; sleep 0.2; done
  rc=$(cat "$T/ow322.rc" 2>/dev/null); out=$(cat "$T/ow322.out" 2>/dev/null); }
# ow322_log <name>: the sender, receiver and outcome logged for that message.
ow322_log() { grep -F "hello-$1-322" $T/ow2/messages.log | cut -f2-4; }
ow322 owner
[ "$rc" = 0 ] && [ "$(ow322_log owner)" = "owner	ob	delivered" ] \
  && ok "say from a pane of a tmux server with no team seat (the owner's own tmux) sends as owner to a team on its own server" || { bad "say from the owner's own tmux (rc=$rc)"; echo "$out"; tail -2 $T/ow2/messages.log; }
# A seat of another team on that server: a session there sets TEAM_ROLE, as up sets it for every seat.
tmux -S "$owo" new-session -d -s owo-seat -e TEAM_ROLE=xx "sleep 600"
ow322 seat
[ "$rc" != 0 ] && [ "$(ow322_log seat)" = "?	ob	NOT-DELIVERED" ] && echo "$out" | grep -qF "where a team's seat runs (session 'owo-seat' sets TEAM_ROLE)" && echo "$out" | grep -qF "terminal outside tmux" \
  && ok "say from a pane of another tmux server where a team's seat runs is refused, naming that session" || { bad "say from a server with a seat (rc=$rc)"; echo "$out"; }
tmux -S "$owo" kill-session -t '=owo-seat' 2>/dev/null
# When say cannot tell, it refuses: TMUX unset, TMUX naming a socket with no server, and TMUX naming the team's
# own server, whose pid is not the ancestor's.
ow322 notmux -u TMUX
[ "$rc" != 0 ] && [ "$(ow322_log notmux)" = "?	ob	NOT-DELIVERED" ] && echo "$out" | grep -qF "TMUX names no socket" \
  && ok "say from a pane of another tmux server with TMUX unset is refused: it cannot tell what that server hosts" || { bad "say from another server with TMUX unset (rc=$rc)"; echo "$out"; }
ow322 nosock "TMUX=$OWT/owo/none,1,0"
[ "$rc" != 0 ] && [ "$(ow322_log nosock)" = "?	ob	NOT-DELIVERED" ] && echo "$out" | grep -qF "could not list the sessions of the server" \
  && ok "say from a pane of another tmux server whose socket TMUX names cannot be read is refused" || { bad "say with a TMUX socket that cannot be read (rc=$rc)"; echo "$out"; }
ow322 wrongsock "TMUX=$s2,1,0"
[ "$rc" != 0 ] && [ "$(ow322_log wrongsock)" = "?	ob	NOT-DELIVERED" ] && echo "$out" | grep -qF "is not the one this runs in" \
  && ok "say from a pane of another tmux server, with TMUX naming a different server, is refused" || { bad "say with TMUX naming another server (rc=$rc)"; echo "$out"; }
# TEAM_ROLE in O's global environment (tl on #841): a server a seat starts copies the seat's environment, TEAM_ROLE
# included, into its global environment, which show-environment -t does not show. say reads that too, and refuses.
tmux -S "$owo" set-environment -g TEAM_ROLE xx
ow322 global
tmux -S "$owo" set-environment -gu TEAM_ROLE
[ "$rc" != 0 ] && [ "$(ow322_log global)" = "?	ob	NOT-DELIVERED" ] && echo "$out" | grep -qF "whose global environment sets TEAM_ROLE" \
  && ok "say from a pane of another tmux server whose global environment sets TEAM_ROLE (one a seat started) is refused" || { bad "say from a server with TEAM_ROLE in its global environment (rc=$rc)"; echo "$out"; }
# A session on O whose environment cannot be read: a stand-in tmux first on PATH fails show-environment -t on O's
# socket alone, and runs the tmux it found on PATH (the guard) for every other call.
mkdir -p $T/ow322bin
printf '#!/bin/sh\nif [ "$1" = -S ] && [ "$2" = "%s" ]; then for a; do [ "$a" = -t ] && exit 1; done; fi\nexec %s "$@"\n' "$owo" "$(command -v tmux)" > $T/ow322bin/tmux; chmod 755 $T/ow322bin/tmux
OW322_PRE=$T/ow322bin: ow322 noenv
[ "$rc" != 0 ] && [ "$(ow322_log noenv)" = "?	ob	NOT-DELIVERED" ] && echo "$out" | grep -qF "say could not read the environment of session '" && echo "$out" | grep -qF "' on the tmux server this runs in" \
  && ok "say from a pane of another tmux server whose sessions' environment cannot be read is refused" || { bad "say with a session environment that cannot be read (rc=$rc)"; echo "$out"; }
[ -S "$owo" ] && tmux -S "$owo" kill-server 2>/dev/null

# A state path with a space and a quote: the team starts there, and the view's command reaches its server.
ow_yaml $T/ow4.yaml o4 o4 own
owq="$T/ow q'4"; s4="$OWT/ow q'4/tmux/server"
owr "$owq" $S -c $T/ow4.yaml up --no-view
ow_one "$s4" && ow_up "$s4" o4-oa && ok "up with a space and a quote in the state path: the seats run on the server in it" || { bad "up with a space and a quote in the state path"; ow_show; }
owr "$owq" $S -c $T/ow4.yaml view --print
# The pane's command as the view writes it into AppleScript, read back, then run with a stand-in tmux that
# records the socket it is given.
owv=$(printf '%s\n' "$out" | grep -o 'tmux -S .* attach -t .=o4-oa:.' | head -1 | ruby -e 'print STDIN.read.chomp.gsub(/\\(.)/, "\\1")')
mkdir -p $T/owvt; printf '#!/bin/sh\nprintf "%%s" "$2" > %s/owv.sock\n' $T > $T/owvt/tmux; chmod +x $T/owvt/tmux; rm -f "$T/owv.sock"
[ -n "$owv" ] && PATH=$T/owvt:$PATH sh -c "$owv" && [ "$(cat $T/owv.sock 2>/dev/null)" = "$s4" ] && ok "the view's command for a seat names its server's socket, a space and a quote in it, as the shell reads it" || bad "the view's command with a space and a quote: '$owv', socket given '$(cat $T/owv.sock 2>&1)'"
owr "$owq" $S -c $T/ow4.yaml down --yes; sleep 0.5
! tmux -S "$s4" has-session 2>/dev/null && ok "down with a space and a quote in the state path leaves no server" || bad "o4's server is still up"

# down: kills the sessions by name on the team's socket and nothing else; no server is left after the last.
owr $T/ow2 $S -c $T/ow2.yaml down --yes
sleep 0.5
ow_one "$s2" && ! grep -q 'kill-server' $T/ow.log && ! tmux -S "$s2" has-session 2>/dev/null && ! kill -0 "$(cat $T/ow2/tmux/server.pid 2>/dev/null || echo 999999999)" 2>/dev/null \
  && ok "down kills the sessions by name on the team's socket, with no kill-server, and no server is left" || { bad "down in own mode"; ow_show; }
owr $T/ow2 $S -c $T/ow2.yaml status
ow_one "$s2" && echo "$out" | grep -qF "tmux server: $s2, not running" && ok "status says when no server runs at the team's socket" || { bad "status with no server"; ow_show; }

# The throwaway-team rule in own mode: a team file outside teams/ is refused unless TEAM_STATE_DIR named its
# state folder, before any tmux call and before anything is written; --real-team overrides it.
ow_yaml $T/ow3.yaml o3 o3 own; printf 'state: %s/ow3st\n' $T >> $T/ow3.yaml
s3=$OWT/ow3st/tmux/server
owr3() { : > $T/ow.log; out=$(env -u TMUX -u TMUX_TMPDIR -u TEAM_STATE_DIR OW_LOG=$T/ow.log "PATH=$T/owtmux:$PATH" TEAM_VIEW=0 "$@" 2>&1 </dev/null); rc=$?; calls=$(grep -c . $T/ow.log); }
for c in "up --no-view" "down --yes" "say oa hi-320" "flush oa" "attach oa" "view --print" "titles"; do
  owr3 $S -c $T/ow3.yaml $c
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_STATE_DIR" && echo "$out" | grep -qF -- "--real-team" && [ ! -e $T/ow3st ] \
    && ok "$c with tmux_server: own, a team file outside teams/ and no TEAM_STATE_DIR is refused before any tmux call or write" || { bad "$c's throwaway refusal in own mode (rc=$rc)"; ow_show; }
done
# The same refusal for a file that leaves the key out (#323, sec on #895): own is the default now, so a copy of
# a real team's file without the key falls under the own-mode rule, never the default server's. Before #323 the
# rule was the default server's, which a private TMUX_TMPDIR passed: each command runs with one here, so the
# case fails on that rule's code by the tmux calls it makes, not only by the option's name.
ow_yaml $T/ow3k.yaml o3k o3k; printf 'state: %s/ow3kst\n' $T >> $T/ow3k.yaml; mkdir -p $T/ow3ktmp
ow3kf=""
for c in "up --no-view" "down --yes" "say oa hi-323" "flush oa" "attach oa" "view --print" "titles"; do
  owr3 TMUX_TMPDIR=$T/ow3ktmp $S -c $T/ow3k.yaml $c
  { [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_STATE_DIR" && echo "$out" | grep -qF -- "--real-team" && [ ! -e $T/ow3kst ]; } \
    || { ow3kf="$ow3kf [$c: rc=$rc calls=$calls]"; ow_show; }
done
! grep -qF tmux_server $T/ow3k.yaml && [ -z "$ow3kf" ] \
  && ok "a team file without sessions.tmux_server, outside teams/ and with no TEAM_STATE_DIR, is refused by up, down, say, flush, attach, view and titles before any tmux call or write (#323)" \
  || bad "the throwaway refusal of a team file without the key (#323):$ow3kf"
# TEAM_STATE_DIR naming the team file's own state folder is no throwaway run: a real team's seats carry the
# variable when the team was started with it, so a copy of the file used there would reach the real seats.
owr3 TEAM_STATE_DIR=$T/ow3st $S -c $T/ow3.yaml say oa hi-320
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF -- "--real-team" && ok "say is refused when TEAM_STATE_DIR names the team file's own state folder (own mode, a file outside teams/)" || { bad "say with TEAM_STATE_DIR on the file's own state folder"; ow_show; }
# The live-test label is refused where TEAM_STATE_DIR did not name another state folder (--real-team
# passes the throwaway rule, so the label's own rule is what answers).
owr3 TEAM_ROLE=live-test $S -c $T/ow3.yaml say --real-team oa hi-320
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_ROLE 'live-test'" && echo "$out" | grep -qF "TEAM_STATE_DIR" && ok "say as live-test is refused on a team's own server when TEAM_STATE_DIR did not name another state folder" || { bad "say as live-test without TEAM_STATE_DIR in own mode"; ow_show; }
# That refusal is logged in the folder the file names itself, which was not there: the folder's record is made
# with it, so the folder is this file's from its first file on and the next refusal is logged there too (#646).
owr3 TEAM_ROLE=live-test $S -c $T/ow3.yaml say --real-team oa hi15-646
[ -f $T/ow3st/team-file ] && [ ! -L $T/ow3st/team-file ] && [ "$(fs_mode $T/ow3st/team-file)" = 600 ] && [ "$(cat $T/ow3st/team-file)" -ef $T/ow3.yaml ] \
  && [ $rc -ne 0 ] && [ "$(grep -c "live-test	oa	NOT-DELIVERED	hi" $T/ow3st/messages.log 2>/dev/null)" = 2 ] \
  && ok "a refused say as live-test that makes the state folder its team file names itself makes the folder's record too, and a second refusal is logged there (#646)" \
  || { bad "the record of a state folder that a refused live-test say made (rc=$rc)"; ls -la $T/ow3st 2>&1 | head -6; cat $T/ow3st/messages.log 2>&1 | tail -3; ow_show; }
# A copy of a team file, used from a seat of the team (tl on #593): the seat carries TEAM_STATE_DIR, the team's
# state folder, which is not the copy's own, so the folder alone would let the copy reach the team's server.
# A shell that is a seat (TEAM_CONFIG another file) of the team whose state folder that is (TEAM_STATE_REAL) is
# refused; the same seat with its own file goes on, as a throwaway seat under test/live-env.sh does.
mkdir -p $T/owcp; cp $T/ow2.yaml $T/owcp/ow2.yaml
for c in "down --yes" "say ob hi-cp-320" "attach oa" "titles"; do
  owr $T/ow2 TEAM_ROLE=oa TEAM_CONFIG=$T/ow2.yaml TEAM_STATE_REAL=$OWT/ow2 $S -c $T/owcp/ow2.yaml $c
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "a seat of the team" \
    && ok "$c with a copy of the team file, from a seat of the team whose state folder it would use, is refused before any tmux call" || { bad "$c with a copy from a seat of the team (rc=$rc)"; ow_show; }
done
owr $T/ow2 TEAM_ROLE=oa TEAM_CONFIG=$T/ow2.yaml TEAM_STATE_REAL=$OWT/ow2 $S -c $T/ow2.yaml titles
[ $rc = 0 ] && ! echo "$out" | grep -qF "a seat of the team" && ok "the seat's own team file goes on from that seat" || { bad "titles with the seat's own file"; ow_show; }
# A socket folder that is no safe folder stops every command, with the reason, not only check and up.
owr $T/owop $S -c $T/ow1.yaml status
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "open to others" && ok "status is refused, with the reason, when the socket folder is open to others" || { bad "status with an unsafe socket folder"; ow_show; }
owr3 $S -c $T/ow3.yaml up --no-view --real-team
ow_one "$s3" && ow_up "$s3" o3-oa && ! echo "$out" | grep -qF "notice:" && ok "--real-team lets up go ahead for such a file, on the team's own server" || { bad "up --real-team in own mode"; ow_show; }
# The refused live-test label is still recorded in the team file's own state folder, as any refused attempt in a
# team's own message log, where the folder's record names that file (#646): up has just written it.
owr3 TEAM_ROLE=live-test $S -c $T/ow3.yaml say --real-team oa hi13-646
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_ROLE 'live-test'" && grep -F hi13-646 $T/ow3st/messages.log 2>/dev/null | cut -f2-4 | grep -qx "live-test	oa	NOT-DELIVERED" \
  && ok "say --real-team as live-test, refused in the team file's own state folder whose record names that file, is recorded in that folder's message log as before (#646)" \
  || { bad "the record of a refused live-test say in the team file's own state folder (rc=$rc)"; tail -2 $T/ow3st/messages.log 2>&1; ow_show; }
owr3 $S -c $T/ow3.yaml down --yes --real-team
sleep 0.5
! tmux -S "$s3" has-session 2>/dev/null && ok "down --yes --real-team stops that team, and no server is left" || bad "o3's server is still up"
# The override's name before 0.5.0 works for one release (#323): each command still goes past the throwaway rule
# with it, as an option (up, down) and as the first argument (say), and prints one notice naming --real-team.
ow_note() { [ "$(echo "$out" | grep -c -- 'notice: --default-socket is now --real-team')" = 1 ]; }
owr3 $S -c $T/ow3.yaml up --no-view --default-socket
ow_one "$s3" && ow_up "$s3" o3-oa && ow_note && ok "up --default-socket still goes ahead on the team's own server, with one notice naming --real-team (#323)" || { bad "up --default-socket and its notice (#323)"; ow_show; }
owr3 $S -c $T/ow3.yaml say --default-socket oa hi-323
[ "$calls" -gt 0 ] && ow_note && ! echo "$out" | grep -qF "looks like a throwaway team" \
  && ok "say --default-socket, its first argument, still passes the throwaway rule, with one notice naming --real-team (#323)" || { bad "say --default-socket and its notice (#323)"; ow_show; }
owr3 $S -c $T/ow3.yaml down --yes --default-socket
sleep 0.5
[ $rc = 0 ] && ow_note && ! tmux -S "$s3" has-session 2>/dev/null && ok "down --yes --default-socket still stops that team, with one notice naming --real-team (#323)" || { bad "down --default-socket and its notice (#323)"; ow_show; }

# test/live-env.sh down stops a team's own server, by its socket, before it removes the folder: else the
# server would run on with its socket gone.
LE=$SRC/test/live-env.sh
ow_yaml $T/ow5.yaml o5 o5 own
if le5=$($LE new 2>/dev/null) && [ -d "$le5" ]; then
  OW_LE=$le5 # for the exit trap of test/e2e.sh, should the run stop before down below
  s5=$(cd "$le5" && pwd -P)/state/tmux/server
  $LE run "$le5" env TEAM_VIEW=0 $S -c $T/ow5.yaml up --no-view >/dev/null 2>&1
  p5=$(cat "$le5/state/tmux/server.pid" 2>/dev/null)
  TMUX_GUARD_ROOTS=$le5 ow_up "$s5" o5-oa && [ -n "$p5" ] && ok "a team with tmux_server: own started under test/live-env.sh run is on the server in its state folder" || bad "o5 under live-env.sh: not on $s5 (pid '$p5')"
  # The environment's own run lock and its live-test label reach that server, as they reach the private one (#348, #115).
  case $(TMUX_GUARD_ROOTS=$le5 tmux -S "$s5" show-environment -g FABRIKITO_RUN_LOCK 2>&1) in FABRIKITO_RUN_LOCK=*/lock/run-exclusive.lock) ow_lk=1 ;; *) ow_lk= ;; esac
  [ -n "$ow_lk" ] && [ "$(TMUX_GUARD_ROOTS=$le5 tmux -S "$s5" show-environment -g TEAM_ROLE 2>&1)" = TEAM_ROLE=live-test ] && ok "a live test's run lock and its live-test label reach the team's own server" || bad "the live test's variables on o5's server: $(TMUX_GUARD_ROOTS=$le5 tmux -S "$s5" show-environment -g 2>&1 | grep -E '^(FABRIKITO_RUN_LOCK|TEAM_ROLE)=' | tr '\n' ' ')"
  # What down printed and its status are kept for the failure below: they say why a folder was left (#908).
  ow5_out=$($LE down "$le5" 2>&1); ow5_rc=$?; OW_LE=
  # Up to 30 seconds for the server's process to end, and no longer than it takes. It was 3 seconds, which is
  # short for a loaded CI runner: one failure there could not be told from a down that does not stop it (#908).
  ow5_i=0; while [ -n "$p5" ] && kill -0 "$p5" 2>/dev/null && [ $ow5_i -lt 60 ]; do sleep 0.5; ow5_i=$((ow5_i + 1)); done
  # What was left, by name: the server, the folder, or both (#908). The process's state is shown with it, since
  # a process that has ended and waits for its parent still answers kill -0.
  ow5_left=
  if [ -z "$p5" ]; then ow5_left="a server whose pid was never read"
  elif kill -0 "$p5" 2>/dev/null; then ow5_left="the server (pid $p5, alive after $((ow5_i / 2)) seconds: $(ps -p "$p5" -o stat= -o comm= 2>&1 | tr -s ' \n' ' '))"; fi
  [ ! -e "$le5" ] || ow5_left="${ow5_left:+$ow5_left, and }the folder $le5"
  if [ -z "$ow5_left" ]; then ok "test/live-env.sh down stops the team's own server before it removes the folder"
  else bad "test/live-env.sh down (rc=$ow5_rc) left $ow5_left"
    [ -z "$ow5_out" ] || printf '%s\n' "$ow5_out" | head -20
    # The folder's listing, with numbers for the owner and group (-n), not names.
    [ ! -e "$le5" ] || ls -lanR "$le5" 2>&1 | head -60
    # Only the server just seen alive, and still a tmux: a pid that has ended may be another process's by now.
    [ -n "$p5" ] && kill -0 "$p5" 2>/dev/null && ps -p "$p5" -o comm= 2>/dev/null | grep -q tmux && kill "$p5" 2>/dev/null; fi
else
  bad "test/live-env.sh new failed"
fi

# down's removal and a writer that the stop of the servers ends (#930). The team's memory watcher (#423,
# lib/resources.rb) writes its stop line when its session ends, opening <state>/resources.log with create, and
# nothing orders that write and down's rm: when the open lands after rm has unlinked the log and before it removes
# state/, the log is made again, rm fails with "Directory not empty" and the folder stays. With a real team that
# order is rare (0 of 310 runs), so here it is forced: the real watcher, started by hand on the environment's
# state folder with no tmux, and a stand-in rm first on PATH (down puts only the guard's folder before it). On its
# first call for the environment's folder (OW930_ENV) the stand-in unlinks the log, sends the watcher its HUP,
# waits for the stop line in the log made again, removes the rest as rm would have, and fails as rm does. Every
# other call is the real rm (OW930_RM). With OW930_MODE=never it removes nothing of that folder and fails each
# time. Each call for the folder is one line in OW930_LOG.
ow930_rm=$(command -v rm); mkdir -p $T/ow930bin
cat > $T/ow930bin/rm <<'OW930'
#!/bin/bash
last=; for a; do last=$a; done
[ "$last" = "$OW930_ENV" ] || exec "$OW930_RM" "$@"
echo call >> "$OW930_LOG"
if [ "${OW930_MODE:-}" = never ]; then echo "rm: $last/state: Directory not empty" >&2; exit 1; fi
[ ! -e "$OW930_MARK" ] || exec "$OW930_RM" "$@"
: > "$OW930_MARK"
"$OW930_RM" -f "$last/state/resources.log"
kill -HUP "$OW930_PID"
i=0; while ! grep -q 'memory watcher stopped' "$last/state/resources.log" 2>/dev/null && [ $i -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
if grep -q 'memory watcher stopped' "$last/state/resources.log" 2>/dev/null; then echo written > "$OW930_MARK"; fi
for e in "$last"/* "$last"/.[!.]* "$last"/state/* "$last"/state/.[!.]*; do
  case $e in "$last/state" | "$last/state/resources.log") continue ;; esac
  if [ -e "$e" ] || [ -L "$e" ]; then "$OW930_RM" -rf "$e"; fi
done
echo "rm: $last/state: Directory not empty" >&2
exit 1
OW930
chmod 755 $T/ow930bin/rm
# ow930_down <environment>: down with the stand-in rm, for that environment's folder as down resolves it.
ow930_down() {
  : > $T/ow930.log
  ow930_out=$(PATH=$T/ow930bin:$PATH OW930_RM=$ow930_rm OW930_ENV=$(cd "$1" && pwd -P) OW930_LOG=$T/ow930.log OW930_MARK=$T/ow930.mark OW930_PID=${ow930_p:-} OW930_MODE=${ow930_mode:-} $LE down "$1" 2>&1); ow930_rc=$?
  ow930_n=$(grep -c . $T/ow930.log)
}
if le6=$($LE new 2>/dev/null) && [ -d "$le6" ]; then
  OW_LE=$le6 # for the exit trap of test/e2e.sh, should the run stop before the folder is gone
  TEAM_WATCH_STATE=$(cd "$le6" && pwd -P)/state TEAM_WATCH_INTERVAL=60 ruby $SRC/lib/resources.rb watch >/dev/null 2>&1 &
  ow930_p=$!
  ow930_i=0; while ! grep -q 'memory watcher started' "$le6/state/resources.log" 2>/dev/null && [ $ow930_i -lt 100 ]; do sleep 0.1; ow930_i=$((ow930_i + 1)); done
  grep -q 'memory watcher started' "$le6/state/resources.log" 2>/dev/null || bad "test setup: the memory watcher started by hand wrote no start line in $le6/state/resources.log"
  # The watcher writes its start line before it sets its HUP trap: a short pause, so that the HUP of the stand-in
  # cannot land between the two and end the watcher with no stop line (a setup failure, never a false pass).
  sleep 0.2
  ow930_mode=; ow930_down "$le6"
  [ "$(cat $T/ow930.mark 2>/dev/null)" = written ] || bad "test setup: the memory watcher's stop line did not land once the removal had begun (down rc=$ow930_rc, $ow930_n calls of rm)"
  [ $ow930_rc = 0 ] && [ ! -e "$le6" ] && ok "test/live-env.sh down removes the folder and exits 0 when the memory watcher writes its stop line once the removal has begun (#930)" \
    || { bad "test/live-env.sh down with the memory watcher's stop line written during the removal (rc=$ow930_rc, $ow930_n calls of rm)"; printf '%s\n' "$ow930_out" | head -20; [ ! -e "$le6" ] || ls -lanR "$le6" 2>&1 | head -30; }
  # Two calls: the one the write spoiled and one more. down does not wait on after nothing is left.
  [ "$ow930_n" = 2 ] && ok "test/live-env.sh down ends its removal with the first try that leaves nothing (#930)" || bad "test/live-env.sh down called rm $ow930_n times for the folder, not 2"
  # A folder that was left goes with a down that has the real rm. The stand-in took its mark and its tmux/ with
  # the rest, and down refuses a folder without them, so they are put back first. The watcher ended at its HUP;
  # one still running is stopped once its state folder is gone, so that it writes nothing.
  if [ -d "$le6" ]; then
    [ -d "$le6/tmux" ] || mkdir "$le6/tmux"; [ -f "$le6/.live-env" ] || : > "$le6/.live-env"
    $LE down "$le6" >/dev/null 2>&1
    [ ! -e "$le6" ] || bad "test setup: $le6 is still there after a down with the real rm"
  fi
  kill -0 "$ow930_p" 2>/dev/null && kill "$ow930_p" 2>/dev/null; wait "$ow930_p" 2>/dev/null
  OW_LE=
else
  bad "test/live-env.sh new failed (#930, the stop line during the removal)"
fi
# A folder that down cannot remove (#930): it exits non-zero and names what is left, after a number of tries that
# has an end. The stand-in rm removes nothing here, each time. Exactly 10 calls: down's bound, so a change that
# raises the tries shows here even when it also drops the pause between them.
if le7=$($LE new 2>/dev/null) && [ -d "$le7" ]; then
  OW_LE=$le7
  echo kept > "$le7/state/ow930-kept"
  ow930_p=; ow930_mode=never; ow930_t=$SECONDS; ow930_down "$le7"; ow930_t=$((SECONDS - ow930_t)); ow930_mode=
  [ $ow930_rc -ne 0 ] && [ -f "$le7/state/ow930-kept" ] && printf '%s\n' "$ow930_out" | grep -qF "state/ow930-kept" && [ "$ow930_n" = 10 ] && [ $ow930_t -le 20 ] \
    && ok "test/live-env.sh down that cannot remove the folder exits non-zero and names what is left, after a bounded number of tries (#930)" \
    || { bad "test/live-env.sh down where rm removes nothing (rc=$ow930_rc, $ow930_n calls of rm, $ow930_t seconds)"; printf '%s\n' "$ow930_out" | head -20; }
  $LE down "$le7" >/dev/null 2>&1; OW_LE=
  [ ! -e "$le7" ] || bad "test setup: $le7 is still there after a down with the real rm"
else
  bad "test/live-env.sh new failed (#930, a folder that cannot be removed)"
fi

# check says so when another team file in teams/ has the same team:, which means the same state folder and,
# in own mode, the same server.
# TEAM_STATE_DIR names a folder of the run, as in the cases above. With none, check's state folder was the
# files' default, <install>/.state/o6, and the install here is the checkout the run started from (lib is a
# link into it): the socket's length then followed the checkout's path, and from a checkout with a long one
# check refused the socket and ended before the notice (#649). The notice does not depend on the variable:
# it compares the state folders the files name themselves.
mkdir -p $T/owinst/teams; cp $SRC/fabrikito $T/owinst/fabrikito; for p in lib roles plugin; do ln -s $SRC/$p $T/owinst/$p; done
ow_yaml $T/owinst/teams/a.yaml o6 o6a own; ow_yaml $T/owinst/teams/b.yaml o6 o6b own; ow_yaml $T/owinst/teams/c.yaml o7 o7 own
owr $T/ow6 $T/owinst/fabrikito -c $T/owinst/teams/a.yaml check
[ $rc = 0 ] && echo "$out" | grep -F "b.yaml" | grep -qF "same state folder" && ! echo "$out" | grep -qF "c.yaml" && ok "check names another team file in teams/ with the same team:, and the state folder they share" || { bad "check with two team files of one team: (rc=$rc)"; ow_show; }
# A subfolder of teams/ that cannot be listed (#646: the lookup enters subfolders): the list of team files is
# not whole, so check says that the comparison was not made, and does not leave its lines out without a word.
owlk="check says that the team files in teams/ could not be compared with this one when a subfolder there cannot be listed (#646)"
mkdir $T/owinst/teams/locked; chmod 000 $T/owinst/teams/locked
if ls $T/owinst/teams/locked >/dev/null 2>&1; then
  skip "$owlk" "this user lists a folder with no permission bits"
else
  owr $T/ow6 $T/owinst/fabrikito -c $T/owinst/teams/a.yaml check
  [ $rc = 0 ] && echo "$out" | grep -F "ATTENTION" | grep -F "same state folder" | grep -qF "could not be checked" && echo "$out" | grep -qF "ROLE " \
    && ok "$owlk" || { bad "$owlk (rc=$rc)"; echo "$out" | grep -i -E "ATTENTION|listed" | head -4; ow_show; }
fi
chmod 700 $T/owinst/teams/locked; rmdir "$T/owinst/teams/locked"

# A TEAM_STATE_DIR that names a real team's state folder is no state folder of its own (#633): a real team (a file
# in teams/) runs on its own server, and another team file outside teams/ with the same prefix and repository,
# run from the owner's shell with TEAM_STATE_DIR naming that team's folder, would reach its seats on that server.
# Its own state folder is another one, and no seat's variables are set, so only the files in teams/ tell it apart.
ow_yaml $T/owinst/teams/r.yaml o8 o8 own; printf 'state: %s/owr8\n' $T >> $T/owinst/teams/r.yaml
ow_yaml $T/owq8.yaml o9 o8 own
s8=$OWT/owr8/tmux/server
owr3 $T/owinst/fabrikito -c $T/owinst/teams/r.yaml up --no-view
ow_one "$s8" && ow_up "$s8" o8-ob || { bad "the real team in teams/ did not start on its own server (#633)"; ow_show; }
# up records in the state folder which team file started it (#646): a file of its own there, for the user alone.
# The record is compared as a file (-ef), not as text: the launcher may spell the path another way.
ow_recf() { [ -f "$1/team-file" ] && [ ! -L "$1/team-file" ] && [ "$(fs_mode "$1/team-file")" = 600 ] && [ "$(cat "$1/team-file")" -ef "$2" ]; }
ow_recf $T/owr8 $T/owinst/teams/r.yaml && ok "up records the team file that started the state folder, in a file there that only the user can read (#646)" \
  || { bad "up's record of the team file in the state folder"; ls -la $T/owr8 2>&1 | head -12; }
# A refused throwaway run leaves the other team's state folder as it was, byte for byte (#646).
# ow_snap <folder>: what the folder holds: every entry but a socket, with its kind (a link with its target), mode,
# size and time of last change, then a checksum of each regular file. A folder's time changes when an entry in it
# is made, renamed or removed, so a file that came and went shows too. Only a regular file is opened, so a FIFO
# there cannot hang it.
ow_snap() {
  [ -e "$1" ] || [ -L "$1" ] || { echo "not there"; return 0; }
  find "$1" ! -type s | LC_ALL=C sort | perl -MTime::HiRes -ne 'chomp; my @s = lstat($_) or next;
    my $k = -l _ ? "link to " . readlink($_) : -f _ ? "file " . $s[7] : -d _ ? "dir" : "other";
    my @h = Time::HiRes::lstat($_); printf "%s\t%s\t%o\t%.6f\n", $_, $k, $s[2] & 07777, $h[9] // $s[9]'
  find "$1" -type f -exec cksum {} + | LC_ALL=C sort
}
# ow_before <folder>: keeps its snapshot, once two taken 0.3 s apart agree (a write still under way, such as a
# seat that starts, is not the refused run's), and a copy of its message log. ow_same <folder>: neither changed
# since. ow_diff: what did, for a failed case.
ow_s0=""; ow_s1=""; ow_sd=""
ow_before() {
  local a b n=0
  ow_sd=$1
  a=$(ow_snap "$1")
  while [ $n -lt 30 ]; do sleep 0.3; b=$(ow_snap "$1"); [ "$a" = "$b" ] && break; a=$b; n=$((n+1)); done
  ow_s0=$a; ow_s1=""; rm -f "$T/ow.mlog"; [ ! -f "$1/messages.log" ] || cp "$1/messages.log" $T/ow.mlog
}
ow_same() {
  ow_s1=$(ow_snap "$1"); [ "$ow_s0" = "$ow_s1" ] || return 1
  if [ -f $T/ow.mlog ]; then cmp -s "$1/messages.log" $T/ow.mlog; else [ ! -e "$1/messages.log" ]; fi
}
ow_diff() { [ -n "$ow_s1" ] || ow_s1=$(ow_snap "$ow_sd"); echo "the state folder, before and after:"; diff <(echo "$ow_s0") <(echo "$ow_s1") | head -8; }
# ow_rec <state folder> <text>: the record of the team file that started the folder, written by hand.
ow_rec() { rmdir "$1/team-file" 2>/dev/null; rm -f "$1/team-file"; printf '%s\n' "$2" > "$1/team-file"; chmod 600 "$1/team-file"; }
# ow_wgone <state folder>: waits until the watcher of a team that stopped has recorded the stop and ended (#324),
# so the folder is at rest. Exit 1 of its probe is no watcher; 2 is one that has not written its pid yet.
ow_wgone() {
  local n=0 r
  while [ $n -lt 50 ]; do
    r=0; ruby $SRC/lib/server_watch.rb running "$1/watch" >/dev/null 2>&1 || r=$?
    [ $r = 1 ] && return 0
    sleep 0.2; n=$((n+1))
  done
  return 1
}
owr $T/owr8 TEAM_ROLE=live-test $T/owinst/fabrikito -c $T/owq8.yaml say ob hi-633
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "$T/owinst/teams/r.yaml" && ow_up "$s8" o8-ob && ! grep -qF hi-633 $T/owr8/messages.log 2>/dev/null \
  && ok "say as live-test with another team file and TEAM_STATE_DIR naming a real team's state folder is refused, naming that team's file, before any tmux call (#633)" || { bad "say as live-test into a real team's state folder (rc=$rc)"; ow_show; }
owr $T/owr8 $T/owinst/fabrikito -c $T/owq8.yaml down --yes
sleep 0.5
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "$T/owinst/teams/r.yaml" && ow_up "$s8" o8-oa && ow_up "$s8" o8-ob \
  && ok "down with another team file and TEAM_STATE_DIR naming a real team's state folder is refused, naming that team's file, and its seats stay up (#633)" || { bad "down into a real team's state folder (rc=$rc)"; ow_show; }
# The same run from another checkout of fabrikito, whose teams/ is empty (#633): it cannot know the real team's
# file, so the throwaway run's session check answers. The sessions there were started with another team file
# (TEAM_CONFIG), so they are not the throwaway team's, from the owner's shell or from a seat of a third team.
mkdir -p $T/owinst2/teams; cp $SRC/fabrikito $T/owinst2/fabrikito; for p in lib roles plugin; do ln -s $SRC/$p $T/owinst2/$p; done
# ow8_back: starts the real team again if a case before stopped it (on main, before #633), so each case stands alone.
ow8_back() { ow_up "$s8" o8-oa && ow_up "$s8" o8-ob && return; owr3 $T/owinst/fabrikito -c $T/owinst/teams/r.yaml up --no-view; }
ow8_back
# A line in the real team's message log, so "the log is as it was" compares a file that is there. Written by
# hand: a say with no TEAM_ROLE is refused where the run itself is in a pane of a tmux server, and as live-test
# it is refused in the team file's own state folder.
printf 'a line of the real team (real-646)\n' >> $T/owr8/messages.log; chmod 600 $T/owr8/messages.log
# From that checkout the record answers first (#646): the state folder says which team file started it, so the
# run is refused before any tmux call and before it writes anything there, whatever the command. The real team's
# seats stay up, and its state folder and message log are byte for byte what they were.
for c in "say ob hi6-646" "flush ob" "down --yes" "titles" "up --no-view"; do
  ow8_back; ow_before $T/owr8
  owr $T/owr8 $T/owinst2/fabrikito -c $T/owq8.yaml $c
  sleep 0.5
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "belongs to the team file $T/owinst/teams/r.yaml" && ow_up "$s8" o8-oa && ow_up "$s8" o8-ob && ow_same $T/owr8 \
    && ok "${c%% *} from another checkout, TEAM_STATE_DIR naming a state folder that a real team's file started, is refused by the folder's record before any tmux call, and the folder and its message log stay as they were (#646)" \
    || { bad "${c%% *} from another checkout into a state folder whose record names a real team's file (rc=$rc)"; ow_show; ow_diff; }
done
# A say or flush as a live test is checked the same way with --real-team (#646): the option lifts the
# refusal of a team file outside teams/, never the check that the state folder is the run's own. The seat's pane
# and the bytes it read (the stand-in's log of them) are as they were too.
ow8_pane() { tmux -S "$s8" capture-pane -p -t '=o8-ob:' 2>&1; }
ow8_keys() { cksum $T/keys-ob.log 2>&1; }
for c in "say --real-team ob hi7-646" "flush --real-team ob"; do
  ow8_back; ow_before $T/owr8; owp0=$(ow8_pane); owk0=$(ow8_keys)
  owr $T/owr8 TEAM_ROLE=live-test $T/owinst2/fabrikito -c $T/owq8.yaml $c
  sleep 0.5
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_ROLE 'live-test'" && echo "$out" | grep -qF "belongs to the team file $T/owinst/teams/r.yaml" \
    && [ "$(ow8_pane)" = "$owp0" ] && [ "$(ow8_keys)" = "$owk0" ] && ow_same $T/owr8 \
    && ok "${c%% *} --real-team as live-test from another checkout, TEAM_STATE_DIR naming a state folder that a real team's file started, is refused by the folder's record: the seat's pane, the folder and its message log stay as they were (#646)" \
    || { bad "${c%% *} --real-team as live-test into a state folder whose record names a real team's file (rc=$rc)"; ow_show; ow_diff; }
done
# The same where the folder is the one the copy names itself (#646): a copy of the real team's file, with its
# state:, and no TEAM_STATE_DIR. --real-team lifts the throwaway rule, and the label is refused. That
# refusal is recorded in the folder's message log only where the folder is this file's by its record (or
# nobody's yet): here the record names the real team's file, so the log is that team's and nothing is written.
cp $T/owinst/teams/r.yaml $T/owq8c.yaml
for c in "say --real-team ob hi12-646" "flush --real-team ob"; do
  ow8_back; ow_before $T/owr8; owp0=$(ow8_pane); owk0=$(ow8_keys)
  owr3 TEAM_ROLE=live-test $T/owinst2/fabrikito -c $T/owq8c.yaml $c
  sleep 0.5
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_ROLE 'live-test'" && echo "$out" | grep -qF "belongs to the team file $T/owinst/teams/r.yaml" \
    && [ "$(ow8_pane)" = "$owp0" ] && [ "$(ow8_keys)" = "$owk0" ] && ow_same $T/owr8 \
    && ok "${c%% *} --real-team as live-test from a copy of a real team's file, which names that team's state folder itself, is refused with nothing recorded: the seat's pane, the folder and its message log stay as they were (#646)" \
    || { bad "${c%% *} --real-team as live-test from a copy that names a real team's state folder itself (rc=$rc)"; ow_show; ow_diff; }
done
# With no record there (a team that a release before the record started), the folder may be another team's too.
rm -f "$T/owr8/team-file"; ow_before $T/owr8
owr3 TEAM_ROLE=live-test $T/owinst2/fabrikito -c $T/owq8c.yaml say --real-team ob hi14-646
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_ROLE 'live-test'" && echo "$out" | grep -qF "no record" && ow_same $T/owr8 \
  && ok "say --real-team as live-test from a copy that names itself a state folder with files and no record is refused with nothing recorded there (#646)" \
  || { bad "say --real-team as live-test from a copy that names itself a state folder with no record (rc=$rc)"; ow_show; ow_diff; }
ow_rec $T/owr8 $T/owinst/teams/r.yaml
# The cases from here to the hex copies are the session check's (#633). The record is set by hand to name the
# throwaway's file, as if that file had started the folder: the record then lets the run through, and only the
# team file the sessions were started with, the real team's, stands in its way.
ow_rec $T/owr8 $T/owq8.yaml
# A throwaway run makes the session check before say or flush writes anything (#646): a state folder whose
# sessions another team file started is that team's, so the refused attempt is not recorded in its message log,
# as a refusal between seats of one team is. It is on the caller's stderr only.
ow8_back; ow_before $T/owr8
owr $T/owr8 TEAM_ROLE=live-test $T/owinst2/fabrikito -c $T/owq8.yaml say ob hi2-633
[ $rc -ne 0 ] && echo "$out" | grep -qF "started with the team file $T/owinst/teams/r.yaml" && ow_up "$s8" o8-ob \
  && ! { grep -F hi2-633 $T/owr8/messages.log 2>/dev/null | grep -vqF NOT-DELIVERED; } \
  && ok "say as live-test from another checkout, TEAM_STATE_DIR naming a real team's state folder, is refused: the seat was started with another team file (#633)" || { bad "say as live-test from another checkout into a real team's state folder (rc=$rc)"; ow_show; }
ow_same $T/owr8 && ok "a throwaway say that the session check refuses writes nothing into the other team's state folder or message log (#646)" \
  || { bad "the other team's state folder after a throwaway say that the session check refused"; ow_diff; }
for c in "say ob hi5-646" "flush ob"; do
  ow8_back; ow_before $T/owr8
  owr $T/owr8 $T/owinst2/fabrikito -c $T/owq8.yaml $c
  sleep 0.5
  [ $rc -ne 0 ] && echo "$out" | grep -qF "started with the team file $T/owinst/teams/r.yaml" && ow_up "$s8" o8-ob && ow_same $T/owr8 \
    && ok "${c%% *} from the owner's shell in another checkout, refused by the session check, writes nothing into the other team's state folder or message log (#646)" \
    || { bad "${c%% *} from the owner's shell in another checkout, refused by the session check (rc=$rc)"; ow_show; ow_diff; }
done
# With --real-team as a live test the session check is made too (#646): the message is not typed into a
# seat that another team file started, and nothing is written.
for c in "say --real-team ob hi12-646" "flush --real-team ob"; do
  ow8_back; ow_before $T/owr8; owp0=$(ow8_pane); owk0=$(ow8_keys)
  owr $T/owr8 TEAM_ROLE=live-test $T/owinst2/fabrikito -c $T/owq8.yaml $c
  sleep 0.5
  [ $rc -ne 0 ] && echo "$out" | grep -qF "started with the team file $T/owinst/teams/r.yaml" && ow_up "$s8" o8-ob \
    && [ "$(ow8_pane)" = "$owp0" ] && [ "$(ow8_keys)" = "$owk0" ] && ow_same $T/owr8 \
    && ok "${c%% *} --real-team as live-test from another checkout is refused by the session check: the seat was started with another team file, and its pane, the state folder and the message log stay as they were (#646)" \
    || { bad "${c%% *} --real-team as live-test from another checkout, the session check (rc=$rc)"; ow_show; ow_diff; }
done
ow8_back
owr $T/owr8 $T/owinst2/fabrikito -c $T/owq8.yaml down --yes
sleep 0.5
[ $rc -ne 0 ] && echo "$out" | grep -qF "started with the team file $T/owinst/teams/r.yaml" && ow_up "$s8" o8-oa && ow_up "$s8" o8-ob \
  && ok "down from another checkout, TEAM_STATE_DIR naming a real team's state folder, is refused before any kill, and the seats stay up (#633)" || { bad "down from another checkout into a real team's state folder (rc=$rc)"; ow_show; }
for c in "down --yes" "titles"; do
  ow8_back
  owr $T/owr8 TEAM_ROLE=tx TEAM_CONFIG=$T/owt.yaml TEAM_STATE_REAL=$OWT/owtst $T/owinst2/fabrikito -c $T/owq8.yaml $c
  sleep 0.5
  [ $rc -ne 0 ] && echo "$out" | grep -qF "started with the team file $T/owinst/teams/r.yaml" && ow_up "$s8" o8-oa && ow_up "$s8" o8-ob \
    && ok "$c from a seat of a third team, TEAM_STATE_DIR naming a real team's state folder, is refused, and the seats stay up (#633)" || { bad "$c from a third team's seat into a real team's state folder (rc=$rc)"; ow_show; }
done
# The throwaway run's file comparison reads the hex copy of the team file when the session has one (#633 with
# #651): on tmux 3.0 to 3.4 the plain TEAM_CONFIG comes back changed when its path holds a $, so the hex copy is
# the one that says which file started the session. Here the two disagree, set by hand. ow_hex: hex_of's digits.
ow_hex() { printf '%s' "$1" | od -An -v -tx1 | tr -dc '0123456789abcdef'; }
ow8_back
# The plain copy names the throwaway's own file, the hex copy the real team's: refused, naming the real team's file.
tmux -S "$s8" set-environment -t '=o8-ob:' TEAM_CONFIG "$T/owq8.yaml"
owr $T/owr8 TEAM_ROLE=live-test $T/owinst2/fabrikito -c $T/owq8.yaml say ob hi3-633
[ $rc -ne 0 ] && echo "$out" | grep -qF "started with the team file $T/owinst/teams/r.yaml" && ! { grep -F hi3-633 $T/owr8/messages.log 2>/dev/null | grep -vqF NOT-DELIVERED; } \
  && ok "a throwaway run compares the hex copy of the session's team file, not the plain one: the plain copy naming its own file does not make another team's seat its own (#633, #651)" || { bad "the throwaway comparison with the plain copy naming its own file (rc=$rc)"; ow_show; }
tmux -S "$s8" set-environment -t '=o8-ob:' TEAM_CONFIG "$T/owinst/teams/r.yaml"
# The other way round, as on a tmux that printed the plain copy changed: the hex copy names the throwaway's file, so
# the session is its own, and the throwaway check does not refuse it.
tmux -S "$s8" set-environment -t '=o8-ob:' TEAM_CONFIG_HEX "$(ow_hex "$T/owq8.yaml")"
owr $T/owr8 TEAM_ROLE=live-test $T/owinst2/fabrikito -c $T/owq8.yaml say ob hi4-633
! echo "$out" | grep -qF "started with" && ! echo "$out" | grep -qF "another team's" \
  && ok "a throwaway run takes the session as its own when the hex copy names its file, whatever the plain copy says (#633, #651)" || { bad "the throwaway comparison with the hex copy naming its own file (rc=$rc)"; ow_show; }
tmux -S "$s8" set-environment -t '=o8-ob:' TEAM_CONFIG_HEX "$(ow_hex "$T/owinst/teams/r.yaml")"
ow_rec $T/owr8 $T/owinst/teams/r.yaml
owr3 $T/owinst/fabrikito -c $T/owinst/teams/r.yaml down --yes
ow_wgone $T/owr8

# The real team is down now, so no session of its own answers for its state folder: the record there does (#646).
# up from the other checkout, TEAM_STATE_DIR naming that folder, would write its files into it and start seats
# under the real team's session names, which that team's next up would take for its own.
# ow8_stop: stops whatever runs at the real team's socket (on main, before #646, the throwaway's up started seats
# there), with the file that started it, and waits for the watcher, so the next case finds the folder at rest.
ow8_stop() {
  if ow_up "$s8" o8-oa || ow_up "$s8" o8-ob; then
    owr $T/owr8 $T/owinst2/fabrikito -c $T/owq8.yaml down --yes --real-team
    owr3 $T/owinst/fabrikito -c $T/owinst/teams/r.yaml down --yes
  fi
  ow_wgone $T/owr8
}
ow_before $T/owr8
owr $T/owr8 $T/owinst2/fabrikito -c $T/owq8.yaml up --no-view
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "belongs to the team file $T/owinst/teams/r.yaml" && ! ow_up "$s8" o8-oa && ! ow_up "$s8" o8-ob && ow_same $T/owr8 \
  && ok "up from another checkout, TEAM_STATE_DIR naming the state folder of a real team that is down, is refused by the folder's record before any tmux call: no seat starts under that team's session names, and the folder and its message log stay as they were (#646)" \
  || { bad "up from another checkout into the state folder of a real team that is down (rc=$rc)"; ow_show; ow_diff; }
ow8_stop
# No record in a state folder that is not empty, or one that cannot be read, is refused the same way: the record
# is read only as a regular file with one name, so a link is not followed (this one leads to a file that names
# the throwaway's own team file) and a FIFO does not hang the run (the alarm ends a run that would wait on it).
printf '%s\n' "$T/owq8.yaml" > $T/owq8rec
for k in none link hardlink fifo folder text gone; do
  rmdir "$T/owr8/team-file" 2>/dev/null; rm -f "$T/owr8/team-file"
  case $k in
    none) kd="has no record of the team file that started it" ;;
    link) ln -s $T/owq8rec $T/owr8/team-file; kd="has a link for its record" ;;
    hardlink) ln $T/owq8rec $T/owr8/team-file; kd="has a file with a second name for its record" ;;
    fifo) mkfifo $T/owr8/team-file; kd="has a FIFO for its record" ;;
    folder) mkdir $T/owr8/team-file; kd="has a folder for its record" ;;
    text) printf 'owq8.yaml\n' > $T/owr8/team-file; kd="has a record that is no absolute path" ;;
    gone) printf '%s\n' "$T/ow-gone.yaml" > $T/owr8/team-file; kd="has a record that names a file that is not there" ;;
  esac
  ow_before $T/owr8; owt0=$(date +%s)
  owr $T/owr8 perl -e 'alarm 20; exec @ARGV' $T/owinst2/fabrikito -c $T/owq8.yaml up --no-view
  owt1=$(date +%s)
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && [ $((owt1 - owt0)) -lt 15 ] && echo "$out" | grep -qF "team-file" && ! ow_up "$s8" o8-oa && ! ow_up "$s8" o8-ob && ow_same $T/owr8 \
    && ok "up of a throwaway team is refused, before any tmux call and with nothing written, when the state folder TEAM_STATE_DIR names is not empty and $kd (#646)" \
    || { bad "up of a throwaway team into a state folder that is not empty and $kd (rc=$rc, $((owt1 - owt0)) s)"; ow_show; ow_diff; }
  ow8_stop
done
# A real team's up is not checked against the record (its file is in teams/): it writes its own, as a new file
# renamed into place, so a link there is replaced and never written through.
rmdir "$T/owr8/team-file" 2>/dev/null; rm -f "$T/owr8/team-file"; ln -s $T/owq8rec $T/owr8/team-file
owr3 $T/owinst/fabrikito -c $T/owinst/teams/r.yaml up --no-view
[ $rc = 0 ] && ow_up "$s8" o8-ob && ow_recf $T/owr8 $T/owinst/teams/r.yaml && [ "$(cat $T/owq8rec)" = "$T/owq8.yaml" ] \
  && ok "up replaces a link where its record of the team file goes with a file of its own, and does not write through the link (#646)" \
  || { bad "up's record of the team file over a link (rc=$rc)"; ls -la $T/owr8 2>&1 | head -12; cat $T/owq8rec; ow_show; }
ow8_stop
# A folder there is not replaced: up stops, before it starts a seat.
rm -f "$T/owr8/team-file"; mkdir $T/owr8/team-file
owr3 $T/owinst/fabrikito -c $T/owinst/teams/r.yaml up --no-view
[ $rc -ne 0 ] && echo "$out" | grep -qF "team-file" && ! ow_up "$s8" o8-oa && ! ow_up "$s8" o8-ob && [ -d $T/owr8/team-file ] \
  && ok "up stops, before it starts a seat, at a folder where its record of the team file goes (#646)" || { bad "up with a folder where its record of the team file goes (rc=$rc)"; ow_show; }
ow8_stop
ow_rec $T/owr8 $T/owinst/teams/r.yaml

# A team file in another checkout's teams/ is a real team's there, so the throwaway rule does not look at it, and
# TEAM_STATE_DIR can still name a state folder that is not its own (#694): the folder of a real team that is down,
# whose record names that team's file, or one with files and no record. up refuses both, unless --state-from-env
# says the folder is meant, before any tmux call and with nothing written there: it would have written its files
# into the other team's folder, replaced its record and started seats under its session names.
mkdir -p $T/owinst3/teams; cp $SRC/fabrikito $T/owinst3/fabrikito; for p in lib roles plugin; do ln -s $SRC/$p $T/owinst3/$p; done
ow_yaml $T/owinst3/teams/t694.yaml o694 o8 own; printf 'state: %s/ow694own\n' $T >> $T/owinst3/teams/t694.yaml
ow694() { owr "$1" $T/owinst3/fabrikito -c $T/owinst3/teams/t694.yaml "${@:2}"; }
# ow694_stop <state folder>: stops what this file's up started there (on main, before #694, it started seats in the
# real team's folder), waits for the watcher, and gives the real team's folder its record back.
ow694_stop() {
  local s="$OWT/${1#$T/}/tmux/server"
  if ow_up "$s" o8-oa || ow_up "$s" o8-ob; then ow694 "$1" down --yes --state-from-env; fi
  ow_wgone "$1"
  [ "$1" != $T/owr8 ] || ow_rec $T/owr8 $T/owinst/teams/r.yaml
}
# A record naming a file that is no longer there (the team file moved or renamed, or a folder from another host)
# reads as another team file's under TEAM_STATE_DIR, so it is refused too (sec on #694: fails closed).
for k in other moved none; do
  case $k in
    moved) ow_rec $T/owr8 $T/owgone/teams/r.yaml ;;
    none) rm -f "$T/owr8/team-file" ;;
  esac
  case $k in
    other) kd="whose record names another team file"; kw="belongs to the team file $T/owinst/teams/r.yaml" ;;
    moved) kd="whose record names a team file that is no longer there (moved or renamed)"; kw="belongs to the team file $T/owgone/teams/r.yaml" ;;
    none) kd="that is not empty and has no record of the team file that started it"; kw="has no record of the team file" ;;
  esac
  ow_before $T/owr8
  ow694 $T/owr8 up --no-view
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "$kw" && echo "$out" | grep -qF "$T/owr8" && echo "$out" | grep -qF -- "--state-from-env" \
    && ! ow_up "$s8" o8-oa && ! ow_up "$s8" o8-ob && ow_same $T/owr8 \
    && ok "up of a team file in teams/ is refused, before any tmux call and with nothing written, when TEAM_STATE_DIR names a state folder $kd: the refusal names the folder and says --state-from-env (#694)" \
    || { bad "up of a team file in teams/ into a state folder $kd (rc=$rc)"; ow_show; ow_diff; }
  ow694_stop $T/owr8
done
# --state-from-env says the folder is meant: up goes on, as before, and the folder's record then names this file.
ow694 $T/owr8 up --no-view --state-from-env
[ $rc = 0 ] && ow_up "$s8" o8-oa && ow_up "$s8" o8-ob && ow_recf $T/owr8 $T/owinst3/teams/t694.yaml \
  && ok "up --state-from-env of a team file in teams/ into a state folder whose record names another team file goes on, and records its own file there (#694)" \
  || { bad "up --state-from-env into a state folder whose record names another team file (rc=$rc)"; ow_show; }
ow694_stop $T/owr8
# --real-team takes a throwaway team file past the throwaway rule, not past this one (tl on #694): with it,
# a file outside teams/ is not a throwaway run, and TEAM_STATE_DIR naming another team's folder is refused the same way.
ow_yaml $T/t694d.yaml o694d o8 own
ow_before $T/owr8
owr $T/owr8 $S -c $T/t694d.yaml up --no-view --real-team
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "belongs to the team file $T/owinst/teams/r.yaml" && echo "$out" | grep -qF -- "--state-from-env" \
  && ! ow_up "$s8" o8-oa && ! ow_up "$s8" o8-ob && ow_same $T/owr8 \
  && ok "up --real-team of a team file outside teams/ is refused, before any tmux call and with nothing written, when TEAM_STATE_DIR names a state folder whose record names another team file (#694)" \
  || { bad "up --real-team into a state folder whose record names another team file (rc=$rc)"; ow_show; ow_diff; }
if ow_up "$s8" o8-oa || ow_up "$s8" o8-ob; then owr $T/owr8 $S -c $T/t694d.yaml down --yes --real-team --state-from-env; fi
ow_wgone $T/owr8; ow_rec $T/owr8 $T/owinst/teams/r.yaml
# An empty state folder, and the team file's own one (here with a file and no record), are taken as before.
mkdir $T/ow694e $T/ow694own; : > $T/ow694own/keep
for d in ow694e ow694own; do
  ow694 $T/$d up --no-view
  [ $rc = 0 ] && ow_up "$OWT/$d/tmux/server" o8-oa && ow_up "$OWT/$d/tmux/server" o8-ob && ow_recf $T/$d $T/owinst3/teams/t694.yaml \
    && ok "up of a team file in teams/ with TEAM_STATE_DIR naming $([ $d = ow694e ] && echo "an empty state folder" || echo "its own state folder, which holds a file and no record") starts its seats and records its file there, as before (#694)" \
    || { bad "up with TEAM_STATE_DIR naming $d (rc=$rc)"; ow_show; }
  ow694_stop $T/$d
done

# A control character in the state folder's path (#744): TEAM_STATE_DIR and the state: key refuse one, as the
# team file's path does (#708): the launcher prints that path in its messages and keeps it in records that hold
# one value to a line. Every command stops there, before any tmux call and with nothing written (the folder
# named is not made, and the team file's own state folder is as it was), and the refusal shows the value
# escaped, so the output holds no ESC byte.
ow_esc=$'\033'; ow_rlo=$'\342\200\256'
# ow_noraw <bytes>: the output of the last run holds none of them. ow_vis: ow_show for a case whose output may
# hold them, made visible.
ow_noraw() { ! printf '%s' "$out" | LC_ALL=C grep -qF -- "$1"; }
ow_vis() { ow_show 2>&1 | LC_ALL=C cat -v | LC_ALL=C cut -c1-600; }
mkdir -p $T/owinst4/teams $T/ow744own; cp $SRC/fabrikito $T/owinst4/fabrikito; for p in lib roles plugin; do ln -s $SRC/$p $T/owinst4/$p; done
: > $T/ow744own/keep
ow_yaml $T/owinst4/teams/t744.yaml o744 o74 own; printf 'state: %s/ow744own\n' $T >> $T/owinst4/teams/t744.yaml
ow744() { owr "$1" $T/owinst4/fabrikito -c $T/owinst4/teams/t744.yaml "${@:2}"; }
# ow744_down <state folder> <launcher> <team file> [<option>]: on the code before #744 the up of a case started
# seats in the folder it should have refused: stops them and waits for the watcher. With #744 the folder is not
# there, and this does nothing.
ow744_down() { [ -e "$1" ] || return 0; owr "$1" "$2" -c "$3" down --yes ${4:+"$4"}; ow_wgone "$1"; }
ow744e="$T/ow744e${ow_esc}[31mx"
ow_before $T/ow744own
# --state-from-env says the folder TEAM_STATE_DIR names is meant: it does not lift this refusal.
for c in "up --no-view" "up --no-view --state-from-env" "down --yes" "say ob hi-744" "flush ob" "migrate" "status" "titles" "pause"; do
  ow744 "$ow744e" $c
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_STATE_DIR holds a control character (shown escaped): $T/ow744e\\x1B[31mx" && ow_noraw "$ow_esc" \
    && [ ! -e "$ow744e" ] && [ ! -L "$ow744e" ] && ow_same $T/ow744own \
    && ok "$c with an ESC in TEAM_STATE_DIR is refused before any tmux call and with nothing written, and the refusal shows the value escaped (#744)" \
    || { bad "$c with an ESC in TEAM_STATE_DIR (rc=$rc)"; ow_vis; ow_diff | LC_ALL=C cat -v; }
done
ow744_down "$ow744e" $T/owinst4/fabrikito $T/owinst4/teams/t744.yaml --state-from-env
# A throwaway team, whose state folder TEAM_STATE_DIR always names, and a live test's say there.
ow_yaml $T/t744.yaml o744t o74 own
ow744t="$T/ow744t${ow_esc}[31mx"
for c in "up --no-view" "say ob hi-744t"; do
  if [ "$c" = "up --no-view" ]; then owr "$ow744t" $S -c $T/t744.yaml $c; else owr "$ow744t" TEAM_ROLE=live-test $S -c $T/t744.yaml $c; fi
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_STATE_DIR holds a control character (shown escaped): $T/ow744t\\x1B[31mx" && ow_noraw "$ow_esc" \
    && [ ! -e "$ow744t" ] && [ ! -L "$ow744t" ] \
    && ok "${c%% *} of a throwaway team$([ "${c%% *}" = say ] && echo ", as a live test,") with an ESC in TEAM_STATE_DIR is refused before any tmux call and with nothing written (#744)" \
    || { bad "${c%% *} of a throwaway team with an ESC in TEAM_STATE_DIR (rc=$rc)"; ow_vis; }
done
ow744_down "$ow744t" $S $T/t744.yaml
# The state: key of a real team's file, with no TEAM_STATE_DIR: the same refusal, naming the key.
ow_yaml $T/owinst4/teams/k744.yaml o744k o74 own; printf 'state: "%s/ow744k\\e[31mx"\n' $T >> $T/owinst4/teams/k744.yaml
ow744k="$T/ow744k${ow_esc}[31mx"
for c in "up --no-view" "down --yes" "say ob hi-744k" "status"; do
  owr3 $T/owinst4/fabrikito -c $T/owinst4/teams/k744.yaml $c
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "state holds a control character (shown escaped): $T/ow744k\\x1B[31mx" && ow_noraw "$ow_esc" \
    && [ ! -e "$ow744k" ] && [ ! -L "$ow744k" ] \
    && ok "$c with an ESC in the team file's state: key is refused before any tmux call and with nothing written, naming the key and showing the value escaped (#744)" \
    || { bad "$c with an ESC in the team file's state: key (rc=$rc)"; ow_vis; }
done
if [ -e "$ow744k" ]; then owr3 $T/owinst4/fabrikito -c $T/owinst4/teams/k744.yaml down --yes; ow_wgone "$ow744k"; fi
rm -f "$T/owinst4/teams/k744.yaml"
# Every message that prints the state folder, or a path in it, shows it escaped (#744). The refusal above leaves
# no control character to print, so these cases put a format character in the folder's name: U+202E, which
# turns the text after it right to left on a terminal. It is no control character, so a state folder may hold
# it, and the launcher's messages escape it as they do a control character (log_field).
ow744r="$T/ow744r${ow_rlo}x"; ow744rs="$T/ow744r\\xE2\\x80\\xAEx"
ow_yaml $T/t744u.yaml o744u o75 own; ow_yaml $T/t744v.yaml o744v o75 own
owr "$ow744r" $S -c $T/t744u.yaml up --no-view
[ $rc = 0 ] && ow_up "$OWT/ow744r${ow_rlo}x/tmux/server" o75-oa && ow_up "$OWT/ow744r${ow_rlo}x/tmux/server" o75-ob \
  && ok "a state folder with a format character (U+202E) in its name is taken, since that is no control character: up starts the seats there (#744)" \
  || { bad "up with U+202E in the state folder's name (rc=$rc)"; ow_vis; }
# say's lock for a seat, where something that is no regular file is at its name. The seat has to be at its
# claude first: until then say stops before the lock.
mkdir -p "$ow744r/say/ob.lock"
own=0; while :; do
  owr "$ow744r" TEAM_ROLE=live-test $S -c $T/t744u.yaml say ob hi-744c
  echo "$out" | grep -qF "has no claude process" && [ $own -lt 30 ] || break
  sleep 0.3; own=$((own+1))
done
[ $rc -ne 0 ] && echo "$out" | grep -qF "not delivered: $ow744rs/say/ob.lock is not a regular file" && ow_noraw "$ow_rlo" \
  && ok "say's notice of a lock that is no regular file shows the state folder escaped (#744)" || { bad "say's lock notice with U+202E in the state folder's name (rc=$rc)"; ow_vis; }
rmdir "$ow744r/say/ob.lock"
# The lock cannot be opened (#759): a file at its name that this user may not read or write. The shell's own
# error for the open names the lock as it is, format character included, so say shows only its own notice.
: > "$ow744r/say/ob.lock"; chmod 000 "$ow744r/say/ob.lock"
if [ -r "$ow744r/say/ob.lock" ]; then
  skip "say's notice of a lock it could not open shows the state folder escaped, and the shell's own error for the open is not shown (#759)" "this user reads a file with no permissions"
else
  owr "$ow744r" TEAM_ROLE=live-test $S -c $T/t744u.yaml say ob hi-759b
  [ $rc -ne 0 ] && echo "$out" | grep -qF "not delivered: could not open $ow744rs/say/ob.lock" && ow_noraw "$ow_rlo" \
    && ok "say's notice of a lock it could not open shows the state folder escaped, and the shell's own error for the open is not shown (#759)" \
    || { bad "say's notice of a lock it could not open, with U+202E in the state folder's name (rc=$rc)"; ow_vis; }
fi
rm -f "$ow744r/say/ob.lock"
# The session check of a throwaway run (#633): the record is set by hand to a second team file, whose say then
# finds seats that the first file started.
ow744rec=$(cat "$ow744r/team-file" 2>/dev/null)
ow_rec "$ow744r" $T/t744v.yaml
owr "$ow744r" $S -c $T/t744v.yaml say ob hi-744e
[ $rc -ne 0 ] && echo "$out" | grep -qF "started with the team file $T/t744u.yaml" && echo "$out" | grep -qF "the state folder TEAM_STATE_DIR names ($ow744rs)" && ow_noraw "$ow_rlo" \
  && ok "the session check's refusal of a throwaway say shows the state folder escaped (#744)" || { bad "the session check's refusal with U+202E in the state folder's name (rc=$rc)"; ow_vis; }
# The same refusal names the throwaway team's own file (#759): here that file's name holds U+202E, which is no
# control character, so the file is taken (#708 refuses only those).
ow759w="$T/t759${ow_rlo}w.yaml"; ow_yaml "$ow759w" o744w o75 own
ow_rec "$ow744r" "$ow759w"
owr "$ow744r" $S -c "$ow759w" say ob hi-759a
[ $rc -ne 0 ] && echo "$out" | grep -qF "started with the team file $T/t744u.yaml, not with this throwaway team's file ($T/t759\\xE2\\x80\\xAEw.yaml)" && ow_noraw "$ow_rlo" \
  && ok "the session check's refusal of a throwaway say shows the team file's own path escaped (#759)" || { bad "the session check's refusal with U+202E in the team file's name (rc=$rc)"; ow_vis; }
ow_rec "$ow744r" "$ow744rec"
owr "$ow744r" $S -c $T/t744u.yaml down --yes; ow_wgone "$ow744r"
# A state folder that cannot be made (#759): its parent takes no new folder. mkdir's own error names the folder
# as it is, so up, say and flush show their own message, with the path escaped, and not mkdir's.
mkdir -p $T/ow759p; chmod 500 $T/ow759p
ow759n="$T/ow759p/st${ow_rlo}x"; ow759ns="$T/ow759p/st\\xE2\\x80\\xAEx"
for c in "up --no-view" "say ob hi-759c" "flush ob"; do
  ow759k="${c%% *} where the state folder cannot be made shows its path escaped in a message of its own, and mkdir's own error is not shown (#759)"
  if [ -w $T/ow759p ]; then skip "$ow759k" "this user writes in a folder without the write permission"; continue; fi
  owr "$ow759n" $S -c $T/t744u.yaml $c
  [ $rc -ne 0 ] && echo "$out" | grep -qF "error: could not make the state folder $ow759ns" && ow_noraw "$ow_rlo" && [ ! -e "$ow759n" ] && ok "$ow759k" \
    || { bad "${c%% *} where the state folder, with U+202E in its name, cannot be made (rc=$rc)"; ow_vis; }
done
chmod 700 $T/ow759p
# up's inner folders and the notes folder (#778): the message says which step failed, creating the folder or
# taking group and other permission off it, and names the folder escaped. up writes its record in the state
# folder just before, so either step fails for real only where that folder stops taking a write between two
# writes of one command. Here a stand-in mkdir and chmod, first on PATH, fail without a word for the one path
# OW778_FAIL names (the call's last argument) and are the real tool for every other call. up stops there, before
# it starts anything.
mkdir -p $T/ow778bin
for c in mkdir chmod; do
  printf '#!/bin/sh\nfor a; do :; done\n[ "${OW778_FAIL:-}" = "%s $a" ] && exit 1\nexec %s "$@"\n' $c "$(command -v $c)" > $T/ow778bin/$c; chmod 755 $T/ow778bin/$c
done
ow778="$T/ow778${ow_rlo}x"; ow778s="$T/ow778\\xE2\\x80\\xAEx"
for c in "mkdir settings" "chmod settings" "mkdir notes" "chmod notes"; do
  ow778f=${c#* }; ow778w="an inner folder"; [ $ow778f != notes ] || ow778w="the notes folder"
  owr "$ow778" "PATH=$T/ow778bin:$T/owtmux:$PATH" "OW778_FAIL=${c%% *} $ow778/$ow778f" $S -c $T/t744u.yaml up --no-view
  if [ ${c%% *} = mkdir ]; then
    [ $rc -ne 0 ] && echo "$out" | grep -qF "error: could not make the folder $ow778s/$ow778f" && ! echo "$out" | grep -qF "could not take group and other permission off" \
      && ow_noraw "$ow_rlo" && [ ! -e "$ow778/$ow778f" ] && ok "up where $ow778w cannot be made says that creating it failed, with its path escaped (#778)" \
      || { bad "up where $ow778w, in a state folder with U+202E in its name, cannot be made (rc=$rc)"; ow_vis; }
  else
    [ $rc -ne 0 ] && echo "$out" | grep -qF "error: could not take group and other permission off $ow778s/$ow778f" && ! echo "$out" | grep -qF "could not make the folder" \
      && ow_noraw "$ow_rlo" && [ -d "$ow778/$ow778f" ] && ok "up where $ow778w is there and its permission cannot be changed says that, with its path escaped (#778)" \
      || { bad "up where the permission of $ow778w, in a state folder with U+202E in its name, cannot be changed (rc=$rc)"; ow_vis; }
  fi
done
# The claude copy's folder, and what up writes into the state folder for a seat (#790): each step that fails
# stops up with a message of fabrikito's own that names the step and the path escaped, and neither the shell's
# error for a redirect nor a tool's own (rm, chmod), which name the path as it is. In the state folder of the
# cases above, which has U+202E in its name and where up has started nothing yet. The failures are real ones
# where a folder's mode or a folder at a file's name brings one about. For the rest, the stand-in chmod above,
# and a stand-in rm that puts a folder at the path OW790_DIR names once it has removed it: what is written
# there next fails, as it would had the name been taken between the two steps.
printf '#!/bin/sh\nhit=\nfor a; do [ -n "${OW790_DIR:-}" ] && [ "$a" = "$OW790_DIR" ] && hit=1; done\n%s "$@"; rc=$?\n[ -z "$hit" ] || %s "$OW790_DIR"\nexit $rc\n' "$(command -v rm)" "$(command -v mkdir)" > $T/ow778bin/rm; chmod 755 $T/ow778bin/rm
ow790cv=$(basename "$(ls -d $T/ow1/bin/claude-* | head -1)"); ow790s="$OWT/ow778${ow_rlo}x/tmux/server"
# ow790u <OW778_FAIL> <OW790_DIR> [<role>]: up there with the stand-ins first on PATH.
ow790u() { owr "$ow778" "PATH=$T/ow778bin:$T/owtmux:$PATH" "OW778_FAIL=$1" "OW790_DIR=$2" $S -c $T/t744u.yaml up --no-view ${3:+"$3"}; }
# ow790_is <the case> <the message, up to the path> <the path under the state folder> [<what follows the path>]:
# the last up stopped with that message, showed no byte of U+202E, no error of the shell or of a tool, and
# started no seat.
ow790_is() {
  [ $rc -ne 0 ] && echo "$out" | grep -qF "error: $2 $ow778s/$3${4:-}" && ow_noraw "$ow_rlo" && ! echo "$out" | grep -q -i -E "permission denied|is a directory|line [0-9]+:" \
    && ! ow_up "$ow790s" o75-oa && ok "$1 (#790)" || { bad "not so: $1 (rc=$rc)"; ow_vis; }
}
ow790u "mkdir $ow778/bin/$ow790cv" ""
ow790_is "up where the claude copy's folder cannot be made says that creating it failed, with its path escaped" "could not copy claude to" "bin/$ow790cv" " (cannot create the folder)"
[ ! -e "$ow778/bin/$ow790cv" ] || bad "the claude copy's folder is there after the mkdir that was to fail"
ow790u "chmod $ow778/bin/$ow790cv" ""
ow790_is "up where the claude copy's folder is there and its permission cannot be changed says that, and not that it could not be created" "could not copy claude to" "bin/$ow790cv" " (the folder is there, but group and other permission could not be taken off it)"
# .how, beside the copy: a folder at its name (rm refuses it), then a name taken after the old file is removed.
mkdir "$ow778/bin/$ow790cv/.how"; ow790u "" ""
ow790_is "up where the old note of how claude was copied cannot be removed says so, with its path escaped" "could not remove the old file" "bin/$ow790cv/.how"
rmdir "$ow778/bin/$ow790cv/.how"; rm -f "$ow778/bin/$ow790cv/claude"
ow790u "" "$ow778/bin/$ow790cv/.how"
ow790_is "up where the note of how claude was copied cannot be written says so, with its path escaped" "could not write" "bin/$ow790cv/.how" ", which says how claude was copied"
# The copy made there has no .how: removed, so that the next up makes one with it.
rmdir "$ow778/bin/$ow790cv/.how"; rm -f "$ow778/bin/$ow790cv/claude"
# A seat's settings, prompt and launch script, each in a folder that takes no new file. The prompt's message
# names both steps, as it cannot tell a render that failed from a write that did (#807).
for c in "settings oa.json the settings file" "prompts oa.md the prompt" "launch oa.sh the launch script"; do
  ow790d=${c%% *}; c=${c#* }; ow790f=${c%% *}; ow790w=${c#* }
  ow790k="up where a seat's ${ow790w#the } cannot be written says so, with its path escaped"
  ow790m="could not write $ow790w"; [ "$ow790d" != prompts ] || ow790m="could not render or write $ow790w"
  chmod 500 "$ow778/$ow790d"
  if [ -w "$ow778/$ow790d" ]; then skip "$ow790k (#790)" "this user writes in a folder without the write permission"
  else ow790u "" ""; ow790_is "$ow790k" "$ow790m" "$ow790d/$ow790f"; fi
  chmod 700 "$ow778/$ow790d"
done
# The kickoff is in the prompt's folder and written after it, so no mode fails its write alone: the stand-in rm.
ow790u "" "$ow778/prompts/oa.kickoff"
ow790_is "up where a seat's kickoff cannot be written says so, with its path escaped" "could not write the kickoff" "prompts/oa.kickoff"
rmdir "$ow778/prompts/oa.kickoff"
# A prompt that cannot be rendered (#807): a stand-in ruby first on PATH fails the render call alone, with a
# message of its own, and runs the real ruby for every other call. up's message names the render as well as
# the write, after ruby's own.
mkdir -p $T/ow807bin
printf '#!/bin/sh\nfor a; do [ "$a" = render ] && { echo "ow807: the render failed" >&2; exit 1; }; done\nexec %s "$@"\n' "$(command -v ruby)" > $T/ow807bin/ruby; chmod 755 $T/ow807bin/ruby
owr "$ow778" "PATH=$T/ow807bin:$T/ow778bin:$T/owtmux:$PATH" "OW778_FAIL=" "OW790_DIR=" $S -c $T/t744u.yaml up --no-view
echo "$out" | grep -qF "ow807: the render failed" || bad "the stand-in ruby did not fail the render (rc=$rc)"
ow790_is "up where a seat's prompt cannot be rendered says it could not render or write it, with its path escaped" "could not render or write the prompt" "prompts/oa.md"
# The old file of each, which up removes first: a folder at its name.
for c in settings/oa.json prompts/oa.md prompts/oa.kickoff launch/oa.sh; do
  rm -f "$ow778/$c"; mkdir "$ow778/$c"; ow790u "" ""
  ow790_is "up where what is at $c cannot be removed says so, with its path escaped" "could not remove the old file" "$c"
  rmdir "$ow778/$c"
done
# The mode of the two that get one after they are written.
ow790u "chmod $ow778/settings/oa.json" ""
ow790_is "up where a seat's settings file cannot be made read-only says so, with its path escaped" "could not make the settings file" "settings/oa.json" " read-only"
ow790u "chmod $ow778/launch/oa.sh" ""
ow790_is "up where a seat's launch script cannot be made runnable says so, with its path escaped" "could not make the launch script" "launch/oa.sh" " runnable"
# After those, an up with nothing in its way starts a seat there, with each file as up leaves it.
ow790u "" "" oa
[ $rc = 0 ] && ow_up "$ow790s" o75-oa && [ "$(fs_mode "$ow778/settings/oa.json")" = 444 ] && [ "$(fs_mode "$ow778/launch/oa.sh")" = 700 ] && [ "$(fs_mode "$ow778/prompts/oa.md")" = 600 ] \
  && [ -s "$ow778/prompts/oa.md" ] && [ -s "$ow778/prompts/oa.kickoff" ] && [ -s "$ow778/bin/$ow790cv/.how" ] && [ "$(cat "$ow778/tmux/server.pid" 2>/dev/null)" = "$(tmux -S "$ow790s" display-message -p '#{pid}' 2>/dev/null)" ] \
  && ok "up in the state folder of those refusals starts a seat, with its settings, prompt, kickoff, launch script and the server's pid written (#790)" || { bad "up after the refused writes of #790 (rc=$rc)"; ow_vis; ls -l "$ow778/settings" "$ow778/launch" "$ow778/prompts" 2>&1 | LC_ALL=C cat -v; }
# The server's pid file: the socket folder takes no new file once the server runs. The seat whose session was
# made is started all the same (a session left at a shell would be skipped by the next up as one that exists),
# then up stops, and starts no later seat.
ow790k="up where the server's pid file cannot be written starts the seat whose session it made, then stops with a message that shows the path escaped and says to run up again"
chmod 500 "$ow778/tmux"
if [ -w "$ow778/tmux" ]; then skip "$ow790k (#790)" "this user writes in a folder without the write permission"
else
  owr "$ow778" $S -c $T/t744u.yaml up --no-view ob
  [ $rc -ne 0 ] && echo "$out" | grep -qF "error: could not write the tmux server's pid file $ow778s/tmux/server.pid" && ow_noraw "$ow_rlo" && ! echo "$out" | grep -q -i -E "permission denied|line [0-9]+:" \
    && echo "$out" | grep -qF ". Make that folder writable, then run the same up command again: it starts the seats this run did not reach, and does what this run left undone" \
    && ! echo "$out" | grep -qF " up again (" \
    && echo "$out" | grep -q "^start  ob:" && ow_up "$ow790s" o75-ob && [ -z "$(ls "$ow778/tmux" | grep '^server\.pid\.')" ] && ok "$ow790k (#790)" || { bad "up where the socket folder takes no pid file (rc=$rc)"; ow_vis; }
fi
chmod 700 "$ow778/tmux"
owr "$ow778" $S -c $T/t744u.yaml down --yes; ow_wgone "$ow778"
# up's line for a team file in teams/ whose state folder comes from the environment (#759): it names the team
# file, here one whose name holds U+202E. up stops at its first look at the folder (a link where it would make
# settings/), after that line and before it starts anything; --state-from-env as the folder has no record.
ow759a="$T/owinst4/teams/t759${ow_rlo}a.yaml"; ow_yaml "$ow759a" o759a o77 own
mkdir -p $T/ow759e && ln -s $T/ow759-nowhere $T/ow759e/settings
owr $T/ow759e $T/owinst4/fabrikito -c "$ow759a" up --no-view --state-from-env
[ $rc -ne 0 ] && echo "$out" | grep -F "ATTENTION" | grep -qF "TEAM_STATE_DIR in the environment, not from the team file $T/owinst4/teams/t759\\xE2\\x80\\xAEa.yaml, which is in" \
  && echo "$out" | grep -qF "is not a real folder" && ow_noraw "$ow_rlo" && [ ! -e $T/ow759-nowhere ] && [ ! -e $T/ow759e/prompts ] \
  && ok "up's line for a team file in teams/ with the state folder from the environment shows the team file's path escaped (#759)" \
  || { bad "up's ATTENTION line with U+202E in the team file's name (rc=$rc)"; ow_vis; }
rm -f "$ow759a"
# The folder fabrikito is installed in, with U+202E in its name (sec on #759): a team file in its teams/ then
# has it in its path, and so has every message that names teams/ there. A copy of the launcher in such a folder:
# up's line above, check's line for the install, and a live test's say that TEAM_STATE_DIR takes to the state
# folder of a team file in that teams/ (the reason names the file and teams/), then the same where teams/ could
# not be read whole (a subfolder that cannot be listed).
ow759i="$T/owinst5${ow_rlo}x"; ow759is="$T/owinst5\\xE2\\x80\\xAEx"
mkdir -p "$ow759i/teams" $T/ow759r; cp $SRC/fabrikito "$ow759i/fabrikito"; for p in lib roles plugin; do ln -s $SRC/$p "$ow759i/$p"; done
ow_yaml "$ow759i/teams/t.yaml" o759i o78 own
ow_yaml "$ow759i/teams/r.yaml" o759r o79 own; printf 'state: %s/ow759r\n' $T >> "$ow759i/teams/r.yaml"
ow_yaml $T/t759q.yaml o759q o79 own
mkdir -p $T/ow759f && ln -s $T/ow759-nowhere2 $T/ow759f/settings
owr $T/ow759f "$ow759i/fabrikito" -c "$ow759i/teams/t.yaml" up --no-view --state-from-env
[ $rc -ne 0 ] && echo "$out" | grep -F "ATTENTION" | grep -qF "not from the team file $ow759is/teams/t.yaml, which is in $ow759is/teams/ (where real teams are kept)" \
  && echo "$out" | grep -qF "is not a real folder" && ow_noraw "$ow_rlo" && [ ! -e $T/ow759-nowhere2 ] && [ ! -e $T/ow759f/prompts ] \
  && ok "up's line for a team file in teams/ with the state folder from the environment shows the folder of teams/ escaped (#759)" \
  || { bad "up's ATTENTION line with U+202E in the install folder's name (rc=$rc)"; ow_vis; }
owr3 "$ow759i/fabrikito" -c "$ow759i/teams/t.yaml" check
[ $rc = 0 ] && echo "$out" | grep -qxF "install   : $ow759is (not a git checkout)" && ow_noraw "$ow_rlo" \
  && ok "check's line for the install shows its folder escaped (#759)" || { bad "check from an install folder with U+202E in its name (rc=$rc)"; ow_vis; }
owr $T/ow759r TEAM_ROLE=live-test "$ow759i/fabrikito" -c $T/t759q.yaml say --real-team ob hi-759r
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_STATE_DIR names the state folder of the team file $ow759is/teams/r.yaml in $ow759is/teams/, a real team's" \
  && ow_noraw "$ow_rlo" && [ -z "$(ls -A $T/ow759r)" ] \
  && ok "a live test's say that TEAM_STATE_DIR takes to a real team's state folder is refused with that team's file and teams/ escaped (#759)" \
  || { bad "a live test's say into the state folder of a team file in an install folder with U+202E in its name (rc=$rc)"; ow_vis; }
ow759lk="a live test's say where the team files in teams/ could not be compared is refused with the folder of teams/ escaped (#759)"
mkdir "$ow759i/teams/locked"; chmod 000 "$ow759i/teams/locked"
if ls "$ow759i/teams/locked" >/dev/null 2>&1; then
  skip "$ow759lk" "this user lists a folder with no permission bits"
else
  owr $T/ow759r TEAM_ROLE=live-test "$ow759i/fabrikito" -c $T/t759q.yaml say --real-team ob hi-759l
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "the team files in $ow759is/teams/ could not be compared with TEAM_STATE_DIR" && ow_noraw "$ow_rlo" && [ -z "$(ls -A $T/ow759r)" ] \
    && ok "$ow759lk" || { bad "$ow759lk (rc=$rc)"; ow_vis; }
fi
chmod 700 "$ow759i/teams/locked"; rmdir "$ow759i/teams/locked"
# A seat's team file with U+202E in its name (TEAM_CONFIG, which a seat carries): a live test's say with another
# team file, from that seat, into the state folder the seat carries, names the seat's file in its reason.
ow759s="$T/t759s${ow_rlo}a.yaml"; ow_yaml "$ow759s" o759s o79 own; mkdir -p $T/ow759s
owr $T/ow759s TEAM_ROLE=live-test "TEAM_CONFIG=$ow759s" $S -c $T/t759q.yaml say --real-team ob hi-759s
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "this shell is a seat of the team whose state folder TEAM_STATE_DIR names (its team file is $T/t759s\\xE2\\x80\\xAEa.yaml)" \
  && ow_noraw "$ow_rlo" && [ -z "$(ls -A $T/ow759s)" ] \
  && ok "a live test's say from a seat of another team file is refused with the seat's team file escaped (#759)" \
  || { bad "a live test's say from a seat whose team file has U+202E in its name (rc=$rc)"; ow_vis; }
rm -f "$ow759s"
# say's notices of a message log it cannot write: a folder at its name, then a link.
ow744l="$T/ow744l${ow_rlo}x"; ow744ls="$T/ow744l\\xE2\\x80\\xAEx"
mkdir -p "$ow744l/messages.log"; ow_rec "$ow744l" $T/t744u.yaml
owr "$ow744l" TEAM_ROLE=live-test $S -c $T/t744u.yaml say ob hi-744d
[ $rc -ne 0 ] && echo "$out" | grep -qF "record could not be written to $ow744ls/messages.log (the message was not delivered)" && ow_noraw "$ow_rlo" \
  && ok "say's notice of a record it could not write shows the message log's path escaped (#744)" || { bad "say's notice of an unwritable log with U+202E in the state folder's name (rc=$rc)"; ow_vis; }
rmdir "$ow744l/messages.log"; ln -s $T/ow744-elsewhere "$ow744l/messages.log"
owr "$ow744l" TEAM_ROLE=live-test $S -c $T/t744u.yaml say ob hi-744d2
[ $rc -ne 0 ] && echo "$out" | grep -qF "not delivered: $ow744ls/messages.log is a symlink, a FIFO or a hard link" && echo "$out" | grep -qF "record could not be written to $ow744ls/messages.log, a symlink, a FIFO or a hard link" \
  && ow_noraw "$ow_rlo" && [ ! -e $T/ow744-elsewhere ] \
  && ok "say's refusal to write through a link at the message log shows the log's path escaped, in both of its lines (#744)" || { bad "say's refusal of a link at the message log with U+202E in the state folder's name (rc=$rc)"; ow_vis; }
# A live test's say where TEAM_STATE_DIR names a folder that is not its own, by each thing its record can be:
# none, another team file's, and one up did not write (here a link).
ow744a="$T/ow744a${ow_rlo}x"; ow744as="$T/ow744a\\xE2\\x80\\xAEx"
mkdir -p "$ow744a"; : > "$ow744a/keep"
for k in none other link; do
  case $k in
    none) kw="is not empty and has no record of the team file that started it ($ow744as/team-file)" ;;
    other) ow_rec "$ow744a" $T/t744v.yaml; kw="belongs to the team file $T/t744v.yaml, which started it (its record: $ow744as/team-file)" ;;
    link) rm -f "$ow744a/team-file"; ln -s $T/ow744-nowhere "$ow744a/team-file"; kw="the record of the team file that started the state folder TEAM_STATE_DIR names ($ow744as/team-file) is not one up wrote" ;;
  esac
  ow_before "$ow744a"
  owr "$ow744a" TEAM_ROLE=live-test $S -c $T/t744u.yaml say --real-team ob hi-744a
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_ROLE 'live-test'" && echo "$out" | grep -qF "$kw" && ow_noraw "$ow_rlo" && ow_same "$ow744a" \
    && ok "a live test's say that TEAM_STATE_DIR takes to a folder not its own (record: $k) is refused with the folder's path escaped (#744)" \
    || { bad "a live test's say into a state folder with U+202E in its name that is not its own (record: $k, rc=$rc)"; ow_vis; ow_diff | LC_ALL=C cat -v; }
done
# The same reason in a refusal that was escaped before (die): it is escaped once, not twice.
owr "$ow744a" $S -c $T/t744u.yaml say ob hi-744a2
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "($ow744as/team-file)" && ! echo "$out" | grep -qF '\\x' && ow_noraw "$ow_rlo" \
  && ok "a refusal that was escaped before shows the state folder's path escaped once, not twice (#744)" || { bad "the throwaway refusal with U+202E in the state folder's name (rc=$rc)"; ow_vis; }
# The folder the team file names itself (state:), with files and no record, then empty: the refusal of the
# live-test label names the folder, then the team's socket in it.
ow_yaml $T/t744b.yaml o744b o76 own; printf 'state: "%s/ow744b\\u202Ex"\n' $T >> $T/t744b.yaml
ow744b="$T/ow744b${ow_rlo}x"; ow744bs="$T/ow744b\\xE2\\x80\\xAEx"
mkdir -p "$ow744b"; : > "$ow744b/keep"; ow_before "$ow744b"
owr3 TEAM_ROLE=live-test $S -c $T/t744b.yaml say --real-team ob hi-744b
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "the state folder this team file names itself ($ow744bs) is not empty and has no record of the team file that started it ($ow744bs/team-file)" \
  && ow_noraw "$ow_rlo" && ow_same "$ow744b" \
  && ok "a live test's say in the folder its team file names itself, which has files and no record, is refused with the folder's path escaped (#744)" \
  || { bad "a live test's say in a state: folder with U+202E in its name and no record (rc=$rc)"; ow_vis; ow_diff | LC_ALL=C cat -v; }
rm -f "$ow744b/keep"
owr3 TEAM_ROLE=live-test $S -c $T/t744b.yaml say --real-team ob hi-744f
[ $rc -ne 0 ] && echo "$out" | grep -qF "addresses the team's own server ($OWT/ow744b\\xE2\\x80\\xAEx/tmux/server)" && ow_noraw "$ow_rlo" \
  && ok "the refusal of the live-test label on a team's own server shows the socket's path escaped (#744)" || { bad "the live-test refusal with U+202E in the socket's path (rc=$rc)"; ow_vis; }
# The messages no case here brings up (a lock that could not be opened or taken) are read in the source: with
# the escaped form taken out, no line of a message (an echo, a reason kept for one, the name state_record_ok is
# given for the folder) names the state folder, the message log, the team's socket or a seat's lock as it is.
# Left out: what is no message (the functions that print a path or its length for their caller, up's list of
# folders, the two lines up writes into a seat's launch script, quoted for the shell), the default server's
# socket, which is not in the state folder, and the reason die prints, which die escapes.
# Since #759 the team file's path is read for too, and a name written ${STATE} is read as $STATE is. A printf
# is read as well, in a second reading with rules of its own, so that the first finds all it did before: a
# printf whose own arguments name one of them (up to the next ; & or |: what follows is another command's),
# with the file the line writes to (>> "$LOG") taken out first, as it is no part of what is printed, and
# without a line that is a die, whose text may hold a printf.
# Read for as well (sec on #759): a seat's team file (SEAT_CONFIG) and the folder fabrikito is installed in
# (HERE), which is in the path of every team file in its teams/. Left out there: the line that runs a program
# of the install (lib/run_exclusive.rb) and prints what that says, not the path.
# What this reading does not see: a printf whose arguments are on a continuation line, a value printed through
# another function or through a variable set from one of these names, and what a tool prints itself. The cases
# above bring up the messages they can.
ow_srcscan() {
  local s v='\$\{?(STATE|LOG|TMUX_SOCK|CONFIG|SEAT_CONFIG|HERE)\}?([^_A-Za-z0-9]|$)'
  s=$(sed -E 's/\$\(log_field "[^"]*"\)//g')
  { printf '%s\n' "$s" | grep -n -E "(echo \"|WHY=\"|why=\"|state_record_ok \").*$v|LOCK_WHY=\"[^\"]*\\\$\\{?f\\}?([^_A-Za-z0-9]|\$)" \
      | grep -v -E '^[0-9]+:setup_(mark|pending)\(\) \{ echo "\$STATE/setup/|for a in \$[gh]dirs; do echo "\$STATE/\$a"; done|the default server for this shell, socket \$TMUX_SOCK|why="the socket path \$TMUX_SOCK is too long|echo "run lock  : \$\(ruby "\$HERE/lib/run_exclusive\.rb" '
    printf '%s\n' "$s" | sed -E 's/[0-9]*>>?[ ]*"[^"]*"//g' | grep -n -E "printf [^;&|]*$v" \
      | grep -v -E '^[0-9]+: +(\[ [^]]*\] \|\| )?die "|^[0-9]+:sock_len\(\) \{ printf |^[0-9]+: +printf .  (--append-system-prompt )?"\$\(cat %q\)".*"\$STATE/prompts/\$r\.'
  } | sort -t: -k1,1n -u
}
osrc=$(ow_srcscan < $S)
[ -z "$osrc" ] && ok "no message in the launcher's source names the state folder, the message log, the team's socket, a seat's lock or the team file unescaped (#744, #759)" \
  || { bad "the launcher's source prints the state folder, a path in it, a team file or the install folder unescaped in a message"; echo "$osrc" | cut -c1-150; }
# The reading itself, on lines written for it: each form of a raw print is found (the first seven lines), and a
# line that escapes the value, names it only in a later command, or is a die (which escapes) is not (the rest).
cat > $T/ow759src <<'OWSRC'
  echo "the state folder ${STATE}/x is not there"
  printf 'the message log %s\n' "$LOG" >&2
  printf '%s is the socket\n' "${TMUX_SOCK}"
  echo "started with the team file $CONFIG"
  why="no record in ${STATE}/team-file"
  echo "its team file is $SEAT_CONFIG"
  WHY="the team files in $HERE/teams/ could not be compared"
  echo "the state folder $(log_field "$STATE"), its log $(log_field "${LOG}")"
  printf '%s\n' "$(log_field "$CONFIG")"
  printf '%s' "$x" > "$t" && touch "$STATE/say/$1"
  echo "its team file is $(log_field "$SEAT_CONFIG"), in $(log_field "$HERE/teams")/"
  [ $rc != 2 ] || die "the socket $(printf '%q' "$u") could not be resolved, and the team file is outside $HERE/teams/"
OWSRC
osrc=$(ow_srcscan < $T/ow759src)
[ "$(printf '%s\n' "$osrc" | cut -d: -f1 | tr '\n' ' ')" = "1 2 3 4 5 6 7 " ] \
  && ok "the reading of the launcher's source finds a raw print written \${STATE} or with printf, and of the team file, and passes an escaped one (#759)" \
  || { bad "the reading of the launcher's source, on lines written for it"; printf '%s\n' "$osrc" | cut -c1-150; }

# A throwaway team in a state folder of its own still runs, from a checkout whose teams/ holds other teams' files
# (#646; the lookup there must not take an unrelated folder for a real team's), and its up records its team file.
sq=$OWT/owq8st/tmux/server
owr $T/owq8st $T/owinst/fabrikito -c $T/owq8.yaml up --no-view
[ $rc = 0 ] && ow_one "$sq" && ow_up "$sq" o8-oa && ow_up "$sq" o8-ob && ow_recf $T/owq8st $T/owq8.yaml \
  && ok "up of a throwaway team in a state folder of its own passes from a checkout whose teams/ holds other teams' files, and records its team file there (#646)" \
  || { bad "up of a throwaway team in a state folder of its own, from a checkout with files in teams/ (rc=$rc)"; ls -la $T/owq8st 2>&1 | head -12; ow_show; }
# The record is compared with the run's team file as files, not as text: one that names the file through a link
# is still the run's own.
ln -s $T/owq8.yaml $T/owq8ln.yaml; ow_rec $T/owq8st $T/owq8ln.yaml
owr $T/owq8st TEAM_ROLE=live-test $T/owinst/fabrikito -c $T/owq8.yaml say ob hi8-646
[ $rc = 0 ] && grep -F hi8-646 $T/owq8st/messages.log 2>/dev/null | grep -v -F NOT-DELIVERED | grep -qF delivered \
  && ok "a throwaway say passes when the state folder's record names its team file through a link: the files are compared, not the text of their paths (#646)" \
  || { bad "a throwaway say with a record that names its team file through a link (rc=$rc)"; ow_show; }
ow_rec $T/owq8st $T/owq8.yaml
owr $T/owq8st $T/owinst/fabrikito -c $T/owq8.yaml down --yes
ow_wgone $T/owq8st
# Another throwaway team's file, with the same session prefix, is refused there, whatever the command, and the
# folder stays as it was: say and flush record nothing in a message log that is another team's.
ow_yaml $T/owq9.yaml o9b o8 own
for c in "up --no-view" "say ob hi9-646" "flush ob"; do
  ow_before $T/owq8st
  owr $T/owq8st $T/owinst/fabrikito -c $T/owq9.yaml $c
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "belongs to the team file $T/owq8.yaml" && ! ow_up "$sq" o8-oa && ! ow_up "$sq" o8-ob && ow_same $T/owq8st \
    && ok "${c%% *} of a throwaway team, TEAM_STATE_DIR naming the state folder another throwaway team's file started, is refused by the folder's record, and the folder and its message log stay as they were (#646)" \
    || { bad "${c%% *} of a throwaway team into another throwaway team's state folder (rc=$rc)"; ow_show; ow_diff; }
  if ow_up "$sq" o8-oa || ow_up "$sq" o8-ob; then owr $T/owq8st $T/owinst/fabrikito -c $T/owq9.yaml down --yes --real-team; fi
  ow_wgone $T/owq8st
done
# say in a state folder that is empty takes it for its team file: the record is written with the first thing the
# run writes there, and the run's own refused attempt (the seat is down) is in its own message log, as before.
owr $T/owq10st TEAM_ROLE=live-test $T/owinst/fabrikito -c $T/owq8.yaml say ob hi10-646
[ $rc -ne 0 ] && ow_recf $T/owq10st $T/owq8.yaml && grep -F hi10-646 $T/owq10st/messages.log 2>/dev/null | grep -qF NOT-DELIVERED \
  && ok "a throwaway say into an empty state folder records its team file there, and its own refused attempt in its own message log (#646)" \
  || { bad "a throwaway say into an empty state folder (rc=$rc)"; ls -la $T/owq10st 2>&1 | head -8; ow_show; }
ow_before $T/owq10st
owr $T/owq10st $T/owinst/fabrikito -c $T/owq9.yaml say ob hi11-646
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "belongs to the team file" && ow_same $T/owq10st \
  && ok "a throwaway say is refused, with nothing written, in a state folder that another throwaway team's say took first (#646)" \
  || { bad "a throwaway say into a state folder another throwaway team's say took first (rc=$rc)"; ow_show; ow_diff; }
# Taking a folder that was nobody's makes its record and never replaces one (#646): of two throwaway runs that
# both found one empty folder free, only the first takes it. The second finds the first one's record where its
# own would go and stops, with the record as it was. The step is run alone here, as say, flush and up run it.
owcl() { out=$(env TEAM_STATE_DIR=$1 ruby $SRC/lib/team_config.rb "$2" claim_state_record 2>&1 </dev/null); rc=$?; }
mkdir $T/owq11st
owcl $T/owq11st $T/owq8.yaml; owcl1=$rc
ow_recf $T/owq11st $T/owq8.yaml; owcl2=$?
ow_before $T/owq11st
owcl $T/owq11st $T/owq9.yaml
[ $owcl1 = 0 ] && [ $owcl2 = 0 ] && [ $rc -ne 0 ] && echo "$out" | grep -qF "$T/owq8.yaml" && ow_same $T/owq11st \
  && ok "a throwaway run that takes a free state folder makes its record, and a second team file that found the same folder free is stopped by that record, which stays as it was (#646)" \
  || { bad "two throwaway team files taking one free state folder (first rc=$owcl1 record=$owcl2, second rc=$rc)"; echo "$out" | head -3; ls -la $T/owq11st 2>&1 | head -6; ow_diff; }
owcl $T/owq11st $T/owq8.yaml
[ $rc = 0 ] && ow_same $T/owq11st && ok "taking a state folder whose record already names the run's team file passes and leaves the record as it was (#646)" \
  || { bad "taking a state folder whose record names the run's own team file (rc=$rc)"; echo "$out" | head -3; ow_diff; }
mkdir $T/owq12st; ln -s $T/owq12.target $T/owq12st/team-file
owcl $T/owq12st $T/owq8.yaml
[ $rc -ne 0 ] && [ -L $T/owq12st/team-file ] && [ ! -e $T/owq12.target ] \
  && ok "taking a free state folder does not write through a link put where its record goes: the run stops (#646)" \
  || { bad "taking a state folder with a link where the record goes (rc=$rc)"; echo "$out" | head -3; ls -la $T/owq12st $T/owq12.target 2>&1 | head -6; }

# The lookup of a real team's file in teams/ (#646) finds one in a subfolder, one whose name ends in capitals,
# and one in a checkout whose path holds a glob character. The state folders these files name are not there (their
# teams never started), so the record cannot answer: only the lookup refuses, and say makes nothing.
# ow_look <checkout> <real team's file> <the state folder it names> <where the file is>.
ow_look() {
  owr "$3" "$1/fabrikito" -c $T/owq8.yaml say ob hi-look-646
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "$2" && [ ! -e "$3" ] \
    && ok "a throwaway say with TEAM_STATE_DIR naming the state folder of a real team's file $4 is refused, naming that file, and makes nothing (#646)" \
    || { bad "the lookup of a real team's file $4 (rc=$rc, $(ls -d "$3" 2>&1))"; ow_show; }
}
mkdir -p $T/owinst/teams/sub
ow_yaml $T/owinst/teams/sub/s.yaml o10 o10 own; printf 'state: %s/owsub\n' $T >> $T/owinst/teams/sub/s.yaml
ow_yaml $T/owinst/teams/u.YML o11 o11 own; printf 'state: %s/owyml\n' $T >> $T/owinst/teams/u.YML
owg4="$T/owin[4]"
mkdir -p "$owg4/teams"; cp $SRC/fabrikito "$owg4/fabrikito"; for p in lib roles plugin; do ln -s $SRC/$p "$owg4/$p"; done
ow_yaml "$owg4/teams/g.yaml" o12 o12 own; printf 'state: %s/owglob\n' $T >> "$owg4/teams/g.yaml"
ow_look $T/owinst $T/owinst/teams/sub/s.yaml $T/owsub "in a subfolder of teams/"
ow_look $T/owinst $T/owinst/teams/u.YML $T/owyml "whose name ends in .YML"
ow_look "$owg4" "$owg4/teams/g.yaml" $T/owglob "in a checkout whose path holds a glob character"
# Folders are compared as folders, not by the text of their names: on a disk that takes OWR8 for owr8, a
# TEAM_STATE_DIR in other letters names the same state folder.
owc1="a throwaway say with TEAM_STATE_DIR naming a real team's state folder in other letter case is refused by the lookup, naming that team's file, with nothing written (#646)"
owc2="a say with TEAM_STATE_DIR naming the team file's own state folder in other letter case is refused as one without a state folder of its own (#646)"
owc3="check with its team file named in other letter case does not name that file as another one with the same state folder (#646)"
if [ $T/OWR8 -ef $T/owr8 ]; then
  ow_before $T/owr8
  owr $T/OWR8 $T/owinst/fabrikito -c $T/owq8.yaml say ob hi-case-646
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "the state folder of the team file $T/owinst/teams/r.yaml" && ow_same $T/owr8 \
    && ok "$owc1" || { bad "$owc1 (rc=$rc)"; ow_show; ow_diff; }
  ow_before $T/ow3st
  owr3 TEAM_STATE_DIR=$T/OW3ST $S -c $T/ow3.yaml say oa hi-case3-646
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "the folder the team file names itself" && echo "$out" | grep -qF -- "--real-team" && ow_same $T/ow3st \
    && ok "$owc2" || { bad "$owc2 (rc=$rc)"; ow_show; ow_diff; }
  owr $T/ow6 $T/owinst/fabrikito -c $T/owinst/teams/A.yaml check
  [ $rc = 0 ] && echo "$out" | grep -F "b.yaml" | grep -qF "same state folder" && ! echo "$out" | grep -i -F "/a.yaml resolves" | grep -qF "same state folder" \
    && ok "$owc3" || { bad "$owc3 (rc=$rc)"; echo "$out" | grep -F "same state folder"; ow_show; }
else
  for c in "$owc1" "$owc2" "$owc3"; do skip "$c" "this disk tells $T/OWR8 from $T/owr8"; done
fi

# A state folder carried from another host (#704): its record names the team file's path there, which is not
# on this host. For the team file whose own folder it is, that is no refusal: check and status do not read the
# record, and up writes it again for this host, keeping what the seats wrote. A run that TEAM_STATE_DIR points
# at the folder still reads such a record as another team file's (state_record_verdict: a gone file is another
# one), so it is refused there (#646, and #694's side of the line).
ow_yaml $T/owinst/teams/mv.yaml omv omv own; printf 'state: %s/owmv\n' $T >> $T/owinst/teams/mv.yaml
smv=$OWT/owmv/tmux/server
mkdir -p $T/owmv/notes && printf 'Status: free\n' > $T/owmv/notes/oa.md
ow_rec $T/owmv "$T/owhostA/teams/mv.yaml"
owr3 $T/owinst/fabrikito -c $T/owinst/teams/mv.yaml check; mvck=$rc; mvcko=$out
owr3 $T/owinst/fabrikito -c $T/owinst/teams/mv.yaml up --no-view; mvup=$rc; mvupo=$out
owr3 $T/owinst/fabrikito -c $T/owinst/teams/mv.yaml status; mvst=$rc; mvsto=$out
[ $mvck = 0 ] && [ $mvup = 0 ] && [ $mvst = 0 ] && ! printf '%s\n%s\n%s\n' "$mvcko" "$mvupo" "$mvsto" | grep -qF "owhostA" \
  && ow_up "$smv" omv-oa && ow_up "$smv" omv-ob && ow_recf $T/owmv $T/owinst/teams/mv.yaml && [ "$(cat $T/owmv/notes/oa.md)" = "Status: free" ] \
  && ok "a state folder whose record names the team file's path on another host is taken over by that team file: check and status pass, up starts its seats and records the file here, and the notes stay (#704)" \
  || { bad "a state folder carried from another host (check rc=$mvck, up rc=$mvup, status rc=$mvst)"; printf '%s\n' "$mvupo" | tail -3; cat $T/owmv/team-file 2>&1; }
owr3 $T/owinst/fabrikito -c $T/owinst/teams/mv.yaml down --yes

# A team in teams/ whose host file does not parse is counted by the throwaway rule (#633), since its state folder on
# this host is not known; the refusal says so, and does not say TEAM_STATE_DIR names that team's folder (#782).
o82=$T/owinst82; mkdir -p "$o82/teams" $T/ow782r; cp $SRC/fabrikito "$o82/fabrikito"; for p in lib roles plugin; do ln -s $SRC/$p "$o82/$p"; done
ow_yaml "$o82/teams/r.yaml" o782r o82 own; printf 'state: [\n' > "$o82/teams/r.host.yaml"
ow_yaml $T/t782q.yaml o782q o83 own
owr $T/ow782r TEAM_ROLE=live-test "$o82/fabrikito" -c $T/t782q.yaml say --real-team ob hi-782
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_STATE_DIR may name the state folder of the team file $o82/teams/r.yaml in $o82/teams/" \
  && echo "$out" | grep -qF "its state folder on this host is not known" && ! echo "$out" | grep -qF "TEAM_STATE_DIR names the state folder of the team file" && [ -z "$(ls -A $T/ow782r)" ] \
  && ok "a throwaway say is refused where a real team's host file does not parse, saying that team's state folder here is not known (#782)" \
  || { bad "the throwaway refusal for a real team whose host file does not parse (rc=$rc)"; ow_tail; }
rm -rf "$o82" "$T/ow782r"; rm -f "$T/t782q.yaml"

# No server is left behind by this area.
for s in "$snk" "$s1" "$s2" "$s3" "$s4" "$s8" "$sq" "$smv"; do
  if [ -S "$s" ] && tmux -S "$s" has-session 2>/dev/null; then bad "a server is left at $s"; tmux -S "$s" kill-server 2>/dev/null; fi
done
e2e_end=ownserver # the last line: test/e2e.sh checks that the file ran to here
