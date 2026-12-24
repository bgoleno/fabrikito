#!/usr/bin/env bash
#
# The access check (#213), a hook fabrikito puts in every seat's generated settings on SessionStart (every source)
# and Stop, each a group of its own:
#
#   access_check.sh <state dir> <role> <event> <working folder> [<temp folder>]     event: start or stop
#
# The event and the folders are named by the settings, not read from the input, which is not needed. lib/access_check.rb
# lists each folder as this seat's own process tree sees it and records the result in <state>/access/<role>, which
# status and check read for their notice.
#
# It always exits 0: an exit of 2 would block the stop. At a session start, what lib/access_check.rb prints (one fixed
# line, only when a folder cannot be read) goes into the seat's context; at a stop it prints nothing. Nothing on
# stderr is passed on. Observability fails open. The hook's own timeout (5s) is a backstop: a run is one ruby start
# and at most 3 seconds of listing.
ruby --disable-gems "${BASH_SOURCE[0]%/*}/access_check.rb" record "$@" 2>/dev/null
exit 0
