# Sourced by fabrikito and by lib/log_message.sh (#319): the one rule for which tmux socket a plain
# `tmux` call made from here reaches, so that every tmux call of the launcher and its hooks can name that
# socket with -S instead of leaving tmux to pick it.

# The socket path a plain `tmux` command run from here reaches, as written, worked out the way tmux 3.7
# picks it: the one named in $TMUX when that is set and its socket part is not empty (tmux, and
# test/guard/tmux, ignore a value that starts with a comma, #469), else tmux-<uid>/default under
# TMUX_TMPDIR. tmux falls back to /tmp, silently, when TMUX_TMPDIR is empty or names nothing that is there
# (seen 2026-10-30), so those count as /tmp. tmux expands TMUX_TMPDIR after it splits its list of socket
# folders on colons (make_label and expand_paths in tmux.c), so a value with a colon is one folder to it, used
# whole when it is there (seen in tmux 3.4 and 3.8a, #605). A value that is there but is no folder (a file) is
# kept too, as tmux keeps it: tmux then fails every call that names no socket, and so does
# tmux_socket_dir_ready for the folder below it; fabrikito refuses it by name first (tmpdir_refuse). Callers
# take it with a . after it, which keeps a trailing newline the $( ) would drop.
tmux_socket_path() {
  local d
  if [ -n "${TMUX:-}" ] && [ "${TMUX#,}" = "$TMUX" ]; then
    printf '%s' "${TMUX%%,*}"
  else
    d=${TMUX_TMPDIR:-}
    # tmux keeps the value when realpath(3) resolves it, and takes what realpath gives. stat agrees with
    # realpath but for a file spelt with a trailing slash, /. or /.. after it, which macOS's realpath resolves
    # (tl on #626): realpath_past_stat (lib/platform.sh) gives that answer there.
    if [ -z "$d" ]; then
      d=/tmp
    elif [ ! -e "$d" ]; then
      d=$(realpath_past_stat "$d") || d=/tmp
    fi
    printf '%s' "$d/tmux-$(id -u)/default"
  fi
}

# The folder tmux makes for that socket itself, tmux-<uid> under TMUX_TMPDIR or /tmp, printed when the
# socket comes from that rule; nothing when TMUX names the socket, as tmux then takes the path as given.
tmux_socket_dir() {
  local p
  [ -n "${TMUX:-}" ] && [ "${TMUX#,}" = "$TMUX" ] && return 0
  p=$(tmux_socket_path; printf .); p=${p%.}
  printf '%s' "${p%/*}"
}

# tmux_socket_dir_ready <folder>: what tmux does with that folder before every call that names no socket
# (make_label in tmux.c): make it, mode 0700, then refuse it unless it is a folder, not a link, owned by
# the user, with no permission for others. With -S tmux does none of this: the folder would not be made,
# so no first server could start in it, and a folder tmux refuses would be used. So a caller that adds -S
# runs this first, for the folder tmux_socket_dir prints. It prints tmux's own message and fails when tmux
# would. Needs fs_mode_sys (lib/platform.sh): the platform's own stat, so a GNU stat first on PATH does not
# refuse a folder that is fine.
tmux_socket_dir_ready() {
  local dir=$1 m
  if [ ! -e "$dir" ] && [ ! -L "$dir" ]; then
    mkdir -m 700 "$dir" 2>/dev/null || [ -d "$dir" ] || { printf "couldn't create directory %s\n" "$dir" >&2; return 1; }
  fi
  if [ -L "$dir" ] || [ ! -d "$dir" ]; then printf '%s is not a directory\n' "$dir" >&2; return 1; fi
  m=$(fs_mode_sys "$dir") && [ -O "$dir" ] && [ "${m#"${m%?}"}" = 0 ] || { printf 'directory %s has unsafe permissions\n' "$dir" >&2; return 1; }
}
