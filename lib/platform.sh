# The platform layer (#376, docs/design-linux.md section 2). Sourced, by fabrikito right after it finds
# its folder and by test/e2e/lib.sh, under bash 3.2 or later. Every operation whose form differs between
# macOS and Linux is a function here, and a caller never writes a platform's own form: one file holds the
# platform behaviour, and a lint (#380) can hold every other file to that.
#
# The contract that makes a helper safe: it prints only on success, and fails with nothing on standard
# output (and nothing on standard error) otherwise. A tool that fails is a failure here even when it
# printed text: GNU `stat`, given the macOS form `stat -f %l <file>`, reads `%l` as a second file name,
# prints the file system's details and exits 1. So is a tool that answers with other text and exits 0,
# as GNU `stat -f <file>` does with the same details. Any answer the helper does not expect is a
# failure, so a caller is never handed text it did not expect. The caller keeps its own decision about
# what a failure means.
#
# FAB_OS is macos or linux, from `uname -s`. lib/platform.rb reads the same name (Etc.uname), so bash
# and Ruby agree. There is no variable or key to force a platform: a forced one would pick commands the
# host does not have. On any other platform, sourcing this file prints the refusal and returns 1.

case $(uname -s 2>/dev/null) in
  Darwin) FAB_OS=macos ;;
  Linux) FAB_OS=linux ;;
  *)
    echo "error: unsupported platform: $(uname -s 2>/dev/null) (fabrikito runs on macOS and Linux)" >&2
    return 1
    ;;
esac
FAB_PLATFORM_RB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/platform.rb"
# FAB_ARCH is the machine, from `uname -m` (arm64 and x86_64 on macOS, aarch64 and x86_64 on Linux): with
# FAB_OS it names the platform a claude copy was made for (#704). Any other machine name made only of letters,
# digits and _ is kept as it is; unknown when uname fails or prints anything else, since the name goes into a path.
FAB_ARCH=$(uname -m 2>/dev/null)
[[ $FAB_ARCH =~ ^[A-Za-z0-9_]+$ ]] || FAB_ARCH=unknown

# pf_out <pattern> <value>: print the value when it matches the extended regular expression (the whole
# of it), else fail. What each helper checks its tool's answer with before printing it.
pf_out() { [[ $2 =~ ^($1)$ ]] || return 1; printf '%s\n' "$2"; }

# fs_links, fs_size, fs_mode, fs_dev_ino <file>: the number of names (hard links) of a file, its size in
# bytes, its permission bits in octal (the low nine bits only: BSD %Lp leaves out the setuid, setgid and
# sticky bits, so GNU %a's fourth digit is dropped to match), and "<device> <inode>", both in decimal.
# None follows a symbolic link at <file>, as `stat` without -L does not.
# On macOS the stat on PATH can be GNU's (Homebrew's coreutils with gnubin first on PATH, #550), which fails
# the BSD form as said above. So when the BSD form fails or answers other text, the same stat is asked in
# GNU's form. Each answer is checked the same way, so a stat that fails or answers other text to both still
# fails. The stat on PATH is kept, not the system's by its path: the e2e puts a failing one first on PATH to
# show that each caller fails closed (fs_mode_sys, below, is the one helper that names the system's). On
# Linux only GNU's form is asked, as before.
fs_stat() { # <BSD format> <GNU format> <pattern> <file>
  local v
  [ -n "${4:-}" ] || return 1
  if [ "$FAB_OS" = macos ]; then
    v=$("$FAB_STAT" -f "$1" -- "$4" 2>/dev/null) && pf_out "$3" "$v" && return 0
  fi
  v=$("$FAB_STAT" -c "$2" -- "$4" 2>/dev/null) || return 1
  pf_out "$3" "$v"
}
# The stat fs_stat runs: the one on PATH. fs_mode_sys sets it to the platform's own for one call. Set here,
# so a value from the environment is never used.
FAB_STAT=stat
fs_links() { fs_stat %l %h '[0-9]+' "${1:-}"; }
fs_size() { fs_stat %z %s '[0-9]+' "${1:-}"; }
fs_mode() {
  local v
  v=$(fs_stat %Lp %a '[0-7]{1,4}' "${1:-}") || return 1
  [ ${#v} -le 3 ] || v=${v#?}
  printf '%s\n' "$v"
}
fs_dev_ino() { fs_stat '%d %i' '%d %i' '[0-9]+ [0-9]+' "${1:-}"; }
# fs_mode_sys <file>: fs_mode, read with the platform's own stat: /usr/bin/stat on macOS, by its path, so a
# GNU stat first on PATH (Homebrew's coreutils with gnubin) cannot fail it on a host that works (tl on
# #513). For a check that a working host must pass, such as the tmux folder check before every tmux call
# (lib/tmux_socket.sh). fs_mode keeps the stat on PATH, which e2e cases replace with a failing one to show
# that a caller fails closed. On Linux the stat on PATH is GNU's, the platform's own, and is kept: not every
# distribution has it at /usr/bin.
fs_mode_sys() {
  local FAB_STAT=stat
  [ "$FAB_OS" != macos ] || FAB_STAT=/usr/bin/stat
  fs_mode "${1:-}"
}

# sock_path_max: the longest socket path tmux can connect to or listen on, in bytes: the size of a socket
# address's sun_path less its closing NUL, 104 on macOS and 108 on Linux (#320). tmux fails a longer one.
# realpath_past_stat <path>: on macOS, the path as realpath(3) resolves it, for a path stat cannot find
# (#605, tl on #626). macOS's realpath resolves a file spelt with a trailing slash, /. or /.. after it,
# where stat fails with ENOTDIR, and tmux takes realpath's answer for TMUX_TMPDIR. glibc's realpath fails on
# those as stat does, so on Linux this fails, and the stat answer stands. Ruby's File.realpath gives
# macOS's answer on both platforms (seen in Ruby 2.6 on macOS and 3.2 on Linux), hence the platform test.
realpath_past_stat() {
  [ "$FAB_OS" = macos ] || return 1
  pf_out '/.+' "$(ruby -e 'print File.realpath(ARGV[0])' -- "$1" 2>/dev/null)"
}
sock_path_max() { if [ "$FAB_OS" = macos ]; then echo 103; else echo 107; fi; }

# user_temp_dir: the per-user temp folder the system gives a login that sets no TMPDIR of its own, as a
# terminal gets it: on macOS, the DARWIN_USER_TEMP_DIR launchd hands it as TMPDIR (under /var/folders,
# trailing slash and all). Linux gives none, so it fails there, as it does on any other answer (#320).
user_temp_dir() {
  [ "$FAB_OS" = macos ] || return 1
  pf_out '/.+' "$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null)"
}

# epoch_time <seconds>: that moment in local time, as 2026-12-02T09:30:00. Only digits are taken: BSD
# `date -r` given a path prints that file's time instead.
epoch_time() {
  local v
  [[ ${1:-} =~ ^[0-9]+$ ]] || return 1
  if [ "$FAB_OS" = macos ]; then v=$(date -r "$1" '+%Y-%m-%dT%H:%M:%S' 2>/dev/null) || return 1
  else v=$(date -d "@$1" '+%Y-%m-%dT%H:%M:%S' 2>/dev/null) || return 1; fi
  pf_out '[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}' "$v"
}

# sha256_hex: the SHA-256 of standard input, as its 64 lowercase hex digits and nothing else.
sha256_hex() {
  local v
  if [ "$FAB_OS" = macos ]; then v=$(shasum -a 256 2>/dev/null) || return 1
  else v=$(sha256sum 2>/dev/null) || return 1; fi
  pf_out '[0-9a-f]{64}' "${v%%[!0-9a-f]*}"
}

# sed_inplace <script> <file>: edit the file in place with sed, leaving no backup. BSD and GNU sed both
# take a suffix written as part of -i (`sed -i<suffix>`, the -i.bak form decided on #373), so the one
# form works on both; the backup is removed after the edit. Its suffix is the helper's own (.fab-sed.<pid>),
# not .bak, so a <file>.bak the caller keeps is never overwritten or removed; if a file with that name is
# there, the helper refuses. The file is replaced by a new one, as sed -i does. Refused before sed runs,
# so nothing is made or changed: a file that is not there, and a link (BSD sed refuses one, GNU sed
# would put a plain file in its place, so the two platforms would differ). When sed fails, the backup is
# removed only while a regular file that is not a link is at the path: a sed that failed between its
# renames (GNU sed can) may have left the file only under the backup's name. It is moved back when
# nothing is there (sec on #384), and left as it is when something else is (a folder, a link: sec on #387).
sed_inplace() {
  local bak=.fab-sed.$$
  [ $# -eq 2 ] && [ -f "$2" ] && [ ! -L "$2" ] || return 1
  [ ! -e "$2$bak" ] && [ ! -L "$2$bak" ] || return 1
  if ! sed -i"$bak" -e "$1" -- "$2" 2>/dev/null; then
    if [ -f "$2" ] && [ ! -L "$2" ]; then rm -f -- "$2$bak"
    elif [ ! -e "$2" ] && [ ! -L "$2" ] && [ -f "$2$bak" ] && [ ! -L "$2$bak" ]; then mv -- "$2$bak" "$2" 2>/dev/null
    fi
    return 1
  fi
  rm -f -- "$2$bak"
}

# sed_lines <sed args...>: sed that passes each line on as it comes, not when its buffer fills (BSD -l,
# GNU -u), for output shown while a program runs. A filter: it prints what sed prints.
sed_lines() { if [ "$FAB_OS" = macos ]; then sed -l "$@"; else sed -u "$@"; fi; }

# clone_copy <src> <dst>: copy a file, sharing its blocks where the file system can (an APFS clone, a
# reflink), and print how: clone or copy. Linux prints copy either way: `cp --reflink=auto` does not say
# which it did. A failed clone attempt's partial file is removed before the plain copy; on failure the
# caller removes <dst>, as it does today. Anything at <dst> that is a link (dangling or not) or a folder
# is refused before cp runs (sec on #384): GNU cp writes through a link where macOS cp -c replaces it, and
# both copy into a folder, so the two platforms would differ and neither would write <dst> itself.
clone_copy() {
  [ $# -eq 2 ] && [ -f "$1" ] || return 1
  [ ! -L "$2" ] && [ ! -d "$2" ] || return 1
  if [ "$FAB_OS" = macos ]; then
    if cp -c -- "$1" "$2" 2>/dev/null; then echo clone; return 0; fi
    rm -f -- "$2"
    cp -- "$1" "$2" 2>/dev/null || return 1
  else
    cp --reflink=auto -- "$1" "$2" 2>/dev/null || return 1
  fi
  echo copy
}

# exe_of_pid <pid>: the real path of the executable process <pid> runs, or REPLACED when the file at
# that path is no longer the one it runs (another file put there, or the path gone). Fails, printing
# nothing, when it cannot be told. Both systems keep naming the old path after a replacement, so the
# device and inode the process runs are compared with those of the file at the path.
exe_of_pid() {
  local line dev ino path
  [[ ${1:-} =~ ^[0-9]+$ ]] || return 1
  if [ "$FAB_OS" = macos ]; then
    # The first text file lsof lists for a process is its executable: "<device, hex> <inode> <path>".
    # awk reads to the end and prints in END: an exit at the first record would leave lsof writing to a
    # closed pipe, and under pipefail (as fabrikito runs) its SIGPIPE would fail the lookup.
    line=$(lsof -a -p "$1" -d txt -FDin 2>/dev/null |
      awk '!r && /^D/ { d = substr($0, 2) } !r && /^i/ { i = substr($0, 2) } !r && /^n/ { r = d " " i " " substr($0, 2) }
        END { if (r != "") print r }') || return 1
    pf_out "0x[0-9a-fA-F]+ [0-9]+ /.*" "$line" >/dev/null || return 1
    dev=$(printf '%d' "${line%% *}" 2>/dev/null) || return 1
    line=${line#* }; ino=${line%% *}; path=${line#* }
    # lsof prints a byte it does not show as \xHH (the format characters of #442, U+200C and the rest,
    # come out as their UTF-8 bytes), a tab and the like as \t, and a backslash doubled, so %b gives the
    # path on disk back, byte for byte (#497). The x keeps a newline at the end. A control character
    # lsof prints as ^A, which cannot be told from those two characters: such a path stays as printed,
    # and is found REPLACED, as before.
    path=$(printf '%bx' "$path"); path=${path%x}
  else
    line=$(stat -L -c '%d %i' -- "/proc/$1/exe" 2>/dev/null) || return 1
    pf_out "[0-9]+ [0-9]+" "$line" >/dev/null || return 1
    dev=${line% *}; ino=${line#* }
    path=$(readlink -- "/proc/$1/exe" 2>/dev/null) || return 1
    # The kernel marks a path whose file was removed; the comparison below then finds REPLACED.
    path=${path% (deleted)}
    [[ $path == /* ]] || return 1
  fi
  if [ "$(fs_dev_ino "$path" 2>/dev/null)" = "$dev $ino" ]; then printf '%s\n' "$path"; else echo REPLACED; fi
}

# run_osa <osascript arguments>: osascript with a time limit of 30 seconds, printing what it printed
# (standard output and error) and returning its status. A macOS Automation permission prompt would
# otherwise leave it waiting forever, and `up` with it. On Linux there is no osascript: it fails, saying
# so on standard error, and runs nothing.
run_osa() {
  local out p i rc=0
  if [ "$FAB_OS" != macos ]; then echo "osascript is macOS only (the iTerm view needs macOS)" >&2; return 1; fi
  out=$(mktemp "${TMPDIR:-/tmp}/fabrikito-osa.XXXXXX") || return 1
  osascript "$@" >"$out" 2>&1 &
  p=$!
  for i in $(seq 1 60); do
    kill -0 "$p" 2>/dev/null || break
    sleep 0.5
  done
  if kill -0 "$p" 2>/dev/null; then
    kill "$p" 2>/dev/null
    rm -f "$out"
    echo "osascript timed out after 30s (is a macOS Automation permission prompt waiting for iTerm?)" >&2
    return 1
  fi
  wait "$p" || rc=$?
  cat "$out"
  rm -f "$out"
  return "$rc"
}

# run_group_limited <seconds> <output file> <dev>:<ino>|- <command> [args...] (#830): runs the command in a process
# group of its own, with stdin from /dev/null and stdout and stderr into the file, and prints "exit <status>" when it
# ends in time or "timeout" when it does not. At the limit the whole group is stopped: TERM, then KILL two seconds
# later. run_osa stops its one pid, which a command that forks outlives.
# - The group comes from perl's setpgrp, as in lib/stop_gate.sh: macOS has no setsid(1), and both systems have perl.
#   "or exit 127" makes a command that cannot be run fail, as perl falls off the end of its script with 0 when exec
#   fails.
# - <dev>:<ino>: the command is run only while it is that file, compared just before the exec (126 and a line in
#   the output when it is not): its caller checked that file, and a link swapped in since would run another.
# - The environment is a fixed one, from env -i: PATH=/usr/bin:/bin:/usr/sbin:/sbin, LANG, and HOME from the user
#   database, not the caller's (a wrapper that reads it finds the account's own). Nothing of the
#   caller's (a PATH with a worktree in it, BASH_ENV, PERL5OPT, PERL5LIB, RUBYOPT) reaches perl or the command, and
#   env and perl are named by their full paths.
# - What the command leaves running in its group when it ends in time is stopped too. The shell's own notice of a
#   job that a signal ended goes nowhere.
run_group_limited() {
  local limit=$1 out=$2 want=$3 pid ticks=0 rc=0 i
  shift 3
  /usr/bin/env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin LANG="${LANG:-C}" /usr/bin/perl -e '
    my $want = shift;
    $ENV{HOME} = (getpwuid($<))[7] || "/";
    if ($want ne "-") {
      my @s = stat($ARGV[0]);
      unless (@s && "$s[0]:$s[1]" eq $want) { print STDERR "the program is not the file that was checked: not run\n"; exit 126 }
    }
    setpgrp(0, 0); exec { $ARGV[0] } @ARGV or exit 127' "$want" "$@" </dev/null >"$out" 2>&1 &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$ticks" -ge $((limit * 10)) ]; then
      kill -TERM -- "-$pid" 2>/dev/null
      for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do kill -0 -- "-$pid" 2>/dev/null || break; sleep 0.1; done
      kill -KILL -- "-$pid" 2>/dev/null
      { wait "$pid"; } 2>/dev/null || true
      echo timeout
      return 0
    fi
    sleep 0.1
    ticks=$((ticks + 1))
  done
  { wait "$pid"; } 2>/dev/null || rc=$?
  kill -KILL -- "-$pid" 2>/dev/null || true
  echo "exit $rc"
}

# The processes at work in a folder. cwd_pids answers for one folder; a caller that asks about several
# takes one list (cwd_list) and matches each folder in it (cwd_form, then cwd_match), so one lsof call
# answers for all of them. Linux reads /proc, which shows the folders of this user's processes only:
# what cannot be read there of another user's is not counted.
#
# cwd_pids <dir>: the pids, on one line, of the processes whose working folder is <dir> (its physical
# path) or a folder inside it; nothing when there are none. Returns 2 when it cannot answer, 3 for a path
# it cannot match as written (cwd_form), and 4 when there is no lsof (macOS).
cwd_pids() {
  local p out rc=0
  p=$(cwd_form "${1:-}") || rc=$?
  [ "$rc" -eq 0 ] || return "$rc"
  out=$(cwd_list) || rc=$?
  [ "$rc" -eq 0 ] || return "$rc"
  printf '%s\n' "$out" | cwd_match "$p" || return 2
}

# cwd_form <dir>: <dir> as cwd_list gives a working folder (its physical path), or status 2 when it
# cannot be entered, or 3 when it cannot be matched there. lsof writes a backslash as two, an ASCII
# control as ^X or backslash-letter, a newline as backslash-n, and a byte that is not valid UTF-8 as \xNN,
# all of which a folder name of its own could also hold, so a path with any of them is not matched at all.
# Linux refuses the same paths, so both answer alike. Any other character is matched in both the forms
# lsof uses (cwd_match).
cwd_form() {
  local p
  [ -n "${1:-}" ] || return 2
  p=$(CDPATH= cd -- "$1" 2>/dev/null && pwd -P) || return 2
  # A newline too: grep reads lines, so it would never see one.
  case $p in *\\* | *$'\n'*) return 3 ;; esac
  # A here-string, not a pipe: under pipefail, grep -q stopping early could fail the printf.
  if LC_ALL=C grep -q '[[:cntrl:]]' <<<"$p"; then return 3; fi
  if LC_ALL=C grep -q '[^ -~]' <<<"$p" && ! ruby -e 'exit(ARGV[0].dup.force_encoding("UTF-8").valid_encoding?)' "$p" 2>/dev/null; then return 3; fi
  printf '%s\n' "$p"
}

# cwd_list: every process's working folder, as `lsof -w -d cwd -F pn` lists them (a line p<pid>, then a
# line n<folder>), or status 2 when there is no answer, and 4 when there is no lsof. macOS: lsof from PATH,
# or /usr/sbin/lsof when PATH has none (a script's PATH of /usr/bin:/bin holds none). It runs with a time
# limit (cwd_list_limit: TEAM_LSOF_TIMEOUT seconds, default 20; it takes about half a second), in a
# process group of its own that is killed at the limit, since an lsof that hangs (an unreachable network
# mount) must not hang its caller. Past the limit there is no answer. The wait after the KILL is bounded
# too: an lsof stuck in the kernel (uninterruptible, on a dead mount) is left behind rather than waited
# for. lsof lists itself, so a list without its own pid is no answer (an empty one, or other text), and
# so is the list of an lsof that a signal ended.
# Linux: the same lines, from /proc/<pid>/cwd, and no answer unless the folder of the shell that reads
# them is among them. A newline in another process's folder only adds lines, which can name a folder
# that is not there but never hide one that is. The list holds what can be seen: /proc shows another
# user's folders to no one, and this user's own non-dumpable processes (ssh, ssh-agent, gpg-agent) to
# no one but root. Each of those that is this user's, by the real uid in /proc/<pid>/status (their
# /proc entries are shown as root's), still there and not a zombie, gets a line u<pid> instead
# (cwd_unread), so a caller can name it rather than skip it silently. It is not counted as a
# user of any folder: such agents are always running and work in / or the home folder, so counting them
# would refuse every worktree on a host with an ssh-agent; a parent that works in the folder (the shell
# or git that started an ssh) is readable and is counted. A caller that removes files decides about
# its own (pid_under).
cwd_list() {
  local l out c pid me self seen
  if [ "$FAB_OS" = macos ]; then
    l=$(cwd_lsof) || return 4
    out=$(ruby -e 'limit = Float(ARGV.shift); r, w = IO.pipe
      pid = spawn(*ARGV, out: w, err: File::NULL, pgroup: true); w.close
      out = +""; t = Thread.new { out << r.read }
      unless t.join(limit)
        begin; Process.kill("KILL", -pid); rescue SystemCallError; end
        Thread.new { Process.wait(pid) }.join(2); exit! 124
      end
      Process.wait(pid)
      # An lsof killed by a signal may have stopped before the folder that matters: no answer.
      exit 1 unless $?.exited?
      exit 1 unless out.b.each_line.any? { |x| x.chomp == "p#{pid}" }
      print out' "$(cwd_list_limit)" "$l" -w -d cwd -F pn 2>/dev/null) || return 2
  else
    [ -r /proc/self/cwd ] || [ -L /proc/self/cwd ] || return 2
    me=$(id -u 2>/dev/null) || return 2
    # The list counts only if it holds the folder of the shell that built it, read like every other,
    # as macOS needs lsof's own pid: a readlink that fails for every pid would otherwise leave only u
    # lines, a list that names no user of any folder. BASHPID (bash 4, which Linux has; macOS bash 3.2
    # has none, so it is read in this branch only) is that shell, a subshell of the caller's.
    self=$BASHPID; seen=""
    out=""
    for c in /proc/[0-9]*/cwd; do
      pid=${c#/proc/}; pid=${pid%/cwd}
      if l=$(readlink -- "$c" 2>/dev/null) && [ -n "$l" ]; then
        out="${out}p$pid"$'\n'"n$l"$'\n'; [ "$pid" != "$self" ] || seen=1; continue
      fi
      l=$(pf_live_uid "$pid") && [ "$l" = "$me" ] && [ -d "/proc/$pid" ] && out="${out}u$pid"$'\n'
    done
    [ -n "$seen" ] || return 2
  fi
  [ -n "$out" ] || return 2
  printf '%s\n' "${out%$'\n'}"
}
# The real uid of process <pid>, from /proc/<pid>/status (Linux), which any user can read, or nothing
# (status 1) for a zombie (State: Z, before Uid: in that file): it has exited and holds no folder, and
# named as unread under the team's tmux server it would keep migrate refusing until it is reaped. A
# process whose main thread has exited while its other threads run shows Z too, and its folder cannot
# be read either (proc(5)): it is still running, so it counts as a zombie only when /proc/<pid>/task
# lists exactly one thread. A listing that cannot be read is not taken for "no other thread".
pf_live_uid() {
  local k v rest
  local -a t
  while read -r k v rest; do
    if [ "$k" = "State:" ] && [ "$v" = Z ]; then
      t=(/proc/"$1"/task/[0-9]*)
      [ "${#t[@]}" -ne 1 ] || [ ! -e "${t[0]}" ] || return 1
    fi
    [ "$k" = "Uid:" ] && { pf_out '[0-9]+' "$v"; return; }
  done 2>/dev/null <"/proc/$1/status"
  return 1
}
# cwd_unread: from cwd_list's lines on stdin, the pids of this user's processes whose working folder
# could not be read (Linux only), on one line; nothing when there are none.
cwd_unread() { awk '/^u[0-9]+$/ { printf "%s%s", (c++ ? " " : ""), substr($0, 2) } END { if (c) print "" }'; }

# pid_under <pid> <ancestor>: whether process <ancestor> is <pid> or one of its ancestors, by the parent
# chain (Linux: /proc/<pid>/stat, which any user can read; macOS: ps). Status 0 when it is, 1 when the
# chain reaches pid 1 or 0 without it, and 2 when the chain cannot be read all the way (a process gone
# meanwhile, a line that cannot be parsed, more than 4096 steps): a caller that removes files takes 2
# as "it is", and refuses rather than guess.
pid_under() {
  local p=${1:-} a=${2:-} n=0 st
  [[ $p =~ ^[0-9]+$ ]] && [[ $a =~ ^[0-9]+$ ]] || return 2
  while [ "$n" -lt 4096 ]; do
    [ "$p" = "$a" ] && return 0
    [ "$p" -gt 1 ] || return 1
    if [ "$FAB_OS" = macos ]; then p=$(ps -o ppid= -p "$p" 2>/dev/null) || return 2; p=${p// /}
    else st=$(cat "/proc/$p/stat" 2>/dev/null) && p=$(pf_stat_ppid "$st") || return 2; fi
    [[ $p =~ ^[0-9]+$ ]] || return 2
    n=$((n + 1))
  done
  return 2
}
# proc_hidepid: when /proc hides other users' processes from this user, the option it is mounted with, as
# /proc/mounts gives it (hidepid=2, or hidepid=invisible), and status 0; else nothing and status 1 (#726). Any
# hidepid but 0 (off) hides them (proc(5): 1 noaccess, 2 invisible, 4 ptraceable), unless this user is root or
# in the group its gid= option names, which see every process. On such a host pid_under cannot read a parent
# that is another user's (the sshd or login above a shell) and answers 2, so a caller can name this as the
# cause. The last mount on /proc is the one in effect. macOS has no /proc/mounts: status 1. It is read with cat,
# as pid_under reads /proc/<pid>/stat, so one stand-in shows a test such a host.
proc_hidepid() {
  local dev mnt fs opts rest o hp="" gid=""
  local -a ops
  [ "$(id -u 2>/dev/null)" != 0 ] || return 1
  while read -r dev mnt fs opts rest; do
    [ "$mnt" = /proc ] && [ "$fs" = proc ] || continue
    hp=""; gid=""
    IFS=, read -r -a ops <<<"$opts"
    for o in "${ops[@]}"; do
      case $o in hidepid=*) hp=$o ;; gid=*) gid=${o#gid=} ;; esac
    done
  done < <(cat /proc/mounts 2>/dev/null)
  case $hp in '' | hidepid=0 | hidepid=off) return 1 ;; esac
  if [ -n "$gid" ]; then for o in $(id -G 2>/dev/null); do [ "$o" != "$gid" ] || return 1; done; fi
  printf '%s\n' "$hp"
}
# pf_stat_ppid <line>: the parent's pid from a /proc/<pid>/stat line. The name (field 2) is in
# parentheses and may hold spaces and ")" (tmux's server is "tmux: server"), so the fields are read
# after the LAST ") ": the state, then the parent's pid.
pf_stat_ppid() {
  local st=${1:-}
  case $st in *") "*) ;; *) return 1 ;; esac
  st=${st##*) }; st=${st#* }
  pf_out '[0-9]+' "${st%% *}"
}
# pid_name <pid>: the process's short name (Linux: /proc/<pid>/comm; macOS: ps), or nothing.
pid_name() {
  [[ ${1:-} =~ ^[0-9]+$ ]] || return 1
  if [ "$FAB_OS" = macos ]; then ps -o comm= -p "$1" 2>/dev/null || return 1
  else cat "/proc/$1/comm" 2>/dev/null || return 1; fi
}
cwd_lsof() {
  local l
  if l=$(command -v lsof 2>/dev/null) && [ -n "$l" ]; then printf '%s\n' "$l"; return 0; fi
  if [ -x /usr/sbin/lsof ]; then echo /usr/sbin/lsof; return 0; fi
  return 1
}
cwd_list_limit() { case ${TEAM_LSOF_TIMEOUT:-} in '' | *[!0-9]*) echo 20 ;; *) echo "$TEAM_LSOF_TIMEOUT" ;; esac; }
# cwd_list_cmd: what cwd_list runs, for a message that tells the owner how to look by hand.
cwd_list_cmd() {
  if [ "$FAB_OS" = macos ]; then printf '%s -w -d cwd -F pn\n' "$(cwd_lsof || echo lsof)"
  else echo "readlink /proc/<pid>/cwd"; fi
}
# cwd_source: where cwd_list's answer comes from (lsof, or /proc), and cwd_why <status>: why cwd_pids,
# cwd_form or cwd_list could not answer, for a caller's message (2: no answer, 3: a path not matched,
# 4: no lsof). The macOS words are the ones the launcher printed before the layer.
cwd_source() { if [ "$FAB_OS" = macos ]; then echo lsof; else echo /proc; fi; }
cwd_why() {
  case ${1:-}:$FAB_OS in
    3:macos) echo "lsof escapes characters in its path (a backslash, a control character or bytes that are not UTF-8)" ;;
    3:*) echo "its path has a backslash, a control character, a newline or bytes that are not UTF-8, which are not matched in the list of working folders" ;;
    4:*) echo "lsof was found neither on PATH nor at /usr/sbin/lsof" ;;
    *) echo "$(cwd_source) gave no answer" ;;
  esac
}

# cwd_match <form>: from cwd_list's lines on stdin, the pids, on one line, whose working folder is <form>
# (as cwd_form gives it) or inside it; nothing when there are none. lsof prints a character it takes as
# printable in its locale as it is, and any other as its bytes, each written \xNN: é comes out as it is
# under a UTF-8 locale and as \xc3\xa9 under C, and a bidi override as its bytes under both, so one path
# can come out in both forms at once. Each character that is not ASCII is matched in either form; cwd_form
# has refused a path with a backslash of its own, so a \x in a line can only be such an escape. Both forms
# are matched on Linux too, where the lines hold the bytes: a folder named with a literal \xc3\xa9 is
# then taken for é, which names more processes, never fewer (qa on #387).
cwd_match() {
  # The path goes in through the environment, as bytes: an argument or awk -v would read escapes in it.
  P=$1 ruby -e '
    pat = ENV["P"].dup.force_encoding("UTF-8").each_char.map do |c|
      next Regexp.escape(c.b) if c.ascii_only?
      "(?:" + Regexp.escape(c.b) + "|" + c.bytes.map { |b| format("\\\\x(?i:%02x)", b) }.join + ")"
    end.join
    # Built as bytes whole: the literals here are in the locale encoding, so a path of ASCII only would
    # otherwise give a UTF-8 regexp under a UTF-8 locale, and matching it against a binary line that holds
    # the raw non-ASCII working folder of another process would raise.
    re = Regexp.new(("\\An" + pat + "(?:/|\\z)").b, Regexp::FIXEDENCODING)
    pids = []; pid = nil
    STDIN.binmode.each_line do |l|
      l = l.chomp
      if l.start_with?("p") then pid = l[1..-1]
      elsif l.start_with?("n") && re.match?(l) then pids << pid
      end
    end
    puts pids.join(" ") unless pids.empty?'
}

# volume_mounted <path>: whether <path> is a mount point (lib/platform.rb, Platform.mounted?). Prints
# nothing.
volume_mounted() {
  [ -n "${1:-}" ] || return 1
  ruby "$FAB_PLATFORM_RB" mounted "$1" >/dev/null 2>&1
}

# volume_fs <path>: "<type> <option,...>" of the mount point <path>, its file-system type and its mount
# options (lib/platform.rb, Platform.mount_entry), for the warnings of `check` (#379). Fails, printing
# nothing, when <path> is not a mount point or the table cannot be read.
volume_fs() {
  local v
  [ -n "${1:-}" ] || return 1
  v=$(ruby "$FAB_PLATFORM_RB" mount-entry "$1" 2>/dev/null) || return 1
  pf_out '[^ ]+ [^ ]*' "$v"
}
