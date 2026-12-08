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
# The spellings the first lint missed (#438), each added to a fresh tree and expected at its own line.
mkdir -p $T/lint2
cp -R $SRC/fabrikito $SRC/lib $T/lint2/
lf=$T/lint2/fabrikito
l0=$(wc -l < $lf | tr -d ' ')
# Combined flags, and a flag after others or after an option's argument.
printf '%s\n' 'n=$(stat -Lf %z "$0")' 'mv -fn "$0" "$0.x"' 't=$(date -u -r "$0" +%s)' "sed -e x -i '' \"\$0\"" >> $lf # portable-ok: the case's own added lines
lw=$(printf '%s\n' "fabrikito:$((l0 + 1)): stat -f: n=\$(stat -Lf %z \"\$0\")" "fabrikito:$((l0 + 2)): mv -n: mv -fn \"\$0\" \"\$0.x\"" \
  "fabrikito:$((l0 + 3)): date -r: t=\$(date -u -r \"\$0\" +%s)" "fabrikito:$((l0 + 4)): sed -i: sed -e x -i '' \"\$0\"") # portable-ok: the lines the lint must print
# A form on a continuation line, and on a heredoc line that starts with # (not a comment there). The
# heredoc's opening is built from two parts, so this file has none of its own. The comment line after
# the heredoc's end is still skipped.
hd='<''<'
printf '%s\n' 'n=$(stat \' '  -c %s "$0")' "cat > \"\$0.x\" ${hd}'EOF'" '# x=$(stat -f %z "$0")' 'EOF' '# y=$(stat -f %z "$0")' >> $lf # portable-ok: the case's own added lines
# A marker followed by more text: here it closes a string, so the line does not end with it.
printf '%s\n' 'echo "# portable-ok: a string"; n=$(stat -f %z "$0")' >> $lf # portable-ok: the case's own added line
# A heredoc that writes a script: a line of it that starts with # is that script's comment.
printf '%s\n' "cat > \"\$0.y\" ${hd}EOF" '#!/bin/sh' '# z=$(stat -f %z "$0")' 'EOF' >> $lf # portable-ok: the case's own added lines
# An option with its argument attached, which the first lint found too: date -r0, sed -i2, stat -c%s.
printf '%s\n' 't=$(date -r0 +%s)' 't=$(date -r1700000000 +%s)' 't=$(date -d1 +%s)' 'sed -i2 x "$0"' 'n=$(stat -c%s "$0")' >> $lf # portable-ok: the case's own added lines
printf '%s\n' 'n=$(stat -f %z "$0")' > $T/lint2/lib/zz.sh # portable-ok: the case's own added line
lo=$($SRC/test/lint-portable.sh $T/lint2 2>&1); rc=$?
[ $rc = 1 ] && [ "$(echo "$lo" | grep -F "fabrikito:$((l0 + 1)):" -A3 | head -4)" = "$lw" ] \
  && ok "the lint fails on stat -Lf %z, mv -fn, date -u -r and sed -e x -i '', naming the file and line of each" || { bad "the lint on combined and later flags (rc=$rc)"; echo "$lo" | head -12; } # portable-ok: the case's name
[ $rc = 1 ] && echo "$lo" | grep -qxF "fabrikito:$((l0 + 5)): stat -c: n=\$(stat -c %s \"\$0\")" \
  && ok "the lint fails on a form on a continuation line, naming the line the command starts on" || { bad "the lint on a continuation line (rc=$rc)"; echo "$lo" | head -12; } # portable-ok: the case's name
[ $rc = 1 ] && echo "$lo" | grep -qxF "fabrikito:$((l0 + 8)): stat -f: # x=\$(stat -f %z \"\$0\")" && ! echo "$lo" | grep -qF "fabrikito:$((l0 + 10)):" \
  && ok "the lint fails on a form in a heredoc line that starts with #, and skips a comment line after the heredoc" || { bad "the lint on a heredoc line (rc=$rc)"; echo "$lo" | head -12; } # portable-ok: the case's name
[ $rc = 1 ] && echo "$lo" | grep -qF "fabrikito:$((l0 + 11)): stat -f: " \
  && ok "a marker followed by more text does not mark its line" || { bad "a marker not at the end of its line (rc=$rc)"; echo "$lo" | head -12; } # portable-ok: the case's own words
[ $rc = 1 ] && ! echo "$lo" | grep -qF "fabrikito:$((l0 + 14)):" \
  && ok "the lint skips a line that starts with # in a heredoc that writes a script (#! first), a comment of that script" || { bad "the lint on a script heredoc's comment (rc=$rc)"; echo "$lo" | head -12; }
la=$(printf '%s\n' "fabrikito:$((l0 + 16)): date -r: t=\$(date -r0 +%s)" "fabrikito:$((l0 + 17)): date -r: t=\$(date -r1700000000 +%s)" \
  "fabrikito:$((l0 + 18)): date -d: t=\$(date -d1 +%s)" "fabrikito:$((l0 + 19)): sed -i: sed -i2 x \"\$0\"" "fabrikito:$((l0 + 20)): stat -c: n=\$(stat -c%s \"\$0\")") # portable-ok: the lines the lint must print
[ $rc = 1 ] && [ "$(echo "$lo" | grep -F "fabrikito:$((l0 + 16)):" -A4 | head -5)" = "$la" ] \
  && ok "the lint fails on an option with its argument attached: date -r0, date -r1700000000, date -d1, sed -i2 and stat -c%s" || { bad "the lint on an option with its argument attached (rc=$rc)"; echo "$lo" | grep -F "fabrikito:" | tail -6; } # portable-ok: the case's name
ls=$($SRC/test/lint-portable.sh $T/lint2/ 2>&1)
echo "$lo" | grep -qxF "lib/zz.sh:1: stat -f: n=\$(stat -f %z \"\$0\")" && [ "$ls" = "$lo" ] \
  && ok "the lint reports the same paths for a tree given with a trailing slash" || { bad "the lint with a trailing slash on the tree"; diff <(echo "$lo") <(echo "$ls") | head -6; } # portable-ok: the line the lint must print
e2e_end=host # the last line: test/e2e.sh checks that the file ran to here
