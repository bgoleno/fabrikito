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
