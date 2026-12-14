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
# state folder sits alone in its own parent, so no other area counts it as a team beside its own. status shows the path
# escaped (#561), so the case looks for the copy's folder name, which the escape leaves as it is.
e7=$T/st497/$(printf 'st\342\200\214\342\200\215\342\200\216\342\200\217\342\200\252\342\200\253\342\200\254\342\200\255\342\200\256\342\201\252\342\201\253\342\201\254\342\201\255\342\201\256\342\201\257\357\273\277')
mkdir -p "$e7"; e7r=$(cd "$e7" && pwd -P)
e7s() { TEAM_STATE_DIR="$e7" TEAM_VIEW=0 $S -c $T/tc.yaml "$@"; }
e7s up --no-view >/dev/null 2>&1
e7o=; for e7i in $(seq 1 50); do e7o=$(e7s status 2>&1); echo "$e7o" | grep -E '^x ' | grep -qE "/bin/claude-|REPLACED" && break; sleep 0.2; done
echo "$e7o" | grep -E '^x ' | grep -qF "/bin/claude-" && ! echo "$e7o" | grep -E '^x ' | grep -qF REPLACED \
  && ok "status: a running seat whose state folder path is printed escaped shows its claude copy, not REPLACED" || { bad "status with an escaped state folder path"; echo "$e7o" | LC_ALL=C cat -v | tail -3; }
e7o=$(e7s up --no-view 2>&1)
echo "$e7o" | grep -qF "skip   x:" && ! echo "$e7o" | grep -qF ATTENTION \
  && ok "a second up with that state folder: no restart notice" || { bad "a second up with an escaped state folder path"; echo "$e7o" | LC_ALL=C cat -v | tail -3; }
e7s down --yes >/dev/null 2>&1
rm -rf "$T/st497"
echo "--- check, status and up show a path that holds a tab or U+202E escaped (#561)"
# A tab and U+202E in the state folder and in a seat's folder would act on the terminal that reads the output. They
# are shown as log_field escapes them (\t, \xE2\x80\xAE), for display only: the seat still runs from those folders.
# The state folder sits alone in its own parent, as #497's does.
e8n=$(printf 'st\tx\342\200\256y'); e8=$T/st561/$e8n; e8w=$T/wd561/$e8n
e8esc='st\tx\xE2\x80\xAEy'
mkdir -p "$e8" "$e8w"
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: tc, claude: { wrapper: %s/bin/wrap } }\nroles:\n  x: { title: X, workdir: { type: project, path: "%s" }, prompt_text: "x" }\n' $T $VOL $ROOT $T "$e8w" > $T/t561.yaml
e8s() { TEAM_STATE_DIR="$e8" TEAM_VIEW=0 $S -c $T/t561.yaml "$@"; }
# e8raw <text>: whether it holds the raw tab or U+202E of the folder name.
e8raw() { printf '%s' "$1" | LC_ALL=C grep -qF -e "$(printf 'st\t')" -e "$(printf '\342\200\256')"; }
e8o=$(e8s check 2>&1); e8rc=$?
[ $e8rc = 0 ] && printf '%s\n' "$e8o" | grep -qF "state     : $T/st561/$e8esc (TEAM_STATE_DIR in the environment)" && ! e8raw "$e8o" \
  && ok "check: a state folder and a seat folder holding a tab and U+202E are shown escaped, on the state line and everywhere else" || { bad "check: a state folder and a seat folder holding a tab and U+202E are shown escaped, on the state line and everywhere else (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C grep -F -e st561 -e wd561 | LC_ALL=C cat -v; }
# A running seat: its folder holds the tab and U+202E, and its state folder U+202E alone, beside the other one's parent.
e8u=$T/su561/$(printf 'su\342\200\256y'); e8uesc='su\xE2\x80\xAEy'; mkdir -p "$e8u"; e8ur=$(cd "$T/su561" && pwd -P)/$e8uesc
# status shows the copy by its real path (e8ur, escaped), as #497's case reads it.
e8us() { TEAM_STATE_DIR="$e8u" TEAM_VIEW=0 $S -c $T/t561.yaml "$@"; }
e8o=$(e8us up --no-view 2>&1)
printf '%s\n' "$e8o" | grep -qF "state     : $T/su561/$e8uesc (" && printf '%s\n' "$e8o" | grep -qF "copied claude " && printf '%s\n' "$e8o" | grep -qF -e "-> tmux session tc-x ($T/wd561/$e8esc)" && ! e8raw "$e8o" \
  && ok "up: the state, copy and start lines show a state folder and a seat folder holding a tab or U+202E escaped" || { bad "up: the state, copy and start lines show a state folder and a seat folder holding a tab or U+202E escaped"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -4; }
e8o=; for e8i in $(seq 1 50); do e8o=$(e8us status 2>&1); echo "$e8o" | grep -E '^x ' | grep -qE "/bin/claude-|REPLACED" && break; sleep 0.2; done
printf '%s\n' "$e8o" | grep -E '^x ' | grep -qF "$T/wd561/$e8esc  $e8ur/bin/claude-" && ! e8raw "$e8o" \
  && ok "status: the WORKDIR and EXE columns of a seat whose folders hold a tab or U+202E are shown escaped" || { bad "status: the WORKDIR and EXE columns of a seat whose folders hold a tab or U+202E are shown escaped"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -3; }
e8o=$(e8us up --no-view 2>&1)
printf '%s\n' "$e8o" | grep -qF "skip   x:" && ! printf '%s\n' "$e8o" | grep -qF ATTENTION && ! e8raw "$e8o" \
  && ok "up: a second up skips that seat with no restart notice (the escaped copy path is not REPLACED)" || { bad "up: a second up skips that seat with no restart notice (the escaped copy path is not REPLACED)"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -3; }
# status's NOTICE for another team's session ends with the handover, a command to paste, whose values come from
# printf %q. In a UTF-8 locale bash 3.2's %q leaves bytes from 0xA0 up as they are, so U+FEFF (EF BB BF) came out
# raw (sec on #634). The values are quoted in the C locale now: ASCII only, and they read back as the path.
e8f=$T/sf561/$(printf 'sf\357\273\277y'); mkdir -p "$e8f"; e8fr=$(cd "$e8f" && pwd -P)
e8o=$(TEAM_STATE_DIR="$e8f" TEAM_VIEW=0 $S -c $T/t561.yaml status 2>&1)
e8h=$(printf '%s\n' "$e8o" | LC_ALL=C sed -n 's/^NOTICE x: .* TEAM_STATE_REAL //p'); e8v=; [ -z "$e8h" ] || eval "e8v=$e8h" 2>/dev/null
[ -n "$e8h" ] && [ "$e8v" = "$e8fr" ] && ! printf '%s' "$e8o" | LC_ALL=C grep -qF "$(printf '\357\273\277')" && ! e8raw "$e8o" \
  && ok "status: the NOTICE's handover for a state folder holding U+FEFF is ASCII only and reads back as the folder" || { bad "status: the NOTICE's handover for a state folder holding U+FEFF is ASCII only and reads back as the folder"; printf '%s\n' "$e8o" | LC_ALL=C grep -F NOTICE | LC_ALL=C cat -v | cut -c1-200; printf '%s\n' "$e8h" | LC_ALL=C cat -v; }
e8us down --yes >/dev/null 2>&1
# up's lines for a worktree seat name its folder too: storage.root holds the tab and U+202E, so the worktree's path
# does. First the line for a new worktree and the start line.
e8wt=$VOL/$ROOT/$e8n/team-w; e8wesc=$VOL/$ROOT/$e8esc/team-w; mkdir -p "$T/sw561/s"
e8wy() { printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git, bootstrap: "true" }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: "%s" }\nsessions: { prefix: tc, claude: { wrapper: %s/bin/wrap } }\nroles:\n  w: { title: W, workdir: { type: worktree }, prompt_text: "w" }\n' $T $VOL "$ROOT/$1" $T > $T/t561w.yaml; }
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
printf 'team: tc\nrepo: { path: "%s/nope", github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: tc }\nroles:\n  x: { title: X, workdir: { type: project, path: %s/proj }, prompt_text: "x" }\n' "$e8w" $VOL $ROOT $T > $T/t561e.yaml
e8o=$(TEAM_STATE_DIR="$e8" $S -c $T/t561e.yaml check 2>&1); e8rc=$?
[ $e8rc != 0 ] && printf '%s\n' "$e8o" | grep -qF "team config error: repo.path is not a directory: $T/wd561/$e8esc/nope" && ! e8raw "$e8o" \
  && ok "check: a config error shows a team-file value holding a tab and U+202E escaped" || { bad "check: a config error shows a team-file value holding a tab and U+202E escaped (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -3; }
# Another: a role's tmpdir outside storage.volume, named in the error.
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: tc }\nroles:\n  x: { title: X, workdir: { type: project, path: "%s" }, tmpdir: "%s", prompt_text: "x" }\n' $T $VOL $ROOT "$e8w" "/$e8n" > $T/t561t.yaml
e8o=$(TEAM_STATE_DIR="$e8" $S -c $T/t561t.yaml check 2>&1); e8rc=$?
[ $e8rc != 0 ] && printf '%s\n' "$e8o" | grep -qF "team config error: roles.x.tmpdir (/$e8esc) must be a folder inside storage.volume" && ! e8raw "$e8o" \
  && ok "check: a config error naming a role's folder holding a tab and U+202E shows it escaped" || { bad "check: a config error naming a role's folder holding a tab and U+202E shows it escaped (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -3; }
# The warnings name those folders escaped too (sec on #634). status, which goes on when a project seat's folder is
# missing, warns about it.
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: tc }\nroles:\n  x: { title: X, workdir: { type: project, path: "%s/gone" }, prompt_text: "x" }\n' $T $VOL $ROOT "$e8w" > $T/t561m.yaml
e8o=$(TEAM_STATE_DIR="$e8" $S -c $T/t561m.yaml status 2>&1)
printf '%s\n' "$e8o" | grep -qF "warning: roles.x.workdir.path is not a directory: $T/wd561/$e8esc/gone" && ! e8raw "$e8o" \
  && ok "status: the warning for a missing seat folder holding a tab and U+202E shows it escaped" || { bad "status: the warning for a missing seat folder holding a tab and U+202E shows it escaped"; printf '%s\n' "$e8o" | LC_ALL=C cat -v | tail -3; }
# check, with TEAM_STATE_DIR naming one folder and state: another that holds a team's state, both holding them: the
# state warning names both, and the triage warning (a seat that lists the triage skill but holds no record folder)
# names the folder in the state folder.
e8o2=$T/so561/$e8n; mkdir -p "$e8o2/settings" "$e8o2/launch" "$e8o2/prompts"
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nstate: "%s"\nsessions: { prefix: tc }\nroles:\n  x: { title: X, workdir: { type: project, path: "%s" }, prompt_text: "x", skills: ["fabrikito:security-triage"] }\n' $T $VOL $ROOT "$e8o2" "$e8w" > $T/t561s.yaml
e8o=$(TEAM_STATE_DIR="$e8" $S -c $T/t561s.yaml check 2>&1); e8rc=$?
[ $e8rc = 0 ] && printf '%s\n' "$e8o" | grep -qF "warning: the state folder is $T/st561/$e8esc (from TEAM_STATE_DIR in the environment), but the team file's own state folder ($T/so561/$e8esc, from state: in the team file)" \
  && printf '%s\n' "$e8o" | grep -qF "($T/st561/$e8esc/triage/), so it may not write records there" && ! e8raw "$e8o" \
  && ok "check: the state and triage warnings show state folders holding a tab and U+202E escaped" || { bad "check: the state and triage warnings show state folders holding a tab and U+202E escaped (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C grep -F -e st561 -e so561 | LC_ALL=C cat -v | head -5; }
# check's lines for the state folders beside this team's own (sec on #634): another team's folder found there, listed
# with an observer, and a symlink check passes over, each with a name holding a tab and U+202E, as this team's own has.
# The permissions report names them on its other teams, skipped and observer lines, and this team's own on its triage
# line (the seat holds the record folder); the limits block names the other team's on its teams added up line and in
# its warning (this team's 50% beside the other's auto share is more than RAM minus the reserve).
e8p=$T/sp561; e8pn=$(printf 'ot\tx\342\200\256y'); e8pesc='ot\tx\xE2\x80\xAEy'; e8ln=$(printf 'ln\tx\342\200\256y'); e8lesc='ln\tx\xE2\x80\xAEy'
mkdir -p "$e8p/$e8n" "$e8p/$e8pn/settings" "$e8p/$e8pn/launch" "$e8p/$e8pn/prompts" "$T/sq561/tz/settings" "$T/sq561/tz/launch" "$T/sq561/tz/prompts"
ln -s "$T/sq561/tz" "$e8p/$e8ln"
printf 'team: tc\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: tc }\nother_teams: [ { state: "%s", observers: [x] } ]\nlimits: { team: { memory: 50%% } }\nroles:\n  x: { title: X, workdir: { type: project, path: "%s" }, prompt_text: "x", triage: true }\n' $T $VOL $ROOT "$e8p/$e8pn" "$e8w" > $T/t561o.yaml
e8o=$(TEAM_STATE_DIR="$e8p/$e8n" $S -c $T/t561o.yaml check 2>&1); e8rc=$?
[ $e8rc = 0 ] && printf '%s\n' "$e8o" | grep -qF "other teams: $e8p/$e8pesc (" && printf '%s\n' "$e8o" | grep -qF "skipped   : $e8p/$e8lesc (a symlink" \
  && printf '%s\n' "$e8o" | grep -qF "(observer of $e8p/$e8pesc: may read its log and notes)" && printf '%s\n' "$e8o" | grep -qF "triage    : $e8p/$e8esc/triage/ held by x" \
  && ok "check: the other teams, skipped, observer and triage lines show a state folder holding a tab and U+202E escaped" || { bad "check: the other teams, skipped, observer and triage lines show a state folder holding a tab and U+202E escaped (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C grep -F -e sp561 | LC_ALL=C cat -v | cut -c1-300 | head -5; }
[ $e8rc = 0 ] && printf '%s\n' "$e8o" | grep -qF "teams added up: 2: this one, $e8p/$e8pesc (" && printf '%s\n' "$e8o" | grep -F "warning: memory: " | grep -qF ", $e8p/$e8pesc " && ! e8raw "$e8o" \
  && ok "check: the limits block and its warning show another team's state folder holding a tab and U+202E escaped, and no line shows it raw" || { bad "check: the limits block and its warning show another team's state folder holding a tab and U+202E escaped, and no line shows it raw (rc=$e8rc)"; printf '%s\n' "$e8o" | LC_ALL=C grep -F -e "teams added up" -e "warning: memory" | LC_ALL=C cat -v | cut -c1-400; }
rm -rf "$T/st561" "$T/su561" "$T/wd561" "$T/so561" "$T/sf561" "$T/sp561" "$T/sq561" "$T/sw561"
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
e2e_end=claude-copy # the last line: test/e2e.sh checks that the file ran to here
