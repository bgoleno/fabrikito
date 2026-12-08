# The host's requirements (docs/design-linux.md, section 6; #380): what check prints about the platform
# and its tools, and the install hint of a missing tool. Sourced by fabrikito after lib/platform.sh, which
# sets FAB_OS. Written for bash 3.2, as the rest of fabrikito.
#
# A tool's minimum is the oldest version tested on the platform, nothing older (section 6): an older one
# may well work, but nothing runs it, so check warns and refuses nothing. git older than 2.36 is refused
# where the worktrees are listed, as before; a missing ruby when fabrikito starts, and a missing tmux by up.

# host_min <tool>: the oldest version tested on this platform. Linux: Ubuntu 24.04's archive. macOS: the
# system bash and ruby, and what the e2e runs. claude: the version the input box `say` recognises was
# checked on (docs/messaging.md).
host_min() {
  case $FAB_OS:$1 in
    macos:bash) echo 3.2 ;; macos:ruby) echo 2.6 ;; macos:tmux) echo 3.7b ;; macos:git) echo 2.36 ;; macos:perl) echo 5.34 ;;
    linux:bash) echo 5.2 ;; linux:ruby) echo 3.2 ;; linux:tmux) echo 3.4 ;; linux:git) echo 2.43 ;; linux:perl) echo 5.38 ;;
    *:claude) echo 2.1.316 ;;
  esac
}

# host_hint <tool>: how to get a missing tool here, as "; ..." to end a message with, or nothing.
host_hint() {
  case $FAB_OS:$1 in
    macos:ruby) echo "; it ships with macOS" ;;
    linux:ruby | linux:tmux | linux:git | linux:perl) echo "; install it: sudo apt install $1" ;;
  esac
}

# host_fields <version>: its numbers, space separated, for comparing. Text before the first digit goes
# (tmux next-3.6), and a letter after a number is one more field, a as 1 (tmux 3.7b is 3 7 2). What
# follows anything else is left out (2.6.10p210 is 2 6 10 16, 3.2.57(1)-release is 3 2 57).
host_fields() {
  local v=$1 n c out=""
  v=${v#"${v%%[0-9]*}"}
  while [ -n "$v" ]; do
    n=${v%%[!0-9]*}
    [ -n "$n" ] || break
    out="$out $((10#$n))"
    v=${v#"$n"}
    case $v in
      .[0-9]*) v=${v#.} ;;
      [a-z]*) c=${v:0:1}; out="$out $(($(printf '%d' "'$c") - 96))"; break ;;
      *) break ;;
    esac
  done
  echo $out
}

# host_older <version> <minimum>: true when the version is older. A version with no number in it is not.
host_older() {
  local a b i x y
  a=($(host_fields "$1")) b=($(host_fields "$2"))
  [ ${#a[@]} -gt 0 ] || return 1
  i=0
  while [ $i -lt ${#a[@]} ] || [ $i -lt ${#b[@]} ]; do
    x=${a[$i]:-0} y=${b[$i]:-0}
    [ "$x" -lt "$y" ] && return 0
    [ "$x" -gt "$y" ] && return 1
    i=$((i + 1))
  done
  return 1
}

# host_version <tool>: its version, or nothing when it is not on PATH or prints none. bash is the one
# running this.
host_version() {
  local v=""
  case $1 in
    bash) v="${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}.${BASH_VERSINFO[2]}" ;;
    ruby) command -v ruby >/dev/null && v=$(ruby -e 'print RUBY_VERSION' 2>/dev/null) ;;
    tmux) command -v tmux >/dev/null && v=$(tmux -V 2>/dev/null) && v=${v#tmux } ;;
    git) command -v git >/dev/null && v=$(git --version 2>/dev/null) && v=${v#git version } && v=${v%% *} ;;
    perl) command -v perl >/dev/null && v=$(perl -e 'printf "%vd", $^V' 2>/dev/null) ;;
  esac
  printf '%s' "$v"
}

# host_block <claude version>: check's lines on the host, then a warning for each tool older than its
# minimum or missing, and on Linux for a locale that is not UTF-8. claude's version comes from the caller,
# which has found claude already; its absence is reported on check's own claude line.
host_block() {
  local name="" t v m list="" warn=""
  # fabrikito runs under set -e: a tool that fails here leaves the name or the character set unknown, and
  # must not end check (#380).
  case $FAB_OS in
    macos) name=$(sw_vers -productVersion 2>/dev/null) || name="" ;;
    linux) if [ -r /etc/os-release ]; then name=$(. /etc/os-release 2>/dev/null && printf '%s' "${PRETTY_NAME:-}") || name=""; fi ;;
  esac
  for t in bash ruby tmux git perl claude; do
    if [ "$t" = claude ]; then v=${1:-}; else v=$(host_version "$t"); fi
    m=$(host_min "$t")
    list="$list${list:+, }$t ${v:-not found} [$m]"
    if [ -z "$v" ]; then
      [ "$t" = claude ] || warn="${warn}warning: $t not found$(host_hint "$t")"$'\n'
    elif host_older "$v" "$m"; then
      warn="${warn}warning: $t $v is older than $m, the oldest version tested on $FAB_OS: it may work, but no test runs it"$'\n'
    fi
  done
  if [ "$FAB_OS" = linux ]; then
    v=$(locale charmap 2>/dev/null) || v=""
    case $v in
      UTF-8 | utf-8 | UTF8 | utf8) ;;
      *) warn="${warn}warning: the locale's character set is ${v:-unknown}, not UTF-8 (LANG=${LANG:-}, LC_ALL=${LC_ALL:-}, LC_CTYPE=${LC_CTYPE:-}): say finds Claude Code's input box by the box-drawing characters it draws, and could refuse every send; set LANG=C.UTF-8, or another UTF-8 locale, where up runs"$'\n' ;;
    esac
  fi
  echo "host      : $FAB_OS${name:+ ($name)}; each tool's version, with the oldest tested here in brackets:"
  echo "            $list"
  printf '%s' "$warn"
}
