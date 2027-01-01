# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# The iTerm view script (generated only). Appends w3 to w5 to team.yaml, which later areas see.
echo "--- iTerm view layout (generated script only; iTerm itself is not driven)"
v3=$($S -c $T/team.yaml view --print)
echo "$v3" | grep -n 'write text' | head -1 | grep -q "tt-em" && ok "view: primary seat (em) is first" || bad "view: primary seat first"
[ "$(echo "$v3" | grep -c 'write text')" = 3 ] && ok "view: one pane per seat (3)" || bad "view: pane count"
[ "$(echo "$v3" | grep -c 'split vertically')" = 2 ] && [ "$(echo "$v3" | grep -c 'split horizontally')" = 0 ] && ok "view: em | w1 | w2 uses 2 vertical splits, no row stack" || bad "view: 3-seat splits"
for k in w3 w4 w5; do echo "  $k: { title: Worker $k, workdir: { type: worktree }, prompt_text: \"$k\" }" >> $T/team.yaml; done
v6=$($S -c $T/team.yaml view --print)
[ "$(echo "$v6" | grep -c 'write text')" = 6 ] && ok "view: 6 seats, 6 panes" || bad "view: 6-seat pane count"
[ "$(echo "$v6" | grep -c 'split horizontally')" = 2 ] && ok "view: 5 other seats make 3 rows (2 row splits)" || bad "view: row splits"
[ "$(echo "$v6" | grep -c 'split vertically')" = 3 ] && ok "view: 1 left/right split + 2 column splits (odd last row full width)" || bad "view: column splits"
echo "$v6" | grep -q "tell s0 to write text .*tt-em" && ok "view: em is in the left pane (s0)" || bad "view: em left"
sed 's#^storage:#display: { primary: w2 }\nstorage:#' $T/team.yaml > $T/team3.yaml
$S -c $T/team3.yaml view --print | grep "tell s0 to write text" | grep -q "tt-w2" && ok "view: display.primary moves w2 to the left" || bad "view: display.primary"
sed 's#^storage:#display: { primary: nobody }\nstorage:#' $T/team.yaml > $T/team4.yaml
$S -c $T/team4.yaml check 2>&1 | grep -q "not a role id" && ok "view: unknown display.primary rejected" || bad "view: unknown primary"
# The view attaches on the tmux server the launcher checked. A pane of the view is a new shell in iTerm,
# with its own environment: a bare `tmux attach` there would pick its server from that, not from what view
# (and its refusal of the default server) saw. So each attach command names the socket outright.
vsock="$(cd $T && pwd -P)/tmux/tmux-$(id -u)/default"
[ "$(echo "$v6" | grep -c 'write text')" = 6 ] && [ "$(echo "$v6" | grep -cF "write text \"tmux -S '$vsock' attach -t '=tt-")" = 6 ] \
  && ok "view: every attach command names the socket of the server view runs against (TMUX_TMPDIR)" || { bad "view: attach commands do not name the server's socket"; echo "$v6" | grep 'write text' | head -2; }
mkdir -p $T/vsk
vt=$(TMUX="$T/vsk/other,4242,0" $S -c $T/team.yaml view --print)
[ "$(echo "$vt" | grep -c 'write text')" = 6 ] && [ "$(echo "$vt" | grep -cF "write text \"tmux -S '$(cd $T && pwd -P)/vsk/other' attach -t '=tt-")" = 6 ] \
  && ok "view: with TMUX set, every attach command names the socket TMUX names" || { bad "view: attach commands with TMUX set"; echo "$vt" | grep 'write text' | head -2; }
# The socket's path is quoted for the shell the pane runs and for the AppleScript string it is written in:
# read back the way iTerm and then the shell would, it is one word, the path as it is.
vq="$T/vsk/it's \"q\" \\ \$(touch $T/vsk/ran)"
vt=$(TMUX="$vq,4242,0" $S -c $T/team.yaml view --print | grep -m1 'write text')
vcmd=$(printf '%s' "$vt" | ruby -e 's = STDIN.read; m = s.match(/write text "((?:[^"\\]|\\.)*)"\s*\z/m); print(m ? m[1].gsub(/\\(.)/m) { $1 } : "no string")')
( eval "set -- $vcmd"; [ $# = 6 ] && [ "$1 $2 $4 $5" = "tmux -S attach -t" ] && [ "$3" = "$(cd $T && pwd -P)/vsk/it's \"q\" \\ \$(touch $T/vsk/ran)" ] ) 2>/dev/null && [ ! -e $T/vsk/ran ] \
  && ok "view: a socket path with quotes, a backslash and a command substitution is one quoted word in the attach command" || { bad "view: quoting of the socket path"; printf '%s\n' "$vt"; }
echo "--- no view on Linux (#379)"
# On Linux, up skips the view with one line and succeeds, and view says so and gives the attach commands.
# On macOS they would drive iTerm, which no run may do (#93): the cases are Linux only.
VL_CASES=(
  "up on Linux with display.iterm true starts the seats, prints the no-view line and exits 0"
  "view on Linux exits 1, says there is no view, and gives the attach command of each running seat"
  "view --print on Linux prints the layout, as on macOS"
)
if [ "$FAB_OS" != macos ]; then
  mkdir -p $T/proj; mk "" "display: { iterm: true }"
  vl=$(TEAM_STATE_DIR=$T/state-vl TEAM_VIEW=1 $S -c $T/v.yaml up em 2>&1); rc=$?
  [ $rc -eq 0 ] && tmux has-session -t '=tv-em' 2>/dev/null && echo "$vl" | grep -qE "^no view on Linux \(the iTerm view is macOS only\): attach with .*/fabrikito attach <role>$" \
    && [ ! -e $T/osascript.log ] && ok "${VL_CASES[0]}" || { bad "${VL_CASES[0]} (rc=$rc)"; echo "$vl" | tail -3; } # portable-ok: the stand-in osascript's log: the Linux view runs none
  vl=$(TEAM_STATE_DIR=$T/state-vl $S -c $T/v.yaml view 2>$T/vl.err); rc=$?
  [ $rc -eq 1 ] && grep -qF "no view on Linux (the iTerm view is macOS only)" $T/vl.err && [ "$(echo "$vl" | wc -l | tr -d " ")" = 1 ] && echo "$vl" | grep -qE "^  [^ ]*/fabrikito -c [^ ]*/v\.yaml attach em$" \
    && [ ! -e $T/osascript.log ] && ok "${VL_CASES[1]}" || { bad "${VL_CASES[1]} (rc=$rc)"; echo "$vl"; cat $T/vl.err; } # portable-ok: the stand-in osascript's log: the Linux view runs none
  vl=$(TEAM_STATE_DIR=$T/state-vl $S -c $T/v.yaml view --print); rc=$?
  [ $rc -eq 0 ] && echo "$vl" | grep -q "tell s0 to write text .*=tv-em" && ok "${VL_CASES[2]}" || { bad "${VL_CASES[2]} (rc=$rc)"; echo "$vl" | head -3; }
  TEAM_STATE_DIR=$T/state-vl $S -c $T/v.yaml down --yes >/dev/null 2>&1
else
  for x in "${VL_CASES[@]}"; do skip "$x" "Linux only: on macOS they would open the iTerm view"; done
fi
echo "--- scrollback: the writer of a team's iTerm2 profile (#427)"
# The writer (lib/iterm_profile.rb) takes the folder as an argument, so these cases write throwaway folders
# only. The user's own DynamicProfiles folder is their live iTerm2 configuration: no case writes it, and
# test/e2e.sh compares it at both ends of the run.
IP=$T/ip; mkdir -p $IP/a $IP/real $IP/b $IP/c/sub $IP/d
ipw() { ruby "$SRC/lib/iterm_profile.rb" "$@"; }
# ipf <file>: what a profile file holds: the top keys, the number of profiles, the first one's keys (sorted),
# its name, and its two scrollback values
ipf() { ruby -rjson -e 'd = JSON.parse(File.read(ARGV[0])); pr = d["Profiles"]; q = pr[0]
  puts [d.keys.join(","), pr.size, q.keys.sort.join(","), q["Name"], q["Unlimited Scrollback"].inspect, q["Scrollback Lines"].inspect].join("|")' "$1" 2>&1; }
ipg() { ruby -rjson -e 'puts JSON.parse(File.read(ARGV[0]))["Profiles"][0]["Guid"]' "$1" 2>/dev/null; }
out=$(ipw write $IP/a tt 1000 2>&1); rc=$?
[ $rc -eq 0 ] && [ "$out" = fabrikito-tt ] && [ "$(ipf $IP/a/fabrikito-tt.json)" = "Profiles|1|Guid,Name,Scrollback Lines,Unlimited Scrollback|fabrikito-tt|false|1000" ] \
  && ipg $IP/a/fabrikito-tt.json | grep -qE '^[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}$' && [ "$(ls -A $IP/a)" = fabrikito-tt.json ] \
  && ok "profile writer: the file holds one profile with its name, its guid and the two scrollback keys (not unlimited, the lines given), and no other key" \
  || { bad "profile writer: the file's keys (rc=$rc)"; echo "$out" | tail -2; ipf $IP/a/fabrikito-tt.json | tail -1; ls -A $IP/a; }
cp $IP/a/fabrikito-tt.json $IP/first.json 2>/dev/null
out=$(ipw write $IP/a tt 2500 2>&1); rc=$?
[ $rc -eq 0 ] && [ "$(ipf $IP/a/fabrikito-tt.json | cut -d'|' -f5-6)" = "false|2500" ] && [ "$(ipg $IP/a/fabrikito-tt.json)" = "$(ipg $IP/first.json)" ] && [ "$(ls -A $IP/a)" = fabrikito-tt.json ] \
  && ok "profile writer: a second write with another number of lines replaces the file, with the same guid, and leaves no other file" || { bad "profile writer: a second write (rc=$rc)"; echo "$out" | tail -2; ls -A $IP/a; }
# An iTerm2 profile can carry a command to run and text to send when a session starts: a file someone edited
# is not merged into, it is replaced.
printf '{"Profiles":[{"Name":"fabrikito-tt","Guid":"x","Custom Command":"Yes","Command":"/bin/sh -c true","Initial Text":"touch %s/ran","Unlimited Scrollback":true}]}' "$IP" > $IP/a/fabrikito-tt.json
out=$(ipw write $IP/a tt 1000 2>&1); rc=$?
[ $rc -eq 0 ] && [ -s $IP/first.json ] && cmp -s $IP/a/fabrikito-tt.json $IP/first.json \
  && ok "profile writer: an edited profile (a command, text to send, unlimited scrollback) is replaced whole: the file is byte for byte the first write's" || { bad "profile writer: an edited profile (rc=$rc)"; echo "$out" | tail -2; cat $IP/a/fabrikito-tt.json 2>/dev/null | cut -c1-200; }
# The message is asserted too: a missing writer also exits 1.
ln -s $IP/real $IP/lnk
out=$(ipw write $IP/lnk tt 1000 2>&1); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -qF "is a link" && [ -z "$(ls -A $IP/real)" ] \
  && ok "profile writer: a DynamicProfiles folder that is a link is refused, and nothing is written at its target" || { bad "profile writer: a folder that is a link (rc=$rc)"; echo "$out" | tail -2; ls -A $IP/real; }
echo keep > $IP/tgt; ln -s $IP/tgt $IP/b/fabrikito-tt.json
out=$(ipw write $IP/b tt 1000 2>&1); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -qF "is a link" && [ "$(cat $IP/tgt)" = keep ] && [ -L $IP/b/fabrikito-tt.json ] && [ "$(ls -A $IP/b)" = fabrikito-tt.json ] \
  && ok "profile writer: a profile path that is a link is refused: the link stays, and its target is unchanged" || { bad "profile writer: a profile path that is a link (rc=$rc)"; echo "$out" | tail -2; ls -lA $IP/b; }
out=$(ipw remove $IP/b tt 2>&1); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -qF "is a link" && [ "$(cat $IP/tgt)" = keep ] && [ -L $IP/b/fabrikito-tt.json ] \
  && ok "profile writer: remove leaves a link at the profile's path, and its target" || { bad "profile writer: remove with a link at the path (rc=$rc)"; echo "$out" | tail -2; ls -lA $IP/b; }
# A folder that is someone else's. Without root no case can make one, so it names / (root's, and never a link);
# the writer refuses before it makes any file. As root, a folder given to another user id.
if [ "$(id -u)" != 0 ]; then ipo=/; else ipo=$IP/o; mkdir -p $ipo && chown 65534 $ipo; fi
out=$(ipw write $ipo tt 1000 2>&1); rc=$?; out2=$(ipw show $ipo tt 1000 2>&1); rc2=$?
[ $rc -eq 1 ] && [ $rc2 -eq 1 ] && echo "$out" | grep -qF "is not yours" && echo "$out2" | grep -qF "is not yours" && [ ! -e $ipo/fabrikito-tt.json ] \
  && ok "profile writer: a folder that is not the user's own is refused, by write and by show" || { bad "profile writer: a folder that is not the user's (rc=$rc, $rc2)"; echo "$out" | tail -2; echo "$out2" | tail -2; }
# The file's name holds the team's id, and the lines go into the file: both are checked, here too.
ipn=$(ls -A $IP/a)
ipr=""
for x in "../x" "a/b" "Tt" "" "t t"; do ipw write $IP/a "$x" 1000 >/dev/null 2>$IP/err; [ $? -eq 1 ] && grep -qF "team id" $IP/err || ipr="$ipr team[$x]"; done
for x in "-1" "1e3" "10 00" '1000,"Command":"x"' "" "inherit"; do ipw write $IP/a tt "$x" >/dev/null 2>$IP/err; [ $? -eq 1 ] && grep -qF "lines" $IP/err || ipr="$ipr lines[$x]"; done
[ -z "$ipr" ] && [ "$(ls -A $IP/a)" = "$ipn" ] && [ ! -e $IP/x.json ] && cmp -s $IP/a/fabrikito-tt.json $IP/first.json \
  && ok "profile writer: a team id that is not one a team file can hold, or lines that are not a whole number, are refused, and nothing is written" || { bad "profile writer: not refused:$ipr"; ls -A $IP/a $IP; }
# The other files of the folder, one of them with a name that starts as the profile's does: the same after a
# write and after a removal, which name one exact path and never a pattern.
printf 'other\n' > $IP/c/other.json; printf 'x' > $IP/c/sub/in; printf '{"Profiles":[]}' > $IP/c/fabrikito-ttx.json; printf 'y' > $IP/c/fabrikito-tt.json.bak
ipb=$(e2e_dir_sums $IP/c; cksum < $IP/c/sub/in)
ipw write $IP/c tt 1000 >/dev/null 2>&1; rc=$?
ipm=$(e2e_dir_sums $IP/c)
ipw remove $IP/c tt >/dev/null 2>&1; rc2=$?
[ $rc -eq 0 ] && [ $rc2 -eq 0 ] && echo "$ipm" | grep -q '^file fabrikito-tt\.json ' && [ "$(echo "$ipm" | grep -v '^file fabrikito-tt\.json ')" = "$(e2e_dir_sums $IP/c)" ] && [ "$(e2e_dir_sums $IP/c; cksum < $IP/c/sub/in)" = "$ipb" ] \
  && ok "profile writer: the other files of the folder are byte for byte the same after a write and after a removal, and no temporary file is left" || { bad "profile writer: the other files of the folder (rc=$rc, $rc2)"; echo "$ipm"; e2e_dir_sums $IP/c; }
out=$(ipw remove $IP/c tt 2>&1); rc=$?
[ $rc -eq 0 ] && [ -z "$out" ] && [ "$(e2e_dir_sums $IP/c; cksum < $IP/c/sub/in)" = "$ipb" ] && ok "profile writer: removing a profile that is not there does nothing, and succeeds" || { bad "profile writer: removing a profile that is not there (rc=$rc)"; echo "$out" | tail -2; }
# Something already at the name of the writer's new file, which holds its pid: the write fails, and that entry,
# which the writer did not make, is left as it is (sec on #843). The pid is given here, so the case knows the name.
mkdir -p $IP/e; printf 'theirs\n' > $IP/e/.fabrikito-tt.json.4242.tmp
out=$(ruby -e 'load ARGV.shift; def Process.pid; 4242; end; begin; exit ItermProfile.write(*ARGV); rescue SystemCallError => e; warn e.class; exit 1; end' "$SRC/lib/iterm_profile.rb" $IP/e tt 1000 2>&1); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q EEXIST && [ "$(cat $IP/e/.fabrikito-tt.json.4242.tmp 2>/dev/null)" = theirs ] && [ "$(ls -A $IP/e)" = .fabrikito-tt.json.4242.tmp ] \
  && ok "profile writer: a file already at the name of its new file fails the write, and is left as it is" || { bad "profile writer: a file already at the name of its new file (rc=$rc)"; echo "$out" | tail -2; ls -A $IP/e; }
# One profile for each team, in one folder.
ipw write $IP/d tt 1000 >/dev/null 2>&1; rc=$?; ipw write $IP/d uu 1000 >/dev/null 2>&1; rc2=$?
cp $IP/d/fabrikito-uu.json $IP/uu.json 2>/dev/null
g1=$(ipg $IP/d/fabrikito-tt.json); g2=$(ipg $IP/d/fabrikito-uu.json)
ipw remove $IP/d tt >/dev/null 2>&1; rc3=$?
[ "$rc$rc2$rc3" = 000 ] && [ -n "$g1" ] && [ -n "$g2" ] && [ "$g1" != "$g2" ] && [ "$g1" = "$(ipg $IP/first.json)" ] && [ "$(ls -A $IP/d)" = fabrikito-uu.json ] && cmp -s $IP/d/fabrikito-uu.json $IP/uu.json \
  && ok "profile writer: two teams have two files and two guids, and removing one team's leaves the other's byte for byte" || { bad "profile writer: two teams in one folder (rc=$rc, $rc2, $rc3)"; ls -A $IP/d; echo "$g1 $g2"; }
# No folder: iTerm2 is not installed, or has never run. Nothing is made, and nothing is said (exit 3 tells
# the launcher there is no profile to name).
ipr=""
for x in "write $IP/none tt 1000" "show $IP/none tt 1000" "remove $IP/none tt"; do out=$(ipw $x 2>&1); [ $? -eq 3 ] && [ -z "$out" ] || ipr="$ipr [$x]"; done
[ -z "$ipr" ] && [ ! -e $IP/none ] && ok "profile writer: with no DynamicProfiles folder, nothing is written, the folder is not made, and nothing is said" || { bad "profile writer: no folder:$ipr"; ls -A $IP; }
out=$(ipw show $IP/d tt 1000 2>&1); rc=$?
[ $rc -eq 0 ] && [ "$(echo "$out" | sed -n 1p)" = fabrikito-tt ] && [ "$(echo "$out" | sed -n 2p)" = "$IP/d/fabrikito-tt.json" ] && [ "$(echo "$out" | sed -n 3p)" = "$(cat $IP/first.json)" ] && [ "$(echo "$out" | wc -l | tr -d ' ')" = 3 ] && [ "$(ls -A $IP/d)" = fabrikito-uu.json ] \
  && ok "profile writer: show prints the profile's name, its path and the content a write would give, and writes nothing" || { bad "profile writer: show (rc=$rc)"; echo "$out" | cut -c1-200; ls -A $IP/d; }
# The check of the user's own folder (test/e2e.sh, --- the user's home), on a throwaway folder: a profile
# written there changes what it compares, and so does one removed.
ips0=$(e2e_dir_sums $IP/d); ipw write $IP/d tt 1000 >/dev/null 2>&1; ips1=$(e2e_dir_sums $IP/d); ipw remove $IP/d tt >/dev/null 2>&1
[ "$ips0" != "$ips1" ] && [ "$(e2e_dir_sums $IP/d)" = "$ips0" ] && [ "$(e2e_dir_sums $IP/none)" = absent ] && [ "$(echo "$ips1" | grep -c .)" = 2 ] \
  && ok "the run's check of the DynamicProfiles folder sees a profile written there, and sees the folder as it was once the profile is removed" || { bad "the run's check of the DynamicProfiles folder misses a written profile"; echo "$ips0"; echo "$ips1"; }

echo "--- scrollback: the view names the team's profile (#427)"
# A throwaway home: view takes the DynamicProfiles folder from the home (HOME), so every case that could reach
# the writer through the launcher runs with this one. platform.rb gives the folder for a home, so no path of the
# user's is spelled here.
VH=$T/vh; mkdir -p $VH
vpd=$(ruby "$SRC/lib/platform.rb" iterm-profiles-dir "$VH" 2>/dev/null)
case $vpd in "$VH"/*) mkdir -p "$vpd" ;; *) vpd="" ;; esac
sed 's#^storage:#display: { scrollback: inherit }\nstorage:#' $T/team.yaml > $T/team5.yaml
sed 's#^storage:#display: { iterm: false }\nstorage:#' $T/team.yaml > $T/team6.yaml
vi=$(HOME=$VH $S -c $T/team5.yaml view --print 2>&1); rc=$?
[ $rc -eq 0 ] && [ "$(echo "$vi" | grep -c 'with default profile')" = 7 ] && ! echo "$vi" | grep -qE 'with profile "|Scrollback|fabrikito-tt\.json' && [ "$(echo "$vi" | grep -c 'write text')" = 6 ] \
  && ok "view --print with display.scrollback: inherit uses the default profile in every pane, and shows no profile" || { bad "view --print with display.scrollback: inherit (rc=$rc)"; echo "$vi" | head -4; }
VP_CASES=(
  "view --print: with the default display.scrollback every pane names the team's profile, and the profile's path and content (1000 lines) are shown; nothing is written"
  "view --print: display.scrollback sets the profile's lines"
  "view --print with display.iterm: false, and with no DynamicProfiles folder, uses the default profile and shows no profile"
  "view writes the team's profile, the script it runs names that profile in every pane, and the state folder records the file"
  "view with display.scrollback: inherit, and with display.iterm: false, writes no profile and removes none"
  "down removes the team's profile, by its exact path: another file of the folder is byte for byte the same"
  "down removes nothing when the state folder's record names another path than this team's profile, and says so"
  "up --no-view writes no profile"
  "view replaces a FIFO where its record of the profile goes with a file of its own, and does not wait on it"
  "view runs its script again when iTerm2 does not know the team's profile yet, and the panes then open with that profile"
  "view opens the panes with the default profile, and says so, when iTerm2 still does not know the team's profile after a bounded number of tries"
  "view does not run its script again after a failure that does not name the team's profile"
  "a down of the whole team that a HUP ends at its first kill has removed the team's profile and its record"
  "view --print: the script marks a failure of its first command, which opened nothing, and no later command is inside that mark"
  "view does not run its script again after a failure that names the team's profile and is not marked as one that opened nothing"
)
if [ "$FAB_OS" = macos ] && [ -n "$vpd" ]; then
  vp=$(HOME=$VH $S -c $T/team.yaml view --print 2>&1); rc=$?
  [ $rc -eq 0 ] && [ "$(echo "$vp" | grep -c 'with profile "fabrikito-tt"')" = 7 ] && ! echo "$vp" | grep -q 'default profile' && echo "$vp" | grep -qxF -- "-- file: $vpd/fabrikito-tt.json" \
    && echo "$vp" | grep -qF '"Unlimited Scrollback":false,"Scrollback Lines":1000' && [ "$(echo "$vp" | grep -c 'write text')" = 6 ] && [ -z "$(ls -A "$vpd")" ] \
    && ok "${VP_CASES[0]}" || { bad "${VP_CASES[0]} (rc=$rc)"; echo "$vp" | head -6 | cut -c1-200; ls -A "$vpd"; }
  # The mark (tl on #843): the script's first command, which opens the window or the tab, is the only one inside
  # a try, whose handler raises the error again with the mark before it. A split names the profile too, and a
  # failure of one comes after something was opened: it is outside the try, so its error carries no mark.
  # Counted: the two commands that open inside the try, no split or typed command inside it, no command that
  # opens outside it, the handler's line, one try.
  vpm=$(echo "$vp" | awk '/^  try$/ { t = 1; next } /^  end try$/ { t = 0; e++; next }
    t && /create (window|tab) with/ { c++ } t && /split|write text/ { s++ } !t && /create (window|tab) with/ { o++ }
    t && /^    error "fabrikito: the view opened nothing: " & m number n$/ { k++ } END { print c + 0, s + 0, o + 0, k + 0, e + 0 }')
  [ "$vpm" = "2 0 0 1 1" ] && ok "${VP_CASES[13]}" || { bad "${VP_CASES[13]} ($vpm)"; echo "$vp" | head -14 | cut -c1-200; }
  sed 's#^storage:#display: { scrollback: 250 }\nstorage:#' $T/team.yaml > $T/team7.yaml
  vp=$(HOME=$VH $S -c $T/team7.yaml view --print 2>&1); rc=$?
  [ $rc -eq 0 ] && echo "$vp" | grep -qF '"Scrollback Lines":250' && [ "$(echo "$vp" | grep -c 'with profile "fabrikito-tt"')" = 7 ] && [ -z "$(ls -A "$vpd")" ] && ok "${VP_CASES[1]}" || { bad "${VP_CASES[1]} (rc=$rc)"; echo "$vp" | head -4 | cut -c1-200; }
  # The control is the first case above: the same commands with the default team file name the profile.
  vp=$(HOME=$VH $S -c $T/team6.yaml view --print 2>&1); rc=$?
  mkdir -p $T/vh0; vp0=$(HOME=$T/vh0 $S -c $T/team.yaml view --print 2>&1); rc2=$?
  [ "$rc$rc2" = 00 ] && [ "$(echo "$vp" | grep -c 'with default profile')" = 7 ] && [ "$(echo "$vp0" | grep -c 'with default profile')" = 7 ] && ! echo "$vp$vp0" | grep -qE 'with profile "|Scrollback|fabrikito-tt\.json' \
    && [ "$(HOME=$VH ruby $SRC/lib/team_config.rb $T/team.yaml get display.scrollback 2>&1)" = 1000 ] && [ -z "$(ls -A "$vpd")" ] && [ -z "$(ls -A $T/vh0)" ] \
    && ok "${VP_CASES[2]}" || { bad "${VP_CASES[2]} (rc=$rc, $rc2)"; echo "$vp" | head -3; echo "$vp0" | head -3; ls -A $T/vh0; }
  # The view itself, with a stand-in osascript of this case's own that records the script it was given and
  # answers a window id: iTerm is not driven, and the run's own stand-in (which fails the run when called) is
  # not reached. The home is the throwaway one, checked before view runs: with any other, view is not run.
  mkdir -p $T/proj $T/vosa
  printf '#!/bin/sh\nprintf "%%s\\n" "$@" >> %s/vosa/args\necho 4242\n' "$T" > $T/vosa/osascript; chmod +x $T/vosa/osascript # portable-ok: a stand-in osascript of this case's own, so the view's script is read and iTerm is not driven
  # One team file path throughout (the state folder's record names the file that started it): vps writes it again
  # with the display keys given, then runs the command.
  vps() { local d=$1; shift; mk "" "display: { window: keep$d }"; HOME=$VH PATH=$T/vosa:$PATH TEAM_STATE_DIR=$T/state-vp $S -c $T/v.yaml "$@"; }
  mk "" "display: { window: keep }"
  out=$(TEAM_STATE_DIR=$T/state-vp $S -c $T/v.yaml up em --no-view 2>&1); rc=$?
  [ $rc -eq 0 ] && tmux has-session -t '=tv-em' 2>/dev/null && [ -z "$(ls -A "$vpd")" ] && [ ! -e $T/state-vp/iterm-profile ] \
    && [ "$(HOME=$VH TEAM_STATE_DIR=$T/state-vp ruby $SRC/lib/team_config.rb $T/v.yaml get display.profile_dir 2>&1)" = "$vpd" ] && vp_go=1 || vp_go=0
  if [ $vp_go = 1 ]; then
    ok "${VP_CASES[7]}"
    out3=$(vps "" view 2>&1); rc3=$?
    [ $rc3 -eq 0 ] && echo "$out3" | grep -qF "opened an iTerm tab with 1 seat(s): em" && [ "$(ipf "$vpd/fabrikito-tv.json")" = "Profiles|1|Guid,Name,Scrollback Lines,Unlimited Scrollback|fabrikito-tv|false|1000" ] \
      && [ "$(grep -c 'with profile "fabrikito-tv"' $T/vosa/args)" = 2 ] && ! grep -q 'default profile' $T/vosa/args && ! grep -qE '^-- ' $T/vosa/args \
      && [ "$(cat $T/state-vp/iterm-profile 2>/dev/null)" = "$vpd/fabrikito-tv.json" ] && [ "$(ls -A "$vpd")" = fabrikito-tv.json ] \
      && ok "${VP_CASES[3]}" || { bad "${VP_CASES[3]} (rc=$rc3)"; echo "$out3" | tail -3; ls -A "$vpd"; head -3 $T/vosa/args; }
    # The profile is there, with a line of this case's in place of its content: a view that wrote it would put
    # the profile back, and one that removed it would leave no file. Both views run, with the default profile.
    printf 'edited\n' > "$vpd/fabrikito-tv.json"; : > $T/vosa/args
    out=$(vps ", scrollback: inherit" view 2>&1); rc=$?; out2=$(vps ", iterm: false" view 2>&1); rc2=$?
    vpn=$(grep -c 'with default profile' $T/vosa/args 2>/dev/null)
    [ "$rc$rc2" = 00 ] && [ "$vpn" = 4 ] && ! grep -q 'with profile "' $T/vosa/args && [ "$(cat "$vpd/fabrikito-tv.json" 2>/dev/null)" = edited ] && [ "$(ls -A "$vpd")" = fabrikito-tv.json ] \
      && ok "${VP_CASES[4]}" || { bad "${VP_CASES[4]} (rc=$rc, $rc2; $vpn)"; echo "$out" | tail -2; echo "$out2" | tail -2; ls -A "$vpd"; }
    # A record that names another path (the home changed since the view, or someone wrote the record): down
    # removes nothing, there or at this team's path, and names the recorded path.
    ipw write $IP/d tv 1000 >/dev/null 2>&1; cp $T/state-vp/iterm-profile $T/vp.rec 2>/dev/null; printf '%s\n' "$IP/d/fabrikito-tv.json" > $T/state-vp/iterm-profile
    printf 'mine\n' > "$vpd/other.json"; vpo=$(cksum < "$vpd/other.json")
    out=$(vps "" down --yes 2>&1); rc=$?
    [ $rc -eq 0 ] && ! tmux has-session -t '=tv-em' 2>/dev/null && [ -e $IP/d/fabrikito-tv.json ] && [ -e "$vpd/fabrikito-tv.json" ] && echo "$out" | grep -F "$IP/d/fabrikito-tv.json" | grep -qF "not removed" \
      && ok "${VP_CASES[6]}" || { bad "${VP_CASES[6]} (rc=$rc)"; echo "$out" | tail -3; ls -A "$vpd" $IP/d; }
    cp $T/vp.rec $T/state-vp/iterm-profile 2>/dev/null
    out=$(vps "" down --yes 2>&1); rc=$?
    [ $rc -eq 0 ] && [ "$(ls -A "$vpd")" = other.json ] && [ "$(cksum < "$vpd/other.json")" = "$vpo" ] && [ ! -e $T/state-vp/iterm-profile ] && [ -e $IP/d/fabrikito-tv.json ] \
      && ok "${VP_CASES[5]}" || { bad "${VP_CASES[5]} (rc=$rc)"; echo "$out" | tail -3; ls -A "$vpd" $T/state-vp; }
    ipw remove $IP/d tv >/dev/null 2>&1; rm -f "$vpd/other.json"
    # A second stand-in of these cases' own, which answers as its mode file says and keeps each script it is
    # given: "first" fails its first call as iTerm2 does for a profile it has not loaded yet (iTerm2 loads a new
    # file of the folder a moment after it appears), "named" fails every script that names the team's profile,
    # "other" fails every call with another error, "late" fails every call as a command after the first would
    # (the same words, which name the profile, and no mark), and any other mode answers a window id. In "first"
    # and "named" the error has the mark before it only when the script it was given holds the handler that puts
    # it there, as osascript's own would. vpv <mode> runs view
    # with it in a process group of its own, which a time limit ends whole (status 124): a view that waited on
    # something would hold the run, and so would a child of it that outlived it with the case's pipe open.
    mkdir -p $T/vosa2
    cat > $T/vosa2/osa.sh <<X
#!/bin/sh
m=\$(cat $T/vosa2/mode); n=\$(cat $T/vosa2/\$m.n 2>/dev/null || echo 0); n=\$((n + 1)); echo \$n > $T/vosa2/\$m.n
printf '%s\n' "\$@" > $T/vosa2/\$m.script.\$n
k=; ! grep -qF 'error "fabrikito: the view opened nothing: " & m number n' $T/vosa2/\$m.script.\$n || k='fabrikito: the view opened nothing: '
case \$m in
  first) [ \$n -gt 1 ] || { echo "42:95: execution error: \${k}iTerm got an error: No profile exists named 'fabrikito-tv' (1)" >&2; exit 1; } ;;
  named) ! grep -q 'with profile "fabrikito-tv"' $T/vosa2/\$m.script.\$n || { echo "42:95: execution error: \${k}iTerm got an error: No profile exists named 'fabrikito-tv' (1)" >&2; exit 1; } ;;
  other) echo "execution error: Not authorized to send Apple events to iTerm. (-1743)" >&2; exit 1 ;;
  late) echo "212:260: execution error: iTerm got an error: No profile exists named 'fabrikito-tv' (1)" >&2; exit 1 ;;
esac
echo 4242
X
    cp $T/vosa2/osa.sh $T/vosa2/osascript; chmod +x $T/vosa2/osascript # portable-ok: a second stand-in osascript, for these cases only, so iTerm is not driven
    vpv() { echo "$1" > $T/vosa2/mode; mk "" "display: { window: keep }"; HOME=$VH PATH=$T/vosa2:$PATH TEAM_STATE_DIR=$T/state-vp perl -e 'my $p = fork; defined $p or exit 125; if (!$p) { setpgrp(0, 0); exec @ARGV; exit 126 } $SIG{ALRM} = sub { kill "KILL", -$p }; alarm 40; waitpid $p, 0; exit($? & 127 ? 124 : $? >> 8)' $S -c $T/v.yaml view; }
    vpc() { grep -c "$2" "$T/vosa2/$1" 2>/dev/null; }
    out=$(vps "" up em --no-view 2>&1); rc=$?
    # The record of the profile's path is read before it is written: a FIFO there is not opened (sec on #843).
    vpr=$T/state-vp/iterm-profile
    mkfifo $vpr; vpt0=$(date +%s)
    out=$(vpv pass 2>&1); rc=$?; vpt1=$(date +%s)
    [ $rc -eq 0 ] && [ $((vpt1 - vpt0)) -lt 30 ] && [ -f $vpr ] && [ ! -L $vpr ] && [ "$(cat $vpr)" = "$vpd/fabrikito-tv.json" ] && [ "$(ipf "$vpd/fabrikito-tv.json")" = "Profiles|1|Guid,Name,Scrollback Lines,Unlimited Scrollback|fabrikito-tv|false|1000" ] \
      && [ "$(vpc pass.script.1 'with profile "fabrikito-tv"')" = 2 ] \
      && ok "${VP_CASES[8]}" || { bad "${VP_CASES[8]} (rc=$rc, $((vpt1 - vpt0)) s)"; echo "$out" | tail -3; ls -la $T/state-vp | grep iterm; }
    [ ! -p $vpr ] || rm -f "$vpr"
    out=$(vpv first 2>&1); rc=$?
    [ $rc -eq 0 ] && echo "$out" | grep -qF "opened an iTerm tab with 1 seat(s): em" && ! echo "$out" | grep -q "warning" && [ "$(cat $T/vosa2/first.n 2>/dev/null)" = 2 ] \
      && [ "$(vpc first.script.1 'with profile "fabrikito-tv"')" = 2 ] && [ "$(vpc first.script.2 'with profile "fabrikito-tv"')" = 2 ] && [ "$(vpc first.script.2 'default profile')" = 0 ] \
      && ok "${VP_CASES[9]}" || { bad "${VP_CASES[9]} (rc=$rc, $(cat $T/vosa2/first.n 2>/dev/null) call(s))"; echo "$out" | tail -3; }
    out=$(vpv named 2>&1); rc=$?; vpn=$(cat $T/vosa2/named.n 2>/dev/null); vpn=${vpn:-0}
    [ $rc -eq 0 ] && echo "$out" | grep -qF "opened an iTerm tab with 1 seat(s): em" && echo "$out" | grep "^warning: " | grep -F "fabrikito-tv" | grep -qF "default profile" && [ "$vpn" -ge 3 ] && [ "$vpn" -le 10 ] \
      && [ "$(vpc named.script.$vpn 'with default profile')" = 2 ] && [ "$(vpc named.script.$vpn 'with profile "')" = 0 ] && [ "$(vpc named.script.$((vpn - 1)) 'with profile "fabrikito-tv"')" = 2 ] && [ -e "$vpd/fabrikito-tv.json" ] \
      && ok "${VP_CASES[10]}" || { bad "${VP_CASES[10]} (rc=$rc, $vpn call(s))"; echo "$out" | tail -3; }
    out=$(vpv other 2>&1); rc=$?
    [ $rc -eq 1 ] && echo "$out" | grep -qF "Not authorized" && ! echo "$out" | grep -q "opened an iTerm tab" && [ "$(cat $T/vosa2/other.n 2>/dev/null)" = 1 ] \
      && ok "${VP_CASES[11]}" || { bad "${VP_CASES[11]} (rc=$rc, $(cat $T/vosa2/other.n 2>/dev/null) call(s))"; echo "$out" | tail -3; }
    # A failure after the first command (a split, when the profile went away in the middle of the script) left
    # a window or a tab open: a second run would open another. One call, the error shown, exit 1.
    out=$(vpv late 2>&1); rc=$?
    [ $rc -eq 1 ] && echo "$out" | grep -qF "No profile exists named 'fabrikito-tv'" && ! echo "$out" | grep -qE "opened an iTerm tab|^warning: " && [ "$(cat $T/vosa2/late.n 2>/dev/null)" = 1 ] \
      && [ "$(vpc late.script.1 'with profile "fabrikito-tv"')" = 2 ] \
      && ok "${VP_CASES[14]}" || { bad "${VP_CASES[14]} (rc=$rc, $(cat $T/vosa2/late.n 2>/dev/null) call(s))"; echo "$out" | tail -3; }
    # A down that one of the team's own seats runs is ended when its own session is killed (a HUP). The stand-in
    # passes every tmux call on to the run's own tmux and sends that HUP after the kill, as the watcher area's
    # does. The profile and its record are gone all the same: down removes them before it kills a seat (tl on #843).
    # The stand-in sends the HUP at the first kill of all, which is the memory watcher's when it runs (#423: down
    # stops it before the seats), so the removal is checked against every kill, not the seats' only. That down
    # stopped one session of the team and no more is the count before and after: the seat or the watcher.
    vpt=$(command -v tmux); mkdir -p $T/vhup
    printf '#!/bin/sh\n"%s" "$@"; rc=$?\ncase " $* " in *" kill-session "*) kill -HUP $PPID ;; esac\nexit $rc\n' "$vpt" > $T/vhup/tmux; chmod +x $T/vhup/tmux
    vpk() { tmux list-sessions -F '#{session_name}' 2>/dev/null | grep -c -E '^tv-(em|watch)$'; }
    vpb=0; [ -f "$vpd/fabrikito-tv.json" ] && [ -f $vpr ] && tmux has-session -t '=tv-em' 2>/dev/null && vpb=1
    vpk0=$(vpk)
    mk "" "display: { window: keep }"
    out=$(HOME=$VH PATH=$T/vhup:$PATH TEAM_STATE_DIR=$T/state-vp $S -c $T/v.yaml down --yes 2>&1); rc=$?
    vpk1=$(vpk)
    [ $vpb = 1 ] && [ $rc -eq 129 ] && [ $((vpk0 - vpk1)) = 1 ] && [ ! -e "$vpd/fabrikito-tv.json" ] && [ ! -e $vpr ] && [ -z "$(ls -A "$vpd")" ] \
      && ok "${VP_CASES[12]}" || { bad "${VP_CASES[12]} (rc=$rc, before: $vpb, the team's sessions: $vpk0 then $vpk1)"; echo "$out" | tail -3; ls -A "$vpd" $T/state-vp; tmux list-sessions -F '#{session_name}' 2>/dev/null | grep -E '^tv-'; }
    # Whatever that left (a seat, or on a failure the profile) goes with a down that nothing ends.
    vps "" down --yes >/dev/null 2>&1
  else
    bad "${VP_CASES[7]} (rc=$rc), or the throwaway home does not give the throwaway DynamicProfiles folder: view is not run"; echo "$out" | tail -3
    for x in 3 4 5 6 8 9 10 11 12 14; do bad "${VP_CASES[$x]} (not run)"; done
    TEAM_STATE_DIR=$T/state-vp $S -c $T/v.yaml down --yes >/dev/null 2>&1
  fi
elif [ "$FAB_OS" = macos ]; then
  for x in "${VP_CASES[@]}"; do bad "$x (not run: lib/platform.rb gave no DynamicProfiles folder for the throwaway home)"; done
else
  vp=$(HOME=$VH $S -c $T/team.yaml view --print 2>&1); rc=$?
  [ $rc -eq 0 ] && [ "$(echo "$vp" | grep -c 'with default profile')" = 7 ] && ! echo "$vp" | grep -qE 'with profile "|Scrollback|fabrikito-tt\.json' && [ -z "$vpd" ] && [ -z "$(ls -A $VH)" ] \
    && [ "$(HOME=$VH ruby $SRC/lib/team_config.rb $T/team.yaml get display.scrollback 2>&1)" = 1000 ] \
    && ok "view --print on Linux uses the default profile and shows no profile, with the default display.scrollback (1000)" || { bad "view --print on Linux and the profile (rc=$rc)"; echo "$vp" | head -3; }
  for x in "${VP_CASES[@]}"; do skip "$x" "macOS only: there is no iTerm2 profile on Linux"; done
fi

echo "--- scrollback: each seat's tmux history (#427)"
# The limit is the pane's own (#{history_limit}): tmux gives a pane its limit when the pane is made, so the
# session's option alone does not say what the seat's pane keeps. The server's global option is read before and
# after: up sets the limit for its sessions, never for the server, which may be the user's own.
[ "$(ruby $SRC/lib/team_config.rb $T/team.yaml get display.history 2>&1)" = 10000 ] && ok "display.history is 10000 lines when the team file does not set it" || bad "display.history default: $(ruby $SRC/lib/team_config.rb $T/team.yaml get display.history 2>&1 | tail -1)"
mkdir -p $T/proj
vhg0=$(tmux show-options -g history-limit 2>&1)
for x in 10000 4321; do
  if [ $x = 10000 ]; then mk "" ""; else mk "" "display: { history: $x }"; fi
  out=$(TEAM_STATE_DIR=$T/state-vh $S -c $T/v.yaml up em --no-view 2>&1); rc=$?
  vhp=$(tmux display-message -p -t '=tv-em:' '#{history_limit}' 2>&1); vhn=$(tmux list-panes -s -t '=tv-em:' 2>/dev/null | grep -c .)
  # The seat itself runs in that pane: a claude process on the pane's terminal, as the launcher looks for one.
  vht=$(tmux display-message -p -t '=tv-em:' '#{pane_tty}' 2>/dev/null); vhe=$(ps -t "${vht#/dev/}" -o comm= 2>/dev/null | grep -cE '(^|/)claude$')
  [ $rc -eq 0 ] && [ "$vhp" = $x ] && [ "$vhn" = 1 ] && [ "$vhe" = 1 ] \
    && ok "up gives the seat's pane a history of $x lines ($([ $x = 10000 ] && echo "the default" || echo "display.history")), in a session of one pane that runs the seat" || { bad "the seat's pane history, wanted $x (rc=$rc): $vhp, $vhn pane(s), $vhe claude process(es) on $vht"; echo "$out" | tail -3; }
  # A guarded run (#353), which every up of this run is: where tmux gives the session's first pane no limit of
  # its own (3.4), the seat runs in a pane up made after it, and that pane is started as the first is, by the bash
  # up runs under, reading no startup file, so the guard stays first on PATH in the pane's own shell. Where the
  # first pane takes the limit (3.8) up makes no other pane, and the same holds of the first.
  if [ $x = 4321 ]; then
    vhc=$(tmux display-message -p -t '=tv-em:' '#{pane_start_command}' 2>&1); vhb=$(env bash -c 'printf %s "$BASH"')
    [ "${TMUX_GUARD_DIR:-}" = "$E2E_GUARD" ] && [ -n "$vhb" ] && [ "$vhc" = "$vhb --noprofile --norc -i" ] \
      && ok "a guarded run: the pane the seat runs in with a display.history of its own is started by the bash up runs under with --noprofile --norc -i, whether it is the session's first pane or one up made for the limit" \
      || bad "a guarded run: the command of the pane the seat runs in with display.history is '$vhc', not '$vhb --noprofile --norc -i'"
  fi
  TEAM_STATE_DIR=$T/state-vh $S -c $T/v.yaml down --yes >/dev/null 2>&1
done
vhg1=$(tmux show-options -g history-limit 2>&1)
echo "$vhg0" | grep -qE '^history-limit [0-9]+$' && [ "$vhg1" = "$vhg0" ] && [ "$vhg0" != "history-limit 4321" ] && [ "$vhg0" != "history-limit 10000" ] \
  && ok "up leaves the server's global history-limit as it was (it sets each seat's session, never the server)" || bad "the server's global history-limit: before '$vhg0', after '$vhg1'"
reject "display.history that is not a whole number" "display.history must be" "" "display: { history: lots }"
reject "a negative display.history" "display.history must be" "" "display: { history: -1 }"
reject "display.scrollback that is neither a whole number nor inherit" "display.scrollback must be" "" "display: { scrollback: unlimited }"
reject "a negative display.scrollback" "display.scrollback must be" "" "display: { scrollback: -5 }"

echo "--- scrollback: check warns when the view would keep unlimited scrollback (#427)"
# With display.scrollback: inherit the view's panes use iTerm2's default profile, so check reads iTerm2's
# preferences for that profile's scrollback. The preferences here are a file this case writes in a throwaway
# home: never the user's own, which no case reads. Two profiles, so the case shows that the one read is the
# default one (Default Bookmark Guid), not the first.
WH=$T/wh; mkdir -p $WH
vwp=$(ruby "$SRC/lib/platform.rb" iterm-prefs "$WH" 2>/dev/null)
case $vwp in "$WH"/*) mkdir -p "$(dirname "$vwp")" ;; *) vwp="" ;; esac
# vwf <guid of the default profile>: G-1 keeps 1000 lines, G-2 is unlimited
vwf() { cat > "$vwp" <<X
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Default Bookmark Guid</key><string>$1</string>
<key>New Bookmarks</key><array>
<dict><key>Guid</key><string>G-1</string><key>Unlimited Scrollback</key><false/><key>Scrollback Lines</key><integer>1000</integer></dict>
<dict><key>Guid</key><string>G-2</string><key>Unlimited Scrollback</key><true/><key>Scrollback Lines</key><integer>1000</integer></dict>
</array></dict></plist>
X
}
vww() { HOME=$WH ruby $SRC/lib/team_config.rb "$1" warnings 2>&1; }
VW_CASES=(
  "check warns that the view keeps unlimited scrollback, with display.scrollback: inherit and an iTerm2 default profile that is unlimited; the preferences file is not changed"
  "check gives no such warning when the default profile keeps 1000 lines, when the team's own profile is used, when display.iterm is false, and when there are no preferences"
)
if [ "$FAB_OS" = macos ] && [ -n "$vwp" ]; then
  vwf G-2; vwc=$(cksum < "$vwp"); vwl=$(ls -A "$(dirname "$vwp")")
  out=$(vww $T/team5.yaml); rc=$?
  out2=$(HOME=$WH $S -c $T/team5.yaml check 2>&1); rc2=$?
  [ "$rc$rc2" = 00 ] && [ "$(echo "$out" | grep -c "unlimited scrollback")" = 1 ] && echo "$out" | grep "unlimited scrollback" | grep -q "^warning: display.scrollback" && echo "$out2" | grep -q "^warning: display.scrollback.*unlimited scrollback" \
    && [ "$(cksum < "$vwp")" = "$vwc" ] && [ "$(ls -A "$(dirname "$vwp")")" = "$vwl" ] \
    && ok "${VW_CASES[0]}" || { bad "${VW_CASES[0]} (rc=$rc, $rc2)"; echo "$out" | tail -2; echo "$out2" | tail -2; }
  vwr=""
  out=$(vww $T/team.yaml); [ $? -eq 0 ] && ! echo "$out" | grep -q "unlimited scrollback" || vwr="$vwr own-profile"
  sed 's#^storage:#display: { iterm: false, scrollback: inherit }\nstorage:#' $T/team.yaml > $T/team8.yaml
  out=$(vww $T/team8.yaml); [ $? -eq 0 ] && ! echo "$out" | grep -q "unlimited scrollback" || vwr="$vwr iterm-false"
  vwf G-1
  out=$(vww $T/team5.yaml); [ $? -eq 0 ] && ! echo "$out" | grep -q "unlimited scrollback" || vwr="$vwr 1000-lines"
  rm -f "$vwp"
  out=$(vww $T/team5.yaml); [ $? -eq 0 ] && ! echo "$out" | grep -q "unlimited scrollback" || vwr="$vwr no-preferences"
  [ -z "$vwr" ] && [ ! -e "$vwp" ] && ok "${VW_CASES[1]}" || { bad "${VW_CASES[1]}:$vwr"; echo "$out" | tail -2; }
elif [ "$FAB_OS" = macos ]; then
  for x in "${VW_CASES[@]}"; do bad "$x (not run: lib/platform.rb gave no preferences path for the throwaway home)"; done
else
  out=$(vww $T/team5.yaml); rc=$?
  [ $rc -eq 0 ] && ! echo "$out" | grep -q "unlimited scrollback" && [ -z "$(ls -A $WH)" ] && ok "check on Linux gives no warning about the view's scrollback, and reads no preferences" || { bad "check on Linux and the view's scrollback (rc=$rc)"; echo "$out" | tail -2; }
  for x in "${VW_CASES[@]}"; do skip "$x" "macOS only: iTerm2 and its preferences are macOS's"; done
fi
echo "--- view leaves the window at its size when a bounds answer is not four integers (#947)"
# size_window, as fabrikito has it, with run_osa from the layer and a stand-in osascript that answers iTerm's
# bounds of the window with VB_WIN and lib/screen_bounds.js with VB_SCR, and logs a set bounds call. No iTerm is
# driven: the stand-in is first on PATH in the subshell only, and FAB_OS=macos there lets run_osa run it on Linux
# too. The subshell has fabrikito's shell options (set -euo pipefail), under which one field made `$2: unbound
# variable`.
mkdir -p $T/vb
cat > $T/vb/osascript <<'EOF' # portable-ok: the case's stand-in osascript
#!/bin/sh
case "$*" in
  *"get bounds"*) printf '%s\n' "$VB_WIN" ;;
  *JavaScript*) printf '%s\n' "$VB_SCR" ;;
  *"set bounds"*) echo "set: $*" >> "$VB_LOG" ;;
esac
EOF
chmod +x $T/vb/osascript # portable-ok: the case's stand-in osascript
# vb_run <window answer> <screen answer>: prints what size_window printed and "rc=<status>"; the set bounds calls
# are in $T/vb/set.log.
vb_run() {
  rm -f "$T/vb/set.log"
  ( set -euo pipefail; PATH=$T/vb:$PATH; HERE=$SRC; FAB_OS=macos
    export VB_WIN="$1" VB_SCR="$2" VB_LOG=$T/vb/set.log
    eval "$(sed -n -e '/^log_field() {/,/^}/p' -e '/^four_ints() {/,/^}/p' -e '/^size_window() {/,/^}/p' "$SRC/fabrikito")"
    size_window 4242 ) 2>&1
  echo "rc=$?"
}
vb_win="warning: left the iTerm window at its size: iTerm's bounds of the window are not four integers:"
vb_scr="warning: left the iTerm window at its size: the screen's usable area (lib/screen_bounds.js) is not four integers:"
# vb_case <name> <window answer> <screen answer> <expected first line>: one line, that line, exit 0, no set bounds.
vb_case() {
  local o
  o=$(vb_run "$2" "$3")
  [ "$o" = "$4"$'\n'"rc=0" ] && [ ! -e $T/vb/set.log ] && ok "view (${vb_tag:-#947}): $1" || { bad "view (${vb_tag:-#947}): $1"; printf '%s\n' "$o" | head -4; cat $T/vb/set.log 2>/dev/null; }
}
# vb_set <name> <window answer> <screen answer> <expected set bounds list>: nothing printed, exit 0, and one set
# bounds call with that list.
vb_set() {
  local o
  o=$(vb_run "$2" "$3")
  [ "$o" = "rc=0" ] && [ "$(cat $T/vb/set.log 2>/dev/null)" = "set: -e tell application \"iTerm2\" to set bounds of window id 4242 to {$4}" ] \
    && ok "view (${vb_tag:-#947}): $1" || { bad "view (${vb_tag:-#947}): $1"; printf '%s\n' "$o" | head -3; cat $T/vb/set.log 2>/dev/null; }
}
vb_case "a window bounds answer of one field is named, and the window left at its size" "100" "0 25 1440 875" "$vb_win '100'"
vb_case "an empty window bounds answer is named, and the window left at its size" "" "0 25 1440 875" "$vb_win ''"
vb_case "a window bounds answer that is not numbers is named, and the window left at its size" "0, 25, wide, 900" "0 25 1440 875" "$vb_win '0, 25, wide, 900'"
vb_case "a screen bounds answer of one field is named, with no unbound variable, and the window left at its size" "0, 25, 1440, 900" "0" "$vb_scr '0'"
vb_case "an empty screen bounds answer is named, and the window left at its size" "0, 25, 1440, 900" "" "$vb_scr ''"
vb_case "a screen bounds answer that is not numbers is named, and the window left at its size" "0, 25, 1440, 900" "0 25 1440 NaN" "$vb_scr '0 25 1440 NaN'"
vb_case "a screen bounds answer with an empty first field (a leading comma) is named" "0, 25, 1440, 900" ", 25, 1440, 875" "$vb_scr ', 25, 1440, 875'"
vb_case "a screen bounds answer with a leading zero (octal to bash) is named" "0, 25, 1440, 900" "0 025 1440 875" "$vb_scr '0 025 1440 875'"
vb_case "a screen bounds answer with an escape in it is shown escaped" "0, 25, 1440, 900" $'0 25\e[2J' "$vb_scr '0 25\\x1B[2J'"
# Four integers keep today's behaviour: one set bounds call with the screen's four numbers, and nothing printed.
# The second pair is a window on a display left of the menu-bar screen, whose coordinates are negative.
vb_o=$(vb_run "0, 25, 1440, 900" "0 25 1440 875")
[ "$vb_o" = "rc=0" ] && [ "$(cat $T/vb/set.log 2>/dev/null)" = "set: -e tell application \"iTerm2\" to set bounds of window id 4242 to {0, 25, 1440, 875}" ] \
  && ok "view (#947): four integers from both answers size the window as before, with nothing printed" || { bad "view (#947): four integers size the window"; printf '%s\n' "$vb_o" | head -3; cat $T/vb/set.log 2>/dev/null; }
vb_o=$(vb_run "-1440, 25, -100, 900" "-1920 0 0 1055")
[ "$vb_o" = "rc=0" ] && [ "$(cat $T/vb/set.log 2>/dev/null)" = "set: -e tell application \"iTerm2\" to set bounds of window id 4242 to {-1920, 0, 0, 1055}" ] \
  && ok "view (#947): negative integers (a display left of the menu-bar screen) size the window as before" || { bad "view (#947): negative integers size the window"; printf '%s\n' "$vb_o" | head -3; cat $T/vb/set.log 2>/dev/null; }
# A number of more than six digits is a bad answer like any other (#953): past 64 bits, bash's arithmetic wraps it
# with no error, and a screen number would reach set bounds as given. Six digits, negative or not, and -0 still size
# the window as before.
vb_tag=#953
vb_case "a window bounds answer with a number past 64 bits is named, and the window left at its size" "0, 25, 99999999999999999999, 900" "0 25 1440 875" "$vb_win '0, 25, 99999999999999999999, 900'"
vb_case "a screen bounds answer with a number past 64 bits is named, and nothing is set" "0, 25, 1440, 900" "0 25 1440 99999999999999999999" "$vb_scr '0 25 1440 99999999999999999999'"
vb_case "a window bounds answer with a seven-digit negative number is named" "-1000000, 25, 1440, 900" "0 25 1440 875" "$vb_win '-1000000, 25, 1440, 900'"
vb_case "a screen bounds answer with a seven-digit number is named" "0, 25, 1440, 900" "0 25 1000000 875" "$vb_scr '0 25 1000000 875'"
vb_set "six-digit numbers, negative or not, in both answers size the window as before" "-999999, 0, 999999, 900" "-999999 0 999999 1055" "-999999, 0, 999999, 1055"
vb_set "-0 in both answers sizes the window as before" "-0, 25, 1440, 900" "-0 25 1440 875" "-0, 25, 1440, 875"
vb_tag=
e2e_end=view # the last line: test/e2e.sh checks that the file ran to here
