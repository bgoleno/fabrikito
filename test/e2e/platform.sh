# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# The platform layer (#376): lib/platform.sh (through test/e2e/lib.sh) and lib/platform.rb. Each helper
# matches this platform's raw form, prints only on success, and fails with nothing on standard output;
# fabrikito refuses an unknown platform before it reads a team file. A case for the other platform's raw
# form is a counted skip. Starts no seat and leaves nothing for later areas.
echo "--- platform layer"
PF=$T/platform; mkdir -p $PF
PFRB="ruby $SRC/lib/platform.rb"
# Each skip of this area also goes to a file, so the last case can check what it printed.
pf_skip() { { skip "$1" "$2"; } >> $PF/skips; tail -1 $PF/skips; }
pf_skips0=$skipn
pf_f=$PF/file; printf 'hello\nworld\n' > $pf_f; ln $pf_f $PF/file2; chmod 640 $pf_f
pf_none=$PF/not-there
case $FAB_OS in macos | linux) ok "lib/platform.sh sets FAB_OS from uname -s ($FAB_OS)" ;; *) bad "lib/platform.sh sets FAB_OS (it is '${FAB_OS:-}')" ;; esac # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
[ "$($PFRB os 2>&1)" = "$FAB_OS" ] && ok "lib/platform.rb names the same platform as lib/platform.sh" || bad "lib/platform.rb names another platform: $($PFRB os 2>&1)"

# Each helper against the raw form it stands for. The raw forms are written out here on purpose (the
# lint of #380 bans them outside the layer).
pf_same() { # <name> <os> <helper output> <raw output>
  if [ "$FAB_OS" != "$2" ]; then pf_skip "$1" "$([ "$2" = macos ] && echo macOS || echo Linux) only: that platform's own form"; return; fi
  [ -n "$3" ] && [ "$3" = "$4" ] && ok "$1" || bad "$1 (helper '$3', raw '$4')"
}
pf_same "fs_links prints what stat -f %l prints (macOS)" macos "$(fs_links $pf_f)" "$(stat -f %l $pf_f 2>&1)" # portable-ok: the raw form the helper must match
pf_same "fs_size prints what stat -f %z prints (macOS)" macos "$(fs_size $pf_f)" "$(stat -f %z $pf_f 2>&1)" # portable-ok: the raw form
pf_same "fs_mode prints what stat -f %Lp prints (macOS)" macos "$(fs_mode $pf_f)" "$(stat -f %Lp $pf_f 2>&1)" # portable-ok: the raw form
pf_same "fs_dev_ino prints what stat -f '%d %i' prints (macOS)" macos "$(fs_dev_ino $pf_f)" "$(stat -f '%d %i' $pf_f 2>&1)" # portable-ok: the raw form
pf_same "epoch_time prints what date -r prints (macOS)" macos "$(epoch_time 0) $(epoch_time 1700000000)" "$(date -r 0 '+%Y-%m-%dT%H:%M:%S' 2>&1) $(date -r 1700000000 '+%Y-%m-%dT%H:%M:%S' 2>&1)" # portable-ok: the raw form
pf_same "sha256_hex prints the hash shasum -a 256 prints (macOS)" macos "$(printf 'a b\nc\303\251' | sha256_hex)" "$(printf 'a b\nc\303\251' | shasum -a 256 2>&1 | cut -c1-64)" # portable-ok: the raw form
pf_same "fs_links prints what stat -c %h prints (Linux)" linux "$(fs_links $pf_f)" "$(stat -c %h $pf_f 2>&1)" # portable-ok: the raw form
pf_same "fs_size prints what stat -c %s prints (Linux)" linux "$(fs_size $pf_f)" "$(stat -c %s $pf_f 2>&1)" # portable-ok: the raw form
pf_same "fs_mode prints what stat -c %a prints (Linux)" linux "$(fs_mode $pf_f)" "$(stat -c %a $pf_f 2>&1)" # portable-ok: the raw form
pf_same "fs_dev_ino prints what stat -c '%d %i' prints (Linux)" linux "$(fs_dev_ino $pf_f)" "$(stat -c '%d %i' $pf_f 2>&1)" # portable-ok: the raw form
pf_same "epoch_time prints what date -d @N prints (Linux)" linux "$(epoch_time 0) $(epoch_time 1700000000)" "$(date -d @0 '+%Y-%m-%dT%H:%M:%S' 2>&1) $(date -d @1700000000 '+%Y-%m-%dT%H:%M:%S' 2>&1)" # portable-ok: the raw form
pf_same "sha256_hex prints the hash sha256sum prints (Linux)" linux "$(printf 'a b\nc\303\251' | sha256_hex)" "$(printf 'a b\nc\303\251' | sha256sum 2>&1 | cut -c1-64)" # portable-ok: the raw form
[ "$(fs_links $pf_f)" = 2 ] && [ "$(fs_size $pf_f)" = 12 ] && [ "$(fs_mode $pf_f)" = 640 ] && ok "fs_links, fs_size and fs_mode give a file's links, bytes and octal mode" || bad "fs_links, fs_size, fs_mode: $(fs_links $pf_f) $(fs_size $pf_f) $(fs_mode $pf_f)"
[ "$(fs_mode_sys $pf_f)" = 640 ] && ok "fs_mode_sys gives a file's octal mode, as fs_mode does" || bad "fs_mode_sys: '$(fs_mode_sys $pf_f)'"
# The permission bits only, on both platforms: BSD %Lp leaves out the sticky, setuid and setgid bits,
# GNU %a does not.
mkdir -p $PF/sticky; chmod 1777 $PF/sticky
[ "$(fs_mode $PF/sticky)" = 777 ] && ok "fs_mode gives the permission bits only (777 for a 1777 folder)" || bad "fs_mode of a 1777 folder: '$(fs_mode $PF/sticky)'"
[ "$(printf x | sha256_hex)" = 2d711642b726b04401627ca9fbac32f5c8530fb1903cc4db02258717921a4881 ] && ok "sha256_hex prints the 64 hex digits of the hash and nothing else" || bad "sha256_hex of x: '$(printf x | sha256_hex)'"

# Failure: nothing on standard output (nor on standard error), and a non-zero exit.
pf_quiet() { # <name> <command...>: fails, printing nothing at all
  local name=$1 out rc; shift
  out=$("$@" 2>&1); rc=$?
  [ $rc -ne 0 ] && [ -z "$out" ] && ok "$name" || bad "$name (rc=$rc, printed '$out')"
}
for pf_h in fs_links fs_size fs_mode fs_mode_sys fs_dev_ino; do pf_quiet "$pf_h: a path that is not there prints nothing and fails" $pf_h $pf_none; done
pf_quiet "epoch_time: a value that is not a number of seconds (a file's path) prints nothing and fails" epoch_time $pf_f
pf_quiet "epoch_time: no value prints nothing and fails" epoch_time
pf_quiet "exe_of_pid: a pid that is not running prints nothing and fails" exe_of_pid 999999999
pf_quiet "cwd_pids: a folder that is not there prints nothing and fails" cwd_pids $pf_none
pf_quiet "volume_mounted: a path that is not there prints nothing and fails" volume_mounted $pf_none
pf_quiet "clone_copy: a source that is not there prints nothing and fails" clone_copy $pf_none $PF/copy-none
[ ! -e $PF/copy-none ] && ok "clone_copy: a source that is not there leaves no file at the destination" || bad "clone_copy left $PF/copy-none"
# A tool that answers with other text and exits 0 (GNU stat -f prints a file system's details): the
# helper prints none of it. Stand-ins first on PATH, in a subshell so the area's PATH is untouched.
mkdir -p $PF/liar
for pf_t in stat date shasum sha256sum readlink lsof; do printf '#!/bin/sh\necho "  File: \\"%s\\" ID: 0 Namelen: 255 Type: apfs"\nexit 0\n' "$pf_t" > $PF/liar/$pf_t; chmod +x $PF/liar/$pf_t; done # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
for pf_h in fs_links fs_size fs_mode fs_dev_ino; do
  out=$(PATH=$PF/liar:$PATH; $pf_h $pf_f 2>/dev/null); rc=$?
  [ $rc -ne 0 ] && [ -z "$out" ] && ok "$pf_h: a stat that prints other text prints nothing through the helper, which fails" || bad "$pf_h passed on a stat's other text (rc=$rc): $out"
done
# A GNU stat first on PATH on macOS (Homebrew's coreutils with gnubin, #550): each helper gives what it gives
# with the system's stat. GNU stat fails the macOS form, so the helper reads the file in GNU's form.
gnu_stat $PF/gnustat
for pf_h in fs_links fs_size fs_mode fs_mode_sys fs_dev_ino; do
  want=$($pf_h $pf_f); out=$(PATH=$PF/gnustat:$PATH; $pf_h $pf_f 2>&1); rc=$?
  [ $rc = 0 ] && [ -n "$want" ] && [ "$out" = "$want" ] && ok "$pf_h with a GNU stat first on PATH gives what it gives with the system's stat" || bad "$pf_h with a GNU stat first on PATH (rc=$rc): '$out', want '$want'"
done
# fs_mode_sys runs the platform's own stat on macOS, by its path (tl on #513), so the stand-in first on PATH
# is not run there; on Linux it is, and the helper fails as fs_mode does.
out=$(PATH=$PF/liar:$PATH; fs_mode_sys $pf_f 2>/dev/null); rc=$?
case $FAB_OS in
  macos) [ $rc = 0 ] && [ "$out" = 640 ] && ok "fs_mode_sys on macOS: a stat first on PATH that prints other text is not run, and the mode is read" || bad "fs_mode_sys on macOS with another stat first on PATH (rc=$rc): $out" ;;
  *) [ $rc -ne 0 ] && [ -z "$out" ] && ok "fs_mode_sys on Linux: a stat that prints other text prints nothing through the helper, which fails" || bad "fs_mode_sys passed on a stat's other text (rc=$rc): $out" ;;
esac
out=$(PATH=$PF/liar:$PATH; epoch_time 0 2>/dev/null); rc=$?
[ $rc -ne 0 ] && [ -z "$out" ] && ok "epoch_time: a date that prints other text prints nothing through the helper, which fails" || bad "epoch_time passed on a date's other text (rc=$rc): $out"
out=$(PATH=$PF/liar:$PATH; printf x | sha256_hex 2>/dev/null); rc=$?
[ $rc -ne 0 ] && [ -z "$out" ] && ok "sha256_hex: a hash tool that prints other text prints nothing through the helper, which fails" || bad "sha256_hex passed on a hash tool's other text (rc=$rc): $out"
out=$(PATH=$PF; printf x | sha256_hex 2>/dev/null); rc=$?
[ $rc -ne 0 ] && [ -z "$out" ] && ok "sha256_hex: with no hash tool on PATH it prints nothing and fails" || bad "sha256_hex with no hash tool (rc=$rc): $out"

# sed_inplace: one in-place edit for BSD and GNU sed, leaving no backup.
printf 'alpha\nbeta\n' > $PF/sed.txt
sed_inplace 's/alpha/gamma/' $PF/sed.txt; rc=$?
[ $rc = 0 ] && [ "$(cat $PF/sed.txt)" = "gamma"$'\n'"beta" ] && ok "sed_inplace edits the file in place ($FAB_OS sed)" || bad "sed_inplace ($FAB_OS sed, rc=$rc): $(cat $PF/sed.txt)"
[ -z "$(ls -A $PF | grep -F sed.txt. )" ] && ok "sed_inplace leaves no backup file beside the file ($FAB_OS sed)" || bad "sed_inplace left: $(ls -A $PF | grep -F sed.txt.)"
pf_quiet "sed_inplace: a file that is not there fails, printing nothing" sed_inplace 's/a/b/' $pf_none
[ -z "$(ls -A $PF | grep -F not-there)" ] && ok "sed_inplace: a file that is not there creates nothing (no file, no backup)" || bad "sed_inplace created: $(ls -A $PF | grep -F not-there)"
# A link is refused on both platforms: BSD sed refuses it, GNU sed would put a plain file in its place.
ln -s sed.txt $PF/sed.lnk
out=$(sed_inplace 's/gamma/delta/' $PF/sed.lnk 2>&1); rc=$?
[ $rc -ne 0 ] && [ -z "$out" ] && [ -L $PF/sed.lnk ] && [ "$(cat $PF/sed.txt)" = "gamma"$'\n'"beta" ] && [ -z "$(ls -A $PF | grep -F sed.lnk.)" ] && ok "sed_inplace refuses a link, printing nothing and changing neither the link nor its file" || bad "sed_inplace on a link (rc=$rc, out '$out', link $([ -L $PF/sed.lnk ] && echo kept || echo gone)): $(cat $PF/sed.txt)"
# The same with a sed that edits as GNU sed does (a new file put at the path, link or not), so the
# helper's own refusal is what is checked on either platform.
mkdir -p $PF/gnused; pf_sed=$(command -v sed)
printf '#!/bin/bash\n# stand-in: sed -i<suffix> -e <script> -- <file>, GNU style\nf=$5; "%s" -e "$3" < "$f" > "$f.new" && cp "$f" "$f${1#-i}" && mv -f "$f.new" "$f"\n' "$pf_sed" > $PF/gnused/sed; chmod +x $PF/gnused/sed # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
out=$(PATH=$PF/gnused:$PATH; sed_inplace 's/gamma/delta/' $PF/sed.lnk 2>&1); rc=$?
[ $rc -ne 0 ] && [ -z "$out" ] && [ -L $PF/sed.lnk ] && ok "sed_inplace refuses a link with a sed that would replace it (GNU's way)" || bad "sed_inplace on a link, GNU-style sed (rc=$rc, link $([ -L $PF/sed.lnk ] && echo kept || echo replaced))"
# A <file>.bak the caller keeps is not touched: the helper's own backup has another name.
printf 'KEEP-ME\n' > $PF/sed.txt.bak
sed_inplace 's/beta/epsilon/' $PF/sed.txt; rc=$?
[ $rc = 0 ] && [ "$(cat $PF/sed.txt.bak 2>&1)" = KEEP-ME ] && [ "$(ls -A $PF | grep -F sed.txt. | tr '\n' ' ')" = "sed.txt.bak " ] && ok "sed_inplace keeps a <file>.bak that was there, and leaves no backup of its own" || bad "sed_inplace and an existing .bak (rc=$rc): '$(cat $PF/sed.txt.bak 2>&1)', beside: $(ls -A $PF | grep -F sed.txt.)"

# clone_copy: the same bytes, and it says how.
out=$(clone_copy $pf_f $PF/copy 2>&1); rc=$?
case "$FAB_OS:$out" in macos:clone | macos:copy | linux:copy) pf_how=ok ;; *) pf_how= ;; esac
[ $rc = 0 ] && [ -n "$pf_how" ] && cmp -s $pf_f $PF/copy && ok "clone_copy copies the bytes and prints how ($out)" || bad "clone_copy (rc=$rc): '$out'"
# A link or a folder at <dst> is refused, printing nothing, on both platforms (sec on #384): GNU cp writes
# through a link, macOS cp -c replaces it, and either copies into a folder.
printf 'sentinel\n' > $PF/cc-target; ln -s cc-target $PF/cc-lnk; ln -s cc-gone $PF/cc-dangle; mkdir $PF/cc-dir
for d in cc-lnk cc-dangle cc-dir; do
  out=$(clone_copy $pf_f $PF/$d 2>&1); rc=$?
  [ $rc -ne 0 ] && [ -z "$out" ] && [ "$(cat $PF/cc-target)" = sentinel ] && [ ! -e $PF/cc-gone ] && [ -z "$(ls -A $PF/cc-dir)" ] \
    && { [ -d $PF/$d ] || [ -L $PF/$d ]; } && ok "clone_copy refuses $d at the destination, printing nothing and writing nowhere" \
    || bad "clone_copy onto $d (rc=$rc, out '$out'): target '$(cat $PF/cc-target)', $(ls -A $PF/cc-dir) $(ls $PF/cc-gone 2>&1)"
done
# sed_inplace when sed fails: a sed that moved the file to the backup's name and then failed (as GNU sed
# can between its renames) must not cost the file; one that failed with the file in place leaves no backup.
printf 'one\ntwo\n' > $PF/sedf.txt; cp $PF/sedf.txt $PF/sedf.want
mkdir -p $PF/sedfail; printf '#!/bin/bash\n# stand-in: sed -i<suffix> -e <script> -- <file>: moves the file to the backup name, then fails\nmv "$5" "$5${1#-i}"; exit 4\n' > $PF/sedfail/sed; chmod +x $PF/sedfail/sed # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
out=$(PATH=$PF/sedfail:$PATH; sed_inplace 's/one/uno/' $PF/sedf.txt 2>&1); rc=$?
[ $rc -ne 0 ] && [ -z "$out" ] && cmp -s $PF/sedf.txt $PF/sedf.want && [ -z "$(ls -A $PF | grep -F sedf.txt.)" ] \
  && ok "sed_inplace: a sed that fails after moving the file to the backup's name leaves the file at its path, unchanged" || bad "sed_inplace after a failed sed (rc=$rc, out '$out'): $(ls -A $PF | grep -F sedf.txt)"
printf 'one\ntwo\n' > "$PF/sedf.txt"; rm -f "$PF/sedf.txt.fab-sed."*
mkdir -p $PF/sedfail2; printf '#!/bin/bash\n# stand-in: copies the file to the backup name, then fails\ncp "$5" "$5${1#-i}"; exit 4\n' > $PF/sedfail2/sed; chmod +x $PF/sedfail2/sed
out=$(PATH=$PF/sedfail2:$PATH; sed_inplace 's/one/uno/' $PF/sedf.txt 2>&1); rc=$?
[ $rc -ne 0 ] && [ -z "$out" ] && cmp -s $PF/sedf.txt $PF/sedf.want && [ -z "$(ls -A $PF | grep -F sedf.txt.)" ] \
  && ok "sed_inplace: a sed that fails with the file in place leaves no backup" || bad "sed_inplace, failed sed with the file in place (rc=$rc): $(ls -A $PF | grep -F sedf.txt)"
# A folder at the file's path when the failure branch runs (sec on #387): the backup is then the only
# copy, and it is left where it is, not removed.
mkdir -p "$PF/sedf3"; printf 'one\ntwo\n' > "$PF/sedf3/f.txt"
mkdir -p $PF/sedfail3; printf '#!/bin/bash\n# stand-in: moves the file to the backup name, puts a folder at its path, then fails\nmv "$5" "$5${1#-i}"; mkdir "$5"; exit 4\n' > $PF/sedfail3/sed; chmod +x $PF/sedfail3/sed
out=$(PATH=$PF/sedfail3:$PATH; sed_inplace 's/one/uno/' "$PF/sedf3/f.txt" 2>&1); rc=$?
pf_b=$(ls "$PF/sedf3" | grep -F 'f.txt.fab-sed.')
[ $rc -ne 0 ] && [ -z "$out" ] && [ -d "$PF/sedf3/f.txt" ] && [ -n "$pf_b" ] && cmp -s "$PF/sedf3/$pf_b" $PF/sedf.want \
  && ok "sed_inplace: a sed that fails leaving a folder at the file's path keeps the backup, the only copy" || bad "sed_inplace, failed sed with a folder at the path (rc=$rc): $(ls -A "$PF/sedf3")"

# run_osa: osascript with a time limit, from the layer. A stand-in osascript, so no iTerm is touched; the
# run's own stand-in counts calls, and the run checks that nothing called it.
mkdir -p $PF/osa; printf '#!/bin/sh\necho "osa args: $*"\nexit 3\n' > $PF/osa/osascript; chmod +x $PF/osa/osascript # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
out=$(PATH=$PF/osa:$PATH; run_osa -e 'x y' 2>&1); rc=$?
if [ "$FAB_OS" = macos ]; then
  [ $rc = 3 ] && [ "$out" = "osa args: -e x y" ] && ok "run_osa runs osascript and passes on its output and exit status (macOS)" || bad "run_osa (rc=$rc): '$out'" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
else
  [ $rc -ne 0 ] && echo "$out" | grep -qF "macOS only" && ! echo "$out" | grep -qF "osa args" && ok "run_osa fails with 'macOS only' and runs no osascript (Linux)" || bad "run_osa on Linux (rc=$rc): '$out'" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
fi

# exe_of_pid: the path a process runs, then REPLACED once another file is put at that path.
# A program built here, not a copy of sleep: macOS kills a copy of a system binary run from another
# folder (signal 9), so there would be no process to ask about.
# It makes the file named by its argument once main() runs, and the case waits for that file: macOS
# kills a process whose binary is replaced while it is still being loaded (signal 9, nearly every time
# when replaced at once), and then there is no process to ask about either.
echo '#include <fcntl.h>
#include <unistd.h>
int main(int c, char **v) { if (c > 1) close(open(v[1], O_CREAT | O_WRONLY, 0600)); sleep(30); return 0; }' > $PF/slp.c
cc -o $PF/slp $PF/slp.c
$PF/slp $PF/slp.up & pf_pid=$!
for pf_i in $(seq 1 100); do [ -e $PF/slp.up ] && break; sleep 0.1; done
[ -e $PF/slp.up ] || echo "the sleeper did not start in 10 s"
pf_real=$(cd $PF && pwd -P)/slp
pf_seen=; for pf_i in 1 2 3 4 5 6 7 8 9 10; do pf_seen=$(exe_of_pid $pf_pid 2>/dev/null) && [ -n "$pf_seen" ] && break; sleep 0.2; done
[ "$pf_seen" = "$pf_real" ] && ok "exe_of_pid prints the real path of the executable a process runs" || bad "exe_of_pid: '$pf_seen', not '$pf_real'"
# Under pipefail, as fabrikito runs: an lsof that has more to write after the executable's record than a
# pipe holds (64 KB) must not fail the helper.
if [ "$FAB_OS" = macos ]; then
  mkdir -p $PF/biglsof
  lsof -a -p $pf_pid -d txt -FDin > $PF/biglsof/rec 2>/dev/null # portable-ok: the raw form, for the stand-in
  awk 'BEGIN { for (i = 0; i < 4000; i++) printf "f%060d\n", i }' > $PF/biglsof/more
  printf '#!/bin/sh\ncat "%s" "%s"\n' $PF/biglsof/rec $PF/biglsof/more > $PF/biglsof/lsof; chmod +x $PF/biglsof/lsof # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
  out=$(set -o pipefail; PATH=$PF/biglsof:$PATH; exe_of_pid $pf_pid 2>&1); rc=$?
  [ $rc = 0 ] && [ "$out" = "$pf_real" ] && ok "exe_of_pid answers under pipefail when lsof writes more than a pipe holds" || bad "exe_of_pid under pipefail (rc=$rc): '$out'" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
else
  pf_skip "exe_of_pid answers under pipefail when lsof writes more than a pipe holds" "macOS only: Linux reads /proc, not lsof" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
fi
# A folder name lsof prints escaped (#497): it writes the bytes of some characters as \xHH (#442's set:
# U+200C to U+200F, U+202A to U+202E, U+206A to U+206F, U+FEFF) and a backslash doubled. The path comes
# back with every byte as it is on disk; é, and a name that holds the text \x41, as well.
pf_442=$(printf 's\342\200\214\342\200\215\342\200\216\342\200\217\342\200\252\342\200\253\342\200\254\342\200\255\342\200\256\342\201\252\342\201\253\342\201\254\342\201\255\342\201\256\342\201\257\357\273\277')
for pf_n in "$pf_442" "s$(printf '\303\251')" 's\x41'; do
  mkdir -p "$PF/esc/$pf_n" && cp $PF/slp "$PF/esc/$pf_n/slp"
  rm -f "$PF/slp.up2"; "$PF/esc/$pf_n/slp" "$PF/slp.up2" & pf_epid=$!
  for pf_i in $(seq 1 100); do [ -e $PF/slp.up2 ] && break; sleep 0.1; done
  pf_ereal=$(cd "$PF/esc/$pf_n" && pwd -P)/slp
  pf_seen=; for pf_i in 1 2 3 4 5 6 7 8 9 10; do pf_seen=$(exe_of_pid $pf_epid 2>/dev/null) && [ -n "$pf_seen" ] && break; sleep 0.2; done
  [ "$pf_seen" = "$pf_ereal" ] && ok "exe_of_pid prints the real path, byte for byte, from a folder named $(printf %s "$pf_n" | od -An -tx1 | tr -d ' \n')" \
    || bad "exe_of_pid from a folder named $(printf %s "$pf_n" | od -An -tx1 | tr -d ' \n'): '$(printf %s "$pf_seen" | LC_ALL=C cat -v)'"
  kill $pf_epid 2>/dev/null; wait $pf_epid 2>/dev/null
done
rm -f "$PF/slp"; cc -o $PF/slp $PF/slp.c
[ "$(exe_of_pid $pf_pid 2>/dev/null)" = REPLACED ] && ok "exe_of_pid prints REPLACED when another file is at the path the process runs" || bad "exe_of_pid after a replacement: '$(exe_of_pid $pf_pid 2>&1)'"
kill $pf_pid 2>/dev/null; wait $pf_pid 2>/dev/null

# cwd_pids: the processes that work in a folder or one inside it.
mkdir -p "$PF/cw/sub"
(cd "$PF/cw/sub" && exec sleep 30) & pf_pid=$!
sleep 0.3
out=$(cwd_pids "$PF/cw"); rc=$?
case " $out " in *" $pf_pid "*) [ $rc = 0 ] && ok "cwd_pids names a process that works in a folder inside the one asked about" || bad "cwd_pids rc=$rc" ;; *) bad "cwd_pids '$PF/cw': '$out' (rc=$rc), not $pf_pid" ;; esac
mkdir -p "$PF/cw-none"
out=$(cwd_pids "$PF/cw-none"); rc=$?
[ $rc = 0 ] && [ -z "$out" ] && ok "cwd_pids prints nothing for a folder no process works in" || bad "cwd_pids of an unused folder (rc=$rc): '$out'"
kill $pf_pid 2>/dev/null; wait $pf_pid 2>/dev/null
# Non-ASCII characters (é and a bidi override). lsof prints a character it takes as printable in its
# locale as it is, and any other as its bytes written \xNN, so one path can come out in both forms at
# once; /proc gives the bytes. cwd_pids matches either form under both locales, and a process in a
# folder with é in its name elsewhere neither stops an ASCII folder being matched nor is named for it.
pf_e="$PF/caf"$'\xc3\xa9'"-"$'\xe2\x80\xae'"x"; pf_a="$PF/caf"$'\xc3\xa9'"-only"
mkdir -p "$pf_e" "$pf_a" "$PF/cw2"
(cd "$pf_e" && exec sleep 30) & pf_pid=$!
(cd "$pf_a" && exec sleep 30) & pf_bp=$!
(cd "$PF/cw2" && exec sleep 30) & pf_hp=$!
sleep 0.3
for pf_loc in C.UTF-8 C; do
  out=$(LC_ALL=$pf_loc cwd_pids "$pf_e" 2>&1); rc=$?
  case " $out " in *" $pf_pid "*) [ $rc = 0 ] && ok "cwd_pids under LC_ALL=$pf_loc names the process in a folder whose name has é and a bidi override" || bad "cwd_pids non-ASCII (LC_ALL=$pf_loc) rc=$rc" ;; *) bad "cwd_pids non-ASCII (LC_ALL=$pf_loc): '$out' (rc=$rc), not $pf_pid" ;; esac
  out=$(LC_ALL=$pf_loc cwd_pids "$PF/cw2" 2>&1); rc=$?
  [ $rc = 0 ] && [ "$out" = "$pf_hp" ] && ok "cwd_pids under LC_ALL=$pf_loc names only the process in an ASCII folder while another works in a folder with é in its name" || bad "cwd_pids ASCII beside non-ASCII (LC_ALL=$pf_loc): '$out' (rc=$rc), not $pf_hp alone"
done
# A path that cannot be matched in lsof's list as written (a backslash, a control character, a newline)
# is refused with 3 on both platforms, printing nothing.
for pf_n in 'back\slash' $'ctl\x01x' $'new\nline'; do
  mkdir -p "$PF/rf/$pf_n"
  out=$(cwd_pids "$PF/rf/$pf_n" 2>&1); rc=$?
  [ $rc = 3 ] && [ -z "$out" ] && ok "cwd_pids refuses with 3, printing nothing, a path it cannot match ($(printf '%q' "$pf_n"))" || bad "cwd_pids $(printf '%q' "$pf_n"): rc=$rc, '$out'"
done
if [ "$FAB_OS" = macos ]; then
  # lsof from /usr/sbin when PATH holds none (a script's PATH of /usr/bin:/bin).
  out=$(PATH=/usr/bin:/bin; cwd_pids "$PF/cw2" 2>&1); rc=$?
  [ $rc = 0 ] && [ "$out" = "$pf_hp" ] && ok "cwd_pids with no lsof on PATH takes /usr/sbin/lsof" || bad "cwd_pids with PATH=/usr/bin:/bin: '$out' (rc=$rc)" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
  # An lsof that answers with other text and exits 0 is no answer: lsof lists itself, so its own pid
  # must be in the list.
  out=$(PATH=$PF/liar:$PATH; cwd_pids "$PF/cw2" 2>&1); rc=$?
  [ $rc = 2 ] && [ -z "$out" ] && ok "cwd_pids: an lsof that prints other text is no answer (2, nothing printed)" || bad "cwd_pids with a lying lsof: rc=$rc, '$out'" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
  # A time limit: an lsof that hangs is stopped at TEAM_LSOF_TIMEOUT seconds, and there is no answer.
  # The stand-in writes its pid, so the check and the clean-up reach that process and no other.
  mkdir -p "$PF/hang"; printf '#!/bin/sh\necho $$ > "%s/hang/pid"\nexec sleep 3232\n' "$PF" > "$PF/hang/lsof"; chmod +x "$PF/hang/lsof"; rm -f "$PF/hang/pid" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
  pf_t0=$SECONDS
  out=$(PATH=$PF/hang:$PATH; TEAM_LSOF_TIMEOUT=2 cwd_pids "$PF/cw2" 2>&1); rc=$?
  pf_dt=$((SECONDS - pf_t0)); pf_lp=$(cat "$PF/hang/pid" 2>/dev/null)
  [ $rc = 2 ] && [ -z "$out" ] && [ $pf_dt -le 6 ] && [ -n "$pf_lp" ] && ! kill -0 "$pf_lp" 2>/dev/null && ok "cwd_pids stops an lsof that hangs at TEAM_LSOF_TIMEOUT: no answer (2), and the lsof is gone" || { bad "cwd_pids with a hanging lsof: rc=$rc, ${pf_dt}s, '$out', stand-in pid '$pf_lp'"; [ -z "$pf_lp" ] || kill "$pf_lp" 2>/dev/null; } # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
else
  # Linux reads /proc: an lsof that fails, first on PATH, changes nothing.
  mkdir -p "$PF/nolsof"; printf '#!/bin/sh\nexit 1\n' > "$PF/nolsof/lsof"; chmod +x "$PF/nolsof/lsof" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
  out=$(PATH=$PF/nolsof:$PATH; cwd_pids "$PF/cw2" 2>&1); rc=$?
  [ $rc = 0 ] && [ "$out" = "$pf_hp" ] && ok "cwd_pids on Linux needs no lsof (/proc)" || bad "cwd_pids on Linux with a failing lsof: '$out' (rc=$rc)" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
  for pf_x in "cwd_pids with no lsof on PATH takes /usr/sbin/lsof" "cwd_pids: an lsof that prints other text is no answer (2, nothing printed)" "cwd_pids stops an lsof that hangs at TEAM_LSOF_TIMEOUT: no answer (2), and the lsof is gone"; do # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
    pf_skip "$pf_x" "macOS only: Linux reads /proc, not lsof" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
  done
fi
if [ "$FAB_OS" = macos ]; then pf_skip "cwd_pids on Linux needs no lsof (/proc)" "Linux only: macOS has no /proc and reads lsof"; fi # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
if [ "$FAB_OS" = macos ]; then
  # An lsof that a signal ends after it printed its own entry: the list may stop before the folder that
  # matters, so it is no answer.
  mkdir -p "$PF/termd"; printf '#!/bin/sh\nprintf "p%%s\\nn/\\n" $$\nkill -TERM $$\n' > "$PF/termd/lsof"; chmod +x "$PF/termd/lsof" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
  out=$(PATH=$PF/termd:$PATH; cwd_pids "$PF/cw2" 2>&1); rc=$?
  [ $rc = 2 ] && [ -z "$out" ] && ok "cwd_pids: an lsof that a signal ends after printing its own entry is no answer (2, nothing printed)" || bad "cwd_pids with an lsof ended by TERM: rc=$rc, '$out'" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
else
  pf_skip "cwd_pids: an lsof that a signal ends after printing its own entry is no answer (2, nothing printed)" "macOS only: Linux reads /proc, not lsof" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
fi
# Linux: one of this user's processes whose working folder cannot be read (a readlink that fails for
# that pid, then a real process made non-dumpable) gets a u<pid> line in cwd_list (cwd_unread), and is
# not counted: cwd_pids still answers.
if [ "$FAB_OS" = linux ]; then
  mkdir -p "$PF/rl"; printf '#!/bin/sh\n[ "$2" = "/proc/$PF_FAILPID/cwd" ] && exit 1\nexec %s "$@"\n' "$(command -v readlink)" > "$PF/rl/readlink"; chmod +x "$PF/rl/readlink" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
  out=$(PATH=$PF/rl:$PATH PF_FAILPID=$pf_hp; export PF_FAILPID; printf '%s\n' "$(cwd_list)" | cwd_unread); rc=$?
  pf_ans=$(PATH=$PF/rl:$PATH PF_FAILPID=$pf_hp; export PF_FAILPID; cwd_pids "$PF/cw2"); pf_rc=$?
  # The host's own agents (ssh-agent, gpg-agent) may be listed too: only pf_hp's presence is asked.
  pf_in=0; case " $out " in *" $pf_hp "*) pf_in=1 ;; esac
  [ $pf_in = 1 ] && [ $pf_rc = 0 ] && [ -z "$pf_ans" ] && ok "cwd_list names this user's process whose folder cannot be read (u<pid>), and cwd_pids still answers without it" || bad "unreadable own process: unread '$out', cwd_pids rc=$pf_rc '$pf_ans' (pid $pf_hp)"
  printf '#include <sys/prctl.h>\n#include <unistd.h>\nint main(int c, char **v) { if (c < 2 || chdir(v[1])) return 1; prctl(PR_SET_DUMPABLE, 0, 0, 0, 0); sleep(30); return 0; }\n' > "$PF/nd.c"
  if cc -o "$PF/nd" "$PF/nd.c" 2>/dev/null; then
    "$PF/nd" "$PF/cw2" & pf_nd=$!
    sleep 0.3
    out=$(cwd_list | cwd_unread); pf_ans=$(cwd_pids "$PF/cw2"); pf_rc=$?
    case " $out " in *" $pf_nd "*) [ $pf_rc = 0 ] && [ "$pf_ans" = "$pf_hp" ] && ok "a real non-dumpable process of this user is named by cwd_unread and not counted by cwd_pids" || bad "non-dumpable: cwd_pids rc=$pf_rc '$pf_ans', not $pf_hp alone" ;;
      *) bad "non-dumpable process $pf_nd not in cwd_unread: '$out'" ;; esac
    kill $pf_nd 2>/dev/null; wait $pf_nd 2>/dev/null
  else bad "cc could not build the non-dumpable stand-in"; fi
  # A readlink that fails for every pid leaves only u lines, which name no user of any folder: no
  # answer (2), since the list lacks the folder of the shell that built it.
  mkdir -p "$PF/rlall"; printf '#!/bin/sh\nexit 1\n' > "$PF/rlall/readlink"; chmod +x "$PF/rlall/readlink"
  out=$(PATH=$PF/rlall:$PATH; cwd_list); rc=$?
  pf_ans=$(PATH=$PF/rlall:$PATH; cwd_pids "$PF/cw2"); pf_rc=$?
  [ $rc = 2 ] && [ -z "$out" ] && [ $pf_rc = 2 ] && [ -z "$pf_ans" ] && ok "cwd_list with a readlink that fails for every pid is no answer (2), and so is cwd_pids" || bad "readlink failing for every pid: cwd_list rc=$rc '$(printf '%s' "$out" | head -c 80)', cwd_pids rc=$pf_rc '$pf_ans'"
  # A zombie of this user's: its folder cannot be read, but it has exited and holds none, so it is not
  # named (under the team's tmux server it would keep migrate refusing until reaped). The stand-in sh
  # starts a child, writes its pid, and becomes a sleep that never reaps it.
  sh -c 'sleep 0 & echo $! > "$1"; exec sleep 30' sh "$PF/zpid" & pf_zh=$!
  sleep 0.5; pf_z=$(cat "$PF/zpid" 2>/dev/null)
  if [ -n "$pf_z" ] && grep -q '^State:[[:space:]]*Z' "/proc/$pf_z/status" 2>/dev/null; then # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
    out=$(cwd_list | cwd_unread)
    case " $out " in *" $pf_z "*) bad "a zombie ($pf_z) is named by cwd_unread: '$out'" ;;
      *) ok "cwd_list does not name a zombie of this user's as a process whose folder cannot be read" ;; esac
  else bad "zombie stand-in: pid '$pf_z' is not a zombie"; fi
  kill "$pf_zh" 2>/dev/null; wait "$pf_zh" 2>/dev/null
  # A process whose main thread has exited (pthread_exit) while another thread runs shows State: Z
  # too, but it is running: it is not skipped as a zombie. Its folder is named by cwd_unread, or
  # counted by cwd_pids where the kernel still shows it.
  printf '#include <pthread.h>\n#include <unistd.h>\nstatic void *run(void *a) { (void)a; sleep(30); return 0; }\nint main(int c, char **v) { pthread_t t; if (c < 2 || chdir(v[1])) return 1; if (pthread_create(&t, 0, run, 0)) return 1; pthread_exit(0); }\n' > "$PF/mt.c"
  if cc -pthread -o "$PF/mt" "$PF/mt.c" 2>/dev/null; then
    "$PF/mt" "$PF/cw2" & pf_mt=$!
    sleep 0.5
    if grep -q '^State:[[:space:]]*Z' "/proc/$pf_mt/status" 2>/dev/null; then # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
      out=$(cwd_list | cwd_unread); pf_ans=$(cwd_pids "$PF/cw2")
      case " $out $pf_ans " in *" $pf_mt "*) ok "cwd_list does not skip as a zombie a process whose main thread has exited while another thread runs" ;;
        *) bad "a process with an exited main thread ($pf_mt) is neither named by cwd_unread ('$out') nor counted by cwd_pids ('$pf_ans')" ;; esac
    else bad "thread stand-in $pf_mt does not show State: Z"; fi
    kill $pf_mt 2>/dev/null; wait $pf_mt 2>/dev/null
  else bad "cc could not build the thread stand-in"; fi
else
  for pf_x in "cwd_list names this user's process whose folder cannot be read (u<pid>), and cwd_pids still answers without it" "a real non-dumpable process of this user is named by cwd_unread and not counted by cwd_pids" "cwd_list with a readlink that fails for every pid is no answer (2), and so is cwd_pids" "cwd_list does not name a zombie of this user's as a process whose folder cannot be read" "cwd_list does not skip as a zombie a process whose main thread has exited while another thread runs"; do
    pf_skip "$pf_x" "Linux only: macOS reads every folder of this user's through lsof" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
  done
fi
# pid_under: a process under this shell, and not the other way round.
pid_under $pf_hp $$ && ! pid_under $$ $pf_hp && ok "pid_under follows the parent chain up, not down" || bad "pid_under $pf_hp $$"
pid_under 999999999 $$; rc=$?
[ $rc = 2 ] && ok "pid_under: a chain it cannot read is status 2, not 'not under'" || bad "pid_under of a pid that is not there: rc=$rc"
# The parent's pid from a stat line whose name holds ") S 1 (": read after the last ") ".
[ "$(pf_stat_ppid '4242 (a) S 1 (b) S 777 4242 4242 0 -1')" = 777 ] && [ "$(pf_stat_ppid '4243 (tmux: server) S 1 4243 4243 0 -1')" = 1 ] && ! pf_stat_ppid 'no parens here' \
  && ok "pf_stat_ppid reads the parent's pid after the last ') ', whatever the name holds" || bad "pf_stat_ppid: '$(pf_stat_ppid '4242 (a) S 1 (b) S 777 4242 4242 0 -1')'"
kill $pf_pid $pf_bp $pf_hp 2>/dev/null; wait $pf_pid $pf_bp $pf_hp 2>/dev/null
# proc_hidepid (#726): whether /proc hides other users' processes from this one, read from /proc/mounts through
# cat. A cat stand-in gives the table in PF_MOUNTS, so these run on both platforms (macOS has no /proc/mounts).
mkdir -p $PF/pcat
printf '#!/bin/bash\n# cat stand-in (proc_hidepid): /proc/mounts is PF_MOUNTS.\nif [ "$*" = /proc/mounts ]; then printf "%%s\\n" "$PF_MOUNTS"; exit 0; fi\nexec %s "$@"\n' "$(command -v cat)" > $PF/pcat/cat # portable-ok: the layer's own cases: a helper against a stand-in of the tool
chmod +x $PF/pcat/cat
pf_hide() { out=$(PATH=$PF/pcat:$PATH PF_MOUNTS=$1; export PF_MOUNTS; proc_hidepid); rc=$?; }
pf_g=$(id -g); pf_ng=$(( $(id -G | tr ' ' '\n' | sort -n | tail -1) + 1 ))
pf_hide "proc /proc proc rw,nosuid,nodev,noexec,relatime,hidepid=invisible 0 0"
[ $rc = 0 ] && [ "$out" = hidepid=invisible ] && ok "proc_hidepid names the hidepid option /proc is mounted with" || bad "proc_hidepid with hidepid=invisible: rc=$rc '$out'"
pf_hide "proc /proc proc rw,relatime,hidepid=2,gid=$pf_ng 0 0"
[ $rc = 0 ] && [ "$out" = hidepid=2 ] && ok "proc_hidepid names hidepid when its gid= names a group this user is not in" || bad "proc_hidepid with hidepid=2,gid=$pf_ng: rc=$rc '$out'"
pf_hide "proc /proc proc rw,relatime,hidepid=2,gid=$pf_g 0 0"
[ $rc = 1 ] && [ -z "$out" ] && ok "proc_hidepid: a hidepid whose gid= names this user's group hides nothing from it (1)" || bad "proc_hidepid with hidepid=2,gid=$pf_g (this user's): rc=$rc '$out'"
pf_hide "$(printf '%s\n' "sysfs /sys sysfs rw 0 0" "proc /proc proc rw,relatime,hidepid=0 0 0" "proc /home/u/proc proc rw,hidepid=2 0 0")"
[ $rc = 1 ] && [ -z "$out" ] && ok "proc_hidepid: hidepid=0 on /proc, and a hidepid on a proc mounted elsewhere, hide nothing (1)" || bad "proc_hidepid with hidepid=0: rc=$rc '$out'"
pf_hide "$(printf '%s\n' "proc /proc proc rw,hidepid=2 0 0" "proc /proc proc rw,relatime 0 0")"
[ $rc = 1 ] && [ -z "$out" ] && ok "proc_hidepid reads the last mount on /proc, the one in effect" || bad "proc_hidepid with /proc mounted twice, the last plain: rc=$rc '$out'"
pf_hide ""
[ $rc = 1 ] && [ -z "$out" ] && ok "proc_hidepid with no /proc in the mount table (macOS) hides nothing (1)" || bad "proc_hidepid with no /proc: rc=$rc '$out'"

# volume_mounted and the mount table.
volume_mounted "$VOL" && ok "volume_mounted: the test volume is mounted" || bad "volume_mounted $VOL"
volume_mounted / && ok "volume_mounted: / is mounted" || bad "volume_mounted /"
! volume_mounted $PF && ok "volume_mounted: a folder that is not a mount point is not mounted" || bad "volume_mounted took $PF for a mount point"
# macOS's rule for a /Volumes/<name> that links to the boot volume is for /Volumes/<name> only: another
# link to a folder that is not a mount point (/usr) is not mounted.
ln -s /usr $PF/vlnk
! volume_mounted $PF/vlnk && ok "volume_mounted: a link to a folder that is not a mount point is not mounted" || bad "volume_mounted took a link to /usr for a mount point"
if [ "$FAB_OS" = macos ]; then
  ! volume_mounted /tmp && ok "volume_mounted: /tmp, a link to /private/tmp, is not mounted" || bad "volume_mounted took /tmp for a mount point"
else
  pf_skip "volume_mounted: /tmp, a link to /private/tmp, is not mounted" "macOS only: /tmp is a link there, and may be a mount point on Linux"
fi
$PFRB mount-points 2>/dev/null | grep -qx / && $PFRB mount-points 2>/dev/null | grep -qxF "$VOL" && ok "Platform.mount_points lists / and the test volume" || bad "Platform.mount_points: $($PFRB mount-points 2>&1 | head -3)"

# parse-mountinfo: field 5, with the kernel's octal escapes decoded to bytes.
pf_mi() { # <name> <fixture line> <expected bytes, printf format>
  printf '%s\n' "$2" > $PF/mountinfo; printf "$3\n" > $PF/expected
  $PFRB parse-mountinfo $PF/mountinfo > $PF/got 2>&1 && cmp -s $PF/got $PF/expected && ok "$1" || bad "$1: $(od -c $PF/got | head -2)"
}
pf_mi "parse-mountinfo decodes \\040 to a space" '36 35 98:0 /mnt1 /mnt/my\040drive rw,noatime master:1 - ext3 /dev/sdb1 rw' '/mnt/my drive'
pf_mi "parse-mountinfo decodes \\134 to a backslash" '37 35 98:0 / /mnt/back\134slash rw shared:7 - ext4 /dev/sdc1 rw' '/mnt/back\\slash'
pf_mi "parse-mountinfo keeps a name that is not valid UTF-8 as its bytes" '38 35 98:0 / /media/u/caf\351 rw - vfat /dev/sdd1 rw' '/media/u/caf\351'
printf '%s\n' '22 1 8:1 / / rw,relatime shared:1 - ext4 /dev/sda1 rw' '23 22 0:5 / /dev rw - devtmpfs udev rw' '24 22 8:2 / /mnt/two\040words\134x rw - ext4 /dev/sda2 rw' > $PF/mountinfo
[ "$($PFRB parse-mountinfo $PF/mountinfo 2>&1 | tr '\n' '|')" = '/|/dev|/mnt/two words\x|' ] && ok "parse-mountinfo prints each mount point of a table on its own line, in order" || bad "parse-mountinfo of three lines: $($PFRB parse-mountinfo $PF/mountinfo 2>&1 | tr '\n' '|')"

# Section 2's paths, for each platform, through the test entry.
pf_eq() { [ "$2" = "$3" ] && ok "$1" || bad "$1: got '$2'"; }
pf_eq "Platform.lock_dir on macOS is <home>/Library/Application Support/fabrikito" "$($PFRB lock-dir /Users/u macos 2>&1)" "/Users/u/Library/Application Support/fabrikito" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
pf_eq "Platform.lock_dir on Linux is <home>/.local/state/fabrikito" "$($PFRB lock-dir /home/u linux 2>&1)" "/home/u/.local/state/fabrikito"
# The path written out, not lock-dir's answer for $FAB_OS: two equal errors would pass that comparison.
case $FAB_OS in macos) pf_e="/h/Library/Application Support/fabrikito" ;; *) pf_e="/h/.local/state/fabrikito" ;; esac # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
pf_eq "Platform.lock_dir with no platform given is this platform's" "$($PFRB lock-dir /h 2>&1)" "$pf_e"
pf_eq "Platform.removable_root on macOS: /Volumes/<name>" "$($PFRB removable-root '/Volumes/My Drive/a/b' macos 2>&1)" "/Volumes/My Drive" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
pf_eq "Platform.removable_root on Linux: /media/<user>/<name>" "$($PFRB removable-root /media/u/Drive/x linux 2>&1)" "/media/u/Drive"
pf_eq "Platform.removable_root on Linux: /run/media/<user>/<name>" "$($PFRB removable-root /run/media/u/Drive/x/y linux 2>&1)" "/run/media/u/Drive"
pf_eq "Platform.removable_root on Linux: /mnt/<name>" "$($PFRB removable-root /mnt/data linux 2>&1)" "/mnt/data"
out=$($PFRB removable-root /Volumes/Drive/x linux 2>&1); rc=$? # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
out2=$($PFRB removable-root /mnt/data/x macos 2>&1); rc2=$?
out3=$($PFRB removable-root /home/u/x linux 2>&1); rc3=$?
[ $rc = 1 ] && [ $rc2 = 1 ] && [ $rc3 = 1 ] && [ -z "$out$out2$out3" ] && ok "Platform.removable_root: none for another platform's root or a path on no removable root" || bad "removable_root none: '$out' '$out2' '$out3' ($rc $rc2 $rc3)"
pf_eq "Platform.fold: NFC and lower case" "$($PFRB fold "$(printf 'E\314\201COLE/Dir')" 2>&1)" "$(printf '\303\251cole/dir')"
# Platform.name_twin (#793): the first name read that a case-insensitive volume may keep as the same ref as the one
# given, by letter case or by Unicode normalization, with no locale read (LC_ALL=C here). pf_tw <name> [<prefix>]
# reads the names on stdin, and prints what name-twin printed, then its status.
pf_tw() { out=$(LC_ALL=C $PFRB name-twin "$@" 2>&1); printf '%s|%s' "$out" $?; }
pf_eq "Platform.name_twin: a twin in letter case outside ASCII, under LC_ALL=C" "$(printf 'main\n\303\244x\n' | pf_tw "$(printf '\303\204x')")" "$(printf '\303\244x|0')"
pf_eq "Platform.name_twin: a twin by Unicode normalization (decomposed and precomposed)" "$(printf 'main\n\303\244x\n' | pf_tw "$(printf 'a\314\210x')")" "$(printf '\303\244x|0')"
pf_eq "Platform.name_twin: none for an ASCII name with no twin, nor for the same name byte for byte" "$(printf 'main\npzm-one\n' | pf_tw pzm-one)" "|0"
pf_eq "Platform.name_twin: a name read that is not valid UTF-8 is compared byte for byte, and stops nothing" "$(printf 'X\377\nX\n' | pf_tw x)" "X|0"
pf_eq "Platform.name_twin: a name given that is not valid UTF-8 exits 3, printing nothing" "$(printf 'main\n' | pf_tw "$(printf 'x\377')")" "|3"
pf_eq "Platform.name_twin: with a prefix, only the lines that start with it, compared without it" "$(printf 'refs/tags/Main\nrefs/heads/Main\n' | pf_tw main refs/heads/)" "Main|0"
# #823: HFS+ leaves some invisible code points out of a name (git's next_hfs_char skips the same), so a name that
# differs only by them is a twin: U+200C alone, and U+200C, U+202E, U+206F and U+FEFF together, one from each run.
# U+200B, which HFS+ keeps, and a visible letter still make another name. An up-case step takes dotless i to i.
pf_eq "Platform.name_twin: a twin by a code point HFS+ ignores (U+200C)" "$(printf 'main\npzm-x\n' | pf_tw "$(printf 'pzm-\342\200\214x')")" "pzm-x|0"
pf_eq "Platform.name_twin: a twin by code points HFS+ ignores from each of its runs (U+200C, U+202E, U+206F, U+FEFF)" "$(printf 'main\npzm-x\n' | pf_tw "$(printf 'pzm-\342\200\214\342\200\256\342\201\257\357\273\277x')")" "pzm-x|0"
pf_eq "Platform.name_twin: none for a visible letter more, nor for U+200B, which HFS+ keeps" "$(printf 'main\npzm-xy\n\342\200\213pzm-x\n' | pf_tw pzm-x)" "|0"
pf_eq "Platform.name_twin: dotless i (U+0131) is a twin of i, by the up-case step" "$(printf 'main\npzm-i\n' | pf_tw "$(printf 'pzm-\304\261')")" "pzm-i|0"

# fabrikito refuses an unknown platform before it reads a team file, and is unchanged on Darwin.
# Each stand-in names its system for `uname` and `uname -s` only, and passes `-m` to the real uname: the machine
# names the platform a claude copy was made for (FAB_ARCH, #704), and a real Darwin uname never prints Darwin there.
pf_uname=$(command -v uname) # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
for pf_n in FreeBSD Darwin; do mkdir -p $PF/uname-$pf_n; printf '#!/bin/sh\n[ "$1" = -m ] && exec %s -m\necho %s\n' "$pf_uname" $pf_n > $PF/uname-$pf_n/uname; chmod +x $PF/uname-$pf_n/uname; done # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
out=$(PATH=$PF/uname-FreeBSD:$PATH $S -c $PF/no-team.yaml check 2>&1); rc=$? # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
[ $rc = 1 ] && [ "$out" = "error: unsupported platform: FreeBSD (fabrikito runs on macOS and Linux)" ] && ok "fabrikito check on FreeBSD exits 1 with unsupported platform, before looking for the team file" || bad "fabrikito check on FreeBSD (rc=$rc): $out"
out=$(PATH=$PF/uname-FreeBSD:$PATH $S -c $T/team.yaml check 2>&1); rc=$? # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
[ $rc = 1 ] && [ "$out" = "error: unsupported platform: FreeBSD (fabrikito runs on macOS and Linux)" ] && ok "fabrikito check on FreeBSD with a valid team file prints only the refusal" || bad "fabrikito check on FreeBSD with a team file (rc=$rc): $(echo "$out" | head -3)"
# Darwin on macOS only: on Linux the stand-in would make bash say macos while Ruby says linux.
if [ "$FAB_OS" = macos ]; then
  out=$($S -c $T/team.yaml check 2>&1); rc=$?
  out2=$(PATH=$PF/uname-Darwin:$PATH $S -c $T/team.yaml check 2>&1); rc2=$? # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
  [ $rc = $rc2 ] && [ "$out" = "$out2" ] && [ -n "$out" ] && ok "fabrikito check with a uname that prints Darwin prints what it prints on this host (rc=$rc)" || { bad "fabrikito check with Darwin differs (rc $rc, $rc2)"; diff <(echo "$out") <(echo "$out2") | head -5; } # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
else
  pf_skip "fabrikito check with a uname that prints Darwin prints what it prints on this host" "macOS only: a Darwin uname on Linux mixes the two platforms" # portable-ok: the layer's own cases: a helper against the raw form, or a stand-in of the tool
fi

# The skips above: each printed its reason, and each was counted.
pf_n=$((skipn - pf_skips0))
[ "$pf_n" -gt 0 ] && [ "$pf_n" = "$(wc -l < $PF/skips | tr -d ' ')" ] && ! grep -vqE '^skip: .+ \((macOS|Linux) only: .+\)$' $PF/skips \
  && ok "each skipped case printed 'skip: <name> (<platform> only: <why>)' and was counted ($pf_n here)" || { bad "skips: counted $pf_n"; cat $PF/skips 2>&1 | head -3; }
rm -rf "$PF"
e2e_end=platform # the last line: test/e2e.sh checks that the file ran to here
