#!/usr/bin/env bash
#
# The EM's reminder of the seats without work (#317, the design in #312), which fabrikito puts in the generated
# settings of a role with idle_on_stop (lib/team_config.rb, settings): a Stop hook of its own, beside the gate's.
# lib/idle_stop.rb does the work and says what it shows and when.
#
#   idle_stop.sh <fabrikito> <team file> <state dir> <role> <re-check interval s>     the hook input on stdin
#
# Its only answer is a JSON decision on stdout that sends the stop back once with the list, or nothing. It is a
# reminder, not a safety control, so every failure lets the stop through: ruby that does not start, is killed or
# exits with any status but 0 prints nothing here, and the hook always exits 0 (an exit of 2 would send the stop
# back with whatever stderr held). The opposite of lib/stop_gate.sh, which fails closed because it guards the gate.
# ruby runs without gems and without RUBYOPT (#808), so neither loads code into it or makes it print.
set -u
out=$(ruby --disable-gems --disable=rubyopt "${BASH_SOURCE[0]%/*}/idle_stop.rb" "$@" 2>/dev/null; printf '\n%s' "$?")
rc=${out##*$'\n'} out=${out%$'\n'*}
[ "$rc" != 0 ] || printf '%s' "$out"
exit 0
