# The platform layer (#376, docs/design-linux.md section 2). Sourced, by fabrikito right after it finds
# its folder and by test/e2e/lib.sh, under bash 3.2 or later. Every operation whose form differs between
# macOS and Linux is a function here, and a caller never writes a platform's own form: one file holds the
# platform behaviour, and a lint (#380) can hold every other file to that.
#
# The contract that makes a helper safe: it prints only on success, and fails with nothing on standard
# output (and nothing on standard error) otherwise. A tool that answers with other text and exits 0, as
# GNU `stat -f` does with a file system's details, is a failure here, so a caller is never handed text
# it did not expect. The caller keeps its own decision about what a failure means.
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

# pf_out <pattern> <value>: print the value when it matches the extended regular expression (the whole
# of it), else fail. What each helper checks its tool's answer with before printing it.
pf_out() { [[ $2 =~ ^($1)$ ]] || return 1; printf '%s\n' "$2"; }

# fs_links, fs_size, fs_mode, fs_dev_ino <file>: the number of names (hard links) of a file, its size in
# bytes, its permission bits in octal (the low nine bits only: BSD %Lp leaves out the setuid, setgid and
# sticky bits, so GNU %a's fourth digit is dropped to match), and "<device> <inode>", both in decimal.
# None follows a symbolic link at <file>, as `stat` without -L does not.
fs_stat() { # <BSD format> <GNU format> <pattern> <file>
  local v
  [ -n "${4:-}" ] || return 1
  if [ "$FAB_OS" = macos ]; then v=$(stat -f "$1" -- "$4" 2>/dev/null) || return 1
  else v=$(stat -c "$2" -- "$4" 2>/dev/null) || return 1; fi
  pf_out "$3" "$v"
}
fs_links() { fs_stat %l %h '[0-9]+' "${1:-}"; }
fs_size() { fs_stat %z %s '[0-9]+' "${1:-}"; }
fs_mode() {
  local v
  v=$(fs_stat %Lp %a '[0-7]{1,4}' "${1:-}") || return 1
  [ ${#v} -le 3 ] || v=${v#?}
  printf '%s\n' "$v"
}
fs_dev_ino() { fs_stat '%d %i' '%d %i' '[0-9]+ [0-9]+' "${1:-}"; }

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
# would put a plain file in its place, so the two platforms would differ).
sed_inplace() {
  local bak=.fab-sed.$$
  [ $# -eq 2 ] && [ -f "$2" ] && [ ! -L "$2" ] || return 1
  [ ! -e "$2$bak" ] && [ ! -L "$2$bak" ] || return 1
  sed -i"$bak" -e "$1" -- "$2" 2>/dev/null || { rm -f -- "$2$bak"; return 1; }
  rm -f -- "$2$bak"
}

# clone_copy <src> <dst>: copy a file, sharing its blocks where the file system can (an APFS clone, a
# reflink), and print how: clone or copy. Linux prints copy either way: `cp --reflink=auto` does not say
# which it did. A failed clone attempt's partial file is removed before the plain copy; on failure the
# caller removes <dst>, as it does today.
clone_copy() {
  [ $# -eq 2 ] && [ -f "$1" ] || return 1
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

# cwd_pids <dir>: the pids, on one line, of the processes whose working folder is <dir> (its physical
# path) or a folder inside it; nothing when there are none. Returns 2 when it cannot answer, and 3 for a
# path it could not match as written (macOS: lsof escapes a backslash, a control or a non-ASCII
# character in what it prints). Linux reads /proc, which shows the folders of this user's processes only:
# what can be read there of another user's is not counted.
cwd_pids() {
  local p out pid c list=
  p=$(CDPATH= cd -- "${1:-}" 2>/dev/null && pwd -P) || return 2
  if [ "$FAB_OS" = macos ]; then
    # A newline too: lsof prints it as backslash-n.
    case $p in *\\* | *$'\n'*) return 3 ;; esac
    LC_ALL=C grep -q '[^ -~]' <<<"$p" && return 3
    out=$(lsof -w -d cwd -F pn 2>/dev/null) || true
    # lsof lists itself at least, so an empty list means it failed.
    [ -n "$out" ] || return 2
    # The path goes in through the environment: awk -v would read escapes in it.
    printf '%s\n' "$out" | P=$p awk '
      BEGIN { p = ENVIRON["P"] }
      /^p/ { pid = substr($0, 2) }
      /^n/ { n = substr($0, 2); if (n == p || index(n, p "/") == 1) printf "%s%s", (c++ ? " " : ""), pid }
      END { if (c) print "" }'
  else
    [ -r /proc/self/cwd ] || [ -L /proc/self/cwd ] || return 2
    for c in /proc/[0-9]*/cwd; do
      pid=${c#/proc/}; pid=${pid%/cwd}
      out=$(readlink -- "$c" 2>/dev/null) || continue
      [ "$out" = "$p" ] || [ "${out#"$p"/}" != "$out" ] || continue
      list="$list${list:+ }$pid"
    done
    [ -z "$list" ] || printf '%s\n' "$list"
  fi
}

# volume_mounted <path>: whether <path> is a mount point (lib/platform.rb, Platform.mounted?). Prints
# nothing.
volume_mounted() {
  [ -n "${1:-}" ] || return 1
  ruby "$FAB_PLATFORM_RB" mounted "$1" >/dev/null 2>&1
}
