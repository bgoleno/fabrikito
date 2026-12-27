# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# The owner's notifier (#830, part A of the merge policy #828): the notify key, the record up keeps of it, and
# fabrikito notify. A stand-in notifier, in this file, records each argv it is given, one argument per line; what
# it does next is read from a file the cases write (ok, fail or hang).
echo "--- the owner's notifier: notify: and fabrikito notify (#830)"
NT=$T/nt; mkdir -p $NT/proj
NTST=$T/ntst
# The stand-ins live on the test volume, in the run's own folder there ($VOL/$ROOT), beside this team's worktree
# folder ($ROOT/nt-wt) and outside it: a notifier may not be in a temp folder, and TMPDIR, where $T is, is one (and
# under /tmp in CI). The area removes both folders at its end: test/e2e.sh checks that $VOL/$ROOT is left empty.
NTB=$VOL/$ROOT/nt-bin; NTW=$VOL/$ROOT/nt-wt; mkdir -p $NTB $NTW
nt_h1=0123456789abcdef0123456789abcdef01234567
cat > $NTB/notifier <<NTEOF
#!/bin/sh
{ echo "--- \$#"; for a; do printf '[%s]\n' "\$a"; done; } >> $NT/calls
case \$(cat $NT/mode 2>/dev/null) in
  env) env > $NT/env ;;
  fail) echo "stand-in failed"; exit 1 ;;
  hang) sleep 300 & echo \$! > $NT/child; sleep 300 & echo \$! > $NT/fg; echo \$\$ > $NT/self; wait ;;
esac
echo "stand-in sent"
NTEOF
sed "s#$NT/calls#$NT/calls2#" $NTB/notifier > $NTB/notifier2
chmod 755 $NTB/notifier $NTB/notifier2
# nt_yaml <file> <notify command, as a YAML list> [<github>]: a team on a server of its own, with em (may_merge) and
# w1, both stand-in seats in one project folder outside the repository, and that notify: (none when empty).
nt_yaml() {
  local nfy=""
  [ -z "$2" ] || nfy="notify: { command: $2, timeout: 2 }"$'\n'
  printf 'team: nt\nrepo: { path: %s/repo, github: "%s" }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s/nt-wt }\nsessions: { prefix: nt, tmux_server: own, claude: { wrapper: %s/bin/wrap } }\n%sroles:\n  em: { title: EM, workdir: { type: project, path: %s/proj }, prompt_text: "em", may_merge: true }\n  w1: { title: W1, workdir: { type: project, path: %s/proj }, prompt_text: "w1" }\n' \
    $T "${3:-acme/widgets}" $VOL $ROOT $T "$nfy" $NT $NT > "$1"
}
nt_yaml $T/nt.yaml "[$NTB/notifier, --topic, team]"
# nt <env assignments...> <fabrikito arguments...>: runs it on this team's state folder, with TMUX, TEAM_ROLE and
# TEAM_CONFIG unset unless an assignment sets one; sets out and rc.
nt() { out=$(env -u TMUX -u TMUX_TMPDIR -u TEAM_ROLE -u TEAM_CONFIG TEAM_STATE_DIR=$NTST TEAM_VIEW=0 "$@" 2>&1 </dev/null); rc=$?; }
# nt_up_detached [<role>...]: up, run where no seat and no tmux server is among its ancestors: its parent exits at
# once, so it is re-parented to pid 1, as a command started from a plain terminal is outside every seat. (Run from a
# seat, the e2e's own ancestors hold that seat's tmux server, and up would rightly leave the record alone.) Waits up
# to 60s; sets out and rc.
nt_up_detached() {
  rm -f "$NT/up.rc" "$NT/up.out"
  ( ( env -u TMUX -u TMUX_TMPDIR -u TEAM_ROLE -u TEAM_CONFIG TEAM_STATE_DIR=$NTST TEAM_VIEW=0 $S -c $T/nt.yaml up --no-view "$@" > "$NT/up.out" 2>&1 </dev/null; echo $? > "$NT/up.rc" ) & )
  local i; for i in $(seq 1 300); do [ -s "$NT/up.rc" ] && break; sleep 0.2; done
  rc=$(cat "$NT/up.rc" 2>/dev/null); out=$(cat "$NT/up.out" 2>/dev/null)
}
# nt_send <role> <PR> <head> <reason>: fabrikito notify from that role, with TEAM_CONFIG naming the team file as a
# seat's shell has it.
nt_send() { local r=$1; shift; nt TEAM_ROLE=$r TEAM_CONFIG=$T/nt.yaml $S -c $T/nt.yaml notify "$@"; }
nt_calls() { cat $NT/calls 2>/dev/null | grep -c '^--- '; }
nt_log() { cut -f2-5 $NTST/notify/log 2>/dev/null; }
nt_rec=$NTST/notify/command.json

# The key: check shows it, refuses the host file setting it, and refuses a program where a seat writes.
nt $S -c $T/nt.yaml check
[ $rc = 0 ] && echo "$out" | grep -qxF "notify    : $NTB/notifier (2s), with an Edit deny on the program in every seat" \
  && ok "check shows the notifier's program and time limit, and names its Edit deny" || { bad "check's notify line (rc=$rc)"; echo "$out" | grep -i notify; echo "$out" | tail -3; }
nt_yaml $T/nt-none.yaml ""
nt $S -c $T/nt-none.yaml check
[ $rc = 0 ] && echo "$out" | grep -qxF "notify    : none" && ok "check shows notify: none for a team file without the key" || { bad "check without notify (rc=$rc)"; echo "$out" | tail -3; }
nt_yaml $T/nt-h.yaml ""; printf 'notify: { command: [%s/bin/notifier] }\n' $NT > $T/nt-h.host.yaml
nt $S -c $T/nt-h.yaml check
[ $rc != 0 ] && echo "$out" | grep -qF "key notify is not one a host file may set" && ok "a host file may not set notify" || { bad "notify in a host file (rc=$rc)"; echo "$out" | tail -3; }
printf '#!/bin/sh\n' > $NT/proj/inside; chmod 755 $NT/proj/inside; ln -sf $NT/proj/inside $NTB/link-in
printf '#!/bin/sh\n' > $NTB/plain; chmod 644 $NTB/plain
for c in "inside:$NT/proj/inside:is inside the working folder of em" "link:$NTB/link-in:(its real path is" "plain:$NTB/plain:is not executable" "relative:bin/notifier:is not an absolute path"; do
  n=${c%%:*}; c=${c#*:}; p=${c%%:*}; w=${c#*:}
  nt_yaml $T/nt-$n.yaml "[$p]"
  nt $S -c $T/nt-$n.yaml check
  [ $rc != 0 ] && echo "$out" | grep -qF "notify.command: " && echo "$out" | grep -qF "$w" \
    && ok "check refuses a notify program that $w ($n)" || { bad "check with a notify program: $n (rc=$rc)"; echo "$out" | tail -3; }
done
# A NUL or a newline in any string of notify.command is refused (tl on #879): the record is read back one argument
# per line. YAML's double-quoted \0 and \n make them.
for c in 'nul:"/bin/ec\0ho"' 'newline:"/bin/echo", "a\nb"'; do
  n=${c%%:*}; nt_yaml $T/nt-$n.yaml "[${c#*:}]"
  nt $S -c $T/nt-$n.yaml check
  [ $rc != 0 ] && echo "$out" | grep -qF "notify.command must be a list of strings" \
    && ok "check refuses a notify.command with a $n in one of its strings" || { bad "check with a $n in notify.command (rc=$rc)"; echo "$out" | tail -3; }
done
# Where else a seat writes: a temp folder (one without roles.<id>.tmpdir inherits a TMPDIR the launcher cannot see,
# so the system's temp roots and the TMPDIR here are refused), by the program's path or by its real path; and a
# program with a second name, which a seat could change through the other.
printf '#!/bin/sh\n' > $NT/tmpprog; chmod 755 $NT/tmpprog; ln -sf $NT/tmpprog $NTB/link-tmp
printf '#!/bin/sh\n' > $NTW/hl; chmod 755 $NTW/hl; ln -f $NTW/hl $NTB/hard
for c in "tmpdir:$NT/tmpprog:is inside a temp folder" "tmplink:$NTB/link-tmp:is inside a temp folder" "hard:$NTB/hard:has more than one name"; do
  n=${c%%:*}; c=${c#*:}; p=${c%%:*}; w=${c#*:}
  nt_yaml $T/nt-$n.yaml "[$p]"
  nt $S -c $T/nt-$n.yaml check
  [ $rc != 0 ] && echo "$out" | grep -qF "notify.command: " && echo "$out" | grep -qF "$w" \
    && ok "check refuses a notify program that $w ($n)" || { bad "check with a notify program: $n (rc=$rc)"; echo "$out" | tail -3; }
done

# up records the notifier for em, from outside every seat, and every seat's settings deny Edit on the program.
nt_up_detached
[ "$rc" = 0 ] && [ -f "$nt_rec" ] && ruby -rjson -e 'r = JSON.parse(File.read(ARGV[0])); exit(r["command"] == [ARGV[1], "--topic", "team"] && r["timeout"] == 2 ? 0 : 1)' "$nt_rec" "$NTB/notifier" \
  && [ "$(fs_mode "$nt_rec")" = 600 ] && [ "$(fs_mode "$NTST/notify")" = 700 ] \
  && ok "up from outside every seat records em's notifier, owner-only, in the state folder" || { bad "up's notifier record (rc=$rc)"; echo "$out"; ls -la "$NTST/notify" 2>&1; cat "$nt_rec" 2>&1; }
grep -qF "Edit(/$NTB/notifier)" $NTST/settings/w1.json && grep -qF "Edit(/$(cd $NTST && pwd -P)/notify/**)" $NTST/settings/w1.json \
  && ok "every seat has an Edit deny on the notify program and on the notify record's folder" || bad "the notify denies in w1's settings"

# A send: the message is one argument, exactly as the launcher builds it, after the recorded argv.
echo ok > $NT/mode; rm -f "$NT/calls"
nt_send em 12 $nt_h1 gate-change
[ $rc = 0 ] && [ "$(cat $NT/calls)" = "--- 3
[--topic]
[team]
[acme/widgets PR #12 at 0123456 needs you: the gate changes]" ] && echo "$out" | grep -qF "notify: sent:" \
  && ok "notify runs the recorded program with the message as one last argument, as the launcher built it" || { bad "a notify send (rc=$rc)"; echo "$out"; cat $NT/calls; }
nt_send em 12 $nt_h1 gate-change
[ $rc = 0 ] && [ "$(nt_calls)" = 1 ] && echo "$out" | grep -qF "was sent already" \
  && ok "a second notify for the same PR, head and reason sends nothing and exits 0" || { bad "a second notify (rc=$rc, calls $(nt_calls))"; echo "$out"; }

# Refusals before any send: a role without may_merge, a reason off the list, and no TEAM_ROLE.
nt_send w1 12 $nt_h1 check-failed; r1=$rc; o1=$out
nt_send em 12 $nt_h1 bogus; r2=$rc; o2=$out
nt $S -c $T/nt.yaml notify 12 $nt_h1 merged; r3=$rc; o3=$out
[ $r1 != 0 ] && echo "$o1" | grep -qF "does not have may_merge: true" && [ $r2 != 0 ] && echo "$o2" | grep -qF "the reason must be one of" \
  && [ $r3 != 0 ] && echo "$o3" | grep -qF "TEAM_ROLE is not set" && [ "$(nt_calls)" = 1 ] \
  && ok "notify refuses a role without may_merge, a reason off the list, and a call with no TEAM_ROLE, sending nothing" || { bad "notify refusals ($r1 $r2 $r3)"; echo "$o1"; echo "$o2"; echo "$o3"; }

# A message refused: a repo.github that would make it start with '-' sends nothing, and the refusal is logged. One
# with a control character never gets that far: the team file is refused (repo.github must be owner/name).
nt_yaml $T/nt-dash.yaml "[$NTB/notifier, --topic, team]" "-evil/widgets"
nt TEAM_ROLE=em TEAM_CONFIG=$T/nt-dash.yaml $S -c $T/nt-dash.yaml notify 20 $nt_h1 merged; r1=$rc; o1=$out
nt_yaml $T/nt-ctl.yaml "[$NTB/notifier, --topic, team]" 'acme/wid\tgets'
nt TEAM_ROLE=em TEAM_CONFIG=$T/nt-ctl.yaml $S -c $T/nt-ctl.yaml notify 21 $nt_h1 merged; r2=$rc; o2=$out
[ $r1 != 0 ] && echo "$o1" | grep -qF "starts with '-'" && nt_log | grep -qxF "20	$nt_h1	merged	message-refused" \
  && [ $r2 != 0 ] && echo "$o2" | grep -qF "repo.github must be owner/name" && [ "$(nt_calls)" = 1 ] \
  && ok "a message that would start with '-' is not sent and is logged; a repo.github with a control character is refused" || { bad "a refused message ($r1 $r2)"; echo "$o1"; echo "$o2"; nt_log; }
# A message over 200 characters (tl on #879): repo.github sets no length, so a long owner and name pass the team
# file and reach the check.
nt_long=$(printf 'a%.0s' $(seq 1 90))/$(printf 'b%.0s' $(seq 1 90))
nt_yaml $T/nt-long.yaml "[$NTB/notifier, --topic, team]" "$nt_long"
nt TEAM_ROLE=em TEAM_CONFIG=$T/nt-long.yaml $S -c $T/nt-long.yaml notify 22 $nt_h1 outside-author
[ $rc != 0 ] && echo "$out" | grep -qF "longer than 200 characters" && nt_log | grep -qxF "22	$nt_h1	outside-author	message-refused" && [ "$(nt_calls)" = 1 ] \
  && ok "a message over 200 characters is not sent, and the refusal is logged" || { bad "a message over 200 characters (rc=$rc)"; echo "$out"; nt_log; }
# The record and the once-per-key ledger are the team's: a TEAM_STATE_DIR that disagrees with the team file's own
# state folder, which holds the team's state, is refused and not followed, so a record in another folder never runs;
# so is a team file other than the seat's own (TEAM_CONFIG as it started).
mkdir -p $NT/other/notify
printf '{"command":["/bin/sh","-c","echo ran > %s/other-ran"],"timeout":2}\n' $NT > $NT/other/notify/command.json
{ cat $T/nt.yaml; echo "state: $NTST"; } > $T/nt-own.yaml
nt TEAM_ROLE=em TEAM_CONFIG=$T/nt-own.yaml TEAM_STATE_DIR=$NT/other $S -c $T/nt-own.yaml notify 31 $nt_h1 merged; r1=$rc; o1=$out
nt TEAM_ROLE=em TEAM_CONFIG=$T/nt.yaml $S -c $T/nt-dash.yaml notify 32 $nt_h1 merged; r2=$rc; o2=$out
[ $r1 != 0 ] && echo "$o1" | grep -qF "refusing to notify for" && [ ! -e $NT/other-ran ] && [ $r2 != 0 ] && echo "$o2" | grep -qF "is not this seat's own" \
  && ok "notify refuses a state folder or a team file that disagrees with the seat's own, and runs no record from another folder" || { bad "notify with another state folder or team file ($r1 $r2)"; echo "$o1"; echo "$o2"; }
# A seat's shell has TEAM_CONFIG, as it has TEAM_ROLE: notify refuses without it, so a -c naming a team file whose
# state folder holds a record of its own never runs that record.
{ cat $T/nt.yaml; echo "state: $NT/other"; } > $T/nt-st.yaml
out=$(env -u TMUX -u TMUX_TMPDIR -u TEAM_CONFIG -u TEAM_STATE_DIR TEAM_ROLE=em TEAM_VIEW=0 $S -c $T/nt-st.yaml notify 34 $nt_h1 merged 2>&1 </dev/null); rc=$?
[ $rc != 0 ] && echo "$out" | grep -qF "TEAM_CONFIG is not set" && [ ! -e $NT/other-ran ] \
  && ok "notify refuses with TEAM_CONFIG unset, and runs no record from the folder another team file names" || { bad "notify with TEAM_CONFIG unset (rc=$rc)"; echo "$out"; }

# A notifier that forks a child and sleeps: both are stopped at the time limit (2s), the failure is logged, and
# status names it.
echo hang > $NT/mode; rm -f "$NT/child" "$NT/fg" "$NT/self"
t0=$(date +%s); nt_send em 13 $nt_h1 owner-question; t1=$(date +%s); sleep 1
nt_child=$(cat $NT/child 2>/dev/null); nt_fg=$(cat $NT/fg 2>/dev/null); nt_self=$(cat $NT/self 2>/dev/null)
[ $rc != 0 ] && [ $((t1 - t0)) -lt 15 ] && [ -n "$nt_child" ] && ! kill -0 "$nt_child" 2>/dev/null && [ -n "$nt_fg" ] && ! kill -0 "$nt_fg" 2>/dev/null && [ -n "$nt_self" ] && ! kill -0 "$nt_self" 2>/dev/null \
  && nt_log | grep -qxF "13	$nt_h1	owner-question	timeout" \
  && ok "a notifier that forks and sleeps is stopped at its time limit with its child, and the timeout is logged" || { bad "notify timeout (rc=$rc, $((t1 - t0))s)"; echo "$out"; nt_log; }
for p in "$nt_child" "$nt_fg" "$nt_self"; do [ -n "$p" ] && kill "$p" 2>/dev/null; done
nt $S -c $T/nt.yaml status
echo "$out" | grep -qF "NOTICE the last notification failed: PR #13, owner-question, at " && echo "$out" | grep -qF "(timeout)" \
  && ok "status names the notification that timed out" || { bad "status after a timed-out notification"; echo "$out" | tail -3; }

# A notifier that exits 1: logged, named by status until a later send succeeds, and not tried again within the hour.
echo fail > $NT/mode
nt_send em 14 $nt_h1 check-failed; r1=$rc
n=$(nt_calls); nt_send em 14 $nt_h1 check-failed; r2=$rc; o2=$out
nt $S -c $T/nt.yaml status; s1=$out
[ $r1 = 1 ] && nt_log | grep -qxF "14	$nt_h1	check-failed	1" && [ $r2 != 0 ] && echo "$o2" | grep -qF "at most once an hour" && [ "$(nt_calls)" = "$n" ] \
  && echo "$s1" | grep -qF "NOTICE the last notification failed: PR #14, check-failed" \
  && ok "a notifier that exits 1 is logged, named by status, and not tried again within the hour" || { bad "a failing notifier ($r1 $r2)"; echo "$o2"; nt_log; echo "$s1" | tail -2; }
echo ok > $NT/mode
nt_send em 15 $nt_h1 merged; r1=$rc
nt $S -c $T/nt.yaml status
[ $r1 = 0 ] && ! echo "$out" | grep -qF "NOTICE the last notification failed" && ok "a later send that succeeds clears status's notice" || { bad "the notice after a later send (rc=$r1)"; echo "$out" | tail -3; }
# The notifier's environment is a fixed one: PATH as the launcher sets it, LANG, and HOME from the user database,
# and nothing else of the caller's (another PATH or HOME, BASH_ENV, PERL5LIB or any other variable).
echo env > $NT/mode; rm -f "$NT/env"
nt TEAM_ROLE=em TEAM_CONFIG=$T/nt.yaml HOME=$NT/caller-home FOO830=caller BASH_ENV=$NT/bash-env PERL5LIB=$NT/plib "PATH=$NT/elsewhere:$PATH" $S -c $T/nt.yaml notify 33 $nt_h1 merged
echo ok > $NT/mode
[ $rc = 0 ] && grep -qx 'PATH=/usr/bin:/bin:/usr/sbin:/sbin' $NT/env && ! grep -q -e '^FOO830=' -e '^BASH_ENV=' -e '^PERL5LIB=' -e '^TEAM_ROLE=' -e "^HOME=$NT/caller-home\$" $NT/env && grep -q '^HOME=/' $NT/env \
  && ok "the notifier runs with a fixed environment, and none of the caller's variables" || { bad "the notifier's environment (rc=$rc)"; echo "$out"; cat $NT/env 2>&1 | head -20; }
# The program runs only while it is the file checked: another device and inode than the ones given, and it is not run.
n=$(nt_calls); nt_rgl=$(run_group_limited 5 $NT/rgl.out 1:1 $NTB/notifier msg)
[ "$nt_rgl" = "exit 126" ] && [ "$(nt_calls)" = "$n" ] && grep -qF "not the file that was checked" $NT/rgl.out \
  && ok "the notifier is not run when it is no longer the file that was checked" || { bad "run_group_limited with another file ($nt_rgl)"; cat $NT/rgl.out; }

# The team file's notify: changed after up: the recorded program runs, the new one does not.
nt_yaml $T/nt.yaml "[$NTB/notifier2, --topic, team]"
n=$(nt_calls); nt_send em 16 $nt_h1 merged
[ $rc = 0 ] && [ "$(nt_calls)" = $((n + 1)) ] && [ ! -e $NT/calls2 ] \
  && ok "with notify: changed after up, the recorded program runs and the new one does not" || { bad "notify after the team file changed (rc=$rc)"; echo "$out"; }
# up from a shell with TEAM_ROLE set (a seat's) starts em again but leaves the record as it was.
nt $S -c $T/nt.yaml down --yes em
cp "$nt_rec" $NT/rec-before
nt TEAM_ROLE=w1 $S -c $T/nt.yaml up --no-view em
[ $rc = 0 ] && cmp -s "$nt_rec" $NT/rec-before && echo "$out" | grep -qF "notify em: up runs inside a seat" \
  && ok "up from a shell with TEAM_ROLE set leaves the notifier record unchanged" || { bad "up from a seat and the notifier record (rc=$rc)"; echo "$out" | tail -3; }
# With the record and the team file naming different programs, every seat's settings deny Edit on both; and a
# linked program is denied as written and by its real path.
TEAM_STATE_DIR=$NTST ruby $SRC/lib/team_config.rb $T/nt.yaml settings w1 > $NT/w1-now.json 2>&1
ln -sf $NTB/notifier $NTB/lnk; nt_yaml $T/nt-lnk.yaml "[$NTB/lnk]"
TEAM_STATE_DIR=$NTST ruby $SRC/lib/team_config.rb $T/nt-lnk.yaml settings w1 > $NT/w1-lnk.json 2>&1
grep -qF "Edit(/$NTB/notifier)" $NT/w1-now.json && grep -qF "Edit(/$NTB/notifier2)" $NT/w1-now.json \
  && grep -qF "Edit(/$NTB/lnk)" $NT/w1-lnk.json && grep -qF "Edit(/$(cd $NTB && pwd -P)/notifier)" $NT/w1-lnk.json \
  && ok "every seat's settings deny Edit on the recorded program and the team file's, each as written and by real path" || { bad "the notify denies after notify.command changed"; grep -o 'Edit([^)]*notifier[^)]*)\|Edit([^)]*lnk)' $NT/w1-now.json $NT/w1-lnk.json; }
# The record is up's to write: the command it calls refuses from a shell with TEAM_ROLE set (a seat's).
TEAM_ROLE=w1 TEAM_STATE_DIR=$NTST ruby $SRC/lib/team_config.rb $T/nt.yaml notify_write_record > $NT/nwr.out 2>&1; rc=$?
[ $rc != 0 ] && cmp -s "$nt_rec" $NT/rec-before && grep -qF "TEAM_ROLE is set" $NT/nwr.out \
  && ok "the record's own command refuses to write it from a shell with TEAM_ROLE set" || { bad "notify_write_record with TEAM_ROLE set (rc=$rc)"; cat $NT/nwr.out; }
# The owner's up of em records the new program.
nt $S -c $T/nt.yaml down --yes em
nt_up_detached em
grep -qF "$NTB/notifier2" "$nt_rec" && ok "the owner's next up of em records the changed notify program" || { bad "the record after the owner's up (rc=$rc)"; cat "$nt_rec"; }

# The recorded program replaced by a link into a working folder: not run, and logged.
printf '#!/bin/sh\necho ran > %s/evil-ran\n' $NT > $NT/proj/evil; chmod 755 $NT/proj/evil
mv $NTB/notifier2 $NTB/notifier2.real; ln -s $NT/proj/evil $NTB/notifier2
nt_send em 17 $nt_h1 merged
[ $rc != 0 ] && [ ! -e $NT/evil-ran ] && nt_log | grep -qxF "17	$nt_h1	merged	program-refused" && echo "$out" | grep -qF "is inside the working folder of em" \
  && ok "a recorded program replaced by a link into a working folder is not run, and the refusal is logged" || { bad "a recorded program linked into a worktree (rc=$rc)"; echo "$out"; nt_log; }
rm -f "$NTB/notifier2"; mv $NTB/notifier2.real $NTB/notifier2

nt $S -c $T/nt.yaml down --yes
[ -S "$NTST/tmux/server" ] && tmux -S "$NTST/tmux/server" has-session 2>/dev/null && bad "the notify team's server is still running after down"
rm -rf "$NTB" "$NTW"
e2e_end=notify # the last line: test/e2e.sh checks that the file ran to here
