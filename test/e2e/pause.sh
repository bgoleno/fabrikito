# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# pause (#704, PR 2): stop a team so that it can resume on another host. It checks every seat, refuses and
# names each failure (unless --force), runs down, checks again on the heads down left, and writes one resume
# record per worktree seat. A team of its own on a tmux server of its own: two worktree seats and a project seat.
echo "--- pause: stop a team so that it can resume elsewhere (#704)"
mkdir -p $T/pzproj $T/pzlock
pz_yaml() {
  printf 'team: pz\nrepo: { path: %s/repo, github: local/origin.git, base: %s }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: pz, tmux_server: own, claude: { wrapper: %s/bin/wrap } }\nroles:\n  pa: { title: PA, workdir: { type: worktree }, prompt_text: "pa" }\n  pb: { title: PB, workdir: { type: worktree }, prompt_text: "pb" }\n  pe: { title: PE, workdir: { type: project, path: %s/pzproj }, prompt_text: "pe" }\n' \
    $T "${2:-origin/main}" "${3:-$VOL}" $ROOT $T $T > "$1"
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
# The down a dry run names is a command to paste: the team file in it is quoted for a shell (as #722 does), here
# one in a folder whose name holds a space. A hard link, not a copy: the state folder's record (#646) names the
# file that started it by its inode, and a copy outside teams/ is refused there as a throwaway team.
mkdir -p "$T/pz space"; ln "$T/pz.yaml" "$T/pz space/pz.yaml"
pzr $S -c "$T/pz space/pz.yaml" pause
[ $rc = 0 ] && echo "$out" | grep -qF "would stop the team ($S -c $T/pz\\ space/pz.yaml down --yes)" && pz_up pa && pz_up pb && [ ! -e $PZS/resume ] \
  && ok "pause's dry run names the down it would run with the team file quoted for a shell" || { bad "pause dry run with a team file path holding a space"; pz_show; }
# The launcher in that command is quoted too (#723): a copy of it in a folder whose name holds a space and a ',
# with the same team file. The command is read as a shell reads it and not run: it would stop this team.
pzq="$T/pz it's"; mkdir -p "$pzq" && cp $SRC/fabrikito "$pzq/fabrikito" && cp $SRC/factory.sh "$pzq/factory.sh"
for pzp in lib roles plugin test; do ln -s $SRC/$pzp "$pzq/$pzp"; done
pzr "$pzq/fabrikito" -c "$T/pz space/pz.yaml" pause
pzc=$(echo "$out" | sed -n 's/^would stop the team (\(.* down --yes\)) and write a resume record.*/\1/p')
pzw=$(eval "set -- $pzc" 2>/dev/null && printf '%s\n' "$@")
[ $rc = 0 ] && [ -n "$pzc" ] && [ "$pzw" = "$(printf '%s\n' "$pzq/fabrikito" -c "$T/pz space/pz.yaml" down --yes)" ] && pz_up pa && pz_up pb && [ ! -e $PZS/resume ] \
  && ok "pause's dry run names the launcher and the team file as one word each when the launcher's path holds a space and a '" || { bad "pause dry run from a launcher in a folder whose name holds a space and a '"; pz_show; }
rm -f "$T/pz space/pz.yaml"; rmdir "$T/pz space"
pz_all() { pz_up pa && pz_up pb && pz_up pe; }

# A seat's shell (TEAM_ROLE and TEAM_CONFIG set) names the team file with -c, as for up, down and migrate.
pzr env TEAM_ROLE=pa "TEAM_CONFIG=$T/pz.yaml" $S pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -qF "pause needs its team file named here" && pz_all && [ ! -e $PZS/resume ] \
  && ok "pause from a seat's shell without -c is refused, as down is, and stops no seat" || { bad "pause --yes without -c from a seat's shell"; pz_show; }
# Where that failed, what it did is undone, so that the cases after it test what they name.
[ ! -e $PZS/resume ] || rm -rf "$PZS/resume"
pz_all || pzr $S -c $T/pz.yaml up --no-view
# pause --yes run in a seat's session: the down it runs would stop it before its second pass, so it is refused.
rm -f "$T/pzin.rc" "$T/pzin.out"
tmux -S "$PZSOCK" new-window -d -t "=pz-pa:" "env -u TMUX -u TMUX_TMPDIR TEAM_STATE_DIR=$PZS FABRIKITO_RUN_LOCK=$T/pzlock/lock TEAM_VIEW=0 $S -c $T/pz.yaml pause --yes >$T/pzin.out 2>&1; echo \$? >$T/pzin.rc"
n=0; while [ ! -s $T/pzin.rc ] && [ $n -lt 60 ]; do sleep 0.5; n=$((n + 1)); done
out=$(cat $T/pzin.out 2>&1); rc=$(cat $T/pzin.rc 2>/dev/null) || rc=none
[ "$rc" != none ] && [ "$rc" != 0 ] && echo "$out" | grep -qF "outside the team" && pz_all && [ ! -e $PZS/resume ] \
  && ok "pause --yes run in a seat's session is refused before it stops any seat" || { bad "pause --yes in a seat's session"; pz_show; }
# Where that failed, what it did is undone, so that the cases after it test what they name.
[ ! -e $PZS/resume ] || rm -rf "$PZS/resume"
pz_all || pzr $S -c $T/pz.yaml up --no-view
# The same in a leftover session (a seat started under a role the team file names no more), which the down
# stops too. pause reaches it by its session id, as down does (leftover_sessions).
pz_yaml $T/pz.yaml; printf '  px: { title: PX, workdir: { type: project, path: %s/pzproj }, prompt_text: "px" }\n' $T >> $T/pz.yaml
pzr $S -c $T/pz.yaml up --no-view px
pz_yaml $T/pz.yaml
rm -f "$T/pzin.rc" "$T/pzin.out"
tmux -S "$PZSOCK" new-window -d -t "=pz-px:" "env -u TMUX -u TMUX_TMPDIR TEAM_STATE_DIR=$PZS FABRIKITO_RUN_LOCK=$T/pzlock/lock TEAM_VIEW=0 $S -c $T/pz.yaml pause --yes >$T/pzin.out 2>&1; echo \$? >$T/pzin.rc"
n=0; while [ ! -s $T/pzin.rc ] && [ $n -lt 60 ]; do sleep 0.5; n=$((n + 1)); done
out=$(cat $T/pzin.out 2>&1); rc=$(cat $T/pzin.rc 2>/dev/null) || rc=none
[ "$rc" != none ] && [ "$rc" != 0 ] && echo "$out" | grep -qF "outside the team" && pz_all && pz_up px && [ ! -e $PZS/resume ] \
  && ok "pause --yes run in a leftover session of the team is refused before it stops any seat" || { bad "pause --yes in a leftover session"; pz_show; }
[ ! -e $PZS/resume ] || rm -rf "$PZS/resume"
! pz_up px || tmux -S "$PZSOCK" kill-session -t "=pz-px:"
pz_all || pzr $S -c $T/pz.yaml up --no-view
# A session that is not the team's, whose name has a seat's session name as a prefix (pz-pa, then x): pause
# reaches each seat's session by the id seat_sid gives, as down does (#709, #737), so a run there is not taken
# for one in that seat. An untracked file in pa makes pass 1 refuse, so this --yes run stops before down. The
# old form (=<name>:) is exact too, so this case guards the form rather than failing without it.
tmux -S "$PZSOCK" new-session -d -s pz-pax "sleep 600"
echo x > "$PZA/pz-untracked"
rm -f "$T/pzin.rc" "$T/pzin.out"
tmux -S "$PZSOCK" new-window -d -t "=pz-pax:" "env -u TMUX -u TMUX_TMPDIR TEAM_STATE_DIR=$PZS FABRIKITO_RUN_LOCK=$T/pzlock/lock TEAM_VIEW=0 $S -c $T/pz.yaml pause --yes >$T/pzin.out 2>&1; echo \$? >$T/pzin.rc"
n=0; while [ ! -s $T/pzin.rc ] && [ $n -lt 60 ]; do sleep 0.5; n=$((n + 1)); done
out=$(cat $T/pzin.out 2>&1); rc=$(cat $T/pzin.rc 2>/dev/null) || rc=none
[ "$rc" != none ] && [ "$rc" != 0 ] && ! echo "$out" | grep -qF "outside the team" && echo "$out" | grep -F "REFUSE pa: " | grep -qF "untracked files" && pz_all && [ ! -e $PZS/resume ] \
  && ok "pause --yes in a session not the team's, whose name has a seat's as a prefix, is not taken for that seat's" || { bad "pause --yes in a session named with a seat's name as a prefix"; pz_show; }
rm -f "$PZA/pz-untracked"
[ ! -e $PZS/resume ] || rm -rf "$PZS/resume"
! tmux -S "$PZSOCK" has-session -t "=pz-pax:" 2>/dev/null || tmux -S "$PZSOCK" kill-session -t "=pz-pax:"
pz_all || pzr $S -c $T/pz.yaml up --no-view
# A Linux host whose /proc is mounted hidepid=2 (#726): this user cannot read another user's process there, so the
# parent chain of a pause run from an ssh session stops at the sshd above it, and pid_under answers 2 ("cannot
# tell"). Stand-ins show the host as such a user sees it: /proc/mounts names the option (unless pzh/plain is
# there), and the parent of the e2e's own shell, an ancestor of every pause run here, cannot be read (cat for
# /proc/<pid>/stat on Linux, ps on macOS, as pid_under reads it on each).
mkdir -p $T/pzh
printf '#!/bin/bash\n# cat stand-in (pause, #726): /proc as on a host that mounts it hidepid=2.\ncase $* in\n  /proc/mounts) if [ -e %s ]; then echo "proc /proc proc rw,nosuid,nodev,noexec,relatime 0 0"; else echo "proc /proc proc rw,nosuid,nodev,noexec,relatime,hidepid=invisible 0 0"; fi; exit 0 ;;\n  /proc/%s/stat) echo "cat: /proc/%s/stat: No such file or directory" >&2; exit 1 ;;\nesac\nexec %s "$@"\n' "$T/pzh/plain" $$ $$ "$(command -v cat)" > $T/pzh/cat # portable-ok: a stand-in of Linux's /proc, as pid_under and proc_hidepid read it
printf '#!/bin/bash\n# ps stand-in (pause, #726): the parent of process %s cannot be read.\n[ "$*" != "-o ppid= -p %s" ] || exit 1\nexec %s "$@"\n' $$ $$ "$(command -v ps)" > $T/pzh/ps
chmod +x $T/pzh/cat $T/pzh/ps
pzr env "PATH=$T/pzh:$PATH" $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -qF "/proc is mounted with hidepid=invisible" && echo "$out" | grep -qF "gid=" && echo "$out" | grep -qF "docs/commands.md (Linux) says what each costs" && pz_all && [ ! -e $PZS/resume ] \
  && ok "pause --yes where /proc hides other users' processes refuses naming the cause and what to do, and stops no seat" || { bad "pause --yes with /proc mounted hidepid"; pz_show; }
: > $T/pzh/plain
pzr env "PATH=$T/pzh:$PATH" $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -qF "the parent chain of this process could not be read" && ! echo "$out" | grep -qF "hidepid" && pz_all && [ ! -e $PZS/resume ] \
  && ok "pause --yes whose parent chain cannot be read, with no hidepid on /proc, refuses as before and names no hidepid" || { bad "pause --yes with an unreadable parent chain and no hidepid"; pz_show; }
rm -f "$T/pzh/plain"
[ ! -e $PZS/resume ] || rm -rf "$PZS/resume"
pz_all || pzr $S -c $T/pz.yaml up --no-view

# Each refusal: named, and nothing is stopped or written.
echo x > "$PZA/pz-untracked"
pzr $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -qF "REFUSE pa: " && echo "$out" | grep -F "REFUSE pa: " | grep -qF "uncommitted or untracked files" && pz_up pa && pz_up pb && [ ! -e $PZS/resume ] \
  && ok "pause refuses a seat whose worktree has untracked files, naming it, and stops no seat" || { bad "pause with an untracked file in a seat's worktree"; pz_show; }
# One problem: the summary says "it" (qa2 on #743).
echo "$out" | grep -qF "pause refused: 1 problem(s) above. No seat was stopped and no resume record written. Fix it (a seat runs" \
  && ok "pause without --force says 'Fix it' in its summary for one problem" || { bad "pause summary for one problem, no --force"; pz_show; }
rm "$PZA/pz-untracked"
# A modified tracked file (qa2 on #717). pb, detached at the base, commits a file and then changes it; its
# detached commit is not in the base, a second refusal this case does not look at. Put back at the base after.
echo one > "$PZB/pz-tracked" && git -C "$PZB" add pz-tracked && git -C "$PZB" commit -q -m "pz tracked" && echo two > "$PZB/pz-tracked"
pzr $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && [ -z "$(git -C "$PZB" ls-files --others --exclude-standard)" ] && echo "$out" | grep -F "REFUSE pb: " | grep -qF "uncommitted or untracked files" && pz_all && [ ! -e $PZS/resume ] \
  && ok "pause refuses a seat whose worktree has a modified tracked file, naming it, and stops no seat" || { bad "pause with a modified tracked file in a seat's worktree"; pz_show; }
git -C "$PZB" checkout -q -f --detach "$PZBASE"
git -C "$PZA" commit -q --allow-empty -m "pz unpushed"
pzr $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE pa: " | grep -qF "origin/pz-one" && echo "$out" | grep -F "REFUSE pa: " | grep -qF "as this clone last saw it" && pz_up pa && [ ! -e $PZS/resume ] \
  && ok "pause refuses a branch with commits not on its remote branch (origin/<branch>, as this clone last saw it), with no upstream set" || { bad "pause with an unpushed commit"; pz_show; }
git -C "$PZA" push -q origin pz-one:pz-one 2>/dev/null
PZH=$(git -C "$PZA" rev-parse HEAD)
git -C "$PZA" branch -q --set-upstream-to=origin/main pz-one
pzr $S -c $T/pz.yaml pause
[ $rc = 0 ] && echo "$out" | grep -qF "ok     pa: branch 'pz-one'" && ! echo "$out" | grep -q REFUSE \
  && ok "pause compares a branch with origin/<branch>, even when its upstream is another branch (the base)" || { bad "pause with the base as the branch's upstream"; pz_show; }
git -C "$PZA" branch -q --unset-upstream pz-one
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
echo "$out" | grep -qF "pause refused: 2 problem(s) above. No seat was stopped and no resume record written. Fix them (a seat runs" \
  && ok "pause without --force says 'Fix them' in its summary for two problems" || { bad "pause summary for two problems, no --force"; pz_show; }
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
# The same run where /proc hides other users' processes (#726, the stand-ins above): its parent chain, through the
# e2e's shell, cannot be read, so it may be the team's. The refusal names the cause.
pzr env "PATH=$T/pzh:$PATH" $S -c $T/pz.yaml pause
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE run lock: " | grep -F "sleep 120" | grep -qF "/proc is mounted with hidepid=invisible" \
  && ok "pause names /proc's hidepid as the reason it cannot tell whether a run holding the lock is the team's" || { bad "pause with another run holding the lock and /proc mounted hidepid"; pz_show; }
pzp=$(sed -n 's/.*"pid": *\([0-9][0-9]*\).*/\1/p' $T/pzlock/lock.holder)
pzr env "FABRIKITO_RUN_EXCLUSIVE_HELD=$T/pzlock/lock:$pzp" ruby $SRC/lib/run_exclusive.rb --holders
[ $rc = 0 ] && echo "$out" | grep -qF "sleep 120" \
  && ok "run-exclusive --holders inside a run that holds the same lock lists its holders and runs no command" || { bad "--holders inside a run of the same lock (pid $pzp)"; pz_show; }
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

# A refusal --force does not skip (no head to record, or no place for a record), found with the seats running:
# pause refuses before down, stops no seat and changes no record (tl on #717).
pzr $S -c $T/pz.yaml up --no-view
pzg=$(git -C "$PZA" rev-parse --absolute-git-dir)
cp "$pzg/HEAD" $T/pz-head
pzsum=$(cat $PZS/resume/pa $PZS/resume/pb | cksum)
printf 'ref: refs/heads/pz-nope\n' > "$pzg/HEAD"
pzr $S -c $T/pz.yaml pause --yes --force
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE pa: " | grep -qF "cannot read the HEAD" && echo "$out" | grep -qF "does not skip" && pz_all && [ "$(cat $PZS/resume/pa $PZS/resume/pb | cksum)" = "$pzsum" ] \
  && ok "pause --force refuses before down a seat whose HEAD git cannot read, stops no seat and changes no record" || { bad "pause --force with an unreadable HEAD before down"; pz_show; }
echo "$out" | grep -qF "a refusal above is one --force does not skip" && ok "pause --force names one refusal --force does not skip in the singular" || { bad "pause --force summary with one refusal it does not skip"; pz_show; }
# The same without --force: one problem in all, which --force does not skip, is "it" (qa2 on #743).
pzr $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -qF "pause refused: 1 problem(s) above, and one is a refusal --force does not skip" && echo "$out" | grep -qF ". Fix it (a seat runs" && pz_all \
  && ok "pause without --force says 'Fix it' for one problem, a refusal --force does not skip" || { bad "pause summary for one hard refusal, no --force"; pz_show; }
cp $T/pz-head "$pzg/HEAD"
pzsum=$(cksum < $PZS/resume/pa)
rm -f "$PZS/resume/pb"; mkdir $PZS/resume/pb
pzr $S -c $T/pz.yaml pause --yes --force
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE pb: " | grep -qF "not a regular file" && echo "$out" | grep -qF "does not skip" && pz_all && [ -z "$(ls -A $PZS/resume/pb)" ] && [ "$(cksum < $PZS/resume/pa)" = "$pzsum" ] \
  && ok "pause --force refuses before down a resume/<role> that is a folder, stops no seat and changes no record" || { bad "pause --force with a folder for a resume record before down"; pz_show; }
rmdir "$PZS/resume/pb"
mv $PZS/resume $T/pz-resume-saved; printf 'x\n' > $PZS/resume
pzr $S -c $T/pz.yaml pause --yes --force
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE pa: " | grep -qF "not a real folder" && echo "$out" | grep -qF "does not skip" && pz_all && [ "$(cat $PZS/resume)" = x ] \
  && ok "pause --force refuses before down a resume folder that is a file, and stops no seat" || { bad "pause --force with a file for the resume folder"; pz_show; }
# That file refuses both worktree seats, and the summary counts them (qa2 on #717).
echo "$out" | grep -qF "2 refusals above are ones --force does not skip" && ok "pause --force counts the refusals --force does not skip in its summary" || { bad "pause --force summary with two refusals it does not skip"; pz_show; }
# Without --force, the refusal says --force would not help, rather than offering it (tl on #717).
pzr $S -c $T/pz.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -qF "does not skip" && ! echo "$out" | grep -qF -- "pass --force" && pz_all && [ "$(cat $PZS/resume)" = x ] \
  && ok "pause without --force, refused for a reason --force does not skip, does not offer --force" || { bad "pause with a hard refusal and no --force"; pz_show; }
echo "$out" | grep -qF "2 problem(s) above, and 2 of them are refusals --force does not skip" && ok "pause without --force counts the refusals --force does not skip in its summary" || { bad "pause summary with two refusals --force does not skip, no --force"; pz_show; }
echo "$out" | grep -qF ". Fix them (a seat runs" && ok "pause without --force says 'Fix them' for two refusals --force does not skip" || { bad "pause summary 'Fix them' for two hard refusals, no --force"; pz_show; }
rm -f "$PZS/resume"; mv $T/pz-resume-saved $PZS/resume
# The same, arising as a seat stops (after pass 1): pass 2 writes no record for that seat, even with --force,
# removes its old one, and writes the others'. A process in the seat's worktree makes the change once the
# team's tmux server has ended; pass 2 waits for it before it reads that seat.
bash -c 'cd "$1" || exit; n=0; while tmux -S "$2" has-session 2>/dev/null && [ $n -lt 600 ]; do sleep 0.2; n=$((n + 1)); done; sleep 1; printf "ref: refs/heads/pz-nope\n" > "$3"' pz "$PZA" "$PZSOCK" "$pzg/HEAD" &
pzl=$!
pzr $S -c $T/pz.yaml pause --yes --force
wait $pzl
[ $rc -ne 0 ] && echo "$out" | grep -qF "no resume record for pa" && [ ! -e $PZS/resume/pa ] && [ -f $PZS/resume/pb ] \
  && ok "pause --force writes no resume record for a seat whose HEAD git cannot read, and removes its old one" || { bad "pause --force with an unreadable HEAD"; pz_show; cat $PZS/resume/pa 2>&1 | head -3; }
cp $T/pz-head "$pzg/HEAD"
pzr $S -c $T/pz.yaml up --no-view
# The folder is made half a second after pa's record appears: pass 2 writes that record just before it checks
# pb, so a check of pb's entry made before pass 2's wait for this process (a second between looks) misses it.
rm -f "$PZS/resume/pa"
bash -c 'cd "$1" || exit; n=0; while tmux -S "$2" has-session 2>/dev/null && [ $n -lt 600 ]; do sleep 0.2; n=$((n + 1)); done; n=0; while [ ! -f "$4" ] && [ $n -lt 300 ]; do sleep 0.1; n=$((n + 1)); done; sleep 0.5; rm -f "$3"; mkdir "$3"' pz "$PZB" "$PZSOCK" "$PZS/resume/pb" "$PZS/resume/pa" &
pzl=$!
pzr $S -c $T/pz.yaml pause --yes --force
wait $pzl
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE pb: " | grep -qF "not a regular file" && [ -d $PZS/resume/pb ] && [ -z "$(ls -A $PZS/resume/pb)" ] && [ -f $PZS/resume/pa ] \
  && ok "pause --force writes no record into a resume/<role> that is a folder, refuses that seat and writes the others'" || { bad "pause with a folder for a resume record"; pz_show; ls -A $PZS/resume/pb 2>&1; }
# A pause that wrote into the folder left a file there: move it aside, so the cases after this one start clean.
rmdir "$PZS/resume/pb" 2>/dev/null || mv "$PZS/resume/pb" "$T/pz-pb-left"
# pause run with a seat's worktree for its working folder: pass 2 finds pause itself there, and says so.
pzr bash -c 'cd "$1" && exec "$2" -c "$3" pause --yes' pz "$PZA" "$S" "$T/pz.yaml"
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE pa: " | grep -qF "run pause from another folder" && [ ! -e $PZS/resume/pa ] && [ -f $PZS/resume/pb ] \
  && ok "pause run from a seat's worktree refuses that seat after down, naming its own shell: run it from another folder" || { bad "pause run from a seat's worktree"; pz_show; }

# Pass 2 waits for a seat's processes to end before it reads its worktree: a commit made as the seat stops is seen.
pzr $S -c $T/pz.yaml up --no-view
bash -c 'cd "$1" || exit; n=0; while tmux -S "$2" has-session 2>/dev/null && [ $n -lt 600 ]; do sleep 0.2; n=$((n + 1)); done; sleep 1; git commit -q --allow-empty -m "pz late"' pz "$PZA" "$PZSOCK" &
pzl=$!
pzr $S -c $T/pz.yaml pause --yes
wait $pzl
[ "$(git -C "$PZA" log -1 --format=%s)" = "pz late" ] && [ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE pa: " | grep -qF "origin/pz-one" && [ ! -e $PZS/resume/pa ] && [ -f $PZS/resume/pb ] \
  && ok "pause's pass after down waits for a seat's processes, then reads its worktree: a commit made as it stops is refused" || { bad "pause with a commit made as a seat stops"; pz_show; git -C "$PZA" log -1 --format=%s; }
[ "$(git -C "$PZA" log -1 --format=%s)" != "pz late" ] || git -C "$PZA" reset -q --soft HEAD~1

# A storage volume that is not mounted hides every worktree: pause must not read each worktree seat as one with
# none, stop the team, and remove the records an earlier pause wrote (tl on #717). It refuses before it checks.
pzr $S -c $T/pz.yaml up --no-view
mkdir -p $T/pz-unmounted
# The same team file (its state folder's record names it), with a folder that is no mount for its volume, then back.
pz_yaml $T/pz.yaml origin/main $T/pz-unmounted
pzr $S -c $T/pz.yaml pause --yes --force
[ $rc -ne 0 ] && echo "$out" | grep -qF "storage volume $T/pz-unmounted is not mounted" && pz_all && [ -f $PZS/resume/pb ] && [ -z "$(ls -A $T/pz-unmounted)" ] \
  && ok "pause with the storage volume not mounted refuses, even with --force, stops no seat and keeps the resume records" || { bad "pause with the storage volume not mounted"; pz_show; ls $PZS/resume 2>&1; }
pz_yaml $T/pz.yaml
# The volume going away while down runs, after pass 1 found it mounted: pass 2 must not read a worktree it no longer
# sees as gone and remove its record (sec on #717). Unmounting a real volume is not something a test can do, nor
# time inside down's few seconds, so a df stand-in (mount_of reads df -P) answers for / once a flag file is there,
# as for a folder that is no mount point, and the seat's worktree is moved aside at the same moment. A process in
# pb's worktree makes both changes once the server has ended, and leaves it only by the move (to a name that pb's
# path is no prefix of): pass 2 waits for it, so it reads pb after both. Whether pa is read before or after them
# is timing, so the case asserts nothing of pa.
mkdir -p $T/pzdf
printf '#!/bin/bash\n# df stand-in (pause): once %s exists, df of the storage volume answers for /.\nif [ -e %s ] && [ "${!#}" = %s ]; then set -- "${@:1:$(($# - 1))}" /; fi\nexec %s "$@"\n' \
  "$T/pzdf/off" "$T/pzdf/off" "$VOL" "$(command -v df)" > $T/pzdf/df
chmod +x $T/pzdf/df
pzb_ck=$(cksum < $PZS/resume/pb)
bash -c 'cd "$1" || exit; n=0; while tmux -S "$2" has-session 2>/dev/null && [ $n -lt 600 ]; do sleep 0.2; n=$((n + 1)); done; sleep 1; : > "$3"; mv "$1" "$4"' pz "$PZB" "$PZSOCK" "$T/pzdf/off" "$VOL/$ROOT/pz-away-pb" &
pzl=$!
pzr env "PATH=$T/pzdf:$PATH" $S -c $T/pz.yaml pause --yes --force
wait $pzl
[ $rc -ne 0 ] && echo "$out" | grep -F "REFUSE pb: " | grep -qF "not mounted" && ! echo "$out" | grep -qF "paused:" && [ "$(cksum < $PZS/resume/pb)" = "$pzb_ck" ] \
  && ok "pause keeps a seat's resume record when the storage volume is gone after down, and does not say paused" || { bad "pause with the storage volume gone after down"; pz_show; ls $PZS/resume 2>&1; }
rm -f "$T/pzdf/off"
[ ! -d "$VOL/$ROOT/pz-away-pb" ] || mv "$VOL/$ROOT/pz-away-pb" "$PZB"
pzr $S -c $T/pz.yaml down --yes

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
# A worktree seat with no worktree now: an earlier pause's record for it goes, since up makes its worktree from the base.
mkdir -p $PZS/resume; printf 'role: pa\nbranch: pz-old\n' > $PZS/resume/pa
pzr $S -c $T/pz.yaml pause --yes
[ $rc = 0 ] && echo "$out" | grep -qF "skip   pa: no worktree" && [ ! -e $PZS/resume/pa ] \
  && ok "pause removes an old resume record of a worktree seat that has no worktree now" || { bad "pause with an old record and no worktree"; pz_show; }

# The state folder's path in pause's own lines (#744): what a dry run would do, each resume record and the
# closing line show it escaped, as the lines of up and say do. A team of its own in a state folder whose name
# holds a format character (U+202E): no control character, so the folder is taken, and one a terminal acts on.
pzu_rlo=$'\342\200\256'
PZU="$T/pzu${pzu_rlo}x"; PZUS="$T/pzu\\xE2\\x80\\xAEx"
printf 'team: pzu\nrepo: { path: %s/repo, github: local/origin.git, base: origin/main }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: pzu, tmux_server: own, claude: { wrapper: %s/bin/wrap } }\nroles:\n  pu: { title: PU, workdir: { type: worktree }, prompt_text: "pu" }\n' \
  $T $VOL $ROOT $T > $T/pzu.yaml
pzur() { out=$(env -u TMUX -u TMUX_TMPDIR "TEAM_STATE_DIR=$PZU" "FABRIKITO_RUN_LOCK=$T/pzlock/lock" TEAM_VIEW=0 "$@" 2>&1 </dev/null); rc=$?; }
pzu_noraw() { ! printf '%s' "$out" | LC_ALL=C grep -qF -- "$pzu_rlo"; }
pzu_show() { echo "rc=$rc"; echo "$out" | LC_ALL=C cat -v | LC_ALL=C cut -c1-400 | head -12; }
pzur $S -c $T/pzu.yaml up --no-view
mkdir -p "$PZU/notes"; printf 'Status: free\npu\n' > "$PZU/notes/pu.md"
pzur $S -c $T/pzu.yaml pause
[ $rc = 0 ] && echo "$out" | grep -qF "write a resume record for each worktree seat in $PZUS/resume; rerun with --yes" && pzu_noraw && [ ! -e "$PZU/resume" ] \
  && ok "pause's dry run shows the state folder escaped where it names the resume folder (#744)" || { bad "pause dry run with U+202E in the state folder's name"; pzu_show; }
pzur $S -c $T/pzu.yaml pause --yes
[ $rc = 0 ] && echo "$out" | grep -qF "resume pu: $PZUS/resume/pu (detached at " && echo "$out" | grep -qF "Carry the state folder $PZUS to the new host" && pzu_noraw && [ -f "$PZU/resume/pu" ] \
  && ok "pause shows the state folder escaped in each resume record's line and in its closing line, and writes the record in the folder itself (#744)" || { bad "pause --yes with U+202E in the state folder's name"; pzu_show; ls -A "$PZU/resume" 2>&1 | LC_ALL=C cat -v; }
# A resume record that cannot be written (#759): the folder takes no new file. mktemp's own error names the
# folder as it is, format character included, so pause shows only its own message, with the path escaped.
chmod 500 "$PZU/resume"
if [ -w "$PZU/resume" ]; then
  skip "pause that cannot write a resume record shows the state folder escaped in a message of its own, and the tool's own error is not shown (#759)" "this user writes in a folder without the write permission"
else
  pzur $S -c $T/pzu.yaml pause --yes
  [ $rc -ne 0 ] && echo "$out" | grep -qF "cannot write in $PZUS/resume" && pzu_noraw \
    && ok "pause that cannot write a resume record shows the state folder escaped in a message of its own, and the tool's own error is not shown (#759)" \
    || { bad "pause that cannot write a resume record, with U+202E in the state folder's name (rc=$rc)"; pzu_show; }
fi
chmod 700 "$PZU/resume"
# The resume folder (#778): the message says which step failed, creating the folder or taking group and other
# permission off it, and names the folder escaped. Creating it fails where the state folder takes no new entry.
# The other step fails for no folder this user owns, so there a stand-in chmod, first on PATH, fails without a
# word for the one path PZ778_FAIL names (the call's last argument) and is the real tool for every other call.
rm -f "$PZU/resume/pu"; rmdir "$PZU/resume"; chmod 500 "$PZU"
pz778k="pause where the resume folder cannot be made says that creating it failed, with its path escaped (#778)"
if [ -w "$PZU" ]; then
  skip "$pz778k" "this user writes in a folder without the write permission"
else
  pzur $S -c $T/pzu.yaml pause --yes
  [ $rc -ne 0 ] && echo "$out" | grep -qF "error: could not make the folder $PZUS/resume" && ! echo "$out" | grep -qF "could not take group and other permission off" && pzu_noraw && [ ! -e "$PZU/resume" ] \
    && ok "$pz778k" || { bad "pause where the resume folder, in a state folder with U+202E in its name, cannot be made (rc=$rc)"; pzu_show; }
fi
chmod 700 "$PZU"
mkdir -p $T/pz778bin
printf '#!/bin/sh\nfor a; do :; done\n[ "${PZ778_FAIL:-}" = "$a" ] && exit 1\nexec %s "$@"\n' "$(command -v chmod)" > $T/pz778bin/chmod; chmod 755 $T/pz778bin/chmod
pzur "PATH=$T/pz778bin:$PATH" "PZ778_FAIL=$PZU/resume" $S -c $T/pzu.yaml pause --yes
[ $rc -ne 0 ] && echo "$out" | grep -qF "error: could not take group and other permission off $PZUS/resume" && ! echo "$out" | grep -qF "could not make the folder" && pzu_noraw && [ -d "$PZU/resume" ] && [ ! -e "$PZU/resume/pu" ] \
  && ok "pause where the resume folder is there and its permission cannot be changed says that, with its path escaped (#778)" \
  || { bad "pause where the permission of the resume folder, in a state folder with U+202E in its name, cannot be changed (rc=$rc)"; pzu_show; }
# Where pause did not stop that team, down does: no seat of it outlives the area. Its worktree goes, as the
# others' did above: the run's folder on the volume is checked empty at the end.
pzur $S -c $T/pzu.yaml down --yes
git -C $T/repo worktree remove --force "$VOL/$ROOT/team-pu" 2>/dev/null
e2e_end=pause
