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
case $FAB_OS in macos | linux) ok "lib/platform.sh sets FAB_OS from uname -s ($FAB_OS)" ;; *) bad "lib/platform.sh sets FAB_OS (it is '${FAB_OS:-}')" ;; esac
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
[ "$(printf x | sha256_hex)" = 2d711642b726b04401627ca9fbac32f5c8530fb1903cc4db02258717921a4881 ] && ok "sha256_hex prints the 64 hex digits of the hash and nothing else" || bad "sha256_hex of x: '$(printf x | sha256_hex)'"

# Failure: nothing on standard output (nor on standard error), and a non-zero exit.
pf_quiet() { # <name> <command...>: fails, printing nothing at all
  local name=$1 out rc; shift
  out=$("$@" 2>&1); rc=$?
  [ $rc -ne 0 ] && [ -z "$out" ] && ok "$name" || bad "$name (rc=$rc, printed '$out')"
}
for pf_h in fs_links fs_size fs_mode fs_dev_ino; do pf_quiet "$pf_h: a path that is not there prints nothing and fails" $pf_h $pf_none; done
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
for pf_t in stat date shasum sha256sum readlink lsof; do printf '#!/bin/sh\necho "  File: \\"%s\\" ID: 0 Namelen: 255 Type: apfs"\nexit 0\n' "$pf_t" > $PF/liar/$pf_t; chmod +x $PF/liar/$pf_t; done
for pf_h in fs_links fs_size fs_mode fs_dev_ino; do
  out=$(PATH=$PF/liar:$PATH; $pf_h $pf_f 2>/dev/null); rc=$?
  [ $rc -ne 0 ] && [ -z "$out" ] && ok "$pf_h: a stat that prints other text prints nothing through the helper, which fails" || bad "$pf_h passed on a stat's other text (rc=$rc): $out"
done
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

# clone_copy: the same bytes, and it says how.
out=$(clone_copy $pf_f $PF/copy 2>&1); rc=$?
case "$FAB_OS:$out" in macos:clone | macos:copy | linux:copy) pf_how=ok ;; *) pf_how= ;; esac
[ $rc = 0 ] && [ -n "$pf_how" ] && cmp -s $pf_f $PF/copy && ok "clone_copy copies the bytes and prints how ($out)" || bad "clone_copy (rc=$rc): '$out'"

# exe_of_pid: the path a process runs, then REPLACED once another file is put at that path.
# A program built here, not a copy of sleep: macOS kills a copy of a system binary run from another
# folder (signal 9), so there would be no process to ask about.
echo '#include <unistd.h>
int main(void) { sleep(30); return 0; }' > $PF/slp.c
cc -o $PF/slp $PF/slp.c
$PF/slp & pf_pid=$!
pf_real=$(cd $PF && pwd -P)/slp
pf_seen=; for pf_i in 1 2 3 4 5 6 7 8 9 10; do pf_seen=$(exe_of_pid $pf_pid 2>/dev/null) && [ -n "$pf_seen" ] && break; sleep 0.2; done
[ "$pf_seen" = "$pf_real" ] && ok "exe_of_pid prints the real path of the executable a process runs" || bad "exe_of_pid: '$pf_seen', not '$pf_real'"
rm -f $PF/slp; cc -o $PF/slp $PF/slp.c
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

# volume_mounted and the mount table.
volume_mounted "$VOL" && ok "volume_mounted: the test volume is mounted" || bad "volume_mounted $VOL"
volume_mounted / && ok "volume_mounted: / is mounted" || bad "volume_mounted /"
! volume_mounted $PF && ok "volume_mounted: a folder that is not a mount point is not mounted" || bad "volume_mounted took $PF for a mount point"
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
pf_eq "Platform.lock_dir on macOS is <home>/Library/Application Support/fabrikito" "$($PFRB lock-dir /Users/u macos 2>&1)" "/Users/u/Library/Application Support/fabrikito"
pf_eq "Platform.lock_dir on Linux is <home>/.local/state/fabrikito" "$($PFRB lock-dir /home/u linux 2>&1)" "/home/u/.local/state/fabrikito"
# The path written out, not lock-dir's answer for $FAB_OS: two equal errors would pass that comparison.
case $FAB_OS in macos) pf_e="/h/Library/Application Support/fabrikito" ;; *) pf_e="/h/.local/state/fabrikito" ;; esac
pf_eq "Platform.lock_dir with no platform given is this platform's" "$($PFRB lock-dir /h 2>&1)" "$pf_e"
pf_eq "Platform.removable_root on macOS: /Volumes/<name>" "$($PFRB removable-root '/Volumes/My Drive/a/b' macos 2>&1)" "/Volumes/My Drive"
pf_eq "Platform.removable_root on Linux: /media/<user>/<name>" "$($PFRB removable-root /media/u/Drive/x linux 2>&1)" "/media/u/Drive"
pf_eq "Platform.removable_root on Linux: /run/media/<user>/<name>" "$($PFRB removable-root /run/media/u/Drive/x/y linux 2>&1)" "/run/media/u/Drive"
pf_eq "Platform.removable_root on Linux: /mnt/<name>" "$($PFRB removable-root /mnt/data linux 2>&1)" "/mnt/data"
out=$($PFRB removable-root /Volumes/Drive/x linux 2>&1); rc=$?
out2=$($PFRB removable-root /mnt/data/x macos 2>&1); rc2=$?
out3=$($PFRB removable-root /home/u/x linux 2>&1); rc3=$?
[ $rc = 1 ] && [ $rc2 = 1 ] && [ $rc3 = 1 ] && [ -z "$out$out2$out3" ] && ok "Platform.removable_root: none for another platform's root or a path on no removable root" || bad "removable_root none: '$out' '$out2' '$out3' ($rc $rc2 $rc3)"
pf_eq "Platform.fold: NFC and lower case" "$($PFRB fold "$(printf 'E\314\201COLE/Dir')" 2>&1)" "$(printf '\303\251cole/dir')"

# fabrikito refuses an unknown platform before it reads a team file, and is unchanged on Darwin.
for pf_n in FreeBSD Darwin; do mkdir -p $PF/uname-$pf_n; printf '#!/bin/sh\necho %s\n' $pf_n > $PF/uname-$pf_n/uname; chmod +x $PF/uname-$pf_n/uname; done
out=$(PATH=$PF/uname-FreeBSD:$PATH $S -c $PF/no-team.yaml check 2>&1); rc=$?
[ $rc = 1 ] && [ "$out" = "error: unsupported platform: FreeBSD (fabrikito runs on macOS and Linux)" ] && ok "fabrikito check on FreeBSD exits 1 with unsupported platform, before looking for the team file" || bad "fabrikito check on FreeBSD (rc=$rc): $out"
out=$(PATH=$PF/uname-FreeBSD:$PATH $S -c $T/team.yaml check 2>&1); rc=$?
[ $rc = 1 ] && [ "$out" = "error: unsupported platform: FreeBSD (fabrikito runs on macOS and Linux)" ] && ok "fabrikito check on FreeBSD with a valid team file prints only the refusal" || bad "fabrikito check on FreeBSD with a team file (rc=$rc): $(echo "$out" | head -3)"
out=$($S -c $T/team.yaml check 2>&1); rc=$?
out2=$(PATH=$PF/uname-Darwin:$PATH $S -c $T/team.yaml check 2>&1); rc2=$?
[ $rc = $rc2 ] && [ "$out" = "$out2" ] && [ -n "$out" ] && ok "fabrikito check with a uname that prints Darwin prints what it prints on this host (rc=$rc)" || { bad "fabrikito check with Darwin differs (rc $rc, $rc2)"; diff <(echo "$out") <(echo "$out2") | head -5; }

# The skips above: each printed its reason, and each was counted.
pf_n=$((skipn - pf_skips0))
[ "$pf_n" -gt 0 ] && [ "$pf_n" = "$(wc -l < $PF/skips | tr -d ' ')" ] && ! grep -vqE '^skip: .+ \((macOS|Linux) only: .+\)$' $PF/skips \
  && ok "each skipped case printed 'skip: <name> (<platform> only: <why>)' and was counted ($pf_n here)" || { bad "skips: counted $pf_n"; cat $PF/skips 2>&1 | head -3; }
rm -rf $PF
e2e_end=platform # the last line: test/e2e.sh checks that the file ran to here
