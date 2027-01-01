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
pzq="$T/pz it's"; mkdir -p "$pzq" && cp $SRC/fabrikito "$pzq/fabrikito"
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
# pause takes the override by its old name too, and hands down the new one (#323, tl on #895): down's own parse
# of --default-socket would print the notice a second time, and a down that did not take the name would fail.
pzr $S -c $T/pz.yaml pause --yes --default-socket
pzra=$(cat $PZS/resume/pa 2>/dev/null)
[ $rc = 0 ] && [ "$(echo "$out" | grep -c -F 'notice: --default-socket is now --real-team')" = 1 ] && echo "$pzra" | grep -qx "head: $PZH" \
  && ok "pause --yes --default-socket runs, prints the old name's notice once and hands down --real-team (#323)" \
  || { bad "pause --yes --default-socket and its notice (#323)"; pz_show; }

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

# up resumes a worktree seat from its resume record (#769, tl's design on #704): when it makes the seat's worktree
# and the record names a branch, it fetches <remote>/<branch>, checks the recorded head is in it, and makes the
# worktree on that branch at the remote tip; every unsafe record is refused for that seat alone. A team of its own
# with a seat per case, so that one up shows each, and that every other seat starts beside a refusal.
pzm_roles="rs0 rs1 rs2 rs3 rs4 rs5 rs6 rs7 rs8 rs9 rs10 rs11 rs12 rs13 rs14 rs15 rs16 rs17 rs18 rs19 rs20 rs21 rs22 rs23 rs24 rs25"
# pzm_yaml <base> <more repo keys> <roles>: the team file, at one path (the state folder records it, #646). The
# seats rs26 to rs31 are added for their own runs, some with another base or a bootstrap that fails, once the first
# up is done (#779, #791).
pzm_yaml() {
  { printf 'team: pzm\nrepo: { path: %s/repo, github: local/origin.git, base: %s%s }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: pzm, tmux_server: own, claude: { wrapper: %s/bin/wrap } }\nroles:\n' $T "$1" "$2" $VOL $ROOT $T
    for r in $3; do printf '  %s: { title: %s, workdir: { type: worktree }, prompt_text: "%s" }\n' $r $r $r; done; } > $T/pzm.yaml
}
pzm_yaml origin/main "" "$pzm_roles"
PZMS=$T/pzmst
pzmr() { out=$(env -u TMUX -u TMUX_TMPDIR "TEAM_STATE_DIR=$PZMS" "FABRIKITO_RUN_LOCK=$T/pzlock/lock" TEAM_VIEW=0 "$@" 2>&1 </dev/null); rc=$?; }
pzm_up() { tmux -S "$(cd $T && pwd -P)/pzmst/tmux/server" has-session -t "=pzm-$1" 2>/dev/null; }
pzm_wt() { printf '%s' "$VOL/$ROOT/team-$1"; }
# Commits made with commit-tree, so no worktree moves: the base's tree, each on the base or on another.
pzm_b=$(git -C $T/repo rev-parse origin/main)
pzm_c() { git -C $T/repo commit-tree -p "$1" -m "$2" "$(git -C $T/repo rev-parse "$pzm_b^{tree}")"; }
pzm_c1=$(pzm_c $pzm_b "pzm one"); pzm_a1=$(pzm_c $pzm_b "pzm ahead 1"); pzm_a2=$(pzm_c $pzm_a1 "pzm ahead 2")
pzm_x=$(pzm_c $pzm_b "pzm stray"); pzm_c5=$(pzm_c $pzm_b "pzm five")
for pzm_p in "$pzm_c1:pzm-one" "$pzm_a2:pzm-ahead" "$pzm_c5:pzm-five" "$pzm_c1:pzm-six" "$pzm_c1:pzm-fourteen" "$pzm_c1:pzm-sixteen" \
  "$pzm_c1:origin/pzm-one" "$pzm_c1:pzm-tt/x" "$pzm_c1:pzm-tt3" "$pzm_c1:refs/heads/pzm-nb" "$pzm_c1:pzm-tt4" "$pzm_c1:pzm-new27" \
  "$pzm_c1:pzm-tt28" "$pzm_c1:pzm-new29"; do
  git -C $T/repo push -q origin "${pzm_p%%:*}:refs/heads/${pzm_p#*:}" 2>/dev/null
done
# A first up, of a seat with no record, so that the state folder has its team file's record (#646) before the
# resume records go in: a folder with files and no record is no throwaway's to take.
pzmr $S -c $T/pzm.yaml up --no-view rs0
pzm_up rs0 || { bad "the resume team's first seat did not start (rc=$rc)"; echo "$out" | tail -5; }
# A local branch at another commit than its remote branch; one checked out in another worktree; one at the tip.
git -C $T/repo branch pzm-five $pzm_b
git -C $T/repo branch pzm-six $pzm_c1 && git -C $T/repo worktree add -q $T/pzm-co pzm-six 2>/dev/null
git -C $T/repo branch pzm-fourteen $pzm_c1
# A second remote of the clone, holding the same branches (a fork added to look at a PR); a local branch whose name
# is a folder of a remote branch's (git cannot make pzm-tt/x beside it); one at the tip that tracks the base.
git -C $T/repo remote add pzmfork "$(git -C $T/repo remote get-url origin)"
git -C $T/repo branch pzm-tt $pzm_b
git -C $T/repo branch pzm-tt3 $pzm_c1 && git -C $T/repo branch -q --set-upstream-to=origin/main pzm-tt3
# One at the tip that pushes to the second remote, with no upstream (#779); one at the tip that a seat whose setup
# fails is to use, and must keep as it was, its upstream and push remote included (tl on #783).
git -C $T/repo branch pzm-tt4 $pzm_c1 && git -C $T/repo config branch.pzm-tt4.pushRemote pzmfork
git -C $T/repo branch pzm-tt28 $pzm_c1 && git -C $T/repo branch -q --set-upstream-to=origin/main pzm-tt28 \
  && git -C $T/repo config branch.pzm-tt28.pushRemote pzmfork
# pzm_rec <role> <role line> <branch> <head> [remote] [forced] [base]: a record as pause writes it.
mkdir -p -m 700 $PZMS/resume
pzm_rec() { printf 'role: %s\nbranch: %s\nhead: %s\nbase: %s\nremote: %s\nforced: %s\nhost: h\npaused: 2026-01-01T00:00:00Z\n' \
  "$2" "$3" "$4" "${7:-origin/main}" "${5-origin}" "${6:-none}" > $PZMS/resume/$1; }
pzm_rec rs1 rs1 pzm-one $pzm_c1
pzm_rec rs2 rs2 pzm-ahead $pzm_a1 origin dirty origin/old
pzm_rec rs3 rs3 pzm-one $pzm_x
pzm_rec rs4 rs4 pzm-gone $pzm_c1
pzm_rec rs5 rs5 pzm-five $pzm_c5
pzm_rec rs6 rs6 pzm-six $pzm_c1
pzm_rec rs1x rs7 pzm-one $pzm_c1; ln -s rs1x $PZMS/resume/rs7
pzm_rec rs8 rs1 pzm-one $pzm_c1
pzm_rec rs9 rs9 'pzm..two' $pzm_c1
pzm_rec rs10 rs10 '-pzm' $pzm_c1
pzm_rec rs11 rs11 pzm-one "${pzm_c1:0:12}"
pzm_rec rs12 rs12 pzm-one $pzm_c1 nosuch
pzm_rec rs13 rs13 '' $pzm_b
pzm_rec rs14 rs14 pzm-fourteen $pzm_c1
mkdir $PZMS/resume/rs15
pzm_rec rs16 rs16 pzm-sixteen $pzm_c1 pzmfork
pzm_rec rs17 rs17 origin/pzm-one $pzm_c1
pzm_rec rs18 rs18 pzm-one $pzm_c1; printf 'branch: pzm-ahead\n' >> $PZMS/resume/rs18
pzm_rec rs19 rs19 '@' $pzm_c1
pzm_rec rs20 rs20 '@{-1}' $pzm_c1
# A record that cannot be read (mode 000). It names another role, so that up refuses it as well where the mode
# does not keep it from being read (a run as root): the case is then skipped, and the closing line holds.
pzm_rec rs21 rs1 pzm-one $pzm_c1; chmod 000 $PZMS/resume/rs21
pzm_nr=1; [ ! -r $PZMS/resume/rs21 ] || pzm_nr=""
pzm_rec rs22 rs22 pzm-tt/x $pzm_c1
pzm_rec rs23 rs23 pzm-tt3 $pzm_c1
# A name under refs/ that is no ref of this clone yet, whose remote branch is there (origin's
# refs/heads/refs/heads/pzm-nb): git would make the local branch refs/heads/refs/heads/pzm-nb (sec on #774).
pzm_rec rs24 rs24 refs/heads/pzm-nb $pzm_c1
pzm_rec rs25 rs25 pzm-tt4 $pzm_c1
pzm_rf() { echo "$out" | grep -F "REFUSE $1: resume record $PZMS/resume/$1: " | grep -qF -- "$2"; }
pzm_br() { [ "$(git -C "$(pzm_wt $1)" symbolic-ref -q --short HEAD)" = "$2" ] && [ "$(git -C "$(pzm_wt $1)" rev-parse HEAD)" = "$3" ] \
  && ! git -C "$(pzm_wt $1)" rev-parse -q --verify "$2@{upstream}" >/dev/null 2>&1; }
pzmr $S -c $T/pzm.yaml up --no-view
pzm_show() { echo "rc=$rc"; echo "$out" | grep -E "rs$1[:' ]" | head -8; }
[ $rc -ne 0 ] && pzm_up rs1 && pzm_br rs1 pzm-one $pzm_c1 && echo "$out" | grep -qF "created worktree $(pzm_wt rs1) on branch 'pzm-one' at ${pzm_c1:0:12}, from its resume record (origin/pzm-one)" \
  && echo "$out" | grep -qF "removed rs1's resume record $PZMS/resume/rs1" && [ ! -e $PZMS/resume/rs1 ] \
  && ok "up makes a seat's worktree on the branch its resume record names, at the remote tip with no upstream, says so and removes the record (#769)" || { bad "up with a resume record naming a branch"; pzm_show 1; }
pzm_up rs2 && pzm_br rs2 pzm-ahead $pzm_a2 && echo "$out" | grep -qF "rs2: origin/pzm-ahead is 1 commit(s) ahead of the head its resume record names (${pzm_a1:0:12}): the seat starts at the remote tip, ${pzm_a2:0:12}" \
  && ok "up starts a seat at the remote tip when it is ahead of the recorded head, and says so (#769)" || { bad "up with a remote branch ahead of the resume record"; pzm_show 2; }
echo "$out" | grep -qF "rs2: its resume record says pause was forced past a refusal (forced: dirty)" && echo "$out" | grep -qF "rs2: its resume record's base, origin/old, is not this team file's base, origin/main" \
  && ok "up names a resume record's forced: other than none and a base: other than the team file's (#769)" || { bad "up with forced and another base in a resume record"; pzm_show 2; }
! pzm_up rs3 && [ ! -e "$(pzm_wt rs3)" ] && pzm_rf rs3 "its head ${pzm_x:0:12} is not in origin/pzm-one" && [ -f $PZMS/resume/rs3 ] \
  && ok "up refuses a seat whose recorded head is not in its remote branch, keeps the record, and starts the others (#769)" || { bad "up with a recorded head not in the remote branch"; pzm_show 3; }
! pzm_up rs4 && [ ! -e "$(pzm_wt rs4)" ] && pzm_rf rs4 "origin/pzm-gone is not on the remote" && pzm_rf rs4 "or remove the record to start the seat from the base" \
  && ok "up refuses a seat whose remote branch is gone, naming the fix (#769)" || { bad "up with a remote branch that is gone"; pzm_show 4; }
! pzm_up rs5 && [ ! -e "$(pzm_wt rs5)" ] && pzm_rf rs5 "this clone has a local branch pzm-five at ${pzm_b:0:12}, not at origin/pzm-five's ${pzm_c5:0:12}" \
  && [ "$(git -C $T/repo rev-parse pzm-five)" = "$pzm_b" ] && ok "up refuses a seat whose branch is a local branch at another commit, and leaves that branch (#769)" || { bad "up with a local branch at another commit"; pzm_show 5; }
# git lists a worktree by its real path, and the run's folder may be reached through a link.
! pzm_up rs6 && [ ! -e "$(pzm_wt rs6)" ] && pzm_rf rs6 "branch pzm-six is checked out in the worktree $(cd $T && pwd -P)/pzm-co" \
  && ok "up refuses a seat whose branch is checked out in another worktree (#769)" || { bad "up with the branch checked out in another worktree"; pzm_show 6; }
! pzm_up rs7 && ! pzm_up rs15 && pzm_rf rs7 "it is a link or not a regular file" && pzm_rf rs15 "it is a link or not a regular file" && [ ! -e "$(pzm_wt rs7)" ] \
  && ok "up refuses a resume record that is a link or a folder (#769)" || { bad "up with a resume record that is a link or a folder"; pzm_show 7; pzm_show 15; }
! pzm_up rs8 && pzm_rf rs8 "it names role rs1, not rs8" \
  && ok "up refuses a resume record that names another role (#769)" || { bad "up with a resume record for another role"; pzm_show 8; }
! pzm_up rs9 && ! pzm_up rs10 && pzm_rf rs9 "its branch pzm..two is no branch name git takes" && pzm_rf rs10 "its branch -pzm is no branch name git takes" \
  && ok "up refuses a resume record whose branch fails git check-ref-format --branch or starts with - (#769)" || { bad "up with a bad branch in a resume record"; pzm_show 9; pzm_show 10; }
! pzm_up rs11 && pzm_rf rs11 "its head ${pzm_c1:0:12} is not a full hex commit id" \
  && ok "up refuses a resume record whose head is not a full hex commit id (#769)" || { bad "up with a short head in a resume record"; pzm_show 11; }
! pzm_up rs12 && pzm_rf rs12 "its remote nosuch is not origin, the remote of this team file's base (origin/main)" \
  && ok "up refuses a resume record whose remote this clone does not have (#769)" || { bad "up with an unknown remote in a resume record"; pzm_show 12; }
# The base's remote is the one whose URL up checks against repo.github; another remote of the clone is not.
! pzm_up rs16 && [ ! -e "$(pzm_wt rs16)" ] && pzm_rf rs16 "its remote pzmfork is not origin, the remote of this team file's base (origin/main)" \
  && ! git -C $T/repo rev-parse -q --verify refs/heads/pzm-sixteen >/dev/null \
  && ok "up refuses a resume record whose remote is another remote of the clone, not the base's (#769)" || { bad "up with a second remote in a resume record"; pzm_show 16; }
! pzm_up rs17 && pzm_rf rs17 "its branch origin/pzm-one is a name git reads as refs/remotes/origin/pzm-one" \
  && ! git -C $T/repo rev-parse -q --verify refs/heads/origin/pzm-one >/dev/null \
  && ok "up refuses a resume record whose branch git reads as another ref, and makes no local branch of that name (#769)" || { bad "up with a branch named as a remote-tracking branch"; pzm_show 17; }
! pzm_up rs18 && pzm_rf rs18 "it holds two branch: lines" \
  && ok "up refuses a resume record that gives a key twice (#769)" || { bad "up with a key twice in a resume record"; pzm_show 18; }
! pzm_up rs19 && ! pzm_up rs20 && pzm_rf rs19 "its branch @ is no branch name git takes" && pzm_rf rs20 "its branch @{-1} is no branch name git takes" \
  && ok "up refuses a resume record whose branch is @ or @{-1}, which git reads as HEAD or an earlier branch (#769)" || { bad "up with @ or @{-1} as the branch"; pzm_show 19; pzm_show 20; }
if [ -n "$pzm_nr" ]; then
  ! pzm_up rs21 && pzm_rf rs21 "it cannot be read" && [ -f $PZMS/resume/rs21 ] \
    && ok "up refuses a resume record it cannot read, and goes on with the other seats (#769)" || { bad "up with a resume record it cannot read"; pzm_show 21; }
else
  skip "up refuses a resume record it cannot read, and goes on with the other seats (#769)" "a file of mode 000 is readable here (a run as root)"
fi
# git words this refusal by how its refs are stored (#784), so the case matches text both forms hold.
pzm_tt_err="'refs/heads/pzm-tt' exists; cannot create 'refs/heads/pzm-tt/x'"
! pzm_up rs22 && [ ! -e "$(pzm_wt rs22)" ] && pzm_rf rs22 "git worktree add of branch pzm-tt/x failed" && pzm_rf rs22 "$pzm_tt_err" && [ -f $PZMS/resume/rs22 ] \
  && ok "up refuses a seat whose branch git cannot make (a local branch named as its folder), and goes on with the other seats (#769)" || { bad "up with a branch git worktree add refuses"; pzm_show 22; }
pzm_up rs23 && pzm_br rs23 pzm-tt3 $pzm_c1 && echo "$out" | grep -qF "rs23: the local branch pzm-tt3 tracked refs/heads/main: up unset that, as a resumed branch has no upstream" \
  && ok "up unsets the upstream of a local branch it uses for a resumed seat, and says so (#769)" || { bad "up with a local branch at the tip that has an upstream"; pzm_show 23; }
! pzm_up rs24 && [ ! -e "$(pzm_wt rs24)" ] && pzm_rf rs24 "its branch refs/heads/pzm-nb starts with refs/" && [ -f $PZMS/resume/rs24 ] \
  && ! git -C $T/repo rev-parse -q --verify refs/heads/refs/heads/pzm-nb >/dev/null \
  && ok "up refuses a resume record whose branch starts with refs/, and makes no branch under refs/heads/refs/ (#779)" || { bad "up with a branch under refs/ in a resume record"; pzm_show 24; }
pzm_up rs25 && pzm_br rs25 pzm-tt4 $pzm_c1 && ! git -C $T/repo config --get branch.pzm-tt4.pushRemote >/dev/null \
  && echo "$out" | grep -qF "rs25: the local branch pzm-tt4 pushed to pzmfork (branch.pzm-tt4.pushRemote): up unset that" \
  && ok "up unsets the push remote of a local branch it uses for a resumed seat, and says so (#779)" || { bad "up with a local branch at the tip that has a push remote"; pzm_show 25; }
pzm_up rs13 && [ "$(git -C "$(pzm_wt rs13)" rev-parse HEAD)" = "$pzm_b" ] && ! git -C "$(pzm_wt rs13)" symbolic-ref -q HEAD >/dev/null && [ -f $PZMS/resume/rs13 ] \
  && ok "up with a resume record whose branch is empty makes the worktree from the base, as with none (#769)" || { bad "up with an empty branch in a resume record"; pzm_show 13; }
pzm_up rs14 && pzm_br rs14 pzm-fourteen $pzm_c1 && [ ! -e $PZMS/resume/rs14 ] \
  && ok "up uses a local branch of the record's name that is at the remote tip and checked out nowhere (#769)" || { bad "up with a local branch at the remote tip"; pzm_show 14; }
echo "$out" | grep -qF "up refused 19 seat(s) above for their resume records: rs3 rs4 rs5 rs6 rs7 rs8 rs9 rs10 rs11 rs12 rs15 rs16 rs17 rs18 rs19 rs20 rs21 rs22 rs24" \
  && ok "up ends by naming the seats it refused for their resume records, and exits 1 (#769)" || { bad "up's closing line after resume record refusals"; echo "rc=$rc"; echo "$out" | tail -3; }
# The same refusal with pzm-tt packed, then loose: git 2.54 says "cannot lock ref 'refs/heads/pzm-tt/x': 'refs/heads/
# pzm-tt' exists; cannot create ..." only while that ref is a loose file, and leaves out the first part once it is
# packed (git pack-refs, or git's own maintenance after a fetch), so the run must not depend on which (#784).
pzm_tt_loose() { [ -f "$(git -C $T/repo rev-parse --path-format=absolute --git-path refs/heads/pzm-tt)" ]; }
for pzm_lz in packed loose; do
  if [ $pzm_lz = packed ]; then git -C $T/repo pack-refs --all
  else git -C $T/repo update-ref -d refs/heads/pzm-tt && git -C $T/repo update-ref refs/heads/pzm-tt $pzm_b; fi
  pzm_st=packed; ! pzm_tt_loose || pzm_st=loose
  pzmr $S -c $T/pzm.yaml up --no-view rs22
  [ $pzm_st = $pzm_lz ] && [ $rc -ne 0 ] && ! pzm_up rs22 && [ ! -e "$(pzm_wt rs22)" ] && pzm_rf rs22 "git worktree add of branch pzm-tt/x failed" \
    && pzm_rf rs22 "$pzm_tt_err" && [ -f $PZMS/resume/rs22 ] && ! git -C $T/repo rev-parse -q --verify refs/heads/pzm-tt/x >/dev/null \
    && ok "up refuses a seat whose branch git cannot make, with the local branch in its way $pzm_lz (#784)" \
    || { bad "up with a branch git worktree add refuses, the ref in its way $pzm_lz"; echo "ref: $pzm_st"; pzm_show 22; }
done
# A worktree that is there is not altered: a record naming a branch gives a notice, and is kept.
pzmr $S -c $T/pzm.yaml down --yes
pzm_rec rs1 rs1 pzm-ahead $pzm_a1
pzmr $S -c $T/pzm.yaml up --no-view rs1
[ $rc = 0 ] && pzm_up rs1 && pzm_br rs1 pzm-one $pzm_c1 && [ -f $PZMS/resume/rs1 ] \
  && echo "$out" | grep -qF "notice rs1: its resume record $PZMS/resume/rs1 names branch pzm-ahead, and is not used: its worktree $(pzm_wt rs1) is there" \
  && ok "up leaves a seat's worktree that is there as it is, with a notice for a resume record naming a branch (#769)" || { bad "up with a worktree there and a resume record"; pzm_show 1; }
# A record that would be refused, for a seat whose worktree is there: the notice says why, and up goes on. The
# record cannot be read (mode 000), or, where it still can (as root), it names another role.
pzm_rec rs2 rs1 pzm-ahead $pzm_a1; chmod 000 $PZMS/resume/rs2
pzm_why="it names role rs1, not rs2"; [ -z "$pzm_nr" ] || pzm_why="it cannot be read"
pzmr $S -c $T/pzm.yaml up --no-view rs2
[ $rc = 0 ] && pzm_up rs2 && pzm_br rs2 pzm-ahead $pzm_a2 && [ -f $PZMS/resume/rs2 ] \
  && echo "$out" | grep -qF "notice rs2: its resume record $PZMS/resume/rs2 is not used, and would be refused if up made the worktree: $pzm_why" \
  && ok "up starts a seat whose worktree is there and whose resume record would be refused, with a notice that says why (#769)" || { bad "up with a worktree there and a record it would refuse"; pzm_show 2; }
chmod 600 $PZMS/resume/rs2 $PZMS/resume/rs21
# A resume folder that is a link: no record in it is read, and the seat is refused.
pzmr $S -c $T/pzm.yaml down --yes
mv $PZMS/resume $PZMS/resume-real && ln -s resume-real $PZMS/resume
pzmr $S -c $T/pzm.yaml up --no-view rs3
[ $rc -ne 0 ] && ! pzm_up rs3 && [ ! -e "$(pzm_wt rs3)" ] && pzm_rf rs3 "the resume folder $PZMS/resume is a link or not a folder" \
  && ok "up refuses a seat whose resume folder is a link (#769)" || { bad "up with a resume folder that is a link"; pzm_show 3; }
rm -f "$PZMS/resume" && mv $PZMS/resume-real $PZMS/resume
pzmr $S -c $T/pzm.yaml down --yes
pzm_xr="rs26 rs27 rs28 rs29 rs30 rs31 rs32 rs33 rs34 rs35 rs36 rs37 rs38 rs39 rs40 rs41"
pzm_yaml origin/main "" "$pzm_roles $pzm_xr"
# A branch under refs/ in another letter case: a case-insensitive volume reads refs/heads/Refs/heads/x and
# refs/heads/refs/heads/x as one ref, so git would make a branch that the second names (sec on #783, #779). Its remote
# branch is there. Such a volume keeps origin's refs/heads/refs/ and refs/heads/Refs/ as one folder, so pzm-nb's
# remote branch goes first, for git to list this one by the name it was pushed as.
git -C $T/repo push -q origin :refs/heads/refs/heads/pzm-nb 2>/dev/null
for b in refs/heads/refs/heads/pzm-nb refs/remotes/origin/refs/heads/pzm-nb; do git -C $T/repo update-ref -d $b 2>/dev/null || true; done
git -C $T/repo push -q origin "$pzm_c1:refs/heads/Refs/heads/pzm-nc"
pzm_rec rs30 rs30 Refs/heads/pzm-nc $pzm_c1
pzmr $S -c $T/pzm.yaml up --no-view rs30
[ $rc -ne 0 ] && ! pzm_up rs30 && [ ! -e "$(pzm_wt rs30)" ] && pzm_rf rs30 "its branch Refs/heads/pzm-nc starts with refs/ in some letter case" && [ -f $PZMS/resume/rs30 ] \
  && ! git -C $T/repo rev-parse -q --verify refs/heads/Refs/heads/pzm-nc >/dev/null && ! git -C $T/repo rev-parse -q --verify refs/heads/refs/heads/pzm-nc >/dev/null \
  && ok "up refuses a resume record whose branch starts with refs/ in another letter case, and makes no branch of it (#779)" || { bad "up with a branch under Refs/ in a resume record"; pzm_show 30; }
# A branch that differs from a local branch only in letter case: a case-insensitive volume keeps the two as one ref,
# so the seat's commits would move the other branch. up refuses it on any volume, so the case runs on any (#791).
git -C $T/repo push -q origin "$pzm_c1:refs/heads/Pzm-twin"
git -C $T/repo branch pzm-twin $pzm_c1
pzm_rec rs31 rs31 Pzm-twin $pzm_c1
pzmr $S -c $T/pzm.yaml up --no-view rs31
[ $rc -ne 0 ] && ! pzm_up rs31 && [ ! -e "$(pzm_wt rs31)" ] && pzm_rf rs31 "its branch Pzm-twin differs only in letter case, Unicode form or a character HFS+ ignores from the local branch pzm-twin" && [ -f $PZMS/resume/rs31 ] \
  && [ "$(git -C $T/repo for-each-ref --format='%(refname) %(objectname)' refs/heads/pzm-twin refs/heads/Pzm-twin)" = "refs/heads/pzm-twin $pzm_c1" ] \
  && ok "up refuses a resume record whose branch differs from a local branch only in letter case, and leaves that branch (#791)" || { bad "up with a branch that is a local branch's case twin"; pzm_show 31; }
# The same outside ASCII, under LC_ALL=C, where awk's tolower folds no such letter (#793): a record's branch that a
# case-insensitive volume may keep as the same ref as a local branch is refused whatever the locale, whichever of the
# two names holds the character, and whether the volume folds them by letter case or by Unicode normalization. Names
# are compared, not the volume asked, so these run on any volume. rs32: a capital and a small letter; rs33: an ASCII
# record beside a local branch whose letter case folding takes to it; rs34: one letter decomposed in the record and
# precomposed in the local branch (git on macOS precomposes a name it is given, so the local one is the precomposed
# one). Each remote branch is there, as for a seat paused on it, and its remote-tracking branch is not.
pzm_r32=$'pzm-\xc3\x8432' pzm_l32=$'pzm-\xc3\xa432' pzm_r33=pzm-k33 pzm_l33=$'pzm-\xe2\x84\xaa33' pzm_r34=$'pzm-a\xcc\x8834' pzm_l34=$'pzm-\xc3\xa434'
# pzm_tw_mk <role> <record's branch> <local branch>. The push makes a remote-tracking branch, of either name where git
# precomposes it.
pzm_tw_mk() {
  git -C $T/repo push -q origin "$pzm_c1:refs/heads/$2"
  git -C $T/repo update-ref -d "refs/remotes/origin/$2" 2>/dev/null; git -C $T/repo update-ref -d "refs/remotes/origin/$3" 2>/dev/null
  git -C $T/repo branch "$3" $pzm_c1
  pzm_rec $1 $1 "$2" $pzm_c1
}
pzm_tw_mk rs32 "$pzm_r32" "$pzm_l32"; pzm_tw_mk rs33 "$pzm_r33" "$pzm_l33"; pzm_tw_mk rs34 "$pzm_r34" "$pzm_l34"
# rs37: a record's branch that is not valid UTF-8 has no such form, so it is refused.
pzm_rec rs37 rs37 $'pzm-\xff37' $pzm_c1
# rs36 (#806): origin holds a branch and its case twin (both in its packed-refs, as a case-insensitive volume holds
# only one loose), the record names the twin, and the clone has no local branch or remote-tracking branch of either:
# fetching the twin would make origin/<the other> of it there. The remote's heads are compared before the fetch.
pzm_o=$(git -C $T/repo remote get-url origin)
git -C $T/repo push -q origin "$pzm_c1:refs/heads/pzm-r36" && git -C "$pzm_o" pack-refs --all
git -C $T/repo push -q origin "$pzm_c1:refs/heads/Pzm-r36" && git -C "$pzm_o" pack-refs --all
for b in refs/remotes/origin/Pzm-r36 refs/remotes/origin/pzm-r36; do git -C $T/repo update-ref -d $b 2>/dev/null || true; done
pzm_rec rs36 rs36 Pzm-r36 $pzm_c1
pzmr LC_ALL=C $S -c $T/pzm.yaml up --no-view rs32 rs33 rs34 rs36 rs37
pzm_tw() { # <role> <record's branch> <local branch>: refused, the record kept, the local branch as it was and no other made
  ! pzm_up $1 && [ ! -e "$(pzm_wt $1)" ] && pzm_rf $1 "its branch $2 differs only in letter case, Unicode form or a character HFS+ ignores from the local branch $3" && [ -f $PZMS/resume/$1 ] \
    && [ "$(git -C $T/repo for-each-ref --format='%(objectname)' "refs/heads/$3")" = "$pzm_c1" ] \
    && ! git -C $T/repo for-each-ref --format='%(refname)' refs/heads/ | grep -qxF "refs/heads/$2"
}
[ $rc -ne 0 ] && pzm_tw rs32 "$pzm_r32" "$pzm_l32" \
  && ok "up refuses, under LC_ALL=C, a resume record whose branch differs from a local branch only in a letter's case outside ASCII (#793)" || { bad "up with a non-ASCII case twin under LC_ALL=C"; pzm_show 32; }
pzm_tw rs33 "$pzm_r33" "$pzm_l33" \
  && ok "up refuses, under LC_ALL=C, an ASCII record branch beside a local branch whose non-ASCII letter folds to its own (#793)" || { bad "up with an ASCII record branch and a non-ASCII local twin"; pzm_show 33; }
pzm_tw rs34 "$pzm_r34" "$pzm_l34" \
  && ok "up refuses, under LC_ALL=C, a resume record whose branch differs from a local branch only in Unicode normalization (#793)" || { bad "up with a normalization twin"; pzm_show 34; }
! pzm_up rs37 && [ ! -e "$(pzm_wt rs37)" ] && pzm_rf rs37 'its branch pzm-\xFF37 is not valid UTF-8' && [ -f $PZMS/resume/rs37 ] \
  && ok "up refuses a resume record whose branch is not valid UTF-8, which no twin check can fold (#793)" || { bad "up with a branch that is not valid UTF-8"; pzm_show 37; }
! pzm_up rs36 && [ ! -e "$(pzm_wt rs36)" ] && pzm_rf rs36 "its branch Pzm-r36 differs only in letter case, Unicode form or a character HFS+ ignores from origin's branch pzm-r36" && [ -f $PZMS/resume/rs36 ] \
  && [ -z "$(git -C $T/repo for-each-ref --format='%(refname)' refs/remotes/origin/ | grep -ixF refs/remotes/origin/pzm-r36)" ] \
  && ok "up refuses a resume record whose branch is a case twin of another of the remote's branches, before it fetches (#806)" || { bad "up with a remote case twin"; pzm_show 36; }
# rs35 (#806): the same, with the other branch the base and its remote-tracking branch loose in the clone, as after a
# fetch: on a case-insensitive volume the forced fetch of the twin wrote that file, moving origin/<base> to the twin's
# tip. The clone's main is a local branch (a twin up refuses already), so this team's base is a branch of its own.
git -C $T/repo push -q origin "$pzm_b:refs/heads/pzm-b35" && git -C "$pzm_o" pack-refs --all
git -C $T/repo push -q origin "$pzm_c1:refs/heads/Pzm-b35" && git -C "$pzm_o" pack-refs --all
for b in refs/remotes/origin/Pzm-b35 refs/remotes/origin/pzm-b35; do git -C $T/repo update-ref -d $b 2>/dev/null || true; done
git -C $T/repo update-ref refs/remotes/origin/pzm-b35 $pzm_b
pzm_t35=$(git -C $T/repo for-each-ref --format='%(refname) %(objectname)' refs/remotes/origin/)
pzm_lz35=""; [ -f "$(git -C $T/repo rev-parse --path-format=absolute --git-path refs/remotes/origin/pzm-b35)" ] && pzm_lz35=loose
pzm_yaml origin/pzm-b35 "" "$pzm_roles $pzm_xr"
pzm_rec rs35 rs35 Pzm-b35 $pzm_c1 origin none origin/pzm-b35
pzmr LC_ALL=C $S -c $T/pzm.yaml up --no-view rs35
[ $rc -ne 0 ] && [ -n "$pzm_lz35" ] && ! pzm_up rs35 && [ ! -e "$(pzm_wt rs35)" ] && [ -f $PZMS/resume/rs35 ] \
  && pzm_rf rs35 "its branch Pzm-b35 differs only in letter case, Unicode form or a character HFS+ ignores from the remote-tracking branch origin/pzm-b35" \
  && [ "$(git -C $T/repo for-each-ref --format='%(refname) %(objectname)' refs/remotes/origin/)" = "$pzm_t35" ] \
  && ok "up refuses a resume record whose branch is a case twin of the base on the remote, and origin/<base> is as it was (#806)" \
  || { bad "up with a record naming the base's remote case twin"; echo "origin/pzm-b35: ${pzm_lz35:-not loose}, now $(git -C $T/repo rev-parse -q --verify refs/remotes/origin/pzm-b35)"; pzm_show 35; }
pzm_yaml origin/main "" "$pzm_roles $pzm_xr"
# #823: twins that a volume of another kind can keep as one ref. Names are compared, so these run on any volume.
# rs38: the record's branch holds U+200C, which HFS+ leaves out of a name (APFS keeps it: two refs here), beside a local
# branch without it. rs39: dotless i in the record, i in the local branch, one name to a volume that compares through
# an up-case table. rs41: the clone has a stale remote-tracking branch, origin/Pzm-S41, of a branch origin no longer
# has; the refusal names git fetch --prune. The record's branch of each is on origin, as for a seat paused on it.
pzm_r38=$'pzm-x\xe2\x80\x8c38' pzm_l38=pzm-x38 pzm_r39=$'pzm-\xc4\xb139' pzm_l39=pzm-i39
pzm_tw_mk rs38 "$pzm_r38" "$pzm_l38"; pzm_tw_mk rs39 "$pzm_r39" "$pzm_l39"
git -C $T/repo push -q origin "$pzm_c1:refs/heads/pzm-s41"; git -C $T/repo update-ref -d refs/remotes/origin/pzm-s41 2>/dev/null
git -C $T/repo update-ref refs/remotes/origin/Pzm-S41 $pzm_c1
pzm_rec rs41 rs41 pzm-s41 $pzm_c1
pzmr LC_ALL=C $S -c $T/pzm.yaml up --no-view rs38 rs39 rs41
[ $rc -ne 0 ] && ! pzm_up rs38 && [ ! -e "$(pzm_wt rs38)" ] && [ -f $PZMS/resume/rs38 ] \
  && pzm_rf rs38 'its branch pzm-x\xE2\x80\x8C38 differs only in letter case, Unicode form or a character HFS+ ignores from the local branch pzm-x38' \
  && [ "$(git -C $T/repo for-each-ref --format='%(objectname)' refs/heads/pzm-x38)" = "$pzm_c1" ] && ! git -C $T/repo rev-parse -q --verify "refs/heads/$pzm_r38" >/dev/null \
  && ok "up refuses a resume record whose branch differs from a local branch only by a code point HFS+ ignores (#823)" \
  || { bad "up refuses a resume record whose branch differs from a local branch only by a code point HFS+ ignores (#823)"; pzm_show 38; }
pzm_tw rs39 "$pzm_r39" "$pzm_l39" \
  && ok "up refuses a resume record whose branch has dotless i where a local branch has i (#823)" \
  || { bad "up refuses a resume record whose branch has dotless i where a local branch has i (#823)"; pzm_show 39; }
! pzm_up rs41 && [ ! -e "$(pzm_wt rs41)" ] && [ -f $PZMS/resume/rs41 ] \
  && pzm_rf rs41 "its branch pzm-s41 differs only in letter case, Unicode form or a character HFS+ ignores from the remote-tracking branch origin/Pzm-S41" \
  && pzm_rf rs41 "or, if that one is a stale remote-tracking branch of a branch the remote no longer has, remove it with git -C " \
  && pzm_rf rs41 " fetch --prune origin, or remove the record" \
  && ok "up refuses a record whose branch is a case twin of a stale remote-tracking branch, and names git fetch --prune (#823)" \
  || { bad "up refuses a record whose branch is a case twin of a stale remote-tracking branch, and names git fetch --prune (#823)"; pzm_show 41; }
# rs40 (#823): a twin made in the clone after up compared its refs, before worktree add. A reference-transaction hook,
# when the forced fetch has written origin/pzm-w40, makes a local branch Pzm-W40. up compares the clone's refs again
# after the fetch, and refuses. The hook is in the case's own folder, named by core.hooksPath in the clone for this
# one up and unset after, so the user's own git settings cannot leave it out.
pzm_hk=$T/pzm-hooks40; mkdir -p "$pzm_hk"
printf '#!/bin/sh\n[ "$1" = committed ] || exit 0\nwhile read -r o n r; do [ "$r" = refs/remotes/origin/pzm-w40 ] && git update-ref refs/heads/Pzm-W40 "$n"; done\nexit 0\n' > "$pzm_hk/reference-transaction"
chmod +x "$pzm_hk/reference-transaction"
git -C $T/repo push -q origin "$pzm_c1:refs/heads/pzm-w40"; git -C $T/repo update-ref -d refs/remotes/origin/pzm-w40 2>/dev/null
pzm_rec rs40 rs40 pzm-w40 $pzm_c1
git -C $T/repo config core.hooksPath "$pzm_hk"
pzmr $S -c $T/pzm.yaml up --no-view rs40
git -C $T/repo config --unset core.hooksPath
[ $rc -ne 0 ] && ! pzm_up rs40 && [ ! -e "$(pzm_wt rs40)" ] && [ -f $PZMS/resume/rs40 ] \
  && pzm_rf rs40 "its branch pzm-w40 differs only in letter case, Unicode form or a character HFS+ ignores from the local branch Pzm-W40" \
  && [ "$(git -C $T/repo for-each-ref --format='%(refname)' refs/heads/ | grep -ixF refs/heads/pzm-w40)" = refs/heads/Pzm-W40 ] \
  && ok "up compares the clone's refs again after its fetch, and refuses a twin made in between (#823)" \
  || { bad "up compares the clone's refs again after its fetch, and refuses a twin made in between (#823)"; pzm_show 40; }
rm -f "$pzm_hk/reference-transaction"; rmdir "$pzm_hk"
# This block's refs: each twin first, so that a case-insensitive volume removes no ref of the other's name with it.
for b in "$pzm_l32" "$pzm_l33" "$pzm_l34" "$pzm_l38" "$pzm_l39" Pzm-W40; do git -C $T/repo branch -q -D "$b" 2>/dev/null || true; done
git -C $T/repo update-ref -d refs/remotes/origin/Pzm-S41 2>/dev/null || true
for b in "$pzm_r32" "$pzm_r33" "$pzm_r34" "$pzm_l34" Pzm-r36 Pzm-b35 pzm-r36 pzm-b35 "$pzm_r38" "$pzm_r39" pzm-w40 pzm-s41; do
  git -C $T/repo push -q origin ":refs/heads/$b" 2>/dev/null || true
  git -C $T/repo update-ref -d "refs/remotes/origin/$b" 2>/dev/null || true
done
pzmr $S -c $T/pzm.yaml down --yes
# A base on a remote other than origin: up checks only origin's URL against repo.github, so it resumes no seat on
# a branch then, even from the base's own remote (sec on #774, #779). The clone's second remote has the same branches.
git -C $T/repo fetch -q pzmfork main
pzm_yaml pzmfork/main "" "$pzm_roles $pzm_xr"
pzm_rec rs26 rs26 pzm-sixteen $pzm_c1 pzmfork none pzmfork/main
pzmr $S -c $T/pzm.yaml up --no-view rs26
[ $rc -ne 0 ] && ! pzm_up rs26 && [ ! -e "$(pzm_wt rs26)" ] && pzm_rf rs26 "this team file's base, pzmfork/main, is on the remote pzmfork, not origin" && [ -f $PZMS/resume/rs26 ] \
  && ! git -C $T/repo rev-parse -q --verify refs/heads/pzm-sixteen >/dev/null \
  && ok "up refuses a resume record that names a branch when the base is on a remote other than origin, whose URL up does not check (#779)" \
  || { bad "up with a resume record and a base on another remote"; pzm_show 26; }
# A setup that fails after up made the seat's branch (-b): the worktree and that branch go, the record stays. A
# local branch that was there before (-B) is left as it was (tl on #774, #779).
pzm_yaml origin/main ', bootstrap: "exit 3"' "$pzm_roles $pzm_xr"
pzm_rec rs27 rs27 pzm-new27 $pzm_c1
pzm_rec rs28 rs28 pzm-tt28 $pzm_c1
pzmr $S -c $T/pzm.yaml up --no-view rs27
[ $rc -ne 0 ] && ! pzm_up rs27 && [ ! -e "$(pzm_wt rs27)" ] && echo "$out" | grep -qF "repo.bootstrap failed (exit 3)" && [ -f $PZMS/resume/rs27 ] \
  && ! git -C $T/repo rev-parse -q --verify refs/heads/pzm-new27 >/dev/null && echo "$out" | grep -qF "removed the branch pzm-new27, which up made for rs27" \
  && ok "up deletes the branch it made for a resumed seat whose setup then fails, and keeps the record (#779)" || { bad "up with a failed setup on a branch it made"; pzm_show 27; }
pzmr $S -c $T/pzm.yaml up --no-view rs28
[ $rc -ne 0 ] && ! pzm_up rs28 && [ ! -e "$(pzm_wt rs28)" ] && echo "$out" | grep -qF "repo.bootstrap failed (exit 3)" && [ -f $PZMS/resume/rs28 ] \
  && [ "$(git -C $T/repo rev-parse -q --verify refs/heads/pzm-tt28)" = "$pzm_c1" ] && ! echo "$out" | grep -qF "removed the branch" \
  && [ "$(git -C $T/repo config --get branch.pzm-tt28.merge)" = refs/heads/main ] && [ "$(git -C $T/repo config --get branch.pzm-tt28.remote)" = origin ] \
  && [ "$(git -C $T/repo config --get branch.pzm-tt28.pushRemote)" = pzmfork ] && ! echo "$out" | grep -qF "up unset that" \
  && ok "up leaves a local branch that was there before as it was when a resumed seat's setup fails (#779)" || { bad "up with a failed setup on a branch that was there"; pzm_show 28; }
# A setup that commits on the branch up made, then fails: the branch is no longer at the tip up made it at, so the
# commit is work and stays, and up says so (sec on #783).
pzm_yaml origin/main ', bootstrap: "git -c user.name=pzm -c user.email=pzm@example.invalid commit -q --allow-empty -m pzm-moved; exit 3"' "$pzm_roles $pzm_xr"
pzm_rec rs29 rs29 pzm-new29 $pzm_c1
pzmr $S -c $T/pzm.yaml up --no-view rs29
pzm_t29=$(git -C $T/repo rev-parse -q --verify refs/heads/pzm-new29)
[ $rc -ne 0 ] && ! pzm_up rs29 && [ ! -e "$(pzm_wt rs29)" ] && echo "$out" | grep -qF "repo.bootstrap failed (exit 3)" && [ -f $PZMS/resume/rs29 ] \
  && [ -n "$pzm_t29" ] && [ "$pzm_t29" != "$pzm_c1" ] && [ "$(git -C $T/repo rev-parse "$pzm_t29^")" = "$pzm_c1" ] \
  && echo "$out" | grep -qF "warning: could not remove the branch pzm-new29, which up made for rs29 at ${pzm_c1:0:12}" \
  && ! echo "$out" | grep -qF "removed the branch" \
  && ok "up keeps the branch it made when the failed setup moved it, and warns (#779)" || { bad "up with a failed setup that moved the branch it made"; pzm_show 29; }
pzmr $S -c $T/pzm.yaml down --yes
for r in $pzm_roles $pzm_xr; do [ ! -d "$(pzm_wt $r)" ] || git -C $T/repo worktree remove --force "$(pzm_wt $r)"; done
git -C "$T/repo" worktree remove --force "$T/pzm-co"
for b in pzm-one pzm-ahead pzm-five pzm-six pzm-fourteen pzm-sixteen origin/pzm-one pzm-tt pzm-tt/x pzm-tt3 pzm-tt4 pzm-new27 pzm-tt28 pzm-new29 pzm-twin; do
  git -C $T/repo branch -q -D $b 2>/dev/null || true
done
# The refs a branch under refs/ (or Refs/) would leave (code before #779 made the local one), the remote branches
# whose names could be read as other refs, and the second remote. pzm-nb's remote branch went before rs30.
for b in refs/heads/Refs/heads/pzm-nc refs/remotes/origin/Refs/heads/pzm-nc refs/heads/Pzm-twin refs/remotes/origin/Pzm-twin; do
  git -C $T/repo update-ref -d $b 2>/dev/null || true
done
git -C $T/repo push -q origin :refs/heads/origin/pzm-one :refs/heads/pzm-tt/x :refs/heads/Refs/heads/pzm-nc :refs/heads/Pzm-twin 2>/dev/null
git -C $T/repo remote remove pzmfork

echo "--- pause: a paused team moves to another host and comes up there (#770)"
# The move end to end, as docs/how-it-works.md gives it (Moving a team to another host), between two stand-in
# hosts: $T/hostA and $T/hostB. Each has an install of the launcher with the team file under its teams/ (so the
# state folder is the one the files name, with no TEAM_STATE_DIR), a clone of the origin, a state folder (st), a
# wrapper and a run lock. The team file is the same on both and holds the first host's paths; the second host
# has a host file beside it (#768). A storage volume is a mount point, which no folder under $T is, so both
# hosts' worktrees and temp folders are on the test volume, under a storage root for each host (pvA, pvB).
PVA=$T/hostA; PVB=$T/hostB; PVWA=$VOL/$ROOT/pvA; PVWB=$VOL/$ROOT/pvB
PVR=$(cd $T && pwd -P)
# pv_host <host's folder>: the launcher, a clone of the origin and a wrapper there. The wrapper writes down the
# environment a seat starts in, then runs the run's own wrapper.
pv_host() {
  mkdir -p "$1/fab/teams" "$1/lock" && cp "$SRC/fabrikito" "$1/fab/fabrikito"
  for pvp in lib roles plugin; do ln -s "$SRC/$pvp" "$1/fab/$pvp"; done
  git clone -q "$T/local/origin.git" "$1/repo" 2>/dev/null
  printf '#!/bin/bash\n# wrapper stand-in (pause, #770): what a seat of this host starts with.\nenv > %s/env-$TEAM_ROLE\nexec %s/bin/wrap "$@"\n' "$1" "$T" > "$1/wrap"
  chmod +x "$1/wrap"
}
# pvr <hostA|hostB> <command...>: that host's launcher for the team, with TMUX, TMUX_TMPDIR and TEAM_STATE_DIR
# unset and that host's run lock; sets out and rc.
pvr() { pvh=$T/$1; shift; out=$(env -u TMUX -u TMUX_TMPDIR -u TEAM_STATE_DIR "FABRIKITO_RUN_LOCK=$pvh/lock/lock" TEAM_VIEW=0 "$pvh/fab/fabrikito" -c "$pvh/fab/teams/pv.yaml" "$@" 2>&1 </dev/null); rc=$?; }
pv_up() { tmux -S "$PVR/$1/st/tmux/server" has-session -t "=pv-$2" 2>/dev/null; }
pv_host "$PVA"
cat > "$PVA/fab/teams/pv.yaml" <<Y
team: pv
repo: { path: $PVA/repo, github: local/origin.git, base: origin/main }
project: { name: B, url: "https://github.com/users/x/projects/9" }
storage: { volume: $VOL, root: $ROOT/pvA }
state: $PVA/st
sessions: { prefix: pv, tmux_server: own, claude: { wrapper: $PVA/wrap } }
roles:
  va: { title: VA, workdir: { type: worktree }, prompt_text: "va", tmpdir: "$PVWA/tmp/pv/va" }
  vb: { title: VB, workdir: { type: worktree }, prompt_text: "vb", tmpdir: "$PVWA/tmp/pv/vb" }
Y
pvr hostA up --no-view
pv_up hostA va && pv_up hostA vb && [ -d "$PVWA/team-va" ] && [ -d "$PVWA/team-vb" ] || { bad "the team to move did not start on its first host (rc=$rc)"; pz_show; }
# Each seat's note names paths of the first host, as a real note does; each seat's work is on a branch it pushed.
mkdir -p "$PVA/st/notes"
for r in va vb; do printf 'Status: working: https://example.invalid/%s\nworktree %s, temp files %s\n' $r "$PVWA/team-$r" "$PVWA/tmp/pv/$r" > "$PVA/st/notes/$r.md"; done
pv_br() { git -C "$PVWA/team-$1" switch -q --no-track -c $2 && git -C "$PVWA/team-$1" commit -q --allow-empty -m "$2" && git -C "$PVWA/team-$1" push -q origin $2:$2 2>/dev/null; }
pv_br va pv-one; pv_br vb pv-two
pv_h1=$(git -C "$PVWA/team-va" rev-parse HEAD); pv_h2=$(git -C "$PVWA/team-vb" rev-parse HEAD)
# What the docs say to leave behind: the first host's copy of claude (bin/, made by up) and say's records of its seats.
mkdir -p "$PVA/st/say"; : > "$PVA/st/say/box-va"; : > "$PVA/st/say/paste-vb"
pvr hostA pause --yes
[ $rc = 0 ] && ! pv_up hostA va && ! pv_up hostA vb && [ -d "$PVA/st/bin" ] \
  && grep -qxF "branch: pv-one" "$PVA/st/resume/va" && grep -qxF "head: $pv_h1" "$PVA/st/resume/va" \
  && grep -qxF "branch: pv-two" "$PVA/st/resume/vb" && grep -qxF "head: $pv_h2" "$PVA/st/resume/vb" \
  && ok "pause on the first host stops the team and leaves a resume record for each seat's pushed branch (#770)" || { bad "pause of the team to move"; pz_show; }
# The move. The state folder is carried without bin/, say/box-* and say/paste-*. The host-only files that need
# not move (watch/, tmux/, team-file, setup/) are carried on purpose: up must not be stopped by them (#714).
# cp names a socket it meets and whether it copies one differs by platform, so its messages are dropped and the
# socket of the first host's server, which tmux leaves behind, is made by hand where cp did not carry it.
mkdir -p "$PVB"; mkdir -m 700 "$PVB/st" "$PVB/st/say"
for pvf in $(ls -A "$PVA/st"); do
  case $pvf in bin|say) ;; *) cp -Rp "$PVA/st/$pvf" "$PVB/st/" 2>/dev/null ;; esac
done
for pvf in $(ls -A "$PVA/st/say"); do
  case $pvf in box-*|paste-*) ;; *) cp -Rp "$PVA/st/say/$pvf" "$PVB/st/say/" 2>/dev/null ;; esac
done
[ -S "$PVB/st/tmux/server" ] || ruby -rsocket -e 'UNIXServer.new(ARGV[0]).close' "$PVB/st/tmux/server"
# Both stand-in hosts are this machine, so the carried records hold this host's id. They get another host's, as
# after a real move (written in place, which keeps each file's mode).
for pvf in "$PVB/st/watch/server" "$PVB/st/watch/down" "$PVB/st/watch/stops"/* "$PVB/st/resume/va" "$PVB/st/resume/vb"; do
  [ -f "$pvf" ] || continue
  pvx=$(sed 's/^host: .*/host: 0000other0000/' "$pvf") && printf '%s\n' "$pvx" > "$pvf"
done
# The second host: its own install, clone and wrapper, the same team file, and a host file with this host's
# paths for everything the team file names on the first.
pv_host "$PVB"
cp "$PVA/fab/teams/pv.yaml" "$PVB/fab/teams/pv.yaml"
cat > "$PVB/fab/teams/pv.host.yaml" <<Y
repo: { path: $PVB/repo }
storage: { volume: $VOL, root: $ROOT/pvB }
state: $PVB/st
sessions: { claude: { wrapper: $PVB/wrap } }
roles:
  va: { tmpdir: "$PVWB/tmp/pv/va" }
  vb: { tmpdir: "$PVWB/tmp/pv/vb" }
Y
# pv_old: every spelling of a path of the first host, one to a line (grep -F takes each line as a text to find):
# its folder as given and as it really is, its storage root likewise, and each as hex digits, the form
# TEAM_STATE_HEX and TEAM_CONFIG_HEX hold a path in.
pv_hex() { printf '%s' "$1" | od -An -v -tx1 | tr -dc '0123456789abcdef'; }
pv_old=$(for pvf in "$PVA" "$PVR/hostA" "$PVWA" "$(cd "$PVWA" && pwd -P)"; do printf '%s\n' "$pvf"; pv_hex "$pvf"; echo; done)
# pv_gen: the files up generates on the second host that name a path of the first.
pv_gen() { grep -r -l -F -- "$pv_old" "$PVB/st/launch" "$PVB/st/settings" "$PVB/st/prompts" 2>/dev/null; }
# Before up: the carried folder is what the move leaves, and its generated files do name the first host, so
# finding none after up says up wrote them again.
[ ! -e "$PVB/st/bin" ] && [ -z "$(ls -A "$PVB/st/say")" ] && cmp -s "$PVA/st/notes/va.md" "$PVB/st/notes/va.md" && [ -f "$PVB/st/resume/va" ] && [ -f "$PVB/st/resume/vb" ] \
  && [ -S "$PVB/st/tmux/server" ] && [ -f "$PVB/st/watch/server" ] && [ -f "$PVB/st/watch/down" ] && [ "$(cat "$PVB/st/team-file")" = "$PVA/fab/teams/pv.yaml" ] && [ -n "$(pv_gen)" ] \
  || { bad "the state folder carried to the second host is not what the move case needs"; ls -A "$PVB/st" "$PVB/st/say" "$PVB/st/tmux"; }
pvr hostB check
pv_l() { echo "$out" | grep -qxF -- "$1"; }
[ $rc = 0 ] && pv_l "host file : $PVR/hostB/fab/teams/pv.host.yaml" && pv_l "  repo.path: $PVB/repo" && pv_l "  storage.volume: $VOL" && pv_l "  storage.root: $ROOT/pvB" \
  && pv_l "  state: $PVB/st" && pv_l "  sessions.claude.wrapper: $PVB/wrap" && pv_l "  roles.va.tmpdir: $PVWB/tmp/pv/va" && pv_l "  roles.vb.tmpdir: $PVWB/tmp/pv/vb" \
  && pv_l "state     : $PVB/st (state: in the host file)" \
  && ok "check on the second host reads the host file beside the carried team file and names each path it sets (#770)" || { bad "check on the second host of the move"; pz_show; }
pvr hostB up --no-view; pv_ur=$rc
# pv_wt <role> <branch> <head>: the seat's worktree on the second host is on that branch at that head, with no upstream.
pv_wt() { [ "$(git -C "$PVWB/team-$1" symbolic-ref -q --short HEAD)" = "$2" ] && [ "$(git -C "$PVWB/team-$1" rev-parse HEAD)" = "$3" ] \
  && ! git -C "$PVWB/team-$1" rev-parse -q --verify "$2@{upstream}" >/dev/null 2>&1; }
[ $pv_ur = 0 ] && pv_up hostB va && pv_up hostB vb && pv_wt va pv-one $pv_h1 && pv_wt vb pv-two $pv_h2 \
  && pv_l "  created worktree $PVWB/team-va on branch 'pv-one' at ${pv_h1:0:12}, from its resume record (origin/pv-one)" \
  && pv_l "  created worktree $PVWB/team-vb on branch 'pv-two' at ${pv_h2:0:12}, from its resume record (origin/pv-two)" \
  && [ ! -e "$PVB/st/resume/va" ] && [ ! -e "$PVB/st/resume/vb" ] && ! echo "$out" | grep -q '^skip \|REFUSE' \
  && ok "up on the second host starts each seat of the moved team in a worktree on its branch at its pushed head, from the carried records (#770)" || { bad "up on the second host of the move"; pz_show; }
cmp -s "$PVA/st/notes/va.md" "$PVB/st/notes/va.md" && cmp -s "$PVA/st/notes/vb.md" "$PVB/st/notes/vb.md" && grep -qF "worktree $PVWA/team-va," "$PVB/st/notes/va.md" \
  && ok "each seat's note is in the moved state folder as it was written, the first host's paths in it included (#770)" || { bad "the notes of the moved team"; ls -l "$PVB/st/notes"; }
# pv_cd <role> <folder>: the seat's launch script on the second host changes into that folder, as a whole line
# (since #964 the line stops the script when the change fails, and names the seat and the folder).
pv_cd() { grep -qxF "$(printf 'cd -- %s 2>/dev/null || { printf "%%s\\n" %q >&2; exit 1; }' "$2" "error: $1: cannot change into the seat's working folder $2, so this script stops and the seat's program is not started")" "$PVB/st/launch/$1.sh"; }
[ -z "$(pv_gen)" ] && pv_cd va "$PVWB/team-va" && grep -qxF "export TMPDIR=$PVWB/tmp/pv/va" "$PVB/st/launch/va.sh" && grep -qxF "wrapper=$PVB/wrap" "$PVB/st/launch/va.sh" \
  && pv_cd vb "$PVWB/team-vb" && grep -qxF "export TMPDIR=$PVWB/tmp/pv/vb" "$PVB/st/launch/vb.sh" \
  && grep -qF "Edit(/$PVB/st/notes/va.md)" "$PVB/st/settings/va.json" && [ -s "$PVB/st/prompts/va.md" ] && [ -s "$PVB/st/prompts/vb.md" ] \
  && ok "no file under launch, settings and prompts of the moved state folder names a path of the first host after up (#770)" || { bad "the generated files of the moved team name the first host"; pv_gen | head -6; }
# A seat's wrapper writes its environment down when the seat starts, which up does not wait for.
pv_n=0; while [ $pv_n -lt 50 ] && ! { [ -s "$PVB/env-va" ] && [ -s "$PVB/env-vb" ]; }; do sleep 0.2; pv_n=$((pv_n+1)); done
pv_se() { tmux -S "$PVR/hostB/st/tmux/server" show-environment -t "=pv-$1:" 2>/dev/null; }
pv_eo=$(grep -F -- "$pv_old" "$PVB/env-va" "$PVB/env-vb" 2>&1; pv_se va | grep -F -- "$pv_old"; pv_se vb | grep -F -- "$pv_old")
[ -z "$pv_eo" ] && grep -qxF "TMPDIR=$PVWB/tmp/pv/va" "$PVB/env-va" && grep -qxF "TMPDIR=$PVWB/tmp/pv/vb" "$PVB/env-vb" && grep -qxF "TEAM_CONFIG=$PVB/fab/teams/pv.yaml" "$PVB/env-va" \
  && grep -qxF "TEAM_STATE_REAL=$PVR/hostB/st" "$PVB/env-va" && pv_se va | grep -qxF "TEAM_LAUNCH=$PVB/st/launch/va.sh" && pv_se vb | grep -qxF "TEAM_LAUNCH=$PVB/st/launch/vb.sh" \
  && ok "a seat of the moved team starts with no path of the first host in its environment, and its session's holds none (#770)" || { bad "the environment of the moved team's seats"; echo "$pv_eo" | cut -c1-200 | head -6; }
pvr hostB status
[ $pv_ur = 0 ] && [ $rc = 0 ] && echo "$out" | grep -qE "^va +VA +pv-va +up " && echo "$out" | grep -qE "^vb +VB +pv-vb +up " && ! echo "$out" | grep -q 'NOTICE\|ATTENTION' \
  && [ "$(cat "$PVB/st/team-file")" = "$PVB/fab/teams/pv.yaml" ] && grep -qxF "socket: $PVR/hostB/st/tmux/server" "$PVB/st/watch/server" && ! grep -qF "0000other0000" "$PVB/st/watch/server" \
  && [ ! -e "$PVB/st/watch/down" ] && ls "$PVB/st/bin"/*/claude >/dev/null 2>&1 \
  && ok "the first host's own files in the moved folder (team-file, watch, tmux) do not stop up, which writes them for the second host, and status flags nothing (#770)" || { bad "the host-only files of the moved state folder"; pz_show; cat "$PVB/st/team-file" "$PVB/st/watch/server"; }
pvr hostB down --yes
[ $rc = 0 ] || { bad "the moved team did not stop on its second host"; pz_show; }
for r in va vb; do
  [ ! -d "$PVWA/team-$r" ] || git -C "$PVA/repo" worktree remove --force "$PVWA/team-$r"
  [ ! -d "$PVWB/team-$r" ] || git -C "$PVB/repo" worktree remove --force "$PVWB/team-$r"
done
git -C "$PVB/repo" push -q origin :refs/heads/pv-one :refs/heads/pv-two 2>/dev/null
rm -rf "$PVWA/tmp" "$PVWB/tmp"; rmdir "$PVWA" "$PVWB"
e2e_end=pause
