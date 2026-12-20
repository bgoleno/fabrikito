#!/usr/bin/env bash
# The scan of the e2e's pid names (#701, #760): no line of the files named puts the pid alone into the name
# of a folder or file (`-$$`, `_$$`, `.$$`) unless it ends with `# pid-name-ok: <reason>`. A pid is reused
# by later processes, so a folder named by it alone can be another run's.
#
#   test/e2e-pid-names.sh <file>...
#
# Prints each such line as `<file>:<line>:<text>`, and exits 1 when there is one, 0 when there is none, 2
# when it cannot read a file or a grep of the scan fails. It reads the files only, and runs nothing of them.
# Two callers, from this one copy of the pattern: the exclusive area, in every whole run, scans test/e2e.sh
# and every area file; and test/e2e.sh itself, in a run narrowed by E2E_AREAS, scans the same files as one
# case of its own.
set -u
[ $# -ge 1 ] || { echo "usage: test/e2e-pid-names.sh <file>..." >&2; exit 64; }
for xp_f in "$@"; do [ -f "$xp_f" ] && [ -r "$xp_f" ] || { echo "test/e2e-pid-names.sh: cannot read $xp_f" >&2; exit 2; }; done
# Each grep in a step of its own, so its status is seen: 0 a line, 1 none, anything else an error (#763). A
# scan that did not run is no pass, so an error stops it, as test/e2e-removes.sh stops when its reader fails.
# -H: the file's name on every line, one file named too.
xp_all=$(grep -n -H -E '[-_.]\$\$' "$@"); xp_rc=$?
[ "$xp_rc" -le 1 ] || { echo "test/e2e-pid-names.sh: the scan failed: grep exited $xp_rc" >&2; exit 2; }
[ "$xp_rc" = 1 ] && exit 0
xp_out=$(printf '%s\n' "$xp_all" | grep -v -E '# pid-name-ok: [^ ]'); xp_rc=$?
[ "$xp_rc" -le 1 ] || { echo "test/e2e-pid-names.sh: the scan failed: grep exited $xp_rc" >&2; exit 2; }
[ -z "$xp_out" ] && exit 0
printf '%s\n' "$xp_out"
exit 1
