# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# migrate, status, a dirty legacy worktree, an unmounted volume. Stops w2 at the end.
echo "--- migrate then up w2"
$S -c $T/team.yaml migrate w2 2>&1 | grep -E "moved|REFUSE|skip" | cut -c1-150
$S -c $T/team.yaml up --no-view w2 2>&1 | grep -E "start|error" | cut -c1-150
case "$(git -C $T/repo worktree list)" in *"$VOL/$ROOT/team-w2"*) ok "w2 recreated on the volume";; *) bad "w2 recreated on the volume";; esac
[ ! -d $T/repo/.claude/worktrees/team-w2 ] && ok "legacy w2 folder gone" || bad "legacy w2 folder gone"
[ "$(grep -c '^w2 ' $T/boot.log)" = 1 ] && [ "$(grep -c '^w1 ' $T/boot.log)" = 1 ] && ok "repo.bootstrap runs once per new worktree: for w2 now, not again for w1" || { bad "repo.bootstrap runs"; cat $T/boot.log; }
# w2 (auto_memory: true) starts only now: its launch script and environment leave auto memory alone.
[ -f $T/state/launch/w2.sh ] && ! grep -q "export CLAUDE_CODE_DISABLE_AUTO_MEMORY" $T/state/launch/w2.sh && grep -qx "unset CLAUDE_CODE_DISABLE_AUTO_MEMORY" $T/state/launch/w2.sh && grep -qx "w2 CLAUDE_CODE_DISABLE_AUTO_MEMORY=unset" $T/env.log && ok "auto memory: w2 (auto_memory: true) runs without the variable: its launch script unsets it, whatever the tmux server holds" || { bad "auto memory: w2 launch"; grep AUTO_MEMORY $T/env.log; grep -H AUTO_MEMORY $T/state/launch/w2.sh 2>&1; }
echo "--- status"; $S -c $T/team.yaml status | cut -c1-150
echo "--- a claude process in a seat's worktree, off its pane (#928)"
# A Claude Code background session (agent view) runs under Claude Code's supervisor, off the seat's pane. Seen on Claude
# Code 2.1.316: a session moved with /bg runs as "claude bg-spare" under a "claude bg-pty-host" that holds a terminal
# of its own for it, and one the supervisor started runs as the claude executable's path under such a host. Three
# stand-ins, each a compiled program (macOS kills a copy of /bin/sleep at its start, 137), started in w2's worktree:
# bgn, named claude, in a session of its own (setsid) with no terminal; bgt, named claude, on a terminal of its own
# (another tmux session's pane), not the seat's: another claude session; bgh, named "claude bg-pty-host", on another
# pane, with its child bgc, named claude: the child is a background session, and the host is never named. w2 is up,
# and its pane's own claude works in the same worktree: it is never named either.
bgw=$VOL/$ROOT/team-w2 bgx=$T/bg928
mkdir -p "$bgx" && printf '#include <unistd.h>\nint main(void) { sleep(120); return 0; }\n' > "$bgx/s.c" && cc -o "$bgx/claude" "$bgx/s.c" \
  && printf '#include <unistd.h>\nint main(int c, char **v) { if (c > 1 && fork() == 0) { execv(v[1], v + 1); _exit(1); } sleep(120); return 0; }\n' > "$bgx/h.c" \
  && cc -o "$bgx/claude bg-pty-host" "$bgx/h.c"
bgs0=$($S -c $T/team.yaml status 2>&1); bgd0=$($S -c $T/team.yaml down w2 2>&1)
perl -MPOSIX -e 'POSIX::setsid(); chdir(shift) or exit 1; exec @ARGV' "$bgw" "$bgx/claude" </dev/null >/dev/null 2>&1 &
bgn=$!
tmux new-session -d -s bg928t -c "$bgw" "exec '$bgx/claude'"
tmux new-session -d -s bg928h -c "$bgw" "exec '$bgx/claude bg-pty-host' '$bgx/claude'"
# bgpids: this run's stand-ins, with their parent; bgc is the host's child. A stand-in is a process whose command line
# starts with a path under $bgx. It reads args, not comm: Linux's comm is the name alone, at most 15 characters, with no
# path. The path reaches awk through the environment, since an awk given it as an argument would match itself.
bgpids() {
  LC_ALL=C ps -U "$(id -u)" -o pid=,ppid=,args= |
    BGX="$bgx/" awk '{ c = $0; sub(/^[ \t]*[0-9]+[ \t]+[0-9]+[ \t]+/, "", c) } index(c, ENVIRON["BGX"]) == 1 { print $1, $2 }'
}
bgt="" bgh="" bgc=""
for bgi in 1 2 3 4 5 6 7 8 9 10; do
  bgt=$(tmux display-message -p -t '=bg928t:' '#{pane_pid}' 2>/dev/null); bgh=$(tmux display-message -p -t '=bg928h:' '#{pane_pid}' 2>/dev/null)
  bgc=$(bgpids | awk -v h="$bgh" '$2 == h { print $1; exit }')
  [ -n "$bgt" ] && [ -n "$bgc" ] && case $(ps -o comm= -p "$bgn" 2>/dev/null) in *claude) true ;; *) false ;; esac && break
  sleep 0.5
done
bgtt=$(ps -o tty= -p "$bgt" 2>/dev/null | tr -d ' ')
bgs1=$($S -c $T/team.yaml status 2>&1); bgd1=$($S -c $T/team.yaml down w2 2>&1); bgy1=$($S -c $T/team.yaml down w1 2>&1)
for bgi in $(bgpids | awk '{ print $1 }'); do kill "$bgi" 2>/dev/null; done; wait "$bgn" 2>/dev/null
for bgi in 1 2 3 4 5 6 7 8 9 10; do [ -z "$(bgpids)" ] && break; sleep 0.5; done
bgleft=$(bgpids)
rm -f "$bgx/claude" "$bgx/claude bg-pty-host" "$bgx/s.c" "$bgx/h.c"; rmdir "$bgx" 2>/dev/null
bgend="Claude Code's own \`claude agents\` lists background sessions, and \`claude stop <id>\` ends one."
bgbg="works in its worktree, off its pane: a Claude Code background session (agent view)."
bgx=""
[ -n "$bgt" ] && [ -n "$bgh" ] && [ -n "$bgc" ] && [ -n "$bgtt" ] || bgx="$bgx [a stand-in did not start: t=$bgt h=$bgh c=$bgc tty=$bgtt]"
printf '%s\n' "$bgs0" "$bgd0" | grep -q 'claude process' && bgx="$bgx [a line with no such process: $(printf '%s\n' "$bgs0" "$bgd0" | grep 'claude process' | tr '\n' '|')]"
for bgi in "w2: claude process $bgn $bgbg" "w2: claude process $bgc $bgbg" "w2: claude process $bgt works in its worktree, on $bgtt, not the seat's pane: another claude session."; do
  printf '%s\n' "$bgs1" | grep -qxF "NOTICE $bgi Status, say and down do not reach it. $bgend" || bgx="$bgx [status, $bgi]"
  printf '%s\n' "$bgd1" | grep -qxF "note: $bgi down --yes would not stop it. $bgend" || bgx="$bgx [down, $bgi]"
done
[ "$(printf '%s\n' "$bgs1" | grep -c 'claude process')" = 3 ] || bgx="$bgx [status names other processes (the host $bgh, or the pane's): $(printf '%s\n' "$bgs1" | grep 'claude process' | tr '\n' '|')]"
! printf '%s\n' "$bgy1" | grep -q 'claude process' || bgx="$bgx [down w1 names w2's processes: $(printf '%s' "$bgy1" | tr '\n' '|')]"
tmux has-session -t '=tt-w2:' 2>/dev/null || bgx="$bgx [w2 is not up]"
[ -z "$bgleft" ] || bgx="$bgx [stand-ins left running: $(printf '%s' "$bgleft" | tr '\n' '|')]"
[ -z "$bgx" ] && ok "status names each claude process at work in a seat's worktree off its pane, a background session when it has no terminal or runs under a bg-pty-host (never named itself), another session on a terminal of its own, and down says it would not stop them; with none, neither says anything, and the pane's own claude is never named (#928)" \
  || bad "claude processes in a seat's worktree off its pane (#928):$bgx"
echo "--- dirty legacy is refused"
$S -c $T/team.yaml down --yes w1 >/dev/null; $S -c $T/team.yaml migrate w1 2>&1 | grep -c "removed 0" | grep -q 1 && true
rm -rf "$VOL/$ROOT/team-w1.tmp" 2>/dev/null
git -C $T/repo worktree remove --force "$VOL/$ROOT/team-w1" && git -C $T/repo worktree add -q --detach $T/repo/.claude/worktrees/team-w1 origin/main && echo scratch > $T/repo/.claude/worktrees/team-w1/untracked.txt
mig=$($S -c $T/team.yaml migrate w1 2>&1); echo "$mig" | grep -E "REFUSE|moved" | cut -c1-140
echo "$mig" | grep -q "REFUSE w1" && [ -f $T/repo/.claude/worktrees/team-w1/untracked.txt ] && ok "dirty worktree refused and untouched" || bad "dirty worktree refused and untouched"
# A worktree that a running process works in is never removed (#121), whatever tmux server migrate
# reaches. w1 is down here, so `alive` sees no seat, as a copy of the team file on another server
# would see a real one. A stand-in "running seat" (a process whose working folder is inside the
# worktree) must keep it whole, git-ignored files included (.env.local and conf/ are excluded).
LW=$T/repo/.claude/worktrees/team-w1
rm "$LW/untracked.txt" && mkdir -p $LW/conf && echo "SEAT=1" > $LW/.env.local && echo '{"seat":1}' > $LW/conf/local.json
[ -z "$(git -C $LW status --porcelain)" ] || bad "test setup: the legacy w1 worktree is not clean"
(cd $LW/conf && exec sleep 600) & seatpid=$!
sleep 1
tree() { (cd $LW 2>/dev/null && find . -path ./.git -prune -o -type f -print | LC_ALL=C sort | while IFS= read -r f; do cksum "$f"; done); }
t0=$(tree)
mig=$($S -c $T/team.yaml migrate w1 2>&1)
[ -d $LW ] && [ -n "$t0" ] && [ "$(tree)" = "$t0" ] && echo "$t0" | grep -qF ".env.local" && echo "$mig" | grep -qE "REFUSE w1: .*/worktrees/team-w1 is the working folder of a running process" && echo "$mig" | grep -qF "removed 0 worktree(s)" \
  && ok "migrate keeps a clean worktree that a running process works in (its folder, ignored files and all, byte-identical)" || { bad "migrate removed or changed a worktree in use"; echo "$mig" | head -4; }
kill $seatpid 2>/dev/null; wait $seatpid 2>/dev/null
mig=$($S -c $T/team.yaml migrate w1 2>&1)
[ ! -e $LW ] && echo "$mig" | grep -qE "moved  w1: removed .*/worktrees/team-w1;" && ok "the same worktree, idle once the process is gone, is migrated" || { bad "idle worktree not migrated"; echo "$mig" | head -4; }
echo "$mig" | grep -qF "; '$S -c $T/team.yaml up w1' recreates it at" && ok "migrate's hint to recreate the worktree names the team file (-c), which up needs when run from a seat" || { bad "migrate's hint without -c"; echo "$mig" | grep moved; }
# A backslash in the path must not hide the process working there: lsof prints it escaped, so the
# path cannot be matched, and migrate refuses the worktree rather than guess. Linux refuses the same
# path (cwd_form in lib/platform.sh), so both platforms answer alike; cwd_why gives each one's words.
BW="$T/back\\tslash/team-w1"; mkdir -p "$T/back\\tslash" && git -C $T/repo worktree add -q --detach "$BW" origin/main
(cd "$BW" && exec sleep 600) & seatpid=$!
sleep 1
mig=$($S -c $T/team.yaml migrate w1 2>&1)
[ -d "$BW" ] && echo "$mig" | grep -qF "tslash/team-w1: $(cwd_why 3)" && echo "$mig" | grep -qF "removed 0 worktree(s)" && ok "migrate keeps a worktree in use whose path has a backslash in it (refused: it cannot be matched as written)" || { bad "worktree in use with a backslash in its path"; echo "$mig" | head -4; }
kill $seatpid 2>/dev/null; wait $seatpid 2>/dev/null
git -C $T/repo worktree remove --force "$BW" 2>/dev/null
# A newline in a worktree's path (#134): read line by line, "$T/nl/a/team-w1<newline>b/team-w1" is
# two paths, the first a truncated one named like w1's worktree. migrate must handle it under its
# full path (lsof would print the newline escaped, so it is refused) and show it escaped, on one line.
# git prints the physical path ($T may sit under a symlink, as /var does on macOS), so NE uses it.
# Every line that names the folder must name all of it: none may show the truncated path.
NW="$T/nl/a/team-w1"$'\n'"b/team-w1"; NE="$(cd "$T" && pwd -P)/nl/a/team-w1\\nb/team-w1"
# The truncated path is made a real folder too, so code that misread the list would get past its -d
# check and act on it, the issue's own case, not only report it "registered but missing".
mkdir -p "$T/nl/a/team-w1"$'\n'"b" "$T/nl/a/team-w1" && git -C $T/repo worktree add -q --detach "$NW" origin/main
mig=$($S -c $T/team.yaml migrate w1 2>&1)
[ -d "$NW" ] && echo "$mig" | grep -qF "REFUSE w1: cannot tell whether a running process works in $NE: $(cwd_why 3)" && echo "$mig" | grep -qxF "  $NE" &&
  ! echo "$mig" | grep -F "/nl/a/team-w1" | grep -qvF '/nl/a/team-w1\nb/team-w1' && ! echo "$mig" | grep -qxF "  b/team-w1" && echo "$mig" | grep -qF "removed 0 worktree(s)" &&
  ok "migrate handles a worktree with a newline in its path under its full path (refused), and lists it escaped on one line" || { bad "worktree with a newline in its path"; echo "$mig"; }
git -C $T/repo worktree remove --force "$NW" 2>/dev/null
rmdir "$T/nl/a/team-w1" 2>/dev/null
# A registered worktree that migrate cannot look up (#851): its parent folder cannot be entered (mode 000), so
# [ -d ] is false although the worktree is there, and git worktree prune would drop its listing. migrate says it
# cannot tell and advises no prune; a worktree that is really gone keeps today's advice. git prints the physical
# path ($T may sit under a symlink), so MP851 is used in what is matched. root enters any folder, so the first
# case is skipped where the parent is still enterable.
MP851=$(cd "$T" && pwd -P)
git -C $T/repo worktree add -q --detach "$T/locked851/team-w1" origin/main && chmod 000 "$T/locked851"
if [ -x "$T/locked851" ]; then
  chmod 755 "$T/locked851"; skip "migrate names no prune for a registered worktree it cannot look up from here (#851)" "the parent folder is still enterable at mode 000 (root)"
else
  mig=$($S -c $T/team.yaml migrate w1 2>&1); chmod 755 "$T/locked851"
  echo "$mig" | grep -qF "skip   w1: cannot tell whether $MP851/locked851/team-w1 is there: migrate cannot look it up from here" && echo "$mig" | grep -qF "Do not run git worktree prune for it" &&
    ! echo "$mig" | grep -qF "registered but missing" && ! echo "$mig" | grep -qF "worktree prune)" && echo "$mig" | grep -qF "removed 0 worktree(s)" &&
    [ -d "$T/locked851/team-w1" ] && git -C $T/repo worktree list --porcelain | grep -qxF "worktree $MP851/locked851/team-w1" &&
    ok "migrate names no prune for a registered worktree it cannot look up from here (#851)" || { bad "migrate with a registered worktree under a folder it cannot enter (#851)"; echo "$mig" | head -4; }
fi
git -C $T/repo worktree remove --force "$T/locked851/team-w1" 2>/dev/null
git -C $T/repo worktree add -q --detach "$T/gone851/team-w1" origin/main && rm -r "$T/gone851/team-w1"
mig=$($S -c $T/team.yaml migrate w1 2>&1)
echo "$mig" | grep -qxF "skip   w1: $MP851/gone851/team-w1 is registered but missing (run: git -C $T/repo worktree prune)" && ! echo "$mig" | grep -qF "cannot tell whether" && echo "$mig" | grep -qF "removed 0 worktree(s)" &&
  ok "migrate still advises git worktree prune for a registered worktree that is gone (#851: unchanged)" || { bad "migrate with a registered worktree that is gone (#851)"; echo "$mig" | head -4; }
# Only this one listing is dropped: a prune would drop every listing git cannot see, not only the case's.
git -C $T/repo worktree remove --force "$T/gone851/team-w1" 2>/dev/null
# A git that cannot list with -z must stop migrate and up (#134, tl's review). The list is read
# through a process substitution, whose exit status bash drops, so without the check it reads as "no
# other worktrees": migrate reports "removed 0" and up skips #121's legacy refusal. The stand-in fails
# only on `worktree list ... -z`, as a git older than 2.36 does, and passes every other call through.
mkdir -p $T/oldgit && cat > $T/oldgit/git <<G
#!/bin/sh
case " \$* " in *" worktree list "*" -z "*) echo "error: unknown switch 'z'" >&2; exit 129 ;; esac
exec $(command -v git) "\$@"
G
chmod +x $T/oldgit/git
og=$(PATH=$T/oldgit:$PATH $S -c $T/team.yaml migrate w1 2>&1); rc=$?
[ $rc -ne 0 ] && echo "$og" | grep -qF "needs git 2.36 or later" && ! echo "$og" | grep -qF "removed 0" &&
  ok "migrate stops when git cannot list the worktrees with -z, instead of reporting nothing to do" || { bad "migrate with a git that cannot list with -z (rc=$rc)"; echo "$og"; }
# Each changed copy of team.yaml below is the same team (prefix tt, its seats running) in its state folder,
# $T/state, whose record names team.yaml: up refuses that without --state-from-env (#694). up writes its record
# before the worktree checks that stop these, so wt_rec gives the folder team.yaml's record back after each.
wt_rec() { rm -f "$T/state/team-file"; printf '%s\n' "$T/team.yaml" > "$T/state/team-file"; chmod 600 "$T/state/team-file"; }
cp $T/team.yaml $T/team9.yaml && echo '  w9: { title: Worker Nine, workdir: { type: worktree }, prompt_text: "w9 prompt" }' >> $T/team9.yaml
git -C $T/repo worktree add -q --detach $T/legacy9/team-w9 origin/main
og=$(PATH=$T/oldgit:$PATH $S -c $T/team9.yaml up --no-view --state-from-env w9 2>&1); rc=$?; wt_rec
[ $rc -ne 0 ] && echo "$og" | grep -qF "needs git 2.36 or later" && [ ! -e $VOL/$ROOT/team-w9 ] && ! tmux has-session -t '=tt-w9' 2>/dev/null &&
  ok "up stops when git cannot list the worktrees with -z, so the legacy-worktree refusal is never skipped (no worktree made, no seat started)" || { bad "up with a git that cannot list with -z (rc=$rc)"; echo "$og"; }
tmux kill-session -t '=tt-w9' 2>/dev/null; git -C $T/repo worktree remove --force "$VOL/$ROOT/team-w9" 2>/dev/null; git -C $T/repo worktree remove --force "$T/legacy9/team-w9" 2>/dev/null
# A seat's worktree registered at a path that is not on disk (#822): a checkout copied from another host keeps
# that host's worktrees registered. migrate has nothing to move there, so up names the step that works, git
# worktree prune, and leaves the registration as it is. A registered worktree that is on disk keeps the
# migrate message, with or without a missing one beside it: migrate moves the one and names prune for the other.
# git prints the physical path ($T may sit under a symlink), so TP is used in what is matched.
TP=$(cd "$T" && pwd -P)
git -C $T/repo worktree add -q --detach "$T/gone9/team-w9" origin/main && rm -r "$T/gone9/team-w9"
og=$($S -c $T/team9.yaml up --no-view --state-from-env w9 2>&1); rc=$?; wt_rec
[ $rc -ne 0 ] && echo "$og" | grep -qF "'w9' already has a worktree elsewhere ($TP/gone9/team-w9), registered but not on disk" && echo "$og" | grep -qF "list what prune would drop: git -C $T/repo worktree prune -n -v. If it names only worktrees that are gone, run: git -C $T/repo worktree prune, then the same up command again" && ! echo "$og" | grep -qF "migrate w9" &&
  git -C $T/repo worktree list --porcelain | grep -qxF "worktree $TP/gone9/team-w9" && [ ! -e "$VOL/$ROOT/team-w9" ] && ! tmux has-session -t '=tt-w9' 2>/dev/null &&
  ok "up names git worktree prune, not migrate, when the seat's worktree elsewhere is registered but not on disk (registration kept, no worktree made, no seat started)" || { bad "up with a registered worktree that is not on disk (rc=$rc)"; echo "$og" | tail -3; }
git -C $T/repo worktree add -q --detach "$T/here9/team-w9" origin/main
og=$($S -c $T/team9.yaml up --no-view --state-from-env w9 2>&1); rc=$?; wt_rec
[ $rc -ne 0 ] && echo "$og" | grep -qF "'w9' already has a worktree elsewhere (" && echo "$og" | grep -qF "$TP/gone9/team-w9" && echo "$og" | grep -qF "$TP/here9/team-w9" && echo "$og" | grep -qF "Stop the seat and run: " && echo "$og" | grep -qF " -c $T/team9.yaml migrate w9" && ! echo "$og" | grep -qF "worktree prune" &&
  [ ! -e "$VOL/$ROOT/team-w9" ] && ! tmux has-session -t '=tt-w9' 2>/dev/null &&
  ok "up keeps the migrate message when one of the seat's worktrees elsewhere is on disk and another is not" || { bad "up with a registered worktree on disk and one not (rc=$rc)"; echo "$og" | tail -3; }
git -C $T/repo worktree prune
og=$($S -c $T/team9.yaml up --no-view --state-from-env w9 2>&1); rc=$?; wt_rec
[ $rc -ne 0 ] && echo "$og" | grep -qF "'w9' already has a worktree elsewhere ($TP/here9/team-w9). Stop the seat and run: " && echo "$og" | grep -qF " -c $T/team9.yaml migrate w9" && ! echo "$og" | grep -qF "worktree prune" &&
  [ -d "$T/here9/team-w9" ] && [ ! -e "$VOL/$ROOT/team-w9" ] && ! tmux has-session -t '=tt-w9' 2>/dev/null &&
  ok "up still names migrate when the seat's worktree elsewhere is on disk (#822: unchanged)" || { bad "up with a registered worktree on disk (rc=$rc)"; echo "$og" | tail -3; }
tmux kill-session -t '=tt-w9' 2>/dev/null; git -C $T/repo worktree remove --force "$VOL/$ROOT/team-w9" 2>/dev/null; git -C $T/repo worktree remove --force "$T/here9/team-w9" 2>/dev/null
# A worktree that is there but that up cannot look up (tl on #833): its parent folder cannot be entered (mode
# 000), so [ -d ] is false for it, and git worktree prune would drop its listing. up says it cannot tell and
# advises no prune. root enters any folder, so the case is skipped where the parent is still enterable.
git -C $T/repo worktree add -q --detach "$T/locked9/team-w9" origin/main && chmod 000 "$T/locked9"
if [ -x "$T/locked9" ]; then
  chmod 755 "$T/locked9"; skip "up names no prune when the seat's worktree elsewhere cannot be looked up from here (#822, tl on #833)" "the parent folder is still enterable at mode 000 (root)"
else
  og=$($S -c $T/team9.yaml up --no-view --state-from-env w9 2>&1); rc=$?; wt_rec; chmod 755 "$T/locked9"
  [ $rc -ne 0 ] && echo "$og" | grep -qF "'w9' already has a worktree elsewhere ($TP/locked9/team-w9), and up cannot tell whether it is on disk: it cannot look up $TP/locked9/team-w9 from here" && echo "$og" | grep -qF "Do not run git worktree prune for it" &&
    ! echo "$og" | grep -qF "prune -n -v" && ! echo "$og" | grep -qF "registered but not on disk" && ! echo "$og" | grep -qF "migrate w9" &&
    [ -d "$T/locked9/team-w9" ] && git -C $T/repo worktree list --porcelain | grep -qxF "worktree $TP/locked9/team-w9" && [ ! -e "$VOL/$ROOT/team-w9" ] && ! tmux has-session -t '=tt-w9' 2>/dev/null &&
    ok "up names no prune when the seat's worktree elsewhere cannot be looked up from here (#822, tl on #833)" || { bad "up with a registered worktree under a folder it cannot enter (rc=$rc)"; echo "$og" | tail -3; }
fi
tmux kill-session -t '=tt-w9' 2>/dev/null; git -C $T/repo worktree remove --force "$VOL/$ROOT/team-w9" 2>/dev/null; git -C $T/repo worktree remove --force "$T/locked9/team-w9" 2>/dev/null
# A worktree's branch name is shown escaped too (sec's review): git refuses ESC and a newline in a ref
# name but takes a bidi override (U+202E), which would reorder the line on a terminal.
BR="bidi"$'\xe2\x80\xae'"txt"; git -C $T/repo worktree add -q -b "$BR" $T/bidi/team-w1 origin/main
mig=$($S -c $T/team.yaml migrate w1 2>&1)
[ -d $T/bidi/team-w1 ] && echo "$mig" | grep -qF "has branch 'bidi\xE2\x80\xAEtxt' checked out" && ! echo "$mig" | grep -qF "$BR" &&
  ok "migrate shows a worktree's branch name escaped (a bidi override), and keeps the worktree" || { bad "branch name with a bidi override"; echo "$mig"; }
git -C $T/repo worktree remove --force "$T/bidi/team-w1" 2>/dev/null; git -C $T/repo branch -q -D "$BR" 2>/dev/null
echo "--- unmounted volume"
$S -c $T/team.yaml down --yes w2 >/dev/null
# The mount point of a drive that is not mounted, on either platform: an empty folder of the run's own
# that is no mount point (on Linux, what /mnt/<name> is when its disk is missing). mkdir -p would work
# there and land on the disk that holds the folder, which is what the mount check is for.
mkdir -p $T/wt-unmounted
sed "s#volume: $VOL#volume: $T/wt-unmounted#" $T/team.yaml > $T/team2.yaml
echo '  w3: { title: Worker Three, workdir: { type: worktree }, prompt_text: "w3 prompt" }' >> $T/team2.yaml
rm_out=$($S -c $T/team2.yaml up --no-view --state-from-env w3 2>&1); rc=$?; wt_rec; echo "$rm_out" | grep -E "error|skip" | cut -c1-150 | head -2
[ $rc -ne 0 ] && echo "$rm_out" | grep -qF "storage volume $T/wt-unmounted is not mounted; refusing to put worktrees on another disk" && ok "unmounted volume refused with a clear error" || { bad "unmounted volume refused (rc=$rc)"; echo "<<<$rm_out>>>"; }
[ -z "$(ls -A $T/wt-unmounted)" ] && ! tmux has-session -t '=tt-w3' 2>/dev/null && ok "nothing created at the missing volume, and no seat started" || { bad "nothing created at the missing volume"; ls -la $T/wt-unmounted; }
# A volume named by a link to a mounted volume (tl on #417): folders made through it would land on the
# volume it leads to, as macOS's /Volumes/<name> link to the boot disk would put them on the internal
# disk. That link cannot be made without root; a link of the run's own to the test volume stands for it.
# On Linux the mount table holds the link's real path, so only the proof that the volume is its own mount
# point refuses it, and it must do so before up makes the worktree folder.
ln -s "$VOL" $T/vol-link
sed "s#volume: $VOL, root: $ROOT#volume: $T/vol-link, root: $ROOT-link#" $T/team.yaml > $T/team-vl.yaml
echo '  w3: { title: Worker Three, workdir: { type: worktree }, prompt_text: "w3 prompt" }' >> $T/team-vl.yaml
rm_out=$($S -c $T/team-vl.yaml up --no-view --state-from-env w3 2>&1); rc=$?; wt_rec
[ $rc -ne 0 ] && echo "$rm_out" | grep -qF "storage volume $T/vol-link is not mounted; refusing to put worktrees on another disk" && ok "a volume that is a link to a mounted volume is refused" || { bad "a volume that is a link to a mounted volume (rc=$rc)"; echo "<<<$rm_out>>>"; }
[ ! -e "$VOL/$ROOT-link" ] && ! tmux has-session -t '=tt-w3' 2>/dev/null && ok "nothing made through a volume that is a link, and no seat started" || { bad "a folder was made through a volume that is a link"; ls -la "$VOL/$ROOT-link"; }
$S -c $T/team-vl.yaml check 2>&1 | grep -qF "[volume $T/vol-link: not mounted]" && ok "check says a volume that is a link to a mounted volume is not mounted" || bad "check on a volume that is a link"
if [ "$FAB_OS" = macos ]; then
  # macOS's own form of the same mistake, a /Volumes/<name> that is not there.
  sed "s#volume: $VOL#volume: /Volumes/NotMounted#" $T/team.yaml > $T/team-nv.yaml # portable-ok: macOS only, its own mount folder
  echo '  w3: { title: Worker Three, workdir: { type: worktree }, prompt_text: "w3 prompt" }' >> $T/team-nv.yaml
  rm_out=$($S -c $T/team-nv.yaml up --no-view --state-from-env w3 2>&1); wt_rec
  echo "$rm_out" | grep -q "is not mounted; refusing" && ok "unmounted /Volumes volume refused with a clear error" || { bad "unmounted /Volumes volume refused"; echo "<<<$rm_out>>>"; }
  [ ! -e /Volumes/NotMounted ] && ok "nothing created at the missing /Volumes volume" || bad "nothing created at the missing /Volumes volume" # portable-ok: macOS only, its own mount folder
else
  skip "unmounted /Volumes volume refused with a clear error" "macOS only: /Volumes is macOS's mount folder"
  skip "nothing created at the missing /Volumes volume" "macOS only: /Volumes is macOS's mount folder"
fi
# The base is the remote branch: a local branch named like it (refs/heads/origin/main, which git takes
# first for the short name) must not make a commit the base does not have look pushed, or migrate would
# remove the only copy of it. The branch is the repository's, seen by every worktree: deleted right after.
BB=$T/basebr/team-w1; git -C $T/repo worktree add -q --detach $BB origin/main
git -C $BB -c user.name=e2e -c user.email=e2e@example.invalid commit -q --allow-empty -m "a commit the base does not have"
git -C $T/repo branch -q origin/main "$(git -C $BB rev-parse HEAD)"
mig=$($S -c $T/team.yaml migrate w1 2>&1)
git -C $T/repo branch -q -D origin/main
[ -d $BB ] && echo "$mig" | grep -qF "basebr/team-w1 HEAD is not contained in origin/main" && echo "$mig" | grep -qF "removed 0 worktree(s)" &&
  ok "migrate keeps a worktree with a commit outside the remote base, even with a local branch named like the base that holds it" || { bad "migrate with a local branch named like the base"; echo "$mig" | head -4; }
git -C $T/repo worktree remove --force "$BB" 2>/dev/null
# status.showUntrackedFiles=no in git's config hides new files from a plain `git status`: migrate asks for them.
UW=$T/untr/team-w1; git -C $T/repo worktree add -q --detach $UW origin/main && echo scratch > $UW/new.txt
git -C $T/repo config status.showUntrackedFiles no; mig=$($S -c $T/team.yaml migrate w1 2>&1); git -C $T/repo config --unset status.showUntrackedFiles
[ -f $UW/new.txt ] && echo "$mig" | grep -qF "untr/team-w1 has uncommitted or untracked files" &&
  ok "migrate keeps a worktree with a new file even with status.showUntrackedFiles=no in git's config" || { bad "migrate with a new file under status.showUntrackedFiles=no"; echo "$mig" | head -4; }
git -C $T/repo worktree remove --force "$UW" 2>/dev/null
# The same for migrate (tl and sec2, reviews at 7266d2f): under a UTF-8 locale, a process in a folder with é
# in its name elsewhere must not cost migrate its answer about a worktree with an ASCII path: busy, it is
# kept and the holder named by its pid; idle, it is moved.
AW=$T/asc/team-w1; git -C $T/repo worktree add -q --detach "$AW" origin/main
AF="$T/caf"$'\xc3\xa9'; mkdir -p "$AF"; (cd "$AF" && exec sleep 600) & bp=$!
(cd "$AW" && exec sleep 600) & seatpid=$!
sleep 1
# The precondition: the list of working folders does give that folder raw (lsof under a UTF-8 locale;
# /proc always does).
if [ "$FAB_OS" = macos ]; then raw=$(LC_ALL=C.UTF-8 lsof -w -d cwd -F n 2>/dev/null | grep -cxF "n$(cd "$AF" && pwd -P)") # portable-ok: a stand-in, or the raw form the layer reads on each platform
else raw=0; [ "$(readlink "/proc/$bp/cwd" 2>/dev/null)" = "$(cd "$AF" && pwd -P)" ] && raw=1; fi # portable-ok: a stand-in, or the raw form the layer reads on each platform
mig=$(LC_ALL=C.UTF-8 $S -c $T/team.yaml migrate w1 2>&1)
[ "$raw" -ge 1 ] && [ -d "$AW" ] && echo "$mig" | grep -E "REFUSE w1: .*/asc/team-w1 is the working folder of a running process" | grep -qE "\(pid ([0-9]+ )*$seatpid( [0-9]+)*\)" && ! echo "$mig" | grep -F "REFUSE w1:" | grep -qE "[( ]$bp[ )]" &&
  ok "migrate under a UTF-8 locale keeps a busy ASCII worktree, naming its holder's pid, while another process works in a folder with é in its name" || { bad "migrate with a busy ASCII worktree and a process in a non-ASCII folder elsewhere (holder $seatpid, bystander $bp, raw lines $raw)"; echo "$mig" | head -4; }
kill $seatpid 2>/dev/null; wait $seatpid 2>/dev/null
mig=$(LC_ALL=C.UTF-8 $S -c $T/team.yaml migrate w1 2>&1)
[ "$raw" -ge 1 ] && [ ! -e "$AW" ] && echo "$mig" | grep -qE "moved  w1: removed .*/asc/team-w1;" &&
  ok "migrate under a UTF-8 locale moves an idle ASCII worktree while another process works in a folder with é in its name" || { bad "migrate with an idle ASCII worktree and a process in a non-ASCII folder elsewhere (raw lines $raw)"; echo "$mig" | head -4; }
kill $bp 2>/dev/null; wait $bp 2>/dev/null
git -C $T/repo worktree remove --force "$AW" 2>/dev/null; rmdir "$AF" 2>/dev/null
# With an lsof that fails, first on PATH (#377). Linux reads /proc and needs no lsof: migrate keeps a
# busy worktree, naming its holder, and moves it once idle. macOS has no answer without lsof, and keeps
# the worktree.
mkdir -p "$T/badlsof"; printf '#!/bin/sh\nexit 1\n' > "$T/badlsof/lsof"; chmod +x "$T/badlsof/lsof" # portable-ok: a stand-in, or the raw form the layer reads on each platform
XW=$T/nolsof/team-w1; git -C $T/repo worktree add -q --detach "$XW" origin/main # portable-ok: a stand-in, or the raw form the layer reads on each platform
(cd "$XW" && exec sleep 600) & seatpid=$!
sleep 1
mig=$(PATH=$T/badlsof:$PATH $S -c $T/team.yaml migrate w1 2>&1) # portable-ok: a stand-in, or the raw form the layer reads on each platform
if [ "$FAB_OS" = linux ]; then
  [ -d "$XW" ] && echo "$mig" | grep -E "REFUSE w1: .*/nolsof/team-w1 is the working folder of a running process" | grep -qE "\(pid ([0-9]+ )*$seatpid( [0-9]+)*\)" && # portable-ok: a stand-in, or the raw form the layer reads on each platform
    ok "migrate on Linux with no working lsof keeps a busy worktree, naming its holder's pid (/proc)" || { bad "migrate on Linux with no lsof, busy worktree (holder $seatpid)"; echo "$mig" | head -4; } # portable-ok: a stand-in, or the raw form the layer reads on each platform
else
  [ -d "$XW" ] && echo "$mig" | grep -qF "nolsof/team-w1 ($(cwd_why 2))" && echo "$mig" | grep -qF "removed 0 worktree(s)" && # portable-ok: a stand-in, or the raw form the layer reads on each platform
    ok "migrate on macOS with an lsof that fails keeps the worktree: it cannot tell (lsof gave no answer)" || { bad "migrate on macOS with an lsof that fails"; echo "$mig" | head -4; } # portable-ok: a stand-in, or the raw form the layer reads on each platform
fi
kill $seatpid 2>/dev/null; wait $seatpid 2>/dev/null
if [ "$FAB_OS" = linux ]; then
  mig=$(PATH=$T/badlsof:$PATH $S -c $T/team.yaml migrate w1 2>&1) # portable-ok: a stand-in, or the raw form the layer reads on each platform
  [ ! -e "$XW" ] && echo "$mig" | grep -qE "moved  w1: removed .*/nolsof/team-w1;" && # portable-ok: a stand-in, or the raw form the layer reads on each platform
    ok "migrate on Linux with no working lsof moves the same worktree once idle (/proc)" || { bad "migrate on Linux with no lsof, idle worktree"; echo "$mig" | head -4; } # portable-ok: a stand-in, or the raw form the layer reads on each platform
else
  skip "migrate on Linux with no working lsof moves the same worktree once idle (/proc)" "Linux only: macOS reads lsof" # portable-ok: a stand-in, or the raw form the layer reads on each platform
fi
git -C $T/repo worktree remove --force "$XW" 2>/dev/null
# Linux: a process of this user's whose working folder cannot be read (not dumpable; here a readlink
# that fails for its pid, then a real non-dumpable one). migrate removes files, so one that this team's
# tmux server started keeps the worktree, named; any other (an ssh-agent's kind, in /) is named as
# "could not be read" and does not block.
UNR=(
  "migrate on Linux keeps a worktree when a process of the team's tmux server cannot have its folder read, naming it"
  "migrate on Linux names a process of this user's outside the team whose folder cannot be read, and still moves the idle worktree"
  "migrate on Linux keeps a worktree while a real non-dumpable process of the team's tmux server works in it"
  "migrate on Linux keeps a busy worktree when readlink fails for every pid: /proc gave no answer"
  "up on Linux starts no seat when readlink fails for every pid, and says /proc gave no answer"
  "migrate on Linux keeps a worktree when the parent chain of a process whose folder cannot be read cannot be read either: it may descend from the team's tmux server"
)
if [ "$FAB_OS" = linux ]; then
  mkdir -p "$T/rlfail"; printf '#!/bin/sh\n[ "$2" = "/proc/$E2E_FAILPID/cwd" ] && exit 1\nexec %s "$@"\n' "$(command -v readlink)" > "$T/rlfail/readlink"; chmod +x "$T/rlfail/readlink" # portable-ok: a stand-in, or the raw form the layer reads on each platform
  YW=$T/unread/team-w1; git -C $T/repo worktree add -q --detach "$YW" origin/main
  tmux new-session -d -s tt-unread -c "$YW" "exec sleep 600"; sleep 0.5
  upid=$(tmux display-message -p -t '=tt-unread:' '#{pane_pid}' 2>/dev/null)
  mig=$(PATH=$T/rlfail:$PATH E2E_FAILPID=$upid $S -c $T/team.yaml migrate w1 2>&1)
  [ -n "$upid" ] && [ -d "$YW" ] && echo "$mig" | grep -qF "the working folder of process $upid, which this team's tmux server started, could not be read" && echo "$mig" | grep -qF "removed 0 worktree(s)" &&
    ok "${UNR[0]}" || { bad "${UNR[0]} (pid $upid)"; echo "$mig" | head -4; }
  tmux kill-session -t '=tt-unread' 2>/dev/null
  (cd / && exec sleep 600) & opid=$!
  sleep 0.3
  mig=$(PATH=$T/rlfail:$PATH E2E_FAILPID=$opid $S -c $T/team.yaml migrate w1 2>&1)
  [ ! -e "$YW" ] && echo "$mig" | grep -qF "note   w1: the working folder of process $opid (sleep), one of this user's, could not be read" && echo "$mig" | grep -qE "moved  w1: removed .*/unread/team-w1;" &&
    ok "${UNR[1]}" || { bad "${UNR[1]} (pid $opid)"; echo "$mig" | head -4; }
  kill $opid 2>/dev/null; wait $opid 2>/dev/null
  git -C $T/repo worktree remove --force "$YW" 2>/dev/null
  printf '#include <sys/prctl.h>\n#include <unistd.h>\nint main(int c, char **v) { (void)c; (void)v; prctl(PR_SET_DUMPABLE, 0, 0, 0, 0); sleep(600); return 0; }\n' > "$T/nd.c"
  git -C $T/repo worktree add -q --detach "$YW" origin/main
  if cc -o "$T/nd" "$T/nd.c" 2>/dev/null; then
    tmux new-session -d -s tt-unread -c "$YW" "exec $T/nd"; sleep 0.5
    upid=$(tmux display-message -p -t '=tt-unread:' '#{pane_pid}' 2>/dev/null)
    mig=$($S -c $T/team.yaml migrate w1 2>&1)
    [ -n "$upid" ] && [ -d "$YW" ] && echo "$mig" | grep -qF "the working folder of process $upid, which this team's tmux server started, could not be read" &&
      ok "${UNR[2]}" || { bad "${UNR[2]} (pid $upid)"; echo "$mig" | head -4; }
    tmux kill-session -t '=tt-unread' 2>/dev/null
  else bad "${UNR[2]}: cc could not build the stand-in"; fi
  git -C $T/repo worktree remove --force "$YW" 2>/dev/null
  # A readlink that fails for every working folder leaves only u lines, a list that names no user of
  # any folder: it is no answer, so migrate keeps a busy worktree and up starts no seat.
  mkdir -p "$T/rlall"; printf '#!/bin/sh\ncase "$2" in /proc/*/cwd) exit 1 ;; esac\nexec %s "$@"\n' "$(command -v readlink)" > "$T/rlall/readlink"; chmod +x "$T/rlall/readlink" # portable-ok: a stand-in, or the raw form the layer reads on each platform
  git -C $T/repo worktree add -q --detach "$YW" origin/main
  (cd "$YW" && exec sleep 600) & seatpid=$!
  sleep 0.3
  mig=$(PATH=$T/rlall:$PATH $S -c $T/team.yaml migrate w1 2>&1)
  [ -d "$YW" ] && echo "$mig" | grep -qF "unread/team-w1 ($(cwd_why 2))" && echo "$mig" | grep -qF "removed 0 worktree(s)" &&
    ok "${UNR[3]}" || { bad "${UNR[3]} (holder $seatpid)"; echo "$mig" | head -4; }
  kill $seatpid 2>/dev/null; wait $seatpid 2>/dev/null
  # w2 is down here (stopped above) and its worktree is in place, so up asks about it.
  pre=0; [ -d "$VOL/$ROOT/team-w2" ] && ! tmux has-session -t '=tt-w2' 2>/dev/null && pre=1
  upo=$(PATH=$T/rlall:$PATH $S -c $T/team.yaml up --no-view w2 2>&1); rc=$?
  [ $pre = 1 ] && [ $rc -ne 0 ] && echo "$upo" | grep -qF "the worktree of w2: 'readlink /proc/<pid>/cwd' gave no answer. No seat was started." && ! tmux has-session -t '=tt-w2' 2>/dev/null && # portable-ok: a stand-in, or the raw form the layer reads on each platform
    ok "${UNR[4]}" || { bad "${UNR[4]} (precondition $pre, rc=$rc)"; echo "$upo" | tail -4; }
  tmux has-session -t '=tt-w2' 2>/dev/null && $S -c $T/team.yaml down --yes w2 >/dev/null
  # A process in / whose folder cannot be read, and whose parent chain cannot be read either (a cat that
  # fails on /proc/<pid>/stat): it may descend from the team's tmux server, so migrate keeps the worktree.
  mkdir -p "$T/catstat"; printf '#!/bin/sh\ncase "$1" in /proc/*/stat) exit 1 ;; esac\nexec %s "$@"\n' "$(command -v cat)" > "$T/catstat/cat"; chmod +x "$T/catstat/cat" # portable-ok: a stand-in, or the raw form the layer reads on each platform
  # A session of its own keeps the run's tmux server up, so migrate has a server to ask.
  tmux new-session -d -s tt-unread -c / "exec sleep 600"
  (cd / && exec sleep 600) & opid=$!
  sleep 0.3
  mig=$(PATH=$T/rlfail:$T/catstat:$PATH E2E_FAILPID=$opid $S -c $T/team.yaml migrate w1 2>&1)
  # Other processes of this user's whose folders cannot be read (a CI runner has some) are listed with
  # it, since the stand-in cat hides every chain: its pid is looked for within the list.
  [ -d "$YW" ] && echo "$mig" | grep -qE "the working folder of process ([0-9]+ )*$opid( [0-9]+)*, which may descend from this team's tmux server \(its parent chain could not be read\), could not be read" && echo "$mig" | grep -qF "removed 0 worktree(s)" &&
    ok "${UNR[5]}" || { bad "${UNR[5]} (pid $opid)"; echo "$mig" | head -4; }
  kill $opid 2>/dev/null; wait $opid 2>/dev/null
  tmux kill-session -t '=tt-unread' 2>/dev/null
  git -C $T/repo worktree remove --force "$YW" 2>/dev/null
else
  for u in "${UNR[@]}"; do skip "$u" "Linux only: macOS reads every folder of this user's through lsof"; done # portable-ok: a stand-in, or the raw form the layer reads on each platform
fi
e2e_end=worktrees # the last line: test/e2e.sh checks that the file ran to here
