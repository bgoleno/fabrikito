# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# The seats' claude copy: replaced, failed, mid-reinstall, a link. Uses the running em. Also the
# files up writes in the state folder, never written through a link.
echo "--- the seats' claude copy: replaced, failed, mid-reinstall"
# Built under the name claude, so the new copy still matches the shared file (see settings.sh, #208).
mkdir -p $T/cc && cc -o $T/cc/claude $T/c.c && mv $T/cc/claude $CP
$S -c $T/team.yaml status | grep -E "^em " | grep -q REPLACED && ok "status: a seat whose claude file was replaced under it shows REPLACED" || { bad "status REPLACED"; $S -c $T/team.yaml status; }
TEAM_VIEW=0 $S -c $T/team.yaml up --no-view em 2>&1 | grep -q "ATTENTION em .*replaced" && ok "up: ATTENTION for a running seat whose claude was replaced" || bad "up: ATTENTION for a replaced claude"
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: tc, claude: { wrapper: %s/bin/wrap } }\nroles:\n  x: { title: X, workdir: { type: project, path: %s/proj }, prompt_text: "x" }\n' $T $VOL $ROOT $T $T > $T/tc.yaml
mkdir -p $T/state2/bin && chmod a-w $T/state2/bin
fc=$(TEAM_STATE_DIR=$T/state2 TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?; chmod u+w $T/state2/bin
[ $rc -ne 0 ] && echo "$fc" | grep -q "could not copy" && ! tmux has-session -t '=tc-x' 2>/dev/null && ok "a claude copy that cannot be written stops the start; nothing falls back to the shared install" || { bad "failed copy (rc=$rc)"; echo "$fc" | tail -3; }
mkdir -p $T/brk && ln -s $T/gone/claude.exe $T/brk/claude && ln -s "$(command -v tmux)" $T/brk/tmux
fc=$(PATH=$T/brk:/usr/bin:/bin TEAM_STATE_DIR=$T/state2 TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc -ne 0 ] && echo "$fc" | grep -q "retry up" && ! tmux has-session -t '=tc-x' 2>/dev/null && ok "a shared claude caught mid-reinstall (a dangling link) stops the start with 'retry up'" || { bad "mid-reinstall (rc=$rc)"; echo "$fc" | tail -3; }
# Two ups at once: the second must not replace a copy the first one's seat may already run. A file
# put at the copy's path before the move (not executable, so up does not take it as finished) stays.
mkdir -p $T/state4/bin/claude-9.9.9 && printf 'x' > $T/state4/bin/claude-9.9.9/claude && ino=$(fs_dev_ino $T/state4/bin/claude-9.9.9/claude)
fc=$(TEAM_STATE_DIR=$T/state4 TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc -ne 0 ] && [ -n "$ino" ] && [ "$(fs_dev_ino $T/state4/bin/claude-9.9.9/claude)" = "$ino" ] && [ -z "$(ls -A $T/state4/bin/claude-9.9.9 | grep partial)" ] && ! tmux has-session -t '=tc-x' 2>/dev/null && ok "an existing file at the copy's path is never replaced (no partial left, and the start is refused while it is not runnable)" || { bad "copy race (rc=$rc)"; echo "$fc" | tail -2; ls -la $T/state4/bin/claude-9.9.9; }
echo "--- a running seat whose state folder path the process lister prints escaped is not REPLACED (#497)"
# lsof prints #442's characters (which Ruby's File.expand_path dropped on macOS) as \xHH bytes: the copy's
# path read back from it must be the one on disk, or status shows REPLACED and up asks for a restart. The
# state folder sits alone in its own parent, so no other area counts it as a team beside its own.
e7=$T/st497/$(printf 'st\342\200\214\342\200\215\342\200\216\342\200\217\342\200\252\342\200\253\342\200\254\342\200\255\342\200\256\342\201\252\342\201\253\342\201\254\342\201\255\342\201\256\342\201\257\357\273\277')
mkdir -p "$e7"; e7r=$(cd "$e7" && pwd -P)
e7s() { TEAM_STATE_DIR="$e7" TEAM_VIEW=0 $S -c $T/tc.yaml "$@"; }
e7s up --no-view >/dev/null 2>&1
e7o=; for e7i in $(seq 1 50); do e7o=$(e7s status 2>&1); echo "$e7o" | grep -E '^x ' | grep -qE "/bin/claude-|REPLACED" && break; sleep 0.2; done
echo "$e7o" | grep -E '^x ' | grep -qF "$e7r/bin/claude-" && ! echo "$e7o" | grep -E '^x ' | grep -qF REPLACED \
  && ok "status: a running seat whose state folder path is printed escaped shows its claude copy, not REPLACED" || { bad "status with an escaped state folder path"; echo "$e7o" | LC_ALL=C cat -v | tail -3; }
e7o=$(e7s up --no-view 2>&1)
echo "$e7o" | grep -qF "skip   x:" && ! echo "$e7o" | grep -qF ATTENTION \
  && ok "a second up with that state folder: no restart notice" || { bad "a second up with an escaped state folder path"; echo "$e7o" | LC_ALL=C cat -v | tail -3; }
e7s down --yes >/dev/null 2>&1
rm -rf "$T/st497"
echo "--- up never writes or trusts a file of the state folder through a link (#194)"
# #165 and #174 refuse a link at the state folders; these are the files in them. A link at a file
# up writes (the prompt, the kickoff, the launch script) would have up write wherever it points; a
# link at the claude copy would have every seat run whatever it points at. Each link points at a
# sentinel, which must come out byte for byte as it went in.
mkdir -p $T/state9/prompts $T/state9/launch
for f in prompts/x.md prompts/x.kickoff launch/x.sh; do
  printf 'sentinel for %s\n' $f > $T/sent9-${f##*/}; cp $T/sent9-${f##*/} $T/sent9-${f##*/}.want; ln -s $T/sent9-${f##*/} $T/state9/$f
done
fc=$(TEAM_STATE_DIR=$T/state9 TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
for f in prompts/x.md prompts/x.kickoff launch/x.sh; do
  [ $rc = 0 ] && cmp -s $T/sent9-${f##*/} $T/sent9-${f##*/}.want && [ -f $T/state9/$f ] && [ ! -L $T/state9/$f ] && [ -s $T/state9/$f ] \
    && ok "up: a link at $f is replaced by the file up writes, and what it pointed at is untouched" || { bad "up wrote $f through a link (rc=$rc)"; ls -l $T/state9/$f; cat $T/sent9-${f##*/}; echo "$fc" | tail -2; }
done
TEAM_STATE_DIR=$T/state9 $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
# The copy's folder is a real one (#174 checks that); the copy in it is a link to a runnable file.
cv=$(basename "$(dirname "$CP")")
printf '#!/bin/sh\necho sentinel claude\n' > $T/sent-claude; chmod +x $T/sent-claude; cp $T/sent-claude $T/sent-claude.want
mkdir -p $T/statea/bin/$cv && ln -s $T/sent-claude $T/statea/bin/$cv/claude
fc=$(TEAM_STATE_DIR=$T/statea TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc -ne 0 ] && echo "$fc" | grep -qF "$T/statea/bin/$cv/claude is a symlink" && ! tmux has-session -t '=tc-x' 2>/dev/null && cmp -s $T/sent-claude $T/sent-claude.want \
  && ok "up refuses a claude copy that is a link, naming it, and starts no seat" || { bad "a linked claude copy (rc=$rc)"; echo "$fc" | tail -2; }
TEAM_STATE_DIR=$T/statea $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
echo "--- up never runs a claude copy that differs from the shared claude (#208)"
# A runnable file already at the copy's path was taken as the copy without a look. Planted at the path
# of the version up is about to use, it would be what every seat runs: here, a script that records
# that it ran and then runs the real claude, as a seat would never notice. up must refuse it, start no
# seat, and leave the file as it is.
cv=$(basename "$(dirname "$CP")")
mkdir -p $T/stateb/bin/$cv && printf '#!/bin/sh\necho ran >> %s/planted.log\nexec %s/bin/claude "$@"\n' $T $T > $T/stateb/bin/$cv/claude && chmod 0555 $T/stateb/bin/$cv/claude
cp $T/stateb/bin/$cv/claude $T/planted.want; ino=$(fs_dev_ino $T/stateb/bin/$cv/claude)
fc=$(TEAM_STATE_DIR=$T/stateb TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
sleep 1
[ $rc -ne 0 ] && echo "$fc" | grep -qF "$T/stateb/bin/$cv/claude is not a copy of" && echo "$fc" | grep -qF "refused, not replaced" && ! tmux has-session -t '=tc-x' 2>/dev/null && [ ! -e $T/planted.log ] \
  && [ -n "$ino" ] && [ "$(fs_dev_ino $T/stateb/bin/$cv/claude)" = "$ino" ] && cmp -s $T/stateb/bin/$cv/claude $T/planted.want \
  && ok "up refuses a runnable claude copy that differs from the shared claude, says it was not replaced, and no seat runs it" || { bad "a planted claude copy (rc=$rc)"; echo "$fc" | tail -3; cat $T/planted.log 2>/dev/null; }
TEAM_STATE_DIR=$T/stateb $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
# A copy that matches the shared claude byte for byte is the copy: reused as it is, never copied again.
mkdir -p $T/statec/bin/$cv && cp $T/bin/claude $T/statec/bin/$cv/claude && chmod 0555 $T/statec/bin/$cv/claude && ino=$(fs_dev_ino $T/statec/bin/$cv/claude)
fc=$(TEAM_STATE_DIR=$T/statec TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc = 0 ] && tmux has-session -t '=tc-x' 2>/dev/null && [ -n "$ino" ] && [ "$(fs_dev_ino $T/statec/bin/$cv/claude)" = "$ino" ] && ! echo "$fc" | grep -qF "copied claude" \
  && [ ! -e $T/statec/bin/$cv/.how ] && [ -z "$(ls -A $T/statec/bin/$cv | grep partial)" ] \
  && ok "up reuses a claude copy that matches the shared claude, unchanged and without a new copy" || { bad "a matching claude copy (rc=$rc)"; echo "$fc" | tail -3; ls -la $T/statec/bin/$cv; }
TEAM_STATE_DIR=$T/statec $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
# A GNU stat first on PATH on macOS (Homebrew's coreutils with gnubin, #550): up reads the copy's size and
# links as with the system's stat, so it makes a new copy and reuses a matching one, and starts the seat.
gnu_stat $T/gnustat3
fc=$(PATH=$T/gnustat3:$PATH TEAM_STATE_DIR=$T/statee TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc = 0 ] && tmux has-session -t '=tc-x' 2>/dev/null && cmp -s $T/statee/bin/$cv/claude $T/bin/claude \
  && ok "up with a GNU stat first on PATH makes the claude copy and starts the seat" || { bad "a new claude copy with a GNU stat first on PATH (rc=$rc)"; echo "$fc" | tail -3; }
TEAM_STATE_DIR=$T/statee $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
mkdir -p $T/statef/bin/$cv && cp $T/bin/claude $T/statef/bin/$cv/claude && chmod 0555 $T/statef/bin/$cv/claude && ino=$(fs_dev_ino $T/statef/bin/$cv/claude)
fc=$(PATH=$T/gnustat3:$PATH TEAM_STATE_DIR=$T/statef TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc = 0 ] && tmux has-session -t '=tc-x' 2>/dev/null && [ -n "$ino" ] && [ "$(fs_dev_ino $T/statef/bin/$cv/claude)" = "$ino" ] \
  && ok "up with a GNU stat first on PATH reuses a claude copy that matches the shared claude, and starts the seat" || { bad "a matching claude copy with a GNU stat first on PATH (rc=$rc)"; echo "$fc" | tail -3; }
TEAM_STATE_DIR=$T/statef $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
# A hard link to the shared claude has its bytes, but a second name: refused too (sec on #234).
mkdir -p $T/stated/bin/$cv && ln $T/bin/claude $T/stated/bin/$cv/claude
fc=$(TEAM_STATE_DIR=$T/stated TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc -ne 0 ] && echo "$fc" | grep -qF "$T/stated/bin/$cv/claude is not a copy of" && echo "$fc" | grep -qF "second name" && ! tmux has-session -t '=tc-x' 2>/dev/null \
  && ok "up refuses a claude copy that is a hard link to the shared claude, and starts no seat" || { bad "a hard-linked claude copy (rc=$rc)"; echo "$fc" | tail -3; }
TEAM_STATE_DIR=$T/stated $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
# And with a GNU stat first on PATH (#604): the link count the layer reads in GNU's form, once the BSD form
# fails, is the real one, so the hard link is refused as with the system's stat. The shared claude behind
# the other name comes out byte for byte as it went in. -ef checks the link was made.
cp $T/bin/claude $T/claude.want && mkdir -p $T/statej/bin/$cv && ln $T/bin/claude $T/statej/bin/$cv/claude
fc=$(PATH=$T/gnustat3:$PATH TEAM_STATE_DIR=$T/statej TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $T/statej/bin/$cv/claude -ef $T/bin/claude ] && [ $rc -ne 0 ] && echo "$fc" | grep -qF "$T/statej/bin/$cv/claude is not a copy of" && echo "$fc" | grep -qF "second name" \
  && ! tmux has-session -t '=tc-x' 2>/dev/null && cmp -s $T/bin/claude $T/claude.want \
  && ok "up with a GNU stat first on PATH refuses a claude copy that is a hard link to the shared claude, starts no seat, and leaves the shared claude as it was" || { bad "a hard-linked claude copy with a GNU stat first on PATH (rc=$rc)"; echo "$fc" | tail -3; }
TEAM_STATE_DIR=$T/statej $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
echo "--- the copy made, reused, and made in a race, on both platforms (#377)"
# up makes the copy and says how in .how (an APFS clone or a plain copy on macOS; a copy on Linux); a
# second up reuses it as it is.
fc=$(TEAM_STATE_DIR=$T/statee TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
how=$(cat $T/statee/bin/$cv/.how 2>/dev/null); case $FAB_OS:$how in macos:clone | macos:copy | linux:copy) how_ok=1 ;; *) how_ok= ;; esac
[ $rc = 0 ] && tmux has-session -t '=tc-x' 2>/dev/null && [ -n "$how_ok" ] && cmp -s $T/statee/bin/$cv/claude $T/bin/claude \
  && ok "up makes the claude copy and .how says how ($how)" || { bad "the first up's copy (rc=$rc, .how '$how')"; echo "$fc" | tail -3; }
ino=$(fs_dev_ino $T/statee/bin/$cv/claude)
fc=$(TEAM_STATE_DIR=$T/statee TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc = 0 ] && [ -n "$ino" ] && [ "$(fs_dev_ino $T/statee/bin/$cv/claude)" = "$ino" ] && ! echo "$fc" | grep -qF "copied claude" \
  && ok "a second up reuses the team's claude copy, unchanged" || { bad "the second up and the copy (rc=$rc)"; echo "$fc" | tail -3; }
TEAM_STATE_DIR=$T/statee $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
# Two ups race to make the copy, and this one loses: another up puts its copy at the path just before
# the move. mv -n then leaves the temp file, and GNU coreutils 9.4 exits 1 ("not replacing"), where macOS
# and older GNU exit 0. A stand-in mv does both, so the case runs the same on either platform: the up
# that lost uses the other's copy, as it does on macOS.
mkdir -p $T/mvn; printf '#!/bin/bash\n# stand-in: mv -n as GNU coreutils 9.4, after another up made the copy\nif [ "$1" = -n ]; then cp "$2" "$3" && chmod 0555 "$3"; echo "mv: not replacing '"'"'$3'"'"'" >&2; exit 1; fi\nexec /bin/mv "$@"\n' > $T/mvn/mv; chmod +x $T/mvn/mv # portable-ok: stand-ins of mv -n as GNU and a failing one, and their cases
fc=$(PATH=$T/mvn:$PATH TEAM_STATE_DIR=$T/statef TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc = 0 ] && tmux has-session -t '=tc-x' 2>/dev/null && cmp -s $T/statef/bin/$cv/claude $T/bin/claude && ! echo "$fc" | grep -qF "copied claude" \
  && [ -z "$(ls -A $T/statef/bin/$cv | grep partial)" ] \
  && ok "an up that loses the race to make the copy uses the other up's copy, even when mv -n exits 1 (GNU 9.4)" || { bad "the lost race for the copy (rc=$rc)"; echo "$fc" | tail -3; ls -la $T/statef/bin/$cv; } # portable-ok: stand-ins of mv -n as GNU and a failing one, and their cases
TEAM_STATE_DIR=$T/statef $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
# An mv -n that fails and moves nothing: up stops, and says why, in mv's own words (tl on #387).
mkdir -p $T/mvx; printf '#!/bin/bash\n# stand-in: mv -n that fails, moving nothing\nif [ "$1" = -n ]; then echo "mv: no space left on device (stand-in)" >&2; exit 1; fi\nexec /bin/mv "$@"\n' > $T/mvx/mv; chmod +x $T/mvx/mv # portable-ok: stand-ins of mv -n as GNU and a failing one, and their cases
fc=$(PATH=$T/mvx:$PATH TEAM_STATE_DIR=$T/statemx TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc != 0 ] && ! tmux has-session -t '=tc-x' 2>/dev/null && echo "$fc" | grep -F "could not copy claude to" | grep -qF "mv: no space left on device (stand-in)" && [ ! -e $T/statemx/bin/$cv/claude ] && [ -z "$(ls -A $T/statemx/bin/$cv 2>/dev/null | grep -v '^\.how$')" ] \
  && ok "an mv -n that fails stops up with mv's own reason, and leaves no partial copy" || { bad "a failing mv -n (rc=$rc)"; echo "$fc" | tail -3; ls -la $T/statemx/bin/$cv 2>&1; } # portable-ok: stand-ins of mv -n as GNU and a failing one, and their cases
TEAM_STATE_DIR=$T/statemx $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
echo "--- up, say and the stop hook make the state the same under umask 0002 as under 0022 (#377)"
# Ubuntu logs a user in with umask 0002, macOS with 0022. Whatever up, say and the stop hook make in the
# state folder has a mode set by them, not by the umask: the same tree under both, path for path. The say
# goes to a seat whose box holds text, so it makes say's state and a box record; the stop hook runs a
# failing gate in a dirty tree, so it makes its folder, log and count.
printf 'team: tu\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: tu, claude: { wrapper: %s/bin/wrap } }\nroles:\n  em: { title: M, workdir: { type: project, path: %s/proj }, prompt_text: "m" }\n  u1: { title: U, workdir: { type: project, path: %s/proj }, prompt_text: "u" }\n' $T $VOL $ROOT $T $T $T > $T/tu.yaml
mkdir -p $T/gu && git -C $T/gu init -q && touch $T/gu/dirty
echo prefill > $T/fake-u1-mode.txt
for u in 0022 0002; do
  (umask $u; TEAM_STATE_DIR=$T/stu$u TEAM_VIEW=0 $S -c $T/tu.yaml up --no-view >/dev/null 2>&1); sleep 2
  (umask $u; TEAM_ROLE=em TEAM_STATE_DIR=$T/stu$u $S -c $T/tu.yaml say u1 "UMASK text" >/dev/null 2>&1)
  (umask $u; TEAM_ROLE=em TEAM_STATE_DIR=$T/stu$u $S -c $T/tu.yaml say u1 "UMASK text" >/dev/null 2>&1)
  (umask $u; printf '{"session_id":"su","stop_hook_active":true}' | $SRC/lib/stop_gate.sh $T/stu$u u1 $T/gu false 30 3 >/dev/null 2>&1)
  TEAM_STATE_DIR=$T/stu$u $S -c $T/tu.yaml down --yes >/dev/null 2>&1
  (cd $T/stu$u && find . | LC_ALL=C sort | while IFS= read -r p; do printf '%s %s\n' "$p" "$(fs_mode "$p")"; done) > $T/stu$u.modes
done
rm -f "$T/fake-u1-mode.txt"
umd=$(diff $T/stu0022.modes $T/stu0002.modes)
for p in ./say ./say/box-u1 ./bin/$cv ./bin/$cv/.how ./gate ./gate/u1.log ./gate/u1.count; do grep -q "^$p [0-7]" $T/stu0002.modes || umd="$umd missing:$p"; done
[ -z "$umd" ] && ok "under umask 0002, up, say and the stop hook make every path in the state folder with the mode it has under 0022" \
  || { bad "state modes under umask 0002 differ from 0022 (< 0022, > 0002): $(echo "$umd" | grep '^[<>m]' | tr '\n' ' ')"; }
echo "--- up starts a seat whose state folder path holds shell syntax, and types none of it (#562, #505)"
# up typed the launch script's path into the seat pane's shell, which split it at a space or a tab, ran what follows a
# ;, expanded $HOME and waited at an open quote, so the seat never started. The path now goes in the session's
# environment and the typed line holds no byte of it. A shim before the tmux guard records each send-keys of up. The
# state folder sits alone in its own parent, as #497's does.
e9n=$(printf '%s\t%s' 'st562 x;touch ran562;y a'"'"'b\c$HOME' 'd'); e9=$T/s562/$e9n
mkdir -p "$e9" "$T/w562" "$T/k562"
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: tc, claude: { wrapper: %s/bin/wrap } }\nroles:\n  x: { title: X, workdir: { type: project, path: %s/w562 }, prompt_text: "x" }\n' $T $VOL $ROOT $T $T > $T/t562.yaml
printf '#!/bin/sh\nfor a in "$@"; do if [ "$a" = send-keys ]; then printf "%%s\\n" "$*" >> %s/k562/keys.log; break; fi; done\nexec %s "$@"\n' "$T" "$(command -v tmux)" > $T/k562/tmux && chmod +x $T/k562/tmux
e9s() { TEAM_STATE_DIR="$e9" TEAM_VIEW=0 $S -c $T/t562.yaml "$@"; }
PATH=$T/k562:$PATH e9s up --no-view >/dev/null 2>&1
e9o=; for e9i in $(seq 1 50); do e9o=$(e9s status 2>&1); echo "$e9o" | grep -E '^x ' | grep -qE "/bin/claude-|REPLACED" && break; sleep 0.2; done
echo "$e9o" | grep -E '^x ' | grep -qF "/bin/claude-" && ! echo "$e9o" | grep -E '^x ' | grep -qF REPLACED && [ -x "$e9/launch/x.sh" ] \
  && ok "up starts a seat whose state folder holds a space, a tab, an apostrophe, a backslash, \$HOME and a ;" || { bad "up starts a seat whose state folder holds a space, a tab, an apostrophe, a backslash, \$HOME and a ;"; echo "$e9o" | LC_ALL=C cat -v | tail -3; }
[ ! -e "$T/w562/ran562" ] && [ ! -e "$HOME/ran562" ] && ok "nothing after the ; in the state folder path is run" || { bad "nothing after the ; in the state folder path is run"; ls -l "$T/w562/ran562" "$HOME/ran562" 2>&1 | head -2; }
e9k=$(grep -F 'send-keys -t =tc-x: ' "$T/k562/keys.log" 2>/dev/null)
[ "$(printf '%s\n' "$e9k" | grep -c .)" = 1 ] && ! printf '%s' "$e9k" | grep -qF -e st562 -e /launch/ -e "$T" \
  && ok "up types one constant line into the seat's pane, with no byte of the launch path" || { bad "up types one constant line into the seat's pane, with no byte of the launch path"; printf '%s\n' "$e9k" | LC_ALL=C cat -v | head -3; }
e9s down --yes >/dev/null 2>&1
# The apostrophe above leaves an untouched shell waiting at an open quote, so nothing after the ; would run even
# without the fix. A state folder with only a space and a ; shows the ; is not run: without the fix, the pane runs
# touch ran562b in the seat folder.
e9=$T/s562b/"st562b x;touch ran562b;y"; mkdir -p "$e9"; e9r=$(cd "$e9" && pwd -P)
e9s up --no-view >/dev/null 2>&1
e9o=; for e9i in $(seq 1 50); do e9o=$(e9s status 2>&1); echo "$e9o" | grep -E '^x ' | grep -qE "/bin/claude-|REPLACED" && break; sleep 0.2; done
echo "$e9o" | grep -E '^x ' | grep -qF "/bin/claude-" && [ ! -e "$T/w562/ran562b" ] && [ ! -e "$HOME/ran562b" ] \
  && ok "up starts a seat whose state folder holds a space and a ;, and runs nothing after the ;" || { bad "up starts a seat whose state folder holds a space and a ;, and runs nothing after the ;"; echo "$e9o" | LC_ALL=C cat -v | tail -3; ls -l "$T/w562/ran562b" "$HOME/ran562b" 2>&1 | head -2; }
# The seat's claude is the team's copy, under the state folder. On macOS ps names a process by its executable's
# whole path, and seat_exe took the second field of that line, which a space in the path cut short: status
# showed no executable, check listed no seat for the copy, and up did not say when the copy was replaced.
e9k=$(e9s check 2>&1 | grep -F "/bin/claude-")
echo "$e9o" | grep -E '^x ' | grep -qF "$e9r/bin/claude-" && printf '%s\n' "$e9k" | grep -qE '\): x$' \
  && ok "status and check name the claude copy a seat runs when the state folder path holds a space" || { bad "status and check name the claude copy a seat runs when the state folder path holds a space"; echo "$e9o" | LC_ALL=C cat -v | tail -1; printf '%s\n' "$e9k" | LC_ALL=C cat -v | tail -2; }
for e9c in "$e9"/bin/claude-*/claude; do break; done
mkdir -p $T/cc && cc -o $T/cc/claude $T/c.c && mv $T/cc/claude "$e9c"
e9o=$(e9s status 2>&1); e9u=$(e9s up --no-view 2>&1)
echo "$e9o" | grep -E '^x ' | grep -q REPLACED && echo "$e9u" | grep -q "ATTENTION x .*replaced" \
  && ok "status shows REPLACED and up asks for a restart when that seat's claude copy is replaced" || { bad "status shows REPLACED and up asks for a restart when that seat's claude copy is replaced"; echo "$e9o" | LC_ALL=C cat -v | tail -1; echo "$e9u" | LC_ALL=C cat -v | tail -3; }
e9s down --yes >/dev/null 2>&1
rm -rf "$T/s562" "$T/s562b" "$T/w562" "$T/k562"
e2e_end=claude-copy # the last line: test/e2e.sh checks that the file ran to here
