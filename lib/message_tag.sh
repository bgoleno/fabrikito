#!/usr/bin/env bash
#
# The hooks of the message check's tag (#333, step C of #311), which fabrikito puts in every seat's generated
# settings when the team file's message_check is not off (lib/team_config.rb, settings). lib/message_tag.rb does
# the work and says what the tag is.
#
#   message_tag.sh tag <mode> <key file> <address folder> <team> <role> [--auto-allowed] [--tmux-socket=<path>]
#                      [<session>=<role> ...]
#       PreToolUse on SendMessage: a message to a teammate goes out with its tag as one added last line.
#       --auto-allowed: the team file sets this seat to auto mode, so in auto the hook allows a tagged send.
#   message_tag.sh record <address folder> <role>
#       SessionStart (every source: startup, resume, clear, compact): this seat's messaging address, in its record.
#   message_tag.sh clear <address folder> <role>
#       SessionEnd: the record removed, if it is this session's.
#
# ruby runs without gems and without RUBYOPT (#808), so neither a gem nor an option there (-r, -d) loads code into
# it or makes it print; RUBYLIB and PATH still choose what a require loads and which ruby runs, as for any command a
# seat runs. A tag hook that fails (ruby that does not start, is killed, or exits with any status but 0) gives no
# answer in warn, so the message goes out untagged, and a deny in enforce, so it is not sent: the hook could not
# tell whether the message was to a teammate. What stays open is a hook that Claude Code stops at its time limit
# or does not run: the message then goes out untagged (#326). The record hooks print nothing and exit 0, whatever
# happens: a missing record costs the fallback lookup, not the session.
set -u
rb=${0%/*}/message_tag.rb
case ${1:-} in
  tag)
    [ $# -ge 6 ] || exit 0
    mode=$2
    shift
    fixed=("$1" "$2" "$3" "$4" "$5")
    shift 5
    # The tmux socket the fallback lookup names with -S, as lib/log_message.sh finds it (#319): the one given
    # (sessions.tmux_server: own, #320), else the one a plain tmux call from this seat reaches. None: no lookup.
    # A session name never starts with "-" (PREFIX_RE in lib/team_config.rb), so the options end at the first pair.
    given= auto=no
    while :; do
      case ${1:-} in
        --tmux-socket=*) given=${1#--tmux-socket=}; shift ;;
        --auto-allowed) auto=yes; shift ;;
        *) break ;;
      esac
    done
    sock=
    if [ -n "$given" ]; then
      sock=$given
    elif . "${0%/*}/platform.sh" 2>/dev/null && . "${0%/*}/tmux_socket.sh" 2>/dev/null; then
      sock=$(tmux_socket_path; printf .); sock=${sock%.}
      sdir=$(tmux_socket_dir; printf .); sdir=${sdir%.}
      [ -z "$sdir" ] || tmux_socket_dir_ready "$sdir" 2>/dev/null || sock=
    fi
    out=$(ruby --disable-gems --disable=rubyopt "$rb" tag "${fixed[@]}" "$sock" "$auto" "$@" 2>/dev/null </dev/stdin; printf '\n%s' "$?")
    rc=${out##*$'\n'} out=${out%$'\n'*}
    if [ "$rc" = 0 ]; then
      printf '%s' "$out"
    elif [ "$mode" = enforce ]; then
      printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"fabrikito: this message was not sent: the message tag hook failed (status %s), and message_check is enforce"}}\n' "$rc"
    fi
    exit 0
    ;;
  record|clear)
    ruby --disable-gems --disable=rubyopt "$rb" "$@" </dev/stdin >/dev/null 2>&1
    exit 0
    ;;
esac
exit 0
