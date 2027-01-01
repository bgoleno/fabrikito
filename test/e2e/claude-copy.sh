# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# The seats' claude copy: replaced, failed, mid-reinstall, a link. Uses the running em. Also the
# files up writes in the state folder, never written through a link.
echo "--- the seats' claude copy: replaced, failed, mid-reinstall"
# Printed only when one of the two cases below fails (#680): the steps seat_exe in fabrikito takes for em,
# each with what it gave, so a failure can be classified (an empty ps or lsof, which seat_exe shows as "-"
# or "?", or a wrong result). Read again after the failure, so it shows the state then, not at the check.
cc_seat() {
  local tty rc pid exe
  tty=$(tmux display-message -p -t '=tt-em:' '#{pane_tty}' 2>&1); rc=$?
  echo "seat_exe's steps for em, read again now: pane tty (rc=$rc): $tty"
  echo "processes on that tty (ps -t, pid and command):"; ps -t "${tty#/dev/}" -o pid=,comm= 2>&1
  pid=$(ps -t "${tty#/dev/}" -o pid=,comm= 2>/dev/null | awk '$2 ~ /(^|\/)claude(\.exe)?$/ { print $1; exit }')
  exe=$(exe_of_pid "${pid:-}" 2>&1); rc=$?
  echo "the claude process: '${pid:-}'; exe_of_pid (rc=$rc): '$exe' (REPLACED, a path, or empty when it gives nothing)"
  echo "the copy at $CP: device and inode $(fs_dev_ino "$CP" 2>&1)"
}
# Built under the name claude, so the new copy still matches the shared file (see settings.sh, #208).
mkdir -p $T/cc && cc -o $T/cc/claude $T/c.c && mv $T/cc/claude $CP
$S -c $T/team.yaml status | grep -E "^em " | grep -q REPLACED && ok "status: a seat whose claude file was replaced under it shows REPLACED" || { bad "status REPLACED"; $S -c $T/team.yaml status; cc_seat; }
cc_t=$SECONDS; cc_up=$(TEAM_VIEW=0 $S -c $T/team.yaml up --no-view em 2>&1); cc_rc=$?; cc_t=$((SECONDS - cc_t))
printf '%s\n' "$cc_up" | grep -q "ATTENTION em .*replaced" && ok "up: ATTENTION for a running seat whose claude was replaced" \
  || { bad "up: ATTENTION for a replaced claude"; echo "up printed (rc=$cc_rc, in about $cc_t s):"; printf '%s\n' "$cc_up"; echo "status after it:"; $S -c $T/team.yaml status; cc_seat; }
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: tc, claude: { wrapper: %s/bin/wrap } }\nroles:\n  x: { title: X, workdir: { type: project, path: %s/proj }, prompt_text: "x" }\n' $T $VOL $ROOT $T $T > $T/tc.yaml
# Each state folder below that a case fills before up stands for this team's own, so it gets the record up
# writes, naming tc.yaml: up refuses a TEAM_STATE_DIR that holds anything and has no record (#694). The up under
# test is unchanged.
cc_rec() { rm -f "$1/team-file"; printf '%s\n' "$T/tc.yaml" > "$1/team-file"; chmod 600 "$1/team-file"; }
mkdir -p $T/state2/bin && chmod a-w $T/state2/bin; cc_rec $T/state2
fc=$(TEAM_STATE_DIR=$T/state2 TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?; chmod u+w $T/state2/bin
[ $rc -ne 0 ] && echo "$fc" | grep -q "could not copy" && ! tmux has-session -t '=tc-x' 2>/dev/null && ok "a claude copy that cannot be written stops the start; nothing falls back to the shared install" || { bad "failed copy (rc=$rc)"; echo "$fc" | tail -3; }
mkdir -p $T/brk && ln -s $T/gone/claude.exe $T/brk/claude && ln -s "$(command -v tmux)" $T/brk/tmux
fc=$(PATH=$T/brk:/usr/bin:/bin TEAM_STATE_DIR=$T/state2 TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc -ne 0 ] && echo "$fc" | grep -q "retry up" && ! tmux has-session -t '=tc-x' 2>/dev/null && ok "a shared claude caught mid-reinstall (a dangling link) stops the start with 'retry up'" || { bad "mid-reinstall (rc=$rc)"; echo "$fc" | tail -3; }
# Two ups at once: the second must not replace a copy the first one's seat may already run. A file
# put at the copy's path before the move (not executable, so up does not take it as finished) stays.
mkdir -p $T/state4/bin/$CK && printf 'x' > $T/state4/bin/$CK/claude && ino=$(fs_dev_ino $T/state4/bin/$CK/claude); cc_rec $T/state4
fc=$(TEAM_STATE_DIR=$T/state4 TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc -ne 0 ] && [ -n "$ino" ] && [ "$(fs_dev_ino $T/state4/bin/$CK/claude)" = "$ino" ] && [ -z "$(ls -A $T/state4/bin/$CK | grep partial)" ] && ! tmux has-session -t '=tc-x' 2>/dev/null && ok "an existing file at the copy's path is never replaced (no partial left, and the start is refused while it is not runnable)" || { bad "copy race (rc=$rc)"; echo "$fc" | tail -2; ls -la $T/state4/bin/$CK; }
# cc_wait <state function>: run its status until seat x's row shows its claude copy (or REPLACED), at most 60 s
# (#963). Sets cc_o to the last status. A seat seen at the first status costs one status, as the 50 tries it
# replaces did. On a timeout, sets cc_to to the reason, which the three cases below add to their FAIL names, and
# cc_diag to what tells a slow start from a launch that never ran: the processes on seat x's pane tty, with their
# process groups (tpgid is the tty's foreground group), and the pane itself. Both are empty otherwise.
cc_wait() {
  local end=$((SECONDS + 60)) tty
  cc_o=; cc_to=; cc_diag=
  while :; do
    cc_o=$("$1" status 2>&1)
    printf '%s\n' "$cc_o" | grep -E '^x ' | grep -qE "/bin/claude-|REPLACED" && return 0
    [ $SECONDS -ge $end ] && break
    sleep 0.2
  done
  cc_to=": timed out waiting for the seat's claude (60 s)"
  tty=$(tmux display-message -p -t '=tc-x:' '#{pane_tty}' 2>&1)
  cc_diag=$({ echo "timed out waiting for the seat's claude: no claude copy in seat x's status row 60 s after up"
    echo "processes on seat x's pane tty $tty (pid ppid pgid tpgid stat command):"
    ps -t "${tty#/dev/}" -o pid=,ppid=,pgid=,tpgid=,stat=,comm= 2>&1
    echo "seat x's pane:"; tmux capture-pane -p -t '=tc-x:' 2>&1 | grep . | tail -8; } | LC_ALL=C cat -v)
  return 1
}
echo "--- a running seat whose state folder path the process lister prints escaped is not REPLACED (#497)"
# lsof prints #442's characters (which Ruby's File.expand_path dropped on macOS) as \xHH bytes: the copy's
# path read back from it must be the one on disk, or status shows REPLACED and up asks for a restart. The
# state folder sits alone in its own parent, so no other area counts it as a team beside its own. status shows the path
# escaped (#561), so the case looks for the copy's folder name, which the escape leaves as it is.
e7=$T/st497/$(printf 'st\342\200\214\342\200\215\342\200\216\342\200\217\342\200\252\342\200\253\342\200\254\342\200\255\342\200\256\342\201\252\342\201\253\342\201\254\342\201\255\342\201\256\342\201\257\357\273\277')
mkdir -p "$e7"; e7r=$(cd "$e7" && pwd -P)
e7s() { TEAM_STATE_DIR="$e7" TEAM_VIEW=0 $S -c $T/tc.yaml "$@"; }
e7s up --no-view >/dev/null 2>&1
cc_wait e7s; e7o=$cc_o
echo "$e7o" | grep -E '^x ' | grep -qF "/bin/claude-" && ! echo "$e7o" | grep -E '^x ' | grep -qF REPLACED \
  && ok "status: a running seat whose state folder path is printed escaped shows its claude copy, not REPLACED" || { bad "status with an escaped state folder path$cc_to"; echo "$e7o" | LC_ALL=C cat -v | tail -3; [ -z "$cc_diag" ] || printf '%s\n' "$cc_diag"; }
e7o=$(e7s up --no-view 2>&1)
echo "$e7o" | grep -qF "skip   x:" && ! echo "$e7o" | grep -qF ATTENTION \
  && ok "a second up with that state folder: no restart notice" || { bad "a second up with an escaped state folder path$cc_to"; echo "$e7o" | LC_ALL=C cat -v | tail -3; }
e7s down --yes >/dev/null 2>&1
rm -rf "$T/st497"
echo "--- under LC_ALL=C, a running seat whose state folder path holds U+00E9 is not REPLACED (#365, guard for #497)"
# Outside a UTF-8 locale lsof prints U+00E9 (e acute), which it shows as it is under one, as \xc3\xa9: the case
# above holds characters lsof escapes in any locale, this one a character it escapes only in the C locale, as
# cron, launchd and env -i give. status and the second up run under LC_ALL=C. The state folder sits alone in its
# own parent, as #497's does. status shows U+00E9 as it is (log_field escapes no printable character), so the EXE
# column is the copy's whole path. On Linux exe_of_pid reads /proc, not lsof, so there the case holds without
# the escape.
e365=$T/st365/$(printf 'st\303\251'); mkdir -p "$e365"; e365r=$(cd "$e365" && pwd -P)
e365s() { LC_ALL=C TEAM_STATE_DIR="$e365" TEAM_VIEW=0 $S -c $T/tc.yaml "$@"; }
e365s up --no-view >/dev/null 2>&1
cc_wait e365s; e365o=$cc_o
e365u=$(e365s up --no-view 2>&1)
echo "$e365o" | grep -E '^x ' | LC_ALL=C grep -qF "$e365r/bin/$CK/claude" && ! echo "$e365o" | grep -E '^x ' | grep -qF REPLACED \
  && echo "$e365u" | grep -qF "skip   x:" && ! echo "$e365u" | grep -qF ATTENTION \
  && ok "under LC_ALL=C, status shows a running seat's claude copy under a state folder holding U+00E9, not REPLACED, and a second up skips it with no restart notice" \
  || { bad "under LC_ALL=C, status shows a running seat's claude copy under a state folder holding U+00E9, not REPLACED, and a second up skips it with no restart notice$cc_to"; echo "status:"; echo "$e365o" | LC_ALL=C cat -v | tail -3; echo "second up:"; echo "$e365u" | LC_ALL=C cat -v | tail -3; [ -z "$cc_diag" ] || printf '%s\n' "$cc_diag"; }
e365s down --yes >/dev/null 2>&1
rm -rf "$T/st365"
echo "--- check, status and up show a path that holds a tab or U+202E escaped (#561)"
# A tab and U+202E in the state folder and in a seat's folder would act on the terminal that reads the output. They
# are shown as log_field escapes them (\t, \xE2\x80\xAE), for display only: the seat still runs from those folders.
# The state folder sits alone in its own parent, as #497's does. Its name holds U+202E alone (e8sn): a tab, as every
# control character, is refused in a state folder's path since #744 (test/e2e/settings.sh has those cases), so only
# the seat's folder and the other values below still hold one.
e8n=$(printf 'st\tx\342\200\256y'); e8sn=$(printf 'st\342\200\256y'); e8=$T/st561/$e8sn; e8w=$T/wd561/$e8n
e8esc='st\tx\xE2\x80\xAEy'; e8sesc='st\xE2\x80\xAEy'
mkdir -p "$e8" "$e8w"
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: tc, claude: { wrapper: %s/bin/wrap } }\nroles:\n  x: { title: X, workdir: { type: project, path: "%s" }, prompt_text: "x" }\n' $T $VOL $ROOT $T "$e8w" > $T/t561.yaml
e8s() { TEAM_STATE_DIR="$e8" TEAM_VIEW=0 $S -c $T/t561.yaml "$@"; }
# e8raw <text>: whether it holds the raw tab or U+202E of the folder name.
e8raw() { printf '%s' "$1" | LC_ALL=C grep -qF -e "$(printf 'st\t')" -e "$(printf '\342\200\256')"; }
e8o=$(e8s check 2>&1); e8rc=$?
[ $e8rc = 0 ] && printf '%s\n' "$e8o" | grep -qF "state     : $T/st561/$e8sesc (TEAM_STATE_DIR in the environment)" && ! e8raw "$e8o" \
  && ok "check: a state folder holding U+202E and a seat folder holding a tab and U+202E are shown escaped, on the state line and everywhere else" || { bad "check: a state folder holding U+202E and a seat folder holding a tab and U+202E are shown escaped, on the state line and everywhere else (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C grep -F -e st561 -e wd561 | LC_ALL=C cat -v; }
# A running seat: its folder holds the tab and U+202E, and its state folder U+202E alone, beside the other one's parent.
e8u=$T/su561/$(printf 'su\342\200\256y'); e8uesc='su\xE2\x80\xAEy'; mkdir -p "$e8u"; e8ur=$(cd "$T/su561" && pwd -P)/$e8uesc
# status shows the copy by its real path (e8ur, escaped), as #497's case reads it.
e8us() { TEAM_STATE_DIR="$e8u" TEAM_VIEW=0 $S -c $T/t561.yaml "$@"; }
e8o=$(e8us up --no-view 2>&1)
printf '%s\n' "$e8o" | grep -qF "state     : $T/su561/$e8uesc (" && printf '%s\n' "$e8o" | grep -qF "copied claude " && printf '%s\n' "$e8o" | grep -qF -e "-> tmux session tc-x ($T/wd561/$e8esc)" && ! e8raw "$e8o" \
  && ok "up: the state, copy and start lines show a state folder and a seat folder holding a tab or U+202E escaped" || { bad "up: the state, copy and start lines show a state folder and a seat folder holding a tab or U+202E escaped"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -4; }
cc_wait e8us; e8o=$cc_o
printf '%s\n' "$e8o" | grep -E '^x ' | grep -qF "$T/wd561/$e8esc  $e8ur/bin/claude-" && ! e8raw "$e8o" \
  && ok "status: the WORKDIR and EXE columns of a seat whose folders hold a tab or U+202E are shown escaped" || { bad "status: the WORKDIR and EXE columns of a seat whose folders hold a tab or U+202E are shown escaped$cc_to"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -3; [ -z "$cc_diag" ] || printf '%s\n' "$cc_diag"; }
e8o=$(e8us up --no-view 2>&1)
printf '%s\n' "$e8o" | grep -qF "skip   x:" && ! printf '%s\n' "$e8o" | grep -qF ATTENTION && ! e8raw "$e8o" \
  && ok "up: a second up skips that seat with no restart notice (the escaped copy path is not REPLACED)" || { bad "up: a second up skips that seat with no restart notice (the escaped copy path is not REPLACED)$cc_to"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -3; }
# status's NOTICE for another team's session ends with the handover, a command to paste, whose values come from
# printf %q. In a UTF-8 locale bash 3.2's %q leaves bytes from 0xA0 up as they are, so U+FEFF (EF BB BF) came out
# raw (sec on #634). The values are quoted in the C locale now: ASCII only, and they read back as the path.
e8f=$T/sf561/$(printf 'sf\357\273\277y'); mkdir -p "$e8f"; e8fr=$(cd "$e8f" && pwd -P)
e8o=$(TEAM_STATE_DIR="$e8f" TEAM_VIEW=0 $S -c $T/t561.yaml status 2>&1)
# The handover has a second command after that value, for the hex copy (#505). The value is cut off before it: the
# eval below reads a value back, and with the second command left on, it would run it and give this team's seat
# to the folder of this case.
e8h=$(printf '%s\n' "$e8o" | LC_ALL=C sed -n '/^NOTICE x: .* TEAM_STATE_REAL /{s///;s/; tmux -S .*//;p;}'); e8v=; [ -z "$e8h" ] || eval "e8v=$e8h" 2>/dev/null
[ -n "$e8h" ] && [ "$e8v" = "$e8fr" ] && ! printf '%s' "$e8o" | LC_ALL=C grep -qF "$(printf '\357\273\277')" && ! e8raw "$e8o" \
  && ok "status: the NOTICE's handover for a state folder holding U+FEFF is ASCII only and reads back as the folder" || { bad "status: the NOTICE's handover for a state folder holding U+FEFF is ASCII only and reads back as the folder"; printf '%s\n' "$e8o" | LC_ALL=C grep -F NOTICE | LC_ALL=C cat -v | cut -c1-200; printf '%s\n' "$e8h" | LC_ALL=C cat -v; }
e8us down --yes >/dev/null 2>&1
# up's lines for a worktree seat name its folder too: storage.root holds the tab and U+202E, so the worktree's path
# does. First the line for a new worktree and the start line.
e8wt=$VOL/$ROOT/$e8n/team-w; e8wesc=$VOL/$ROOT/$e8esc/team-w; mkdir -p "$T/sw561/s"
e8wy() { printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git, bootstrap: "true" }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: "%s" }\nsessions: { tmux_server: default, prefix: tc, claude: { wrapper: %s/bin/wrap } }\nroles:\n  w: { title: W, workdir: { type: worktree }, prompt_text: "w" }\n' $T $VOL "$ROOT/$1" $T > $T/t561w.yaml; }
e8wy "$e8n"
e8ws() { TEAM_STATE_DIR="$T/sw561/s" TEAM_VIEW=0 $S -c $T/t561w.yaml "$@"; }
e8o=$(e8ws up --no-view 2>&1); e8rc=$?
[ $e8rc = 0 ] && printf '%s\n' "$e8o" | grep -qF "  created worktree $e8wesc" && printf '%s\n' "$e8o" | grep -qF -e "-> tmux session tc-w ($e8wesc)" && ! e8raw "$e8o" \
  && ok "up: the line for a new worktree and its seat's start line show a worktree folder holding a tab and U+202E escaped" || { bad "up: the line for a new worktree and its seat's start line show a worktree folder holding a tab and U+202E escaped (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -4; }
e8ws down --yes >/dev/null 2>&1; git -C $T/repo worktree remove --force "$e8wt" 2>/dev/null; rmdir "$VOL/$ROOT/$e8n" 2>/dev/null
# Then the two lines for a worktree that is not marked set up: a clean one, set up again, and one with a new file,
# left as it is, with the bootstrap to run by hand, whose folder is quoted to paste (ASCII only, and it reads back
# as the folder). up refuses an existing worktree whose path holds a control character (it cannot match that path
# in what lsof prints), so this worktree's path holds U+202E alone.
e8wn=$(printf 'wr\342\200\256y'); e8wt=$VOL/$ROOT/$e8wn/team-w; e8wesc=$VOL/$ROOT/'wr\xE2\x80\xAEy'/team-w
e8wy "$e8wn"; e8ws up --no-view >/dev/null 2>&1
e8ws down --yes >/dev/null 2>&1; rm -f "$T/sw561/s/setup/w"
e8o=$(e8ws up --no-view 2>&1); e8rc=$?
[ $e8rc = 0 ] && printf '%s\n' "$e8o" | grep -qF "  w: $e8wesc is not marked set up (a start was stopped" && ! e8raw "$e8o" \
  && ok "up: the line for a clean worktree that is not marked set up shows its folder holding U+202E escaped" || { bad "up: the line for a clean worktree that is not marked set up shows its folder holding U+202E escaped (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -4; }
e8ws down --yes >/dev/null 2>&1; rm -f "$T/sw561/s/setup/w"; : > "$e8wt/new561"
e8o=$(e8ws up --no-view 2>&1); e8rc=$?
e8h=$(printf '%s\n' "$e8o" | LC_ALL=C sed -n 's/.*run the bootstrap by hand: cd \(.*\) && env \$(env .*/\1/p'); e8v=; [ -z "$e8h" ] || eval "e8v=$e8h" 2>/dev/null
[ $e8rc = 0 ] && printf '%s\n' "$e8o" | grep -qF "  w: $e8wesc is not marked set up, and it has changed or new files, so" && ! e8raw "$e8o" \
  && [ -n "$e8h" ] && [ "$e8v" = "$e8wt" ] && ! printf '%s' "$e8h" | LC_ALL=C grep -q '[^ -~]' \
  && ok "up: the line for a changed worktree that is not marked set up shows its folder escaped, and the folder in the bootstrap to run by hand is ASCII only and reads back" || { bad "up: the line for a changed worktree that is not marked set up shows its folder escaped, and the folder in the bootstrap to run by hand is ASCII only and reads back (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C grep -F "not marked set up" | LC_ALL=C cat -v | cut -c1-400; printf '%s\n' "$e8h" | LC_ALL=C cat -v; }
e8ws down --yes >/dev/null 2>&1; git -C $T/repo worktree remove --force "$e8wt" 2>/dev/null; rmdir "$VOL/$ROOT/$e8wn" 2>/dev/null
# check's config errors print the team file's values escaped too (tl on #617): repo.path, a folder that is not there.
printf 'team: tc\nrepo: { path: "%s/nope", github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: tc }\nroles:\n  x: { title: X, workdir: { type: project, path: %s/proj }, prompt_text: "x" }\n' "$e8w" $VOL $ROOT $T > $T/t561e.yaml
e8o=$(TEAM_STATE_DIR="$e8" $S -c $T/t561e.yaml check 2>&1); e8rc=$?
[ $e8rc != 0 ] && printf '%s\n' "$e8o" | grep -qF "team config error: repo.path is not a directory: $T/wd561/$e8esc/nope" && ! e8raw "$e8o" \
  && ok "check: a config error shows a team-file value holding a tab and U+202E escaped" || { bad "check: a config error shows a team-file value holding a tab and U+202E escaped (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -3; }
# Another: a role's tmpdir outside storage.volume, named in the error.
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: tc }\nroles:\n  x: { title: X, workdir: { type: project, path: "%s" }, tmpdir: "%s", prompt_text: "x" }\n' $T $VOL $ROOT "$e8w" "/$e8n" > $T/t561t.yaml
e8o=$(TEAM_STATE_DIR="$e8" $S -c $T/t561t.yaml check 2>&1); e8rc=$?
[ $e8rc != 0 ] && printf '%s\n' "$e8o" | grep -qF "team config error: roles.x.tmpdir (/$e8esc) must be a folder inside storage.volume" && ! e8raw "$e8o" \
  && ok "check: a config error naming a role's folder holding a tab and U+202E shows it escaped" || { bad "check: a config error naming a role's folder holding a tab and U+202E shows it escaped (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -3; }
# The warnings name those folders escaped too (sec on #634). status, which goes on when a project seat's folder is
# missing, warns about it.
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: tc }\nroles:\n  x: { title: X, workdir: { type: project, path: "%s/gone" }, prompt_text: "x" }\n' $T $VOL $ROOT "$e8w" > $T/t561m.yaml
e8o=$(TEAM_STATE_DIR="$e8" $S -c $T/t561m.yaml status 2>&1)
printf '%s\n' "$e8o" | grep -qF "warning: roles.x.workdir.path is not a directory: $T/wd561/$e8esc/gone" && ! e8raw "$e8o" \
  && ok "status: the warning for a missing seat folder holding a tab and U+202E shows it escaped" || { bad "status: the warning for a missing seat folder holding a tab and U+202E shows it escaped"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -3; }
# check, with TEAM_STATE_DIR naming one folder and state: another that holds a team's state, both holding U+202E: the
# state warning names both, and the triage warning (a seat that lists the triage skill but holds no record folder)
# names the folder in the state folder.
e8o2=$T/so561/$e8sn; mkdir -p "$e8o2/settings" "$e8o2/launch" "$e8o2/prompts"
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nstate: "%s"\nsessions: { tmux_server: default, prefix: tc }\nroles:\n  x: { title: X, workdir: { type: project, path: "%s" }, prompt_text: "x", skills: ["fabrikito:security-triage"] }\n' $T $VOL $ROOT "$e8o2" "$e8w" > $T/t561s.yaml
e8o=$(TEAM_STATE_DIR="$e8" $S -c $T/t561s.yaml check 2>&1); e8rc=$?
[ $e8rc = 0 ] && printf '%s\n' "$e8o" | grep -qF "warning: the state folder is $T/st561/$e8sesc (from TEAM_STATE_DIR in the environment), but the team file's own state folder ($T/so561/$e8sesc, from state: in the team file)" \
  && printf '%s\n' "$e8o" | grep -qF "($T/st561/$e8sesc/triage/), so it may not write records there" && ! e8raw "$e8o" \
  && ok "check: the state and triage warnings show state folders holding U+202E escaped" || { bad "check: the state and triage warnings show state folders holding U+202E escaped (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C grep -F -e st561 -e so561 | LC_ALL=C cat -v | head -5; }
# check's lines for the state folders beside this team's own (sec on #634): another team's folder found there, listed
# with an observer, and a symlink check passes over, each with a name holding a tab and U+202E (this team's own holds U+202E alone).
# The permissions report names them on its other teams, skipped and observer lines, and this team's own on its triage
# line (the seat holds the record folder); the limits block names the other team's on its teams added up line and in
# its warning (this team's 50% beside the other's auto share is more than RAM minus the reserve).
e8p=$T/sp561; e8pn=$(printf 'ot\tx\342\200\256y'); e8pesc='ot\tx\xE2\x80\xAEy'; e8ln=$(printf 'ln\tx\342\200\256y'); e8lesc='ln\tx\xE2\x80\xAEy'
mkdir -p "$e8p/$e8sn" "$e8p/$e8pn/settings" "$e8p/$e8pn/launch" "$e8p/$e8pn/prompts" "$T/sq561/tz/settings" "$T/sq561/tz/launch" "$T/sq561/tz/prompts"
ln -s "$T/sq561/tz" "$e8p/$e8ln"
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: tc }\nother_teams: [ { state: "%s", observers: [x] } ]\nlimits: { team: { memory: 50%% } }\nroles:\n  x: { title: X, workdir: { type: project, path: "%s" }, prompt_text: "x", triage: true }\n' $T $VOL $ROOT "$e8p/$e8pn" "$e8w" > $T/t561o.yaml
e8o=$(TEAM_STATE_DIR="$e8p/$e8sn" $S -c $T/t561o.yaml check 2>&1); e8rc=$?
[ $e8rc = 0 ] && printf '%s\n' "$e8o" | grep -qF "other teams: $e8p/$e8pesc (" && printf '%s\n' "$e8o" | grep -qF "skipped   : $e8p/$e8lesc (a symlink" \
  && printf '%s\n' "$e8o" | grep -qF "(observer of $e8p/$e8pesc: may read its log and notes; its log can carry private security reports: never quote it, only a pointer to the EM and \`x\`)" && printf '%s\n' "$e8o" | grep -qF "triage    : $e8p/$e8sesc/triage/ held by x" \
  && ok "check: the other teams, skipped and observer lines show a state folder holding a tab and U+202E escaped, and the triage line this team's own, holding U+202E" || { bad "check: the other teams, skipped and observer lines show a state folder holding a tab and U+202E escaped, and the triage line this team's own, holding U+202E (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C grep -F -e sp561 | LC_ALL=C cat -v | cut -c1-300 | head -5; }
[ $e8rc = 0 ] && printf '%s\n' "$e8o" | grep -qF "teams added up: 2: this one, $e8p/$e8pesc (" && printf '%s\n' "$e8o" | grep -F "warning: memory: " | grep -qF ", $e8p/$e8pesc " && ! e8raw "$e8o" \
  && ok "check: the limits block and its warning show another team's state folder holding a tab and U+202E escaped, and no line shows it raw" || { bad "check: the limits block and its warning show another team's state folder holding a tab and U+202E escaped, and no line shows it raw (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C grep -F -e "teams added up" -e "warning: memory" | LC_ALL=C cat -v | cut -c1-400; }
rm -rf "$T/st561" "$T/su561" "$T/wd561" "$T/so561" "$T/sf561" "$T/sp561" "$T/sq561" "$T/sw561"
echo "--- up never writes or trusts a file of the state folder through a link (#194)"
# #165 and #174 refuse a link at the state folders; these are the files in them. A link at a file
# up writes (the prompt, the kickoff, the launch script) would have up write wherever it points; a
# link at the claude copy would have every seat run whatever it points at. Each link points at a
# sentinel, which must come out byte for byte as it went in.
mkdir -p $T/state9/prompts $T/state9/launch; cc_rec $T/state9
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
mkdir -p $T/statea/bin/$cv && ln -s $T/sent-claude $T/statea/bin/$cv/claude; cc_rec $T/statea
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
mkdir -p $T/stateb/bin/$cv && printf '#!/bin/sh\necho ran >> %s/planted.log\nexec %s/bin/claude "$@"\n' $T $T > $T/stateb/bin/$cv/claude && chmod 0555 $T/stateb/bin/$cv/claude; cc_rec $T/stateb
cp $T/stateb/bin/$cv/claude $T/planted.want; ino=$(fs_dev_ino $T/stateb/bin/$cv/claude)
fc=$(TEAM_STATE_DIR=$T/stateb TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
sleep 1
[ $rc -ne 0 ] && echo "$fc" | grep -qF "$T/stateb/bin/$cv/claude is not a copy of" && echo "$fc" | grep -qF "refused, not replaced" && ! tmux has-session -t '=tc-x' 2>/dev/null && [ ! -e $T/planted.log ] \
  && [ -n "$ino" ] && [ "$(fs_dev_ino $T/stateb/bin/$cv/claude)" = "$ino" ] && cmp -s $T/stateb/bin/$cv/claude $T/planted.want \
  && ok "up refuses a runnable claude copy that differs from the shared claude, says it was not replaced, and no seat runs it" || { bad "a planted claude copy (rc=$rc)"; echo "$fc" | tail -3; cat $T/planted.log 2>/dev/null; }
TEAM_STATE_DIR=$T/stateb $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
# A copy that matches the shared claude byte for byte is the copy: reused as it is, never copied again.
mkdir -p $T/statec/bin/$cv && cp $T/bin/claude $T/statec/bin/$cv/claude && chmod 0555 $T/statec/bin/$cv/claude && ino=$(fs_dev_ino $T/statec/bin/$cv/claude); cc_rec $T/statec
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
mkdir -p $T/statef/bin/$cv && cp $T/bin/claude $T/statef/bin/$cv/claude && chmod 0555 $T/statef/bin/$cv/claude && ino=$(fs_dev_ino $T/statef/bin/$cv/claude); cc_rec $T/statef
fc=$(PATH=$T/gnustat3:$PATH TEAM_STATE_DIR=$T/statef TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc = 0 ] && tmux has-session -t '=tc-x' 2>/dev/null && [ -n "$ino" ] && [ "$(fs_dev_ino $T/statef/bin/$cv/claude)" = "$ino" ] \
  && ok "up with a GNU stat first on PATH reuses a claude copy that matches the shared claude, and starts the seat" || { bad "a matching claude copy with a GNU stat first on PATH (rc=$rc)"; echo "$fc" | tail -3; }
TEAM_STATE_DIR=$T/statef $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
# A state folder carried from a host of another platform (#704) holds that host's copy of the same version:
# at the path of a copy made before #704 (bin/claude-<version>), and at another platform's folder. Neither is
# this host's copy: up makes its own in this platform's folder and starts the seat, and leaves both as they are.
cvv=claude-$($T/bin/claude --version 2>/dev/null | awk 'NR == 1 { print $1 }')
printf '#!/bin/sh\necho another platform\n' > $T/otherplat; chmod 0555 $T/otherplat
mkdir -p $T/stateo/bin/$cvv $T/stateo/bin/$cvv-otheros-otherarch && cp $T/otherplat $T/stateo/bin/$cvv/claude && cp $T/otherplat $T/stateo/bin/$cvv-otheros-otherarch/claude; cc_rec $T/stateo
fc=$(TEAM_STATE_DIR=$T/stateo TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc = 0 ] && tmux has-session -t '=tc-x' 2>/dev/null && cmp -s $T/stateo/bin/$cv/claude $T/bin/claude \
  && cmp -s $T/stateo/bin/$cvv/claude $T/otherplat && cmp -s $T/stateo/bin/$cvv-otheros-otherarch/claude $T/otherplat \
  && ok "up with a state folder from a host of another platform makes this platform's own claude copy, starts the seat, and leaves that host's copies as they are (#704)" \
  || { bad "a claude copy from another platform's host (rc=$rc)"; echo "$fc" | tail -3; ls -la $T/stateo/bin; }
TEAM_STATE_DIR=$T/stateo $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
# A hard link to the shared claude has its bytes, but a second name: refused too (sec on #234).
mkdir -p $T/stated/bin/$cv && ln $T/bin/claude $T/stated/bin/$cv/claude; cc_rec $T/stated
fc=$(TEAM_STATE_DIR=$T/stated TEAM_VIEW=0 $S -c $T/tc.yaml up --no-view 2>&1); rc=$?
[ $rc -ne 0 ] && echo "$fc" | grep -qF "$T/stated/bin/$cv/claude is not a copy of" && echo "$fc" | grep -qF "second name" && ! tmux has-session -t '=tc-x' 2>/dev/null \
  && ok "up refuses a claude copy that is a hard link to the shared claude, and starts no seat" || { bad "a hard-linked claude copy (rc=$rc)"; echo "$fc" | tail -3; }
TEAM_STATE_DIR=$T/stated $S -c $T/tc.yaml down --yes x >/dev/null 2>&1
# And with a GNU stat first on PATH (#604): the link count the layer reads in GNU's form, once the BSD form
# fails, is the real one, so the hard link is refused as with the system's stat. The shared claude behind
# the other name comes out byte for byte as it went in. -ef checks the link was made.
cp $T/bin/claude $T/claude.want && mkdir -p $T/statej/bin/$cv && ln $T/bin/claude $T/statej/bin/$cv/claude; cc_rec $T/statej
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
printf 'team: tu\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: tu, claude: { wrapper: %s/bin/wrap } }\nroles:\n  em: { title: M, workdir: { type: project, path: %s/proj }, prompt_text: "m" }\n  u1: { title: U, workdir: { type: project, path: %s/proj }, prompt_text: "u" }\n' $T $VOL $ROOT $T $T $T > $T/tu.yaml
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
# state folder sits alone in its own parent, as #497's does. Its name held a tab too until #744, which refuses one in
# a state folder's path: the space is what still splits a typed line.
e9n='st562 x;touch ran562;y a'"'"'b\c$HOME d'; e9=$T/s562/$e9n
mkdir -p "$e9" "$T/w562" "$T/k562"
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: tc, claude: { wrapper: %s/bin/wrap } }\nroles:\n  x: { title: X, workdir: { type: project, path: %s/w562 }, prompt_text: "x" }\n' $T $VOL $ROOT $T $T > $T/t562.yaml
printf '#!/bin/sh\nfor a in "$@"; do if [ "$a" = send-keys ]; then printf "%%s\\n" "$*" >> %s/k562/keys.log; break; fi; done\nexec %s "$@"\n' "$T" "$(command -v tmux)" > $T/k562/tmux && chmod +x $T/k562/tmux
e9s() { TEAM_STATE_DIR="$e9" TEAM_VIEW=0 $S -c $T/t562.yaml "$@"; }
PATH=$T/k562:$PATH e9s up --no-view >/dev/null 2>&1
e9o=; for e9i in $(seq 1 50); do e9o=$(e9s status 2>&1); echo "$e9o" | grep -E '^x ' | grep -qE "/bin/claude-|REPLACED" && break; sleep 0.2; done
echo "$e9o" | grep -E '^x ' | grep -qF "/bin/claude-" && ! echo "$e9o" | grep -E '^x ' | grep -qF REPLACED && [ -x "$e9/launch/x.sh" ] \
  && ok "up starts a seat whose state folder holds a space, an apostrophe, a backslash, \$HOME and a ;" || { bad "up starts a seat whose state folder holds a space, an apostrophe, a backslash, \$HOME and a ;"; echo "$e9o" | LC_ALL=C cat -v | tail -3; }
[ ! -e "$T/w562/ran562" ] && [ ! -e "$HOME/ran562" ] && ok "nothing after the ; in the state folder path is run" || { bad "nothing after the ; in the state folder path is run"; ls -l "$T/w562/ran562" "$HOME/ran562" 2>&1 | head -2; }
# up types into the seat by its session's id (#709).
e9k=$(grep -F "send-keys -t $(tmux display-message -p -t '=tc-x:' '#{session_id}'): " "$T/k562/keys.log" 2>/dev/null)
[ "$(printf '%s\n' "$e9k" | grep -c .)" = 1 ] && ! printf '%s' "$e9k" | grep -qF -e st562 -e /launch/ -e "$T" \
  && ok "up types one constant line into the seat's pane, with no byte of the launch path" || { bad "up types one constant line into the seat's pane, with no byte of the launch path"; printf '%s\n' "$e9k" | LC_ALL=C cat -v | head -3; }
# tmux 3.0 to 3.4 print a command's output with a backslash before a $ that a letter, _ or { follows; 3.5 and later
# do not. show-environment then gave this state folder's path back changed, and every command took the team's own
# seat for another team's: down left it up, and say and a second up were refused (a run on tmux 3.4 showed it). up
# now stores the path a second time as hex digits, which every tmux prints as they are, and that copy is the one
# compared. A stand-in before the guard prints show-environment's output as those versions do, so these cases
# run the same on any tmux. They are the team's own say, up and down, another team's say, up and down (still
# refused, with the seat, its pane and the first team's state as they were), a seat the team file no longer names,
# and a session that has no hex copy (started before it was stored), which the handover gives the team.
mkdir -p "$T/k562b"
sed "s|@TMUX@|$(command -v tmux)|g" > "$T/k562b/tmux" <<'E9_TMUX'
#!/bin/sh
# stand-in: show-environment's output as tmux 3.0 to 3.4 print it, a backslash before a $ that a letter, _ or { follows
for a in "$@"; do
  if [ "$a" = show-environment ]; then
    o=$(@TMUX@ "$@"); rc=$?
    [ -z "$o" ] || printf '%s\n' "$o" | sed 's/\$\([A-Za-z_{]\)/\\$\1/g'
    exit $rc
  fi
done
exec @TMUX@ "$@"
E9_TMUX
chmod +x "$T/k562b/tmux"
e9t() { PATH=$T/k562b:$PATH e9s "$@"; }
e9w() { e9o=; for e9i in $(seq 1 50); do e9o=$(e9s status 2>&1); echo "$e9o" | grep -E '^x ' | grep -qE "/bin/claude-|REPLACED" && break; sleep 0.2; done; }
e9p() { tmux display-message -p -t '=tc-x:' '#{pane_pid}' 2>/dev/null; }
e9h() { printf '%s' "$1" | od -An -v -tx1 | tr -d ' \n'; }
# What another team's command must leave as it was: the first team's state folder, file by file, and the
# session's environment, pane text and pane process.
e9z() { (cd "$e9" && find . -type f | LC_ALL=C sort | while IFS= read -r p; do printf '%s %s\n' "$p" "$(cksum < "$p")"; done); tmux show-environment -t '=tc-x:' 2>&1; tmux capture-pane -p -t '=tc-x:' 2>&1; e9p; }
e9r=$(cd "$e9" && pwd -P)
"$T/k562b/tmux" show-environment -t '=tc-x:' TEAM_STATE_REAL 2>&1 | grep -qF '\$HOME' \
  && ok "the stand-in tmux prints the seat's state folder with a backslash before \$HOME, as tmux 3.0 to 3.4 do" || { bad "the stand-in tmux prints the seat's state folder with a backslash before \$HOME, as tmux 3.0 to 3.4 do"; "$T/k562b/tmux" show-environment -t '=tc-x:' TEAM_STATE_REAL 2>&1 | LC_ALL=C cat -v | head -2; }
for e9i in $(seq 1 50); do tmux capture-pane -p -t '=tc-x:' 2>/dev/null | grep -q '❯' && break; sleep 0.2; done
e9d=$(PATH=$T/k562b:$PATH TEAM_ROLE=live-test TEAM_STATE_DIR="$e9" $S -c $T/t562.yaml say x "K562-OWN-SAY" 2>&1); rc=$?; sleep 1
[ $rc = 0 ] && keytext $T/keys-x.log | grep -q "K562-OWN-SAY" \
  && ok "say reaches the team's own seat when tmux prints its state folder's \$HOME with a backslash" || { bad "say reaches the team's own seat when tmux prints its state folder's \$HOME with a backslash (rc=$rc)"; echo "$e9d" | tail -2 | cut -c1-500 | LC_ALL=C cat -v; }
e9i=$(e9p); e9d=$(e9t up --no-view 2>&1); rc=$?
[ $rc = 0 ] && [ -n "$e9i" ] && [ "$(e9p)" = "$e9i" ] && ! echo "$e9d" | grep -qF "another team's" && ! e9t status 2>&1 | grep -q '^NOTICE' \
  && ok "a second up takes that seat for the team's own and leaves it running, and status has no notice for it" || { bad "a second up takes that seat for the team's own and leaves it running, and status has no notice for it (rc=$rc)"; echo "$e9d" | tail -2 | cut -c1-500 | LC_ALL=C cat -v; e9t status 2>&1 | grep '^NOTICE' | cut -c1-300 | LC_ALL=C cat -v; }
# Another team: the same team file with another state folder, whose path holds $HOME too.
e9x=$T/s562c/'o562 c$HOME'; mkdir -p "$e9x"
e9v() { PATH=$T/k562b:$PATH TEAM_ROLE=live-test TEAM_STATE_DIR="$e9x" TEAM_VIEW=0 $S -c $T/t562.yaml "$@"; }
e9z > $T/k562b/before
# The refused say leaves its log line in that folder, which has no record: --state-from-env takes up past
# that (#694) to the refusal this case is about.
e9d=$(e9v say x "K562-OTHER-SAY" 2>&1); rc1=$?; e9u=$(e9v up --no-view --state-from-env 2>&1); rc2=$?; e9k=$(e9v down --yes 2>&1); rc3=$?; sleep 1
e9z > $T/k562b/after
[ $rc1 != 0 ] && [ $rc2 != 0 ] && [ $rc3 != 0 ] && echo "$e9d" | grep -qF "session tc-x is another team's" && echo "$e9u" | grep -qF "session tc-x is another team's" && echo "$e9k" | grep -qF "session tc-x is another team's" \
  && ! keytext $T/keys-x.log | grep -q "K562-OTHER-SAY" && [ -s $T/k562b/before ] && cmp -s $T/k562b/before $T/k562b/after \
  && ok "another team's say, up and down are still refused there, and leave the seat, its pane and the first team's state as they were" || { bad "another team's say, up and down are still refused there, and leave the seat, its pane and the first team's state as they were (rc=$rc1 $rc2 $rc3)"; printf '%s\n' "$e9d" "$e9u" "$e9k" | cut -c1-200 | LC_ALL=C cat -v | head -6; diff $T/k562b/before $T/k562b/after | LC_ALL=C cat -v | head -6; }
e9d=$(e9t down --yes 2>&1); rc=$?
[ $rc = 0 ] && ! tmux has-session -t '=tc-x' 2>/dev/null \
  && ok "down stops the team's own seat when tmux prints its state folder's \$HOME with a backslash" || { bad "down stops the team's own seat when tmux prints its state folder's \$HOME with a backslash (rc=$rc)"; echo "$e9d" | tail -2 | cut -c1-500 | LC_ALL=C cat -v; }
e9s down --yes >/dev/null 2>&1
# A seat the team file no longer names (#412) is known by the same stored path: down --yes stops it.
e9t up --no-view >/dev/null 2>&1; e9w
cp $T/t562.yaml $T/k562b/t562.keep
sed 's/^  x: { title: X/  y: { title: Y/' $T/k562b/t562.keep > $T/t562.yaml
e9d=$(e9t down --yes 2>&1); rc=$?
[ $rc = 0 ] && grep -q '^  y: ' $T/t562.yaml && echo "$e9d" | grep -qxF "killed tc-x (role x, a seat this team file no longer names)" && ! tmux has-session -t '=tc-x' 2>/dev/null \
  && ok "down --yes stops a seat the team file no longer names when tmux prints its state folder's \$HOME with a backslash" || { bad "down --yes stops a seat the team file no longer names when tmux prints its state folder's \$HOME with a backslash (rc=$rc)"; echo "$e9d" | tail -2 | cut -c1-500 | LC_ALL=C cat -v; }
cp $T/k562b/t562.keep $T/t562.yaml
e9s down --yes >/dev/null 2>&1
# The hex copy decides when a session has one: a copy that is no hex digits is not this team's folder, on any tmux.
e9t up --no-view >/dev/null 2>&1; e9w
tmux set-environment -t '=tc-x:' TEAM_STATE_HEX zz 2>/dev/null
e9d=$(e9s down --yes 2>&1); rc=$?
[ $rc != 0 ] && tmux has-session -t '=tc-x' 2>/dev/null && echo "$e9d" | grep -qF "session tc-x is another team's" && echo "$e9d" | grep -qF "TEAM_STATE_HEX is not hex digits" \
  && ok "a session whose stored hex copy of the state folder is no hex digits is refused as another team's" || { bad "a session whose stored hex copy of the state folder is no hex digits is refused as another team's (rc=$rc)"; echo "$e9d" | tail -2 | cut -c1-500 | LC_ALL=C cat -v; }
# A session with no hex copy, as one started before it was stored: where tmux prints the path changed it is
# refused, as it was, and the refusal's command, which sets the hex copy too, hands it to the team. It is run
# only when it is exactly the expected command, as printed, from a shell that would reach another server.
tmux set-environment -u -t '=tc-x:' TEAM_STATE_HEX 2>/dev/null; tmux set-environment -u -t '=tc-x:' TEAM_CONFIG_HEX 2>/dev/null
e9k="tmux -S $(cd $T/tmux/tmux-$(id -u) && pwd -P)/default set-environment -t '=tc-x:'"
e9d=$(e9t down --yes 2>&1); rc=$?; e9u=${e9d##*hand it over: }; e9u=${e9u%%$'\n'*}
[ $rc != 0 ] && tmux has-session -t '=tc-x' 2>/dev/null && [ "$e9u" = "$e9k TEAM_STATE_REAL $(printf '%q' "$e9r"); $e9k TEAM_STATE_HEX $(e9h "$e9r")" ] \
  && env -u TMUX -u TMUX_TMPDIR bash -c "$e9u" && e9d=$(e9t down --yes 2>&1) && ! tmux has-session -t '=tc-x' 2>/dev/null \
  && ok "a session with no hex copy is refused where tmux prints its path changed, and the refusal's command, run as printed, gives the team the seat" || { bad "a session with no hex copy is refused where tmux prints its path changed, and the refusal's command, run as printed, gives the team the seat (rc=$rc)"; echo "$e9d" | tail -2 | cut -c1-900 | LC_ALL=C cat -v; printf '%s\n' "$e9k TEAM_STATE_REAL $(printf '%q' "$e9r"); $e9k TEAM_STATE_HEX $(e9h "$e9r")" | LC_ALL=C cat -v; }
e9s down --yes >/dev/null 2>&1
# The apostrophe above leaves an untouched shell waiting at an open quote, so nothing after the ; would run even
# without the fix. A state folder with only a space and a ; shows the ; is not run: without the fix, the pane runs
# touch ran562b in the seat folder.
e9=$T/s562b/"st562b x;touch ran562b;y"; mkdir -p "$e9"; e9r=$(cd "$e9" && pwd -P)
e9s up --no-view >/dev/null 2>&1
e9o=; for e9i in $(seq 1 50); do e9o=$(e9s status 2>&1); echo "$e9o" | grep -E '^x ' | grep -qE "/bin/claude-|REPLACED" && break; sleep 0.2; done
echo "$e9o" | grep -E '^x ' | grep -qF "$e9r/bin/claude-" && [ ! -e "$T/w562/ran562b" ] && [ ! -e "$HOME/ran562b" ] \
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
# No damage to a session with no hex copy whose path tmux prints as it is (no $ in it): it is compared by the
# path, as before, and is still the team's own, under the stand-in too.
tmux set-environment -u -t '=tc-x:' TEAM_STATE_HEX 2>/dev/null; tmux set-environment -u -t '=tc-x:' TEAM_CONFIG_HEX 2>/dev/null
e9d=$(e9t down --yes 2>&1); rc=$?
[ $rc = 0 ] && ! tmux has-session -t '=tc-x' 2>/dev/null && ! echo "$e9d" | grep -qF "another team's" \
  && ok "a session with no hex copy, whose state folder path tmux prints as it is, is still the team's own: down stops it" || { bad "a session with no hex copy, whose state folder path tmux prints as it is, is still the team's own: down stops it (rc=$rc)"; echo "$e9d" | tail -2 | cut -c1-500 | LC_ALL=C cat -v; }
e9s down --yes >/dev/null 2>&1
# od prints a * in place of a 16-byte row that repeats the row before it, unless it is given -v. The hex copy was
# made without it, so a path with such a row was stored 16 bytes short for each row left out, and the team's own
# say and down were refused on every tmux. 48 identical characters hold two such rows wherever the name starts
# in the path. The stored copy is checked by its length (two digits for each byte), not by a helper that makes
# it the same way.
e9=$T/s562d/$(printf '%048d' 0); mkdir -p "$e9"; e9r=$(cd "$e9" && pwd -P)
e9s up --no-view >/dev/null 2>&1; e9w
for e9i in $(seq 1 50); do tmux capture-pane -p -t '=tc-x:' 2>/dev/null | grep -q '❯' && break; sleep 0.2; done
e9k=$(tmux show-environment -t '=tc-x:' TEAM_STATE_HEX 2>/dev/null); e9k=${e9k#TEAM_STATE_HEX=}
e9d=$(TEAM_ROLE=live-test TEAM_STATE_DIR="$e9" $S -c $T/t562.yaml say x "K562-ROW-SAY" 2>&1); rc=$?; sleep 1
[ $rc = 0 ] && keytext $T/keys-x.log | grep -q "K562-ROW-SAY" && [ "${#e9k}" = "$((2 * $(printf '%s' "$e9r" | wc -c)))" ] && [ "$e9k" = "$(e9h "$e9r")" ] \
  && ok "say reaches the team's own seat when its state folder's name is 48 identical characters, and the stored hex copy has two digits for each byte of the path" || { bad "say reaches the team's own seat when its state folder's name is 48 identical characters, and the stored hex copy has two digits for each byte of the path (rc=$rc, ${#e9k} digits for $(printf '%s' "$e9r" | wc -c | tr -d ' ') bytes)"; echo "$e9d" | tail -2 | cut -c1-500 | LC_ALL=C cat -v; }
e9d=$(e9s down --yes 2>&1); rc=$?
[ $rc = 0 ] && ! tmux has-session -t '=tc-x' 2>/dev/null && ! echo "$e9d" | grep -qF "another team's" \
  && ok "down --yes stops the team's own seat when its state folder's name is 48 identical characters" || { bad "down --yes stops the team's own seat when its state folder's name is 48 identical characters (rc=$rc)"; echo "$e9d" | tail -2 | cut -c1-500 | LC_ALL=C cat -v; }
e9s down --yes >/dev/null 2>&1
rm -rf "$T/s562" "$T/s562b" "$T/s562c" "$T/s562d" "$T/w562" "$T/k562" "$T/k562b"
e2e_end=claude-copy # the last line: test/e2e.sh checks that the file ran to here
