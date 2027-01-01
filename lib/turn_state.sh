#!/usr/bin/env bash
#
# The turn-state recorder (#315), a hook fabrikito puts in every seat's generated settings on SessionStart,
# UserPromptSubmit, PostToolUse and PostToolUseFailure (no matcher), Stop and StopFailure, and Notification (#863),
# each a group of its own:
#
#   turn_state.sh <state dir> <role> <event>     event: start, prompt, tool, stop or wait
#
# The event is named by the settings, not read from the input. lib/turn_state.rb does the work and says what each
# event does to <state>/turns/<role>, which `status` reads for its TURN column.
#
# It prints nothing and always exits 0, whatever happens: for SessionStart and UserPromptSubmit, Claude Code adds
# what a hook prints to the seat's context, and an exit of 2 would block the prompt or the stop. Observability
# fails open. The hook's own timeout (5s) is a backstop: a run takes one ruby start, about 10ms on the system ruby.
ruby --disable-gems "${BASH_SOURCE[0]%/*}/turn_state.rb" record "$@" >/dev/null 2>&1
exit 0
