#!/usr/bin/env bash
#
# The message check on arrival (#334, step D of #311), which fabrikito puts in every seat's generated settings when
# the team file's message_check is warn (lib/team_config.rb, settings): a UserPromptSubmit hook of its own, apart
# from any other hook on that event, since it reads the team key. lib/message_check.rb does the work and says what
# the line of context is.
#
#   message_check.sh <mode> <key file> <failure record> <team> [<session>=<role> ...]
#       For a peer's message, one line of context: verified, with the role, team, time and id, or not verified
#       and why. For any other prompt, nothing.
#
# It never blocks: its only answer is that line. ruby runs without gems and without RUBYOPT (#808), so neither a gem
# nor an option there (-r, -d) loads code into it or makes it print; RUBYLIB and PATH still choose what a require
# loads and which ruby runs, as for any command a seat runs. A check that fails (ruby that does not start, is killed, or
# exits with any status but 0) prints nothing, and by the shared prompt's rule the message is then not verified;
# the failures ruby can see itself leave a line in the failure record. The hook exits 0 whatever happens.
set -u
out=$(ruby --disable-gems --disable=rubyopt "${0%/*}/message_check.rb" "$@" 2>/dev/null </dev/stdin; printf '\n%s' "$?")
rc=${out##*$'\n'} out=${out%$'\n'*}
[ "$rc" != 0 ] || printf '%s' "$out"
exit 0
