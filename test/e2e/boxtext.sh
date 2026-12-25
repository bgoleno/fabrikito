# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# say and a box that holds text (#212): the refusal is logged with its class and no text, a repeat of a
# refused text is refused as a repeat, one notice per seat shows in status, the records go when the box
# is seen empty (the resend after the remedy is not blocked), and `flush` submits a fragment say itself
# left, and nothing else. Its own team (tx), on the same tmux server, in a state folder of its own.
echo "--- say: a box that holds text (#212)"
roles=""
for r in em n1 n2 n3 bl f1 f2 f3 f4 f5 fsh sec ctl; do roles="$roles  $r: { title: Seat $r, workdir: { type: project, path: $T/proj }, prompt_text: \"$r prompt\" }
"; done
# sec2 holds the triage folder beside sec (roles.sec2.triage, #343); ctl holds none, the control for #492.
roles="$roles  sec2: { title: Seat sec2, workdir: { type: project, path: $T/proj }, prompt_text: \"sec2 prompt\", triage: true }
"
cat > $T/tx.yaml <<Y
team: tx
repo: { path: $T/repo, github: local/origin.git }
project: { name: TestBoard, url: "https://github.com/users/x/projects/9" }
storage: { volume: $VOL, root: $ROOT }
sessions: { tmux_server: default, prefix: tx, claude: { wrapper: $T/bin/wrap } }
roles:
$roles
Y
for r in n1 n2 n3; do echo prefill > $T/fake-$r-mode.txt; done
echo below > $T/fake-bl-mode.txt
# A state folder of its own for this area (#694): $T/state's record names the run's first team file, and up
# refuses a TEAM_STATE_DIR whose record names another one. Put back at the end of the area, so no later
# area sees it.
TXS=$T/state-tx; TEAM_STATE_DIR=$TXS
TEAM_VIEW=0 $S -c $T/tx.yaml up --no-view >/dev/null 2>&1; sleep 2
RL=$TXS/say-refusals.log; : > $RL
# txsay <to> <message>: a say from em; sets out and rc.
txsay() { out=$(TEAM_ROLE=em $S -c $T/tx.yaml say "$1" "$2" 2>&1); rc=$?; sleep 0.5; }
touch $T/keys-n1.log; kn=$(wc -c < $T/keys-n1.log)
txsay n1 "BOXSENT first text"
[ $rc -ne 0 ] && echo "$out" | grep -qF "input box" && ! echo "$out" | grep -qF "exact text" \
  && [ "$(tail -1 $RL | cut -f2-4)" = "em	n1	box-text" ] && ! grep -qF BOXSENT $RL \
  && tail -1 $TXS/messages.log | grep -q "	n1	NOT-DELIVERED	BOXSENT first text$" \
  && ok "a refusal for a box that holds text is logged with its class, sender and receiver, and no text, besides the NOT-DELIVERED line" || { bad "the box-text refusal is logged with a reason (rc=$rc)"; echo "$out"; cat $RL; }
echo "$out" | grep -qF "flush n1" && ! echo "$out" | grep -qF "and clear it" \
  && ok "the refusal names the remedy, flush, and no longer tells a seat to clear another's box" || { bad "the refusal's remedy"; echo "$out"; }
txsay n1 "BOXSENT first text"
[ $rc -ne 0 ] && echo "$out" | grep -qF "exact text" && echo "$out" | grep -qF "do not resend" && echo "$out" | grep -qF "do not loop" \
  && [ "$(tail -1 $RL | cut -f2-4)" = "em	n1	box-text-repeat" ] \
  && ok "a repeat of the refused text within the window is refused as a repeat, saying so, and logged as that class" || { bad "the repeat of a refused text"; echo "$out"; cat $RL; }
txsay n1 "BOXSENT another text"
[ $rc -ne 0 ] && ! echo "$out" | grep -qF "exact text" && [ "$(tail -1 $RL | cut -f4)" = "box-text" ] \
  && ok "a different text to the same seat is refused for the box, not as a repeat" || { bad "a different text is not a repeat"; echo "$out"; cat $RL; }
# One notice per seat, in status, however many sends are refused: below the threshold there is none.
ns=$($S -c $T/tx.yaml status 2>&1 | grep -c '^NOTICE n1')
[ "$ns" = 1 ] && ok "after 3 refusals status shows a notice for n1" || { bad "no notice after 3 refusals (count=$ns)"; $S -c $T/tx.yaml status 2>&1 | tail -3; }
for i in 1 2 3 4; do txsay n1 "BOXSENT more $i"; done
st=$($S -c $T/tx.yaml status 2>&1)
[ "$(echo "$st" | grep -c '^NOTICE n1')" = 1 ] && echo "$st" | grep '^NOTICE n1' | grep -qF "as of the last refusal" && ! echo "$st" | grep -q '^NOTICE n[23]' \
  && ok "after 7 refusals there is still one notice for n1 (not one per send), it says as of the last refusal, and no other seat has one" || { bad "one notice per seat"; echo "$st" | tail -4; }
# The notice says when, as local times, on both platforms (#377: date -r takes a file on GNU date).
tre='[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}'
echo "$st" | grep '^NOTICE n1' | grep -qE "refused between $tre and $tre " && ok "the box notice in status gives the first and last refusal as times" || { bad "the times in the box notice"; echo "$st" | grep '^NOTICE n1'; }
txsay n2 "BOXSENT n2 once"
[ "$($S -c $T/tx.yaml status 2>&1 | grep -c '^NOTICE n2')" = 0 ] && ok "one refusal to n2 shows no notice" || bad "a notice after one refusal"
[ "$(wc -c < $T/keys-n1.log)" = "$kn" ] && ok "no key reached the seat whose box held text, through all the refusals" || bad "keys reached n1"
# Other refusals are not counted: a seat with a list below its box (not recognised as ready).
txsay bl "BOXSENT bl"; txsay bl "BOXSENT bl"
[ $rc -ne 0 ] && echo "$out" | grep -qF "not recognised" && ! echo "$out" | grep -qF "exact text" && [ ! -e $TXS/say/box-bl ] && ! cut -f3 $RL | grep -qx bl \
  && ok "a refusal that is not a box with text (a screen not recognised) is neither counted nor treated as a repeat" || { bad "other refusals stay as they were"; echo "$out"; cat $RL; }
# The records are private: the hash is in a 600 file in a 700 folder, and in no log.
[ "$(fs_mode $TXS/say)" = 700 ] && [ "$(fs_mode $TXS/say/box-n1)" = 600 ] && ! grep -qiE '^hash=|hash=[0-9a-f]{16}' $TXS/messages.log $RL \
  && ok "the refusal records are mode 600 in a mode 700 folder, and the hash is in no log" || { bad "the refusal records are private"; ls -l $TXS/say | head; }
# A link put at a record's name is replaced, never written through.
echo keep > $T/linktarget; rm -f "$TXS/say/box-n3"; ln -s $T/linktarget $TXS/say/box-n3
txsay n3 "BOXSENT n3"
[ "$(cat $T/linktarget)" = keep ] && [ ! -L $TXS/say/box-n3 ] && ok "a link at a refusal record's name is replaced by the record, not written through" || { bad "a link at the record's name"; cat $T/linktarget; }
# The records go when the box is seen empty: the resend after the remedy is not blocked (tl on #212).
# n2 holds a draft; the owner clears it; the very same text goes at once.
txsay n2 "BOXSENT n2 twice"; txsay n2 "BOXSENT n2 twice"
echo "$out" | grep -qF "exact text" && ok "the same text to n2 twice is refused as a repeat" || { bad "n2's repeat"; echo "$out"; }
tmux send-keys -t '=tx-n2:' C-u; sleep 0.5
txsay n2 "BOXSENT n2 twice"
[ $rc -eq 0 ] && tmux capture-pane -p -t '=tx-n2:' | grep -qF "❯ [from em] BOXSENT n2 twice" && [ ! -e $TXS/say/box-n2 ] \
  && ok "after the box is cleared, the same text goes at once, and its refusal record is gone" || { bad "the resend after the remedy"; echo "$out"; ls $TXS/say; }
[ ! -e $TXS/say/paste-n2 ] && ok "a delivered message leaves no paste record" || bad "a paste record after a delivery"
# flush: a fragment say itself left. The record is what say writes before a paste (white box here: the
# stand-in cannot be made to lose half a paste); the box text is typed in, since flush goes by its text.
frag() { # frag <role> <box text> <record label> <record body>
  tmux send-keys -t "=tx-$1:" C-u; sleep 0.3
  [ -z "$2" ] || tmux send-keys -t "=tx-$1:" -l "$2"; sleep 0.4
  mkdir -p -m 700 $TXS/say; printf '%s\n%s\n%s\n%s' qa "$(date +%s)" "$3" "$4" > $TXS/say/paste-$1
}
flushed() { touch $T/keys-$1.log; kk=$(wc -c < $T/keys-$1.log); fo=$(TEAM_ROLE=em $S -c $T/tx.yaml flush "$1" 2>&1); frc=$?; sleep 0.7; }
frag f1 "[from qa]" "[from qa] " "qa verdict PR 305: ready"
flushed f1
[ $frc -eq 0 ] && echo "$fo" | grep -qF "a fragment of a message from qa" && echo "$fo" | grep -qF "ask qa to resend" \
  && tmux capture-pane -p -t '=tx-f1:' | grep -qF "❯ [from qa]" && [ ! -e $TXS/say/paste-f1 ] && tail -1 $TXS/messages.log | grep -q "	em	f1	FLUSHED	\[flush\]$" \
  && [ "$(tail -c +$((kk + 1)) $T/keys-f1.log | od -An -c | tr -d ' \n')" = '\r' ] \
  && ok "flush submits a label left alone, with one Enter, says it was a fragment from qa, drops the record, logs [flush]" || { bad "flush of a label alone (rc=$frc)"; echo "$fo"; tail -2 $TXS/messages.log; }
frag f2 "[from qa] qa verdict PR" "[from qa] " "qa verdict PR 305: ready, see the comment for the head and the gate"
flushed f2
[ $frc -eq 0 ] && echo "$fo" | grep -qF "a fragment of a message from qa" && tmux capture-pane -p -t '=tx-f2:' | grep -qF "❯ [from qa] qa verdict PR" \
  && ok "flush submits the start of a recorded message (the 23 characters of the field-test case)" || { bad "flush of a fragment (rc=$frc)"; echo "$fo"; }
frag f3 "[from qa] qa verdict PR 305: ready" "[from qa] " "qa verdict PR 305: ready"
flushed f3
[ $frc -eq 0 ] && echo "$fo" | grep -qF "the whole message from qa" && ok "flush submits a whole recorded message and says so" || { bad "flush of the whole record (rc=$frc)"; echo "$fo"; }
echo "$fo" | grep -qE "from qa \(at $tre\)" && ok "flush says when the message it submits was sent, as a time" || { bad "the time in flush's message"; echo "$fo"; }
frag f4 "my own words, typed by someone" "[from qa] " "qa verdict PR 305: ready"
flushed f4
[ $frc -ne 0 ] && echo "$fo" | grep -qF "not touched" && tmux capture-pane -p -t '=tx-f4:' | grep -qF "my own words, typed by someone" \
  && [ "$(wc -c < $T/keys-f4.log)" = "$kk" ] && tail -1 $TXS/messages.log | grep -q "	f4	NOT-FLUSHED	\[flush\]$" \
  && ok "flush refuses text someone typed: the box is unchanged, no key reached the seat, and the line says NOT-FLUSHED" || { bad "flush of typed text (rc=$frc)"; echo "$fo"; }
rm -f "$TXS/say/paste-f5"; tmux send-keys -t '=tx-f5:' -l "[from qa] qa verdict PR"; sleep 0.4
flushed f5
[ $frc -ne 0 ] && echo "$fo" | grep -qF "no record" && tmux capture-pane -p -t '=tx-f5:' | grep -qF "[from qa] qa verdict PR" && [ "$(wc -c < $T/keys-f5.log)" = "$kk" ] \
  && ok "flush refuses a box say has no record of leaving text in, and touches nothing" || { bad "flush without a record (rc=$frc)"; echo "$fo"; }
tmux kill-session -t '=tx-fsh' 2>/dev/null; tmux new-session -d -s tx-fsh 'sleep 600'
printf '%s\n%s\n%s\n%s' qa "$(date +%s)" "[from qa] " "x" > $TXS/say/paste-fsh
fo=$(TEAM_ROLE=em $S -c $T/tx.yaml flush fsh 2>&1); frc=$?
[ $frc -ne 0 ] && echo "$fo" | grep -qF "no claude process" && ok "flush refuses a seat whose pane is at a shell, as say does" || { bad "flush at a shell (rc=$frc)"; echo "$fo"; }
tmux kill-session -t '=tx-fsh' 2>/dev/null
# The box changes between flush's check and its Enter: a tmux stand-in changes the box on the second read.
frag f5 "[from qa]" "[from qa] " "qa verdict PR"
mkdir -p $T/fshim && printf '#!/bin/sh\nv=$1; [ "$v" = -S ] && v=$3\nn=$(cat %s/fshim.n 2>/dev/null || echo 0)\nif [ "$v" = capture-pane ]; then n=$((n+1)); echo $n > %s/fshim.n; [ $n = 2 ] && %s send-keys -t "=tx-f5:" -l " typed in between"; fi\nexec %s "$@"\n' $T $T "$(command -v tmux)" "$(command -v tmux)" > $T/fshim/tmux && chmod +x $T/fshim/tmux
rm -f "$T/fshim.n"; touch $T/keys-f5.log; kk=$(wc -c < $T/keys-f5.log)
fo=$(PATH=$T/fshim:$PATH TEAM_ROLE=em $S -c $T/tx.yaml flush f5 2>&1); frc=$?; sleep 0.5
[ $frc -ne 0 ] && echo "$fo" | grep -qF "changed between" && ! tail -c +$((kk + 1)) $T/keys-f5.log | LC_ALL=C grep -q $'\r' \
  && ok "flush sends no Enter when the box changed between its check and the Enter" || { bad "flush with the box changing (rc=$frc)"; echo "$fo"; tail -c +$((kk + 1)) $T/keys-f5.log | od -c | head -3; }
# The resend limit is per text (tl on #292): two senders interleaved, or one sender alternating two texts,
# do not hide each other's repeats.
txsayas() { out=$(TEAM_ROLE=$1 $S -c $T/tx.yaml say "$2" "$3" 2>&1); rc=$?; sleep 0.5; }
txsayas em n1 "INTERLEAVED text X"; txsayas f1 n1 "INTERLEAVED text Y"; txsayas em n1 "INTERLEAVED text X"
[ $rc -ne 0 ] && echo "$out" | grep -qF "exact text" && [ "$(tail -1 $RL | cut -f2-4)" = "em	n1	box-text-repeat" ] \
  && ok "a resend is refused as a repeat although another sender's text was refused in between" || { bad "interleaved senders (rc=$rc)"; echo "$out"; tail -3 $RL; }
txsayas em n1 "ALTERNATE text A"; txsayas em n1 "ALTERNATE text B"; txsayas em n1 "ALTERNATE text A"
[ $rc -ne 0 ] && echo "$out" | grep -qF "exact text" && [ "$(tail -1 $RL | cut -f4)" = "box-text-repeat" ] \
  && ok "a resend is refused as a repeat when one sender alternates two texts" || { bad "alternating texts (rc=$rc)"; echo "$out"; tail -3 $RL; }
# A link to a folder at a record's name: nothing is moved into the folder, and the refusal goes out as before.
mkdir -p $T/linkdir; rm -rf "$TXS/say/box-n3"; ln -s $T/linkdir $TXS/say/box-n3
txsayas em n3 "FOLDERLINK text"
[ $rc -ne 0 ] && echo "$out" | grep -qF "input box" && [ -z "$(ls -A $T/linkdir)" ] && [ -z "$(find $TXS/say -name '.put.*')" ] \
  && ok "a link to a folder at a record's name receives nothing, leaves no temporary file, and the refusal goes out as before" || { bad "a link to a folder at a record's name (rc=$rc)"; echo "$out"; ls -A $T/linkdir; ls -a $TXS/say; }
rm -f "$TXS/say/box-n3"
# A message to or from sec leaves no body and no hash in say's state (sec on #292): the box holds text, the
# say is refused, and neither the record nor the box state holds the sentinel or a hash of it.
echo prefill > $T/fake-sec-mode.txt
tmux kill-session -t '=tx-sec:' 2>/dev/null; TEAM_VIEW=0 $S -c $T/tx.yaml up --no-view >/dev/null 2>&1; sleep 2
txsay sec "SECSENTINEL-292 body"; txsay sec "SECSENTINEL-292 body"
[ $rc -ne 0 ] && ! echo "$out" | grep -qF "exact text" && [ "$(tail -1 $RL | cut -f4)" = "box-text" ] \
  && ! grep -rqF SECSENTINEL $TXS/say $RL && ! grep -q '^hash=.' $TXS/say/box-sec 2>/dev/null \
  && ok "a say to sec that is refused for the box leaves no body and no hash in say's state, and is not refused as a repeat" || { bad "a refused say to sec leaves nothing (rc=$rc)"; echo "$out"; ls $TXS/say; cat $TXS/say/box-sec 2>/dev/null; }
# Every role that holds the triage folder (#492), not sec alone: a refused say to sec2 leaves no body and no
# hash in say's state, while the same to ctl (no triage folder) leaves a hash and is refused as a repeat. Then,
# with both boxes empty and the label's paste failing (the record stays), sec2's paste record keeps the
# label only, and ctl's the body as well. The shim reads the command after say's -S <socket> (#319).
echo prefill > $T/fake-sec2-mode.txt; echo prefill > $T/fake-ctl-mode.txt
for r in sec2 ctl; do tmux kill-session -t "=tx-$r:" 2>/dev/null; done; TEAM_VIEW=0 $S -c $T/tx.yaml up --no-view >/dev/null 2>&1; sleep 2
txsay sec2 "SEC2SENTINEL-492 body"; txsay sec2 "SEC2SENTINEL-492 body"
[ $rc -ne 0 ] && ! echo "$out" | grep -qF "exact text" && [ "$(tail -1 $RL | cut -f3-4)" = "sec2	box-text" ] && [ -f $TXS/say/box-sec2 ] \
  && ! grep -rqF SEC2SENTINEL $TXS/say $RL && ! grep -q '^seen ' $TXS/say/box-sec2 \
  && ok "a say to a second triage role that is refused for the box leaves no body and no hash in say's state, and is not refused as a repeat (#492)" || { bad "a refused say to a second triage role leaves nothing (#492, rc=$rc)"; echo "$out"; cat $TXS/say/box-sec2 2>/dev/null; }
txsay ctl "CTLTEXT-492 body"; txsay ctl "CTLTEXT-492 body"
[ $rc -ne 0 ] && echo "$out" | grep -qF "exact text" && grep -q '^seen ' $TXS/say/box-ctl \
  && ok "the control: a say to a role that holds no triage folder, refused for the box, keeps its hash and is refused as a repeat (#492)" || { bad "the control's refused say (#492, rc=$rc)"; echo "$out"; cat $TXS/say/box-ctl 2>/dev/null; }
mkdir -p $T/pfshim && printf '#!/bin/sh\nv=$1; [ "$v" = -S ] && v=$3\n[ "$v" = paste-buffer ] && exit 1\nexec %s "$@"\n' "$(command -v tmux)" > $T/pfshim/tmux && chmod +x $T/pfshim/tmux
for r in sec2 ctl; do tmux send-keys -t "=tx-$r:" C-u; done; sleep 0.5
pfsay() { out=$(PATH=$T/pfshim:$PATH TEAM_ROLE=em $S -c $T/tx.yaml say "$1" "$2" 2>&1); rc=$?; sleep 0.5; }
pfsay sec2 "SEC2SENTINEL-492 paste"; r2=$rc; o2=$out; pfsay ctl "CTLTEXT-492 paste"
[ $r2 -ne 0 ] && echo "$o2" | grep -qF "could not paste" && [ "$(sed -n 3p $TXS/say/paste-sec2)" = "[from em] " ] && [ -z "$(sed -n '4,$p' $TXS/say/paste-sec2)" ] \
  && ! grep -rqF SEC2SENTINEL $TXS/say && [ $rc -ne 0 ] && [ "$(sed -n '4,$p' $TXS/say/paste-ctl)" = "CTLTEXT-492 paste" ] \
  && ok "the paste record of a say to a second triage role keeps the label only, and the control's keeps its body (#492)" || { bad "paste records of a second triage role and the control (#492)"; echo "$o2"; echo "$out"; cat $TXS/say/paste-sec2 $TXS/say/paste-ctl 2>/dev/null; }
rm -f "$TXS/say/paste-sec2" "$TXS/say/paste-ctl"
# The refusals' log is never appended to through a second name (a hard link), as the message log (#216).
mv $RL $RL.keep; printf 'other name\n' > $T/rl-sent; cp $T/rl-sent $T/rl-sent.want; ln $T/rl-sent $RL
txsay n1 "HARDLINK text"
[ $rc -ne 0 ] && echo "$out" | grep -qF "input box" && cmp -s $T/rl-sent $T/rl-sent.want \
  && ok "a hard link at say-refusals.log is not appended to, and the refusal goes out as before" || { bad "say-refusals.log through a hard link (rc=$rc)"; echo "$out"; cat $T/rl-sent; }
rm -f "$RL"; mv "$RL.keep" "$RL"
# A link count say cannot read while the message log is there is taken as a second name (sec on #387):
# a stat that fails, first on PATH. say writes no line, and says why.
mkdir -p $T/nostat2; printf '#!/bin/sh\nexit 1\n' > $T/nostat2/stat; chmod +x $T/nostat2/stat
n0=$(wc -l < $TXS/messages.log)
out=$(PATH=$T/nostat2:$PATH TEAM_ROLE=em $S -c $T/tx.yaml say n1 "NOSTAT text" 2>&1); rc=$?; sleep 0.5
[ $rc -ne 0 ] && [ "$(wc -l < $TXS/messages.log)" = "$n0" ] && ! grep -qF "NOSTAT text" $TXS/messages.log && echo "$out" | grep -qF "a symlink, a FIFO or a hard link" \
  && ok "say with a link count it cannot read for messages.log writes no line there and says why" || { bad "say with an unreadable link count (rc=$rc)"; echo "$out"; }
# A GNU stat first on PATH on macOS (#550) reads the link counts as the system's stat does: say takes the
# logs as they are, so its refusal for the box goes out and is logged, as with the system's stat.
gnu_stat $T/gnustat2; r0=$(wc -l < $RL)
out=$(PATH=$T/gnustat2:$PATH TEAM_ROLE=em $S -c $T/tx.yaml say n1 "GNUSTAT text" 2>&1); rc=$?; sleep 0.5
[ $rc -ne 0 ] && echo "$out" | grep -qF "input box" && ! echo "$out" | grep -qF "a symlink, a FIFO or a hard link" && [ "$(wc -l < $RL)" -eq $((r0 + 1)) ] && [ "$(tail -1 $RL | cut -f2-4)" = "em	n1	box-text" ] \
  && ok "say with a GNU stat first on PATH reads the logs' link counts: the refusal for the box goes out and is logged" || { bad "say with a GNU stat first on PATH (rc=$rc)"; echo "$out"; tail -2 $RL; }
# And it still sees a second name (#565): the count the layer reads in GNU's form, once the BSD form fails,
# is the real one, so a hard link at messages.log is refused as with the system's stat, and the file behind
# the other name comes out byte for byte as it went in.
printf 'other name\n' > $T/ml-sent; cp $T/ml-sent $T/ml-sent.want
mv $TXS/messages.log $TXS/messages.log.keep && ln $T/ml-sent $TXS/messages.log
[ $TXS/messages.log -ef $T/ml-sent ]; linked=$? # the link was made: the case means nothing otherwise
out=$(PATH=$T/gnustat2:$PATH TEAM_ROLE=em $S -c $T/tx.yaml say n1 "GNUSTAT hardlink text" 2>&1); rc=$?; sleep 0.5
rm "$TXS/messages.log" && mv "$TXS/messages.log.keep" "$TXS/messages.log"
[ $linked = 0 ] && [ $rc -ne 0 ] && echo "$out" | grep -F "$TXS/messages.log" | grep -qF "a symlink, a FIFO or a hard link" && cmp -s $T/ml-sent $T/ml-sent.want && ! grep -qF "GNUSTAT hardlink text" $TXS/messages.log \
  && ok "say with a GNU stat first on PATH refuses a hard link at messages.log and leaves the other name's file as it was" || { bad "say through a hard-linked messages.log with a GNU stat first on PATH (rc=$rc)"; echo "$out"; cat $T/ml-sent; }
# With no shasum, the repeat refusal still works: the layer hashes with sha256sum on Linux (#377).
if [ "$FAB_OS" = linux ]; then
  mkdir -p $T/noshasum; printf '#!/bin/sh
exit 127
' > $T/noshasum/shasum; chmod +x $T/noshasum/shasum # portable-ok: a stand-in and a case for the layer's fallback when shasum is missing
  txsaynosha() { out=$(PATH=$T/noshasum:$PATH TEAM_ROLE=em $S -c $T/tx.yaml say "$1" "$2" 2>&1); rc=$?; sleep 0.5; }
  txsaynosha n1 "NOSHASUM text"; txsaynosha n1 "NOSHASUM text"
  [ $rc -ne 0 ] && echo "$out" | grep -qF "exact text" && ok "with no shasum, a repeat of a refused text is still refused as a repeat" || { bad "the repeat refusal with no shasum (rc=$rc)"; echo "$out"; } # portable-ok: a stand-in and a case for the layer's fallback when shasum is missing
else
  skip "with no shasum, a repeat of a refused text is still refused as a repeat" "Linux only: macOS has shasum, which the layer uses there" # portable-ok: a stand-in and a case for the layer's fallback when shasum is missing
fi
$S -c $T/tx.yaml down --yes >/dev/null 2>&1
# say all tries every seat (#289): ba1's box holds text, ba2 and ba3 are ready, ba4 is down (never started).
# The ready ones get the message; ba1 and ba4 are each named with the reason, as a say to that seat alone
# names it; the exit is 1; and the log has one line per seat but the sender, in roster order, whose
# recipient is all:<role>, each NOT-DELIVERED line ending in the reason. A team and a state folder of its own.
roles=""
for r in em ba1 ba2 ba3 ba4; do roles="$roles  $r: { title: Seat $r, workdir: { type: project, path: $T/proj }, prompt_text: \"$r prompt\" }
"; done
cat > $T/sy.yaml <<Y
team: sy
repo: { path: $T/repo, github: local/origin.git }
project: { name: TestBoard, url: "https://github.com/users/x/projects/9" }
storage: { volume: $VOL, root: $ROOT }
sessions: { tmux_server: default, prefix: sy, claude: { wrapper: $T/bin/wrap } }
roles:
$roles
Y
echo prefill > $T/fake-ba1-mode.txt
TEAM_STATE_DIR=$T/state-sayall # its own: tmpdir.sh's team ta owns $T/state-ta, and up refuses another's folder
taup=$(TEAM_VIEW=0 $S -c $T/sy.yaml up --no-view ba1 ba2 ba3 2>&1); taurc=$?; sleep 2
TAL=$T/state-sayall/messages.log; touch $TAL; n=$(wc -l < $TAL)
out=$(TEAM_ROLE=em $S -c $T/sy.yaml say all "SAYALL-289 to every seat" 2>&1); rc=$?; sleep 1
ta_got() { keytext $T/keys-$1.log 2>/dev/null | grep -qF "[from em] SAYALL-289 to every seat"; }
[ $taurc = 0 ] && [ $rc = 1 ] && ta_got ba2 && ta_got ba3 && ! ta_got ba1 && ! ta_got ba4 \
  && echo "$out" | grep -qF "not delivered: the input box of ba1 is not empty" && echo "$out" | grep -qxF "not delivered: ba4 is down (sy-ba4)" \
  && ok "say all delivers to the ready seats, names a seat whose box holds text and a seat that is down with their reasons, and exits 1 (#289)" \
  || { bad "say all with a seat that is not ready and a seat that is down (rc=$rc)"; echo "$out"; echo "up (rc=$taurc):"; echo "$taup"; }
tal=$(tail -n +$((n + 1)) $TAL)
[ "$(printf '%s\n' "$tal" | wc -l | tr -d ' ')" = 4 ] && [ "$(printf '%s\n' "$tal" | cut -f2-5)" = "em	all:ba1	NOT-DELIVERED	SAYALL-289 to every seat
em	all:ba2	delivered	SAYALL-289 to every seat
em	all:ba3	delivered	SAYALL-289 to every seat
em	all:ba4	NOT-DELIVERED	SAYALL-289 to every seat" ] \
  && printf '%s\n' "$tal" | sed -n 1p | cut -f6- | grep -q '^the input box of ba1 is not empty' && [ "$(printf '%s\n' "$tal" | sed -n 4p | cut -f6-)" = "ba4 is down (sy-ba4)" ] \
  && [ -z "$(printf '%s\n' "$tal" | sed -n 2,3p | cut -f6-)" ] \
  && ok "say all logs one line per seat, all:<role>, delivered or NOT-DELIVERED with the reason (#289)" || { bad "say all's log lines per seat"; printf '%s\n' "$tal"; }
# Each line whole (sec on #800): another append to the log while say all runs (here a ruby appender,
# as the SendMessage hook writes, one whole line a write) lands between say's lines, never inside one. A line
# written in parts, with a ruby run for the reason's escaping between them, was split every time. The lines
# here are under 1 KB; the case after this one has longer ones (#803).
n=$(wc -l < $TAL); touch $T/sayall-go
ruby -e 'f = File.open(ARGV[0], "a"); while File.exist?(ARGV[1]); f.syswrite("APPENDER\n"); sleep 0.001; end' $TAL $T/sayall-go &
apid=$!; sleep 0.3
out=$(TEAM_ROLE=em $S -c $T/sy.yaml say all "SAYALL-289 beside another writer" 2>&1); rc=$?
rm -f "$T/sayall-go"; wait $apid
tal=$(tail -n +$((n + 1)) $TAL | grep -v -x APPENDER)
[ $rc = 1 ] && [ "$(printf '%s\n' "$tal" | wc -l | tr -d ' ')" = 4 ] && [ "$(tail -n +$((n + 1)) $TAL | grep -c -x APPENDER)" -gt 0 ] \
  && [ "$(printf '%s\n' "$tal" | sed -n 4p | cut -f2-)" = "em	all:ba4	NOT-DELIVERED	SAYALL-289 beside another writer	ba4 is down (sy-ba4)" ] \
  && [ -z "$(printf '%s\n' "$tal" | grep -v -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}	em	all:ba[1-4]	(delivered|NOT-DELIVERED)	SAYALL-289 beside another writer(	[^	]+)?$')" ] \
  && ok "say all writes each log line whole while another writer appends to the log (sec on #800)" || { bad "say all's log lines beside another writer (rc=$rc)"; tail -n +$((n + 1)) $TAL | grep -v -x APPENDER; }
# A record over 1 KB (#803): bash 3.2 wrote it in 1 KB pieces, and the appender's lines landed inside it (on
# macOS a 4000-byte line was whole 5 times in 100). say now writes each record in one write, so every line
# is either the appender's or one of say's, whole: a say to one seat (ba4, down, so the record is all there
# is to it), five times, and a say all, whose four lines are one write. The appender does not sleep: the
# pieces go out microseconds apart, and with even a 0.1 ms sleep between its lines the old code's 4000-byte
# line was whole 100 times in 100. Its count is capped, so a run that dies here cannot fill the volume.
big="LONG803-$(ruby -e 'print "x" * 4000')"
n=$(wc -l < $TAL); touch $T/sayall-go
ruby -e 'f = File.open(ARGV[0], "a"); i = 0; while File.exist?(ARGV[1]) && (i += 1) < 3_000_000; f.syswrite("APPENDER\n"); end' $TAL $T/sayall-go &
apid=$!; sleep 0.3
lrcs=""
for i in 1 2 3 4 5; do TEAM_ROLE=em $S -c $T/sy.yaml say ba4 "$big" >/dev/null 2>&1; lrcs="$lrcs$?"; done
TEAM_ROLE=em $S -c $T/sy.yaml say all "$big" >/dev/null 2>&1; lrcs="$lrcs$?"
rm -f "$T/sayall-go"; wait $apid
tal=$(tail -n +$((n + 1)) $TAL | grep -v -x APPENDER)
ldate='[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}'
[ "$lrcs" = 111111 ] && [ "$(tail -n +$((n + 1)) $TAL | grep -c -x APPENDER)" -gt 0 ] && [ "$(printf '%s\n' "$tal" | wc -l | tr -d ' ')" = 9 ] \
  && [ "$(printf '%s\n' "$tal" | grep -c -E "^$ldate	em	ba4	NOT-DELIVERED	$big\$")" = 5 ] \
  && [ "$(printf '%s\n' "$tal" | grep -c -E "^$ldate	em	all:ba[1-4]	(delivered|NOT-DELIVERED)	$big(	[^	]+)?\$")" = 4 ] \
  && ok "say writes a log record over 1 KB whole, to one seat and to all, while another writer appends to the log (#803)" \
  || { bad "say's log records over 1 KB beside another writer (statuses $lrcs)"; tail -n +$((n + 1)) $TAL | grep -v -x APPENDER | cut -c1-120; }
$S -c $T/sy.yaml down --yes >/dev/null 2>&1
TEAM_STATE_DIR=$T/state
e2e_end=boxtext # the last line: test/e2e.sh checks that the file ran to here
