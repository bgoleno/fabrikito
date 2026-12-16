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
# state folder, before any tmux call and before anything is written; --default-socket overrides it.
ow_yaml $T/ow3.yaml o3 o3 own; printf 'state: %s/ow3st\n' $T >> $T/ow3.yaml
s3=$OWT/ow3st/tmux/server
owr3() { : > $T/ow.log; out=$(env -u TMUX -u TMUX_TMPDIR -u TEAM_STATE_DIR OW_LOG=$T/ow.log "PATH=$T/owtmux:$PATH" TEAM_VIEW=0 "$@" 2>&1 </dev/null); rc=$?; calls=$(grep -c . $T/ow.log); }
for c in "up --no-view" "down --yes" "say oa hi-320" "flush oa" "attach oa" "view --print" "titles"; do
  owr3 $S -c $T/ow3.yaml $c
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_STATE_DIR" && echo "$out" | grep -qF -- "--default-socket" && [ ! -e $T/ow3st ] \
    && ok "$c with tmux_server: own, a team file outside teams/ and no TEAM_STATE_DIR is refused before any tmux call or write" || { bad "$c's throwaway refusal in own mode (rc=$rc)"; ow_show; }
done
# TEAM_STATE_DIR naming the team file's own state folder is no throwaway run: a real team's seats carry the
# variable when the team was started with it, so a copy of the file used there would reach the real seats.
owr3 TEAM_STATE_DIR=$T/ow3st $S -c $T/ow3.yaml say oa hi-320
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF -- "--default-socket" && ok "say is refused when TEAM_STATE_DIR names the team file's own state folder (own mode, a file outside teams/)" || { bad "say with TEAM_STATE_DIR on the file's own state folder"; ow_show; }
# The live-test label is refused where TEAM_STATE_DIR did not name another state folder (--default-socket
# passes the throwaway rule, so the label's own rule is what answers).
owr3 TEAM_ROLE=live-test $S -c $T/ow3.yaml say --default-socket oa hi-320
[ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TEAM_ROLE 'live-test'" && echo "$out" | grep -qF "TEAM_STATE_DIR" && ok "say as live-test is refused on a team's own server when TEAM_STATE_DIR did not name another state folder" || { bad "say as live-test without TEAM_STATE_DIR in own mode"; ow_show; }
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
owr3 $S -c $T/ow3.yaml up --no-view --default-socket
ow_one "$s3" && ow_up "$s3" o3-oa && ok "--default-socket lets up go ahead for such a file, on the team's own server" || { bad "up --default-socket in own mode"; ow_show; }
owr3 $S -c $T/ow3.yaml down --yes --default-socket
sleep 0.5
! tmux -S "$s3" has-session 2>/dev/null && ok "down --yes --default-socket stops that team, and no server is left" || bad "o3's server is still up"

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
  $LE down "$le5" >/dev/null 2>&1; OW_LE=
  for i in 1 2 3 4 5 6; do [ -n "$p5" ] && kill -0 "$p5" 2>/dev/null || break; sleep 0.5; done
  if [ -n "$p5" ] && ! kill -0 "$p5" 2>/dev/null && [ ! -e "$le5" ]; then ok "test/live-env.sh down stops the team's own server before it removes the folder"
  else bad "test/live-env.sh down left the team's own server (pid $p5) or the folder"
    # Only the server just seen alive, and still a tmux: a pid that has ended may be another process's by now.
    [ -n "$p5" ] && kill -0 "$p5" 2>/dev/null && ps -p "$p5" -o comm= 2>/dev/null | grep -q tmux && kill "$p5" 2>/dev/null; fi
else
  bad "test/live-env.sh new failed"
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

# A TEAM_STATE_DIR that names a real team's state folder is no state folder of its own (#633): a real team (a file
# in teams/) runs on its own server, and another team file outside teams/ with the same prefix and repository,
# run from the owner's shell with TEAM_STATE_DIR naming that team's folder, would reach its seats on that server.
# Its own state folder is another one, and no seat's variables are set, so only the files in teams/ tell it apart.
ow_yaml $T/owinst/teams/r.yaml o8 o8 own; printf 'state: %s/owr8\n' $T >> $T/owinst/teams/r.yaml
ow_yaml $T/owq8.yaml o9 o8 own
s8=$OWT/owr8/tmux/server
owr3 $T/owinst/fabrikito -c $T/owinst/teams/r.yaml up --no-view
ow_one "$s8" && ow_up "$s8" o8-ob || { bad "the real team in teams/ did not start on its own server (#633)"; ow_show; }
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
# The refusal here comes from the session check, after say has opened the log of the state folder TEAM_STATE_DIR
# names, and say records every attempt, a refused one as NOT-DELIVERED ("the text was typed either way"). So the
# check is that no line with the message records it as delivered, not that there is no line at all.
owr $T/owr8 TEAM_ROLE=live-test $T/owinst2/fabrikito -c $T/owq8.yaml say ob hi2-633
[ $rc -ne 0 ] && echo "$out" | grep -qF "started with the team file $T/owinst/teams/r.yaml" && ow_up "$s8" o8-ob \
  && ! { grep -F hi2-633 $T/owr8/messages.log 2>/dev/null | grep -vqF NOT-DELIVERED; } \
  && ok "say as live-test from another checkout, TEAM_STATE_DIR naming a real team's state folder, is refused: the seat was started with another team file (#633)" || { bad "say as live-test from another checkout into a real team's state folder (rc=$rc)"; ow_show; }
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
owr3 $T/owinst/fabrikito -c $T/owinst/teams/r.yaml down --yes

# No server is left behind by this area.
for s in "$s1" "$s2" "$s3" "$s4" "$s8"; do
  if [ -S "$s" ] && tmux -S "$s" has-session 2>/dev/null; then bad "a server is left at $s"; tmux -S "$s" kill-server 2>/dev/null; fi
done
e2e_end=ownserver # the last line: test/e2e.sh checks that the file ran to here
