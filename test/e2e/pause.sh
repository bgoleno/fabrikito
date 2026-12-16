# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# pause (#704, PR 2): stop a team so that it can resume on another host. It checks every seat, refuses and
# names each failure (unless --force), runs down, checks again on the heads down left, and writes one resume
# record per worktree seat. A team of its own on a tmux server of its own: two worktree seats and a project seat.
echo "--- pause: stop a team so that it can resume elsewhere (#704)"
mkdir -p $T/pzproj $T/pzlock
pz_yaml() {
  printf 'team: pz\nrepo: { path: %s/repo, github: local/origin.git, base: %s }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: pz, tmux_server: own, claude: { wrapper: %s/bin/wrap } }\nroles:\n  pa: { title: PA, workdir: { type: worktree }, prompt_text: "pa" }\n  pb: { title: PB, workdir: { type: worktree }, prompt_text: "pb" }\n  pe: { title: PE, workdir: { type: project, path: %s/pzproj }, prompt_text: "pe" }\n' \
    $T "${2:-origin/main}" $VOL $ROOT $T $T > "$1"
}
pz_yaml $T/pz.yaml
PZS=$T/pzst
# pzr <command...>: runs fabrikito for this team with TMUX and TMUX_TMPDIR unset, the run lock of this area,
# and the team's own state folder; sets out and rc.
pzr() { out=$(env -u TMUX -u TMUX_TMPDIR "TEAM_STATE_DIR=$PZS" "FABRIKITO_RUN_LOCK=$T/pzlock/lock" TEAM_VIEW=0 "$@" 2>&1 </dev/null); rc=$?; }
pz_show() { echo "rc=$rc"; echo "$out" | head -12; }
PZA=$VOL/$ROOT/team-pa
PZB=$VOL/$ROOT/team-pb
PZSOCK=$(cd $T && pwd -P)/pzst/tmux/server
pz_up() { tmux -S "$PZSOCK" has-session -t "=pz-$1" 2>/dev/null; }
pz_notes() { mkdir -p $PZS/notes; for r in pa pb pe; do printf 'Status: free\n%s\n' "$r" > $PZS/notes/$r.md; done; }
# The notes after up: a state folder with files in it and no record of a team file is not a throwaway's to take.
pzr $S -c $T/pz.yaml up --no-view
pz_notes
pz_up pa && pz_up pb && pz_up pe && [ -d "$PZA" ] && [ -d "$PZB" ] || { bad "pause's team did not start (rc=$rc)"; pz_show; }
# pa works on a branch it pushed by name (git push origin <b>:<b>, which sets no upstream); pb stays detached at the base.
git -C "$PZA" switch -q --no-track -c pz-one && git -C "$PZA" commit -q --allow-empty -m "pz one" && git -C "$PZA" push -q origin pz-one:pz-one 2>/dev/null
PZH=$(git -C "$PZA" rev-parse HEAD)
PZBASE=$(git -C $T/repo rev-parse origin/main)

# A dry run (no --yes) with nothing wrong: says what it would do, stops nothing, writes nothing.
pzr $S -c $T/pz.yaml pause
[ $rc = 0 ] && echo "$out" | grep -qF "rerun with --yes" && ! echo "$out" | grep -q REFUSE && pz_up pa && pz_up pb && [ ! -e $PZS/resume ] \
  && ok "pause without --yes is a dry run: it checks, stops no seat and writes no resume record" || { bad "pause dry run on a clean team"; pz_show; }

# Each refusal: named, and nothing is stopped or written.
echo x > "$PZA/pz-untracked"
pzr $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -qF "REFUSE pa: " && echo "$out" | grep -F "REFUSE pa: " | grep -qF "uncommitted or untracked files" && pz_up pa && pz_up pb && [ ! -e $PZS/resume ] \
  && ok "pause refuses a seat whose worktree has untracked files, naming it, and stops no seat" || { bad "pause with an untracked file in a seat's worktree"; pz_show; }
rm "$PZA/pz-untracked"
git -C "$PZA" commit -q --allow-empty -m "pz unpushed"
pzr $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE pa: " | grep -qF "origin/pz-one" && echo "$out" | grep -F "REFUSE pa: " | grep -qF "as this clone last saw it" && pz_up pa && [ ! -e $PZS/resume ] \
  && ok "pause refuses a branch with commits not on its remote branch (origin/<branch>, as this clone last saw it), with no upstream set" || { bad "pause with an unpushed commit"; pz_show; }
git -C "$PZA" push -q origin pz-one:pz-one 2>/dev/null
PZH=$(git -C "$PZA" rev-parse HEAD)
git -C "$PZB" switch -q --no-track -c pz-two
pzr $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE pb: " | grep -qF "origin/pz-two" && ! echo "$out" | grep -q "REFUSE pa: " && pz_up pb && [ ! -e $PZS/resume ] \
  && ok "pause refuses a branch that was never pushed (no origin/<branch>), and passes a pushed one" || { bad "pause with a branch never pushed"; pz_show; }
git -C "$PZB" switch -q --detach origin/main && git -C "$PZB" branch -q -D pz-two
git -C "$PZB" commit -q --allow-empty -m "pz detached"
pzr $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE pb: " | grep -qF "not contained in origin/main" && pz_up pb && [ ! -e $PZS/resume ] \
  && ok "pause refuses a seat detached at a commit not contained in the base" || { bad "pause with a detached commit outside the base"; pz_show; }
git -C "$PZB" switch -q --detach origin/main
rm "$PZS/notes/pe.md"; printf 'no status here\n' > $PZS/notes/pb.md
pzr $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE pe: " | grep -qF "no progress note" && echo "$out" | grep -F "REFUSE pb: " | grep -qF "Status: " && pz_up pe && [ ! -e $PZS/resume ] \
  && ok "pause refuses a seat with no progress note, and one whose note does not start with a Status: line, project seats included" || { bad "pause with a missing or malformed note"; pz_show; }
pz_notes
# A base that is no remote-tracking branch: there is no remote to compare a branch with, so that seat is refused.
git -C $T/repo tag -f pz-base origin/main >/dev/null
# The same team file (its state folder's record names it), with the tag for its base, then back.
pz_yaml $T/pz.yaml pz-base
pzr $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE pa: " | grep -qF "remote-tracking" && ! echo "$out" | grep -q "REFUSE pb: " && pz_up pa && [ ! -e $PZS/resume ] \
  && ok "pause refuses a seat on a branch when the base is not a remote-tracking branch (a tag): no remote to compare with" || { bad "pause with a tag for the base"; pz_show; }
pz_yaml $T/pz.yaml

# The run lock: a run of this team's (it descends from the team's tmux server) is refused; another's is a note.
tmux -S "$PZSOCK" new-session -d -s pzlk "FABRIKITO_RUN_LOCK=$T/pzlock/lock $S run-exclusive -- sleep 120"
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s $T/pzlock/lock.holder ] && break; sleep 0.5; done
pzr $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE run lock: " | grep -qF "sleep 120" && pz_up pa && [ ! -e $PZS/resume ] \
  && ok "pause refuses while a run of this team's (under its tmux server) holds the run lock, naming it" || { bad "pause with this team's run holding the lock"; pz_show; }
tmux -S "$PZSOCK" kill-session -t "=pzlk:" 2>/dev/null
for _ in 1 2 3 4 5 6 7 8 9 10; do pzr ruby $SRC/lib/run_exclusive.rb --holders; [ -z "$out" ] && break; sleep 0.5; done
env FABRIKITO_RUN_LOCK=$T/pzlock/lock $S run-exclusive -- sleep 120 >/dev/null 2>&1 &
pzo=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do pzr ruby $SRC/lib/run_exclusive.rb --holders; [ -n "$out" ] && break; sleep 0.5; done
pzr $S -c $T/pz.yaml pause
[ $rc = 0 ] && echo "$out" | grep -F "note   run lock: " | grep -qF "sleep 120" && ! echo "$out" | grep -q REFUSE \
  && ok "pause lists a run that is not this team's holding the run lock as a note, and does not refuse for it" || { bad "pause with another run holding the lock"; pz_show; }
kill $pzo 2>/dev/null; wait $pzo 2>/dev/null
# --holders decides by the lock, not by the record: a record whose run ended, with a live pid in it, names no holder.
printf '{"pid":%s,"who":"pz stale","cwd":"/","since":"x","cmd":"pz stale"}\n' $$ > $T/pzlock/lock.holder
pzr ruby $SRC/lib/run_exclusive.rb --holders
[ $rc = 0 ] && [ -z "$out" ] && ok "run-exclusive --holders names no holder for a free lock whose record names a live pid" || { bad "--holders with a stale record"; pz_show; }

# --force: pauses with a refusal, and the record says which checks it skipped.
echo x > "$PZA/pz-untracked"
pzr $S -c $T/pz.yaml pause --yes --force
[ $rc = 0 ] && ! pz_up pa && ! pz_up pb && ! pz_up pe && grep -qx "forced: .*uncommitted or untracked files.*" $PZS/resume/pa && grep -qx "forced: none" $PZS/resume/pb \
  && ok "pause --force stops the team and writes the records, naming the refusals it skipped in forced:" || { bad "pause --yes --force"; pz_show; cat $PZS/resume/pa 2>&1 | head -8; }
rm "$PZA/pz-untracked"

# A team already down: both passes run, and the records are written from the heads.
pzr $S -c $T/pz.yaml pause --yes
pzra=$(cat $PZS/resume/pa 2>/dev/null); pzrb=$(cat $PZS/resume/pb 2>/dev/null)
[ $rc = 0 ] && echo "$pzra" | grep -qx "role: pa" && echo "$pzra" | grep -qx "branch: pz-one" && echo "$pzra" | grep -qx "head: $PZH" && echo "$pzra" | grep -qx "base: origin/main" \
  && echo "$pzra" | grep -qx "remote: origin" && echo "$pzra" | grep -qx "forced: none" && echo "$pzra" | grep -q "^host: " && echo "$pzra" | grep -q "^paused: " \
  && echo "$pzrb" | grep -qx "branch: " && echo "$pzrb" | grep -qx "head: $PZBASE" && [ ! -e $PZS/resume/pe ] \
  && ok "pause writes a resume record per worktree seat (role, branch, head, base, remote, forced, host, paused), an empty branch for one detached in the base, none for a project seat" \
  || { bad "pause's resume records"; pz_show; echo "$pzra"; echo "$pzrb"; ls $PZS/resume; }
[ "$(fs_mode $PZS/resume)" = 700 ] && [ "$(fs_mode $PZS/resume/pa)" = 600 ] && ok "the resume folder and its records are the owner's only" || { bad "resume folder modes $(fs_mode $PZS/resume) $(fs_mode $PZS/resume/pa)"; }

# The pass after down: a process still at work in a seat's worktree gets that seat no record, and pause exits 1.
pzr $S -c $T/pz.yaml up --no-view
bash -c 'cd "$1" && exec sleep 120' pz "$PZA" &
pzw=$!
sleep 0.5
rm -rf "$PZS/resume"
pzr $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && ! pz_up pa && ! pz_up pb && echo "$out" | grep -F "REFUSE pa: " | grep -qF "pid $pzw" && [ ! -e $PZS/resume/pa ] && [ -f $PZS/resume/pb ] \
  && ok "after down, pause refuses a seat whose worktree a process still works in (no record for it, exit 1), and writes the others'" || { bad "pause with a process left in a worktree"; pz_show; ls $PZS/resume 2>&1; }
kill $pzw 2>/dev/null; wait $pzw 2>/dev/null
for r in pa pb; do git -C $T/repo worktree remove --force "$VOL/$ROOT/team-$r" 2>/dev/null; done
e2e_end=pause
