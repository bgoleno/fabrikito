# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# The host's requirements (#380, docs/design-linux.md, section 6): check's host block and its warnings, the
# message for a missing tool, and the portability lint (section 2).
echo "--- host: check's host block, version warnings, missing tools (#380)"
hb=$($S -c $T/team.yaml check 2>&1)
echo "$hb" | grep -qE "^host      : $FAB_OS( \(.*\))?; each tool's version, with the oldest tested here in brackets:$" \
  && echo "$hb" | grep -qE "^            bash [0-9][^ ]* \[[0-9.]+\], ruby [0-9][^ ]* \[[0-9.]+\], tmux [^ ]+ \[[0-9.a-z]+\], git [0-9][^ ]* \[[0-9.]+\], perl [0-9][^ ]* \[[0-9.]+\], claude [^ ]+ \[[0-9.]+\]$" \
  && ok "check prints the platform and each tool's version with the oldest tested" || { bad "check's host block"; echo "$hb" | grep -A1 '^host'; }
# A stand-in tmux that says it is 3.1, and passes every other call on to the tmux after it (the guard).
mkdir -p $T/tmux31
printf '#!/bin/sh\n[ "$1" = -V ] && { echo "tmux 3.1"; exit 0; }\nexec "%s" "$@"\n' "$(command -v tmux)" > $T/tmux31/tmux; chmod +x $T/tmux31/tmux
hb=$(PATH=$T/tmux31:$PATH $S -c $T/team.yaml check 2>&1)
if [ "$FAB_OS" = macos ]; then hm=3.7b; else hm=3.4; fi
echo "$hb" | grep -qF "tmux 3.1 [$hm]" && echo "$hb" | grep -qxF "warning: tmux 3.1 is older than $hm, the oldest version tested on $FAB_OS: it may work, but no test runs it" \
  && ok "check warns for a tmux older than the oldest tested (a stand-in tmux -V printing tmux 3.1)" || { bad "the warning for tmux 3.1"; echo "$hb" | grep -E 'tmux|warning'; }
# The system's folders as links, less one tool: the launcher then finds everything but that tool.
hostpath() {
  local d=$T/no-$1 s
  mkdir -p "$d"
  for s in /usr/bin /bin /usr/sbin /sbin; do [ -d "$s" ] && ln -s "$s"/* "$d"/ 2>/dev/null; done
  rm -f "$d/$1"
  echo "$d"
}
nr=$(hostpath ruby)
hb=$(env PATH="$nr" "$BASH" $S -c $T/team.yaml check 2>&1); rc=$?
if [ "$FAB_OS" = macos ]; then hh="it ships with macOS"; else hh="install it: sudo apt install ruby"; fi
[ $rc = 1 ] && [ "$hb" = "error: ruby not found (it parses the team file; $hh)" ] \
  && ok "with no ruby on PATH, fabrikito exits 1 and says how to get it here ($hh)" || { bad "no ruby (rc=$rc)"; echo "$hb"; }
nt=$(hostpath tmux)
hs0=$(tmux list-sessions -F "#S" 2>/dev/null | LC_ALL=C sort)
hb=$(env PATH="$nt" "$BASH" $S -c $T/team.yaml up --no-view em 2>&1); rc=$?
hs1=$(tmux list-sessions -F "#S" 2>/dev/null | LC_ALL=C sort)
if [ "$FAB_OS" = macos ]; then hh=""; else hh="; install it: sudo apt install tmux"; fi
[ $rc = 1 ] && echo "$hb" | grep -qxF "error: tmux not found$hh" && [ "$hs0" = "$hs1" ] \
  && ok "with no tmux on PATH, up stops and says how to get it here, starting nothing" || { bad "no tmux for up (rc=$rc)"; echo "$hb" | tail -3; }
# The locale: on Linux, check warns when its character set is not UTF-8 (say reads the box-drawing
# characters of Claude Code's input box). macOS is unchanged: no warning whatever the locale.
hb=$(LC_ALL=C $S -c $T/team.yaml check 2>&1)
hu=$(LC_ALL=C.UTF-8 $S -c $T/team.yaml check 2>&1)
if [ "$FAB_OS" = linux ]; then
  echo "$hb" | grep -qE "^warning: the locale's character set is [^ ]+, not UTF-8 \(LANG=.*, LC_ALL=C, LC_CTYPE=.*\): say finds Claude Code's input box" \
    && ok "check on Linux warns when the locale is not UTF-8 (LC_ALL=C)" || { bad "the locale warning on Linux"; echo "$hb" | grep warning; }
  ! echo "$hu" | grep -qF "the locale's character set" && ok "check on Linux gives no locale warning under C.UTF-8" || { bad "a locale warning under C.UTF-8"; echo "$hu" | grep warning; }
else
  ! echo "$hb$hu" | grep -qF "the locale's character set" && ok "check on macOS gives no locale warning, whatever the locale" || bad "a locale warning on macOS"
  skip "check on Linux warns when the locale is not UTF-8 (LC_ALL=C)" "Linux only: section 6 asks for it there"
fi
[ "$FAB_OS" = linux ] || skip "check on Linux gives no locale warning under C.UTF-8" "Linux only: section 6 asks for it there"
# The tools check asks for the platform's name and the character set fail (stand-ins print an answer and
# exit 1): fabrikito runs under set -e, and check must go on to its role table all the same, the name left
# out and the character set unknown.
mkdir -p $T/hostfail
for c in sw_vers locale; do printf '#!/bin/sh\necho UTF-8\nexit 1\n' > $T/hostfail/$c; chmod +x $T/hostfail/$c; done
hb=$(PATH=$T/hostfail:$PATH $S -c $T/team.yaml check 2>&1); rc=$?
# On Linux the name comes from /etc/os-release, not from a tool, so it stays.
if [ "$FAB_OS" = linux ]; then hw="the locale's character set is unknown, not UTF-8" hn="( \(.*\))?"; else hw="" hn=""; fi
echo "$hb" | grep -qE "^host      : $FAB_OS$hn; each tool's version" && echo "$hb" | grep -q "^ROLE " && { [ -z "$hw" ] || echo "$hb" | grep -qF "warning: $hw"; } \
  && ok "check goes on to its role table when the tool for the platform's name or the locale's character set fails${hw:+, and warns that $hw}" \
  || { bad "check with a failing sw_vers and locale (rc=$rc)"; echo "$hb" | grep -E '^(host|warning|ROLE|error)'; }

echo "--- the portability lint (#380)"
lo=$($SRC/test/lint-portable.sh 2>&1); rc=$?
[ $rc = 0 ] && ok "test/lint-portable.sh passes on this tree" || { bad "test/lint-portable.sh on this tree (rc=$rc)"; echo "$lo" | head -10; }
# A tree of fabrikito and lib/ only, to add lines to: what test/ holds is checked by the case above.
mkdir -p $T/lint/test/e2e
cp -R $SRC/fabrikito $SRC/lib $T/lint/
la='n=$(stat -f %z "$0")' # portable-ok: the case's own added line
echo "$la" >> $T/lint/fabrikito
ln=$(wc -l < $T/lint/fabrikito | tr -d ' ')
lo=$($SRC/test/lint-portable.sh $T/lint 2>&1); rc=$?
lw="fabrikito:$ln: stat -f: $la" # portable-ok: the line the lint must print
[ $rc = 1 ] && echo "$lo" | grep -qxF "$lw" && [ "$(echo "$lo" | grep -c '^[^ ]*:[0-9]*: ')" = 1 ] \
  && ok "the lint fails on a line added with stat -f %z to fabrikito, naming its file and line" || { bad "the lint on an added stat -f %z (rc=$rc)"; echo "$lo" | head -5; } # portable-ok: the case's name
sed_inplace '$ s/$/ # portable-ok: a case of the lint/' $T/lint/fabrikito
lo=$($SRC/test/lint-portable.sh $T/lint 2>&1); rc=$?
[ $rc = 0 ] && ok "the lint passes when that line ends with # portable-ok: <reason>" || { bad "the lint on the marked line (rc=$rc)"; echo "$lo" | head -5; }
printf '  # n=$(stat -f %%z "$0")\n' >> $T/lint/fabrikito # portable-ok: the case's own added line
printf '// osascript -l JavaScript\n' >> $T/lint/lib/screen_bounds.js # portable-ok: the case's own added line
lo=$($SRC/test/lint-portable.sh $T/lint 2>&1); rc=$?
[ $rc = 0 ] && ok "the lint skips a line that is only a comment (# in a script, // in .js)" || { bad "the lint on comment lines (rc=$rc)"; echo "$lo" | head -5; }
printf 'x=1 # portable-ok:\n' > $T/lint/test/e2e/zz.sh
printf 'y=$(sha256sum < /dev/null) # portable-ok:\n' >> $T/lint/test/e2e/zz.sh # portable-ok: the case's own added line
lo=$($SRC/test/lint-portable.sh $T/lint 2>&1); rc=$?
[ $rc = 1 ] && echo "$lo" | grep -qF "test/e2e/zz.sh:2: sha256sum:" && ok "a marker with no reason does not count" || { bad "a marker with no reason (rc=$rc)"; echo "$lo" | head -5; } # portable-ok: the case's own words
e2e_end=host # the last line: test/e2e.sh checks that the file ran to here
