#!/usr/bin/env bash
# Regression test of what test/e2e.sh does before its first case: the paths it refuses at entry, and the
# repositories its setup may act on.
#
#   test/e2e-entry.sh [e2e.sh]     the file to test; test/e2e.sh next to this one if not given
#
# A run takes three paths from outside: TEST_VOLUME, TMPDIR and the checkout it is started from. Each goes
# into commands, into PATH and into the scripts the run writes, so a path with whitespace, a glob
# character, a colon or a character a shell reads as syntax is refused before the run makes anything.
# And the run's git commands act on its own throwaway repositories only: no GIT_* variable of the caller
# reaches them, from the first one the run makes (in its lock step, before anything else is cleared), each
# names its repository with -C and none depends on the folder the shell is in, and
# the run stops when a step of the setup fails or the repository it made is not inside its scratch folder.
# Once that folder is made, the run's git commands read a git config of the run's own and none of the
# host's (#395): a host with no git identity, or one whose global config would make a commit fail, gives
# the same result as any other. This test's own git commands (its scratch repository) read a config of its
# own as well, so the host's config cannot stop the test itself either.
#
# It runs the file under test as it is, from a scratch tree where every area is a stub, as
# test/e2e-exit-trap.sh does, and it is safe on any machine, on the old code too:
#   git show <base>:test/e2e.sh > "$TMPDIR/old-e2e.sh" && test/e2e-entry.sh "$TMPDIR/old-e2e.sh"
# Stand-ins come first on the PATH of every nested run and record each call: mktemp, mkdir, rm, rmdir, ln,
# chmod, cc and git (and a tmux and a test/live-env.sh that do nothing else, and a fabrikito that does
# nothing but run the command of the run's own `run-exclusive --`, with no lock). In a run that
# must be refused they do nothing but record, so a file under test that goes on makes and removes nothing.
# In a run that goes on they pass the call to the real tool. The stand-in git passes a call on only when it
# carries no GIT_* variable but the run's own (below) and its repository is inside this test's scratch
# folder or the nested run's own, and it stops git's search for a repository at those folders: whatever the file under test does,
# no git command here can act on a repository that is not the test's own.
set -u
# This test is about the git variables a run inherits, and it makes git calls of its own in this shell
# (the scratch repository further down). So it clears every GIT_* name it was started with before
# anything else, as test/e2e.sh does: started from a git hook or a rebase step, those calls would land in
# the repository the variables name. test/e2e/live.sh starts it that way and looks.
for xn_v in $(compgen -e); do case $xn_v in GIT_*) unset "$xn_v" ;; esac; done
SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
UNDER=${1:-$SRC/test/e2e.sh}
[ $# -le 1 ] && [ -f "$UNDER" ] || { echo "usage: test/e2e-entry.sh [e2e.sh]   ($UNDER is not a file)" >&2; exit 64; }
areas=$(sed -n 's/^AREAS="\(.*\)"$/\1/p' "$UNDER"); first=${areas%% *}
[ -n "$first" ] || { echo "no AREAS=\"...\" line in $UNDER" >&2; exit 2; }
xn_tmp=${TMPDIR:-/tmp}; xn_tmp=${xn_tmp%/}
xn_tmp=$(cd -P -- "$xn_tmp" && pwd -P) || { echo "TMPDIR ($xn_tmp) is not a folder this test can enter" >&2; exit 2; }
# The cases put one odd character at a time into a path. A temp folder that has one already would make
# every run here a refusal, and prove nothing.
case $xn_tmp in *[!A-Za-z0-9._/+@%=,-]*) echo "refusing to run: this test needs a TMPDIR of plain characters, not $xn_tmp" >&2; exit 2 ;; esac
X=$(mktemp -d "$xn_tmp/e2e-entry.XXXXXX") || { echo "cannot make a scratch folder under $xn_tmp" >&2; exit 2; }
LOG=$X/calls.log; SYS=$PATH; tok=${X##*.}; tok=${tok%???}
# What this test makes beside its scratch folder, in the temp folder: a few folders and links with the odd
# names it is about. Each is recorded by its exact path when this test has made it (mkdir and ln -s fail
# on a name that is there already, so nothing that was there before is ever recorded), and removed by that
# path: after its case, and when the test is stopped early. Only the shell that started the test cleans
# up: bash 3.2 runs an EXIT trap in a child too (see test/e2e.sh, e2e_top).
xn_mine=()
xn_mk() { mkdir "$1" && xn_mine+=("$1"); }
xn_ln() { ln -s "$1" "$2" && xn_mine+=("$2"); }
xn_rm() {
  local d
  for d in ${xn_mine[@]+"${xn_mine[@]}"}; do if [ -L "$d" ]; then rm -f "$d"; elif [ -d "$d" ]; then rm -rf "$d"; fi; done
  xn_mine=()
}
xn_top() { [ "$(exec /bin/sh -c 'echo "$PPID"')" = "$$" ]; }
xn_clean() { local rc=$?; xn_top || return 0; trap '' TERM INT; xn_rm; rm -rf "$X"; exit "$rc"; }
trap xn_clean EXIT; trap 'exit 143' TERM INT
printf '%s\n' "$SYS" > "$X/syspath"
mkdir -p "$X/bin" "$X/tree/test/e2e" "$X/tree/test/guard" "$X/vol" "$X/cwd" || exit 2
cp "$UNDER" "$X/tree/test/e2e.sh" && cp "$SRC/test/e2e/fake-claude.c" "$X/tree/test/e2e/fake-claude.c" || exit 2
# The scans of the removes and of pid names (#760), which a narrowed run of the file under test runs; the
# old code does not.
if [ -f "$SRC/test/e2e-removes.sh" ]; then cp "$SRC/test/e2e-removes.sh" "$X/tree/test/e2e-removes.sh" || exit 2; fi
if [ -f "$SRC/test/e2e-pid-names.sh" ]; then cp "$SRC/test/e2e-pid-names.sh" "$X/tree/test/e2e-pid-names.sh" || exit 2; fi
for a in lib $areas; do echo "e2e_end=$a" > "$X/tree/test/e2e/$a.sh"; done
if [ -f "$SRC/test/guard/tmux" ]; then cp "$SRC/test/guard/tmux" "$X/tree/test/guard/tmux" && chmod +x "$X/tree/test/guard/tmux" || exit 2; fi
# The stand-ins. A line is one call: the tool, the folder it was called in, then its arguments. $X/pass
# lists the tools that pass their call on to the real one; the others only record, and fail. mktemp also
# writes down the folder it made, by its real path: that is the nested run's own scratch folder.
for tool in mkdir rm rmdir ln chmod cc; do
  cat > "$X/bin/$tool" <<EOF
#!/bin/sh
printf '%s\t%s\t%s\n' $tool "\$(pwd -P)" "\$*" >> "$LOG"
grep -qx $tool "$X/pass" 2>/dev/null || exit 1
PATH=\$(cat "$X/syspath") exec $tool "\$@"
EOF
done
cat > "$X/bin/mktemp" <<EOF
#!/bin/sh
printf '%s\t%s\t%s\n' mktemp "\$(pwd -P)" "\$*" >> "$LOG"
grep -qx mktemp "$X/pass" 2>/dev/null || exit 1
p=\$(PATH=\$(cat "$X/syspath") mktemp "\$@") || exit 1
(cd -P -- "\$p" 2>/dev/null && pwd -P) >> "$X/made"
printf '%s\n' "\$p"
EOF
# git: the names of the GIT_* variables it was given are part of the line. $X/gitmode says what it does:
#   record       nothing, and fails
#   real         the call, when it is this test's own to make (see the top)
#   failinit     as real, but init fails; failclone: but clone fails
#   elsewhere    as real, but clone puts the new repository's git folder outside the nested run's scratch folder
cat > "$X/bin/git" <<EOF
#!/bin/sh
X="$X"; mode=\$(cat "\$X/gitmode" 2>/dev/null)
# GIT_OPTIONAL_LOCKS=0 is the run's own, set on the calls that only read a tree's state: not counted.
# So is GIT_CEILING_DIRECTORIES when it names the nested run's own scratch folder, which the run sets for
# itself: that one is recorded as ceil=yes, and any other value counts as a variable of the caller.
ceil=no; cv=\${GIT_CEILING_DIRECTORIES-}
if [ -n "\$cv" ] && grep -qxF -- "\$cv" "\$X/made" 2>/dev/null; then ceil=yes; fi
# So are GIT_CONFIG_GLOBAL and GIT_CONFIG_NOSYSTEM (#395), and only as the pair the run sets for itself: the
# first a file inside the nested run's own scratch folder, by its real path, and the second 1. That is
# recorded as cfg=yes. Either one with any other value, or without the other, counts as a variable of the caller.
cfg=no; gv=\${GIT_CONFIG_GLOBAL-}
if [ -n "\$gv" ] && [ "\${GIT_CONFIG_NOSYSTEM-}" = 1 ] && [ -f "\$gv" ] && [ ! -L "\$gv" ] && [ -f "\$X/made" ]; then
  gd=\$(cd -P -- "\$(dirname -- "\$gv")" 2>/dev/null && pwd -P) || gd=
  if [ -n "\$gd" ]; then while IFS= read -r m; do case \$gd/ in "\$m"/*) cfg=yes ;; esac; done < "\$X/made"; fi
fi
names=\$(env | grep -v '^GIT_OPTIONAL_LOCKS=0\$' | sed -n 's/^\(GIT_[A-Za-z0-9_]*\)=.*/\1/p' | { if [ \$ceil = yes ]; then grep -v '^GIT_CEILING_DIRECTORIES\$'; else cat; fi; } | { if [ \$cfg = yes ]; then grep -v -e '^GIT_CONFIG_GLOBAL\$' -e '^GIT_CONFIG_NOSYSTEM\$'; else cat; fi; } | sort | tr '\n' ' ')
at=\$(pwd -P); repo=\$at; [ "\${1-}" = -C ] && repo=\$2
sub=; skip=; for a in "\$@"; do
  if [ -n "\$skip" ]; then skip=; continue; fi
  case \$a in -C|-c) skip=1 ;; -*) ;; *) sub=\$a; break ;; esac
done
printf 'git\t%s\tGIT=[%s]\tceil=%s\tcfg=%s\tsub=%s\t%s\n' "\$at" "\${names% }" "\$ceil" "\$cfg" "\$sub" "\$*" >> "$LOG"
[ "\$mode" = record ] && exit 1
[ -z "\$names" ] || { printf 'git-not-run\tit carries %s\n' "\$names" >> "$LOG"; exit 1; }
# Its own to make: the repository the call names, or the folder it runs in, and every absolute path among
# its arguments, is inside this test's scratch folder or the nested run's, by its real path as far as it exists.
roots=\$(printf '%s\n' "\$X"; cat "\$X/made" 2>/dev/null)
inside() {
  q=\$1; while [ ! -d "\$q" ] && [ "\$q" != / ] && [ "\$q" != . ]; do q=\$(dirname "\$q"); done
  q=\$(cd -P -- "\$q" 2>/dev/null && pwd -P) || return 1
  for r in \$roots; do case \$q/ in "\$r"/*) return 0 ;; esac; done
  return 1
}
inside "\$repo" || { printf 'git-not-run\toutside the scratch folders: %s\n' "\$repo" >> "$LOG"; exit 1; }
for a in "\$@"; do case \$a in /*) inside "\$a" || { printf 'git-not-run\tan argument outside the scratch folders: %s\n' "\$a" >> "$LOG"; exit 1; } ;; esac; done
case \$mode:\$sub in
  failinit:init|failclone:clone) exit 1 ;;
  elsewhere:clone) set -- "\$@" --separate-git-dir "\$X/elsewhere.git" ;;
esac
GIT_CEILING_DIRECTORIES=\$(printf '%s' "\$roots" | tr '\n' ':') PATH=\$(cat "\$X/syspath") exec git "\$@"
EOF
cat > "$X/bin/tmux" <<EOF
#!/bin/sh
printf 'tmux\t%s\t%s\n' "\$(pwd -P)" "\$*" >> "$LOG"
exit 1
EOF
# fabrikito: test/e2e.sh starts itself again under `fabrikito run-exclusive -- <command>` (#309). The
# stand-in records the call and, for that one, runs the command in its own place, as run-exclusive does
# for a nested call: no lock is taken, and the run goes through its lock step as it is.
cat > "$X/tree/fabrikito" <<EOF
#!/bin/sh
printf 'fabrikito\t%s\n' "\$*" >> "$LOG"
if [ "\${1-}" = run-exclusive ] && [ "\${2-}" = -- ]; then shift 2; exec "\$@"; fi
EOF
printf '#!/bin/sh\nprintf "live-env\\t%%s\\n" "$*" >> "%s"\n' "$LOG" > "$X/tree/test/live-env.sh"
chmod +x "$X"/bin/* "$X/tree/fabrikito" "$X/tree/test/live-env.sh"
# Nothing below runs unless the tools a nested run finds are the stand-ins, and they record.
xn_path=$X/bin:$PATH
for tool in mktemp mkdir rm rmdir ln chmod cc git tmux; do
  got=$(env PATH="$xn_path" /bin/sh -c "command -v $tool")
  [ "$got" = "$X/bin/$tool" ] || { echo "refusing to run: $tool would be '$got', not the stand-in $X/bin/$tool" >&2; rm -rf "$X"; exit 2; }
done
: > "$X/pass"; echo record > "$X/gitmode"
(cd "$X/cwd" && env PATH="$xn_path" rm -rf "$X/self-test"; env PATH="$xn_path" GIT_SELF_TEST=1 git -C "$X/self-test" status) >/dev/null 2>&1
want="rm	$X/cwd	-rf $X/self-test
git	$X/cwd	GIT=[GIT_SELF_TEST]	ceil=no	cfg=no	sub=status	-C $X/self-test status"
[ "$(cat "$LOG" 2>/dev/null)" = "$want" ] || { echo "refusing to run: the stand-ins did not record their calls in $LOG" >&2; rm -rf "$X"; exit 2; }

n=0; f=0
# check <name> <status>: one check, passed when the status is 0. The name holds no $(...): $? would then be
# the status of that command, not of the test before it.
check() { n=$((n+1)); if [ "$2" = 0 ]; then echo "ok   $1"; else f=$((f+1)); echo "FAIL $1"; fi; }
# What exists where a refused run could have written: the folder it is started in, the volume folders and
# the temp folders this test made for it. A run that is refused at entry leaves all of it as it was.
seen() { find "$X/cwd" "$X/vol" "$X"/v[0-9]* "$xn_tmp/n$tok"* "$xn_tmp/o$tok" 2>/dev/null | LC_ALL=C sort; }
# run <e2e.sh> <stand-ins: record | pass> <git mode> [NAME=value ...]: one nested run, started in $X/cwd,
# or in $xn_cwd when a case sets that, with TEST_VOLUME=$X/vol and this test's own TMPDIR unless given. Sets out, rc, before and after (what
# seen saw), and made: the scratch folder the run made, if it got that far.
xn_cwd=$X/cwd
run() {
  local script=$1 tools=$2 gitmode=$3; shift 3
  : > "$LOG"; rm -f "$X/made"; echo "$gitmode" > "$X/gitmode"; f0=$f
  if [ "$tools" = pass ]; then printf '%s\n' mktemp mkdir rm rmdir ln chmod cc > "$X/pass"; else : > "$X/pass"; fi
  before=$(seen)
  out=$(cd "$xn_cwd" && env -u LIVE_D -u TD PATH="$xn_path" TEST_VOLUME="$X/vol" TMPDIR="$xn_tmp" ${1+"$@"} "$BASH" "$script" 2>&1); rc=$?
  after=$(seen); made=$(head -1 "$X/made" 2>/dev/null)
}
calls() { grep -c "^$1	" "$LOG"; }
# After a run's checks: what it printed and recorded if one of them failed, and its scratch folder removed
# if the run left it (by the path mktemp wrote down, and only one shaped like a run's own).
finish() {
  if [ "$f" -ne "$f0" ]; then
    echo "  --- its output (last 8 lines)"; printf '%s\n' "$out" | tail -8 | cut -c1-300 | sed 's/^/  /'
    echo "  --- the calls recorded (first 12 of $(wc -l < "$LOG" | tr -d ' '))"; head -12 "$LOG" | cut -c1-300 | sed 's/^/  /'
  fi
  case $made in "$xn_tmp"/team-e2e.????) if [ -d "$made" ]; then rm -rf "$made"; fi ;; esac
}
ended() { [ "$rc" = 0 ] && printf '%s\n' "$out" | grep -qE '^RESULT pass=[1-9][0-9]* fail=0$'; }
gone() { [ -n "$made" ] && [ ! -e "$made" ] && [ "$before" = "$after" ]; }

echo "--- the control: with plain paths the run goes on to its end, and the stand-ins record what it does"
run "$X/tree/test/e2e.sh" pass real
ended; check "plain paths: the run reaches its end and exits 0 (exit $rc)" $?
ng=$(calls git); nc=$(grep -c '^git-not-run' "$LOG")
[ "$(calls mktemp)" -ge 1 ] && [ "$(calls rm)" -ge 1 ] && [ "$ng" -ge 4 ] && [ "$nc" = 0 ]; check "plain paths: mktemp, rm and git are recorded, and each of the $ng git calls was the test's own to make" $?
gone; check "plain paths: the run removes its scratch folder, and leaves nothing in its volume or where it was started" $?
finish

# refused <which path> <what the odd character is> <the path with it> <e2e.sh to run> [NAME=value ...]
refused() {
  local which=$1 what=$2 path=$3 script=$4; shift 4
  run "$script" record record ${1+"$@"}
  [ "$rc" = 64 ] && printf '%s\n' "$out" | grep -qF -- "$which may not hold" && printf '%s\n' "$out" | grep -qF -- "$path"; check "$which with $what: refused at entry, naming it and the path (exit $rc)" $?
  nc=$(wc -l < "$LOG" | tr -d ' ')
  [ "$nc" = 0 ] && [ "$before" = "$after" ]; check "$which with $what: nothing was made or removed, and no git command ran ($nc call(s) recorded)" $?
  finish
}
# The odd characters, with a name for each. Each folder below really exists, so a file under test that
# does not refuse it goes on with it. A character is written as printf reads it (the space as \040: a
# line that ends in a space does not survive every editor). The temp folder with the character sits beside this test's scratch
# folder and has a short name: the run under test also refuses a TMPDIR that is too long for tmux's socket.
xn_i=0; xn_odd=
while IFS='=' read -r what ch; do
  [ -n "$what" ] || continue
  xn_i=$((xn_i+1)); ch=$(printf "$ch"; echo .); ch=${ch%.}
  echo "--- $what"
  v="$X/v${xn_i}${ch}y"; t="$xn_tmp/n$tok${ch}"; c="$X/c${xn_i}${ch}y"
  mkdir "$v" && xn_mk "$t" && ln -s "$X/tree" "$c" || { check "$what: the test could make a folder with it" 1; xn_rm; continue; }
  refused TEST_VOLUME "$what" "$v" "$X/tree/test/e2e.sh" TEST_VOLUME="$v"
  refused TMPDIR "$what" "$t" "$X/tree/test/e2e.sh" TMPDIR="$t"
  refused "this checkout's path" "$what" "$c" "$c/test/e2e.sh"
  xn_rm
done <<'CHARS'
a space=\040
a tab=\t
a newline=\n
a carriage return=\r
a star=*
a question mark=?
a bracket=[
a closing bracket=]
a colon=:
a dollar sign=$
a backquote=`
a double quote="
a single quote='
a backslash=\\
a semicolon=;
an ampersand=&
a bar=|
a less-than sign=<
a greater-than sign=>
a parenthesis=(
a closing parenthesis=)
CHARS

# The refusal reads TMPDIR as given and by its real path, and the checkout the same two ways: a link with a
# plain name to a folder with an odd one passes the first reading, and the run would then work under the
# second (the scratch folder's real path goes into the rules the cases check, the checkout's into PATH
# through test/live-env.sh).
echo "--- an odd character in the real path only"
t="$xn_tmp/n$tok "; l="$xn_tmp/m$tok"
if xn_mk "$t" && xn_ln "$t" "$l"; then
  refused "TMPDIR, by its real path," "a space behind a link with a plain name" "$t" "$X/tree/test/e2e.sh" TMPDIR="$l"
else check "the test could make a temp folder with a space and a link to it" 1; fi
xn_rm
if mkdir "$X/r x" && cp -R "$X/tree" "$X/r x/tree" && ln -s "$X/r x/tree" "$X/plain"; then
  refused "this checkout's path, by its real path," "a space behind a link with a plain name" "$X/r x/tree" "$X/plain/test/e2e.sh"
else check "the test could make a checkout under a folder with a space and a link to it" 1; fi

# A path that is not absolute is spelled by the folder the run happens to be in, which the refusal above
# never saw: with TMPDIR=. the scratch folder is named through that folder's own path, odd characters and
# all. So TMPDIR and TEST_VOLUME must be absolute. Here the run is started through a link with a space.
# notabs <which> <the value> [NAME=value ...]
notabs() {
  local which=$1 value=$2; shift 2
  run "$X/tree/test/e2e.sh" record record ${1+"$@"}
  [ "$rc" = 64 ] && printf '%s\n' "$out" | grep -qF -- "$which must be an absolute path"; check "$which that is not absolute ($value), from a folder reached through a link with a space: refused at entry (exit $rc)" $?
  nc=$(wc -l < "$LOG" | tr -d ' ')
  [ "$nc" = 0 ] && [ "$before" = "$after" ]; check "$which that is not absolute: nothing was made or removed, and no git command ran ($nc call(s) recorded)" $?
  finish
}
# The folder and the link sit beside this test's scratch folder, with short names: as TMPDIR, the folder
# must not be too long for tmux's socket, or the run under test would refuse it for that.
echo "--- a path that is not absolute"
o="$xn_tmp/o$tok"; k="$xn_tmp/p$tok x"
if xn_mk "$o" && xn_ln "$o" "$k"; then
  xn_cwd=$k
  notabs TMPDIR . TMPDIR=.
  notabs TEST_VOLUME ../vol TEST_VOLUME=../vol
  xn_cwd=$X/cwd
else check "the test could make a folder and a link with a space to it, to start a run in" 1; fi
xn_rm

echo "--- git variables of the caller: none reaches a git command of the run"
# This test's own git commands read a git config of its own too, as the run's do (#395): a file in its
# scratch folder, with an identity, and no system config. So a host config that would make a commit fail
# does not stop the test before its cases. The scratch repository is made under a home whose config signs
# every commit with a signer that fails, so a git command here that reads the host's config fails the test.
printf '[user]\n\tname = fabrikito e2e-entry\n\temail = e2e-entry@example.invalid\n' > "$X/own.gitconfig" || exit 2
xn_git() { GIT_CONFIG_GLOBAL="$X/own.gitconfig" GIT_CONFIG_NOSYSTEM=1 git "$@"; }
mkdir -p "$X/home-own/.config/git" && printf '[commit]\n\tgpgsign = true\n[gpg]\n\tprogram = false\n' > "$X/home-own/.gitconfig" && cp "$X/home-own/.gitconfig" "$X/home-own/.config/git/config" || exit 2
HOME=$X/home-own XDG_CONFIG_HOME=$X/home-own/.config xn_git init -q "$X/victim" && HOME=$X/home-own XDG_CONFIG_HOME=$X/home-own/.config xn_git -C "$X/victim" commit -q --allow-empty -m "the victim's own commit"
check "the test's own scratch repository is made and committed under its own git config, whatever the host's (a home whose config signs every commit with a signer that fails)" $?
[ -n "$(xn_git -C "$X/victim" rev-parse -q --verify HEAD 2>/dev/null)" ] || { echo "cannot make the scratch repository: the cases about the caller's git variables need it" >&2; echo "e2e-entry: $n checks, $f failed"; exit 1; }
snap() { xn_git -C "$X/victim" rev-parse HEAD; xn_git -C "$X/victim" for-each-ref; cat "$X/victim/.git/config" "$X/victim/.git/HEAD"; xn_git -C "$X/victim" worktree list; xn_git -C "$X/victim" status --porcelain; }
s0=$(snap)
# GIT_CONFIG_GLOBAL and GIT_CONFIG_NOSYSTEM among them (#395): the run sets its own, and never takes the caller's.
printf '[commit]\n\tgpgsign = true\n[gpg]\n\tprogram = false\n' > "$X/victim.gitconfig" || exit 2
run "$X/tree/test/e2e.sh" pass real GIT_DIR="$X/victim/.git" GIT_WORK_TREE="$X/victim" GIT_INDEX_FILE="$X/victim/.git/index" GIT_OBJECT_DIRECTORY="$X/victim/.git/objects" GIT_NAMESPACE=xn GIT_SOME_LATER_NAME=1 GIT_CEILING_DIRECTORIES=/ GIT_CONFIG_GLOBAL="$X/victim.gitconfig" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_SYSTEM="$X/victim.gitconfig"
ng=$(calls git); nc=$(grep '^git	' "$LOG" | grep -c -v '	GIT=\[\]	')
[ "$ng" -ge 4 ] && [ "$nc" = 0 ]; check "no git command of the run carries a GIT_* variable of the caller ($nc of $ng do)" $?
[ "$(snap)" = "$s0" ]; check "the repository those variables name is as it was: HEAD, refs, config, worktrees, status" $?
ended; check "with those variables the run still reaches its end and exits 0 (exit $rc)" $?
finish

echo "--- the setup's git commands name their repository, and none depends on the folder the shell is in"
run "$X/tree/test/e2e.sh" pass real
# hash-object --stdin, in the lock step, names no repository and writes to none: it only hashes its input.
ng=$(calls git); nc=$(grep '^git	' "$LOG" | grep -c -v "^git	$X/cwd	"); nn=$(grep '^git	' "$LOG" | grep -v -E '	sub=(init|clone|hash-object)	' | grep -c -v -E '	-C /')
[ "$ng" -ge 4 ] && [ "$nc" = 0 ]; check "every git command runs in the folder the run was started in ($nc of $ng do not)" $?
[ "$ng" -ge 4 ] && [ "$nn" = 0 ]; check "every git command but init, clone and hash-object --stdin names its repository with -C and an absolute path ($nn do not)" $?
# The areas make more repositories in the scratch folder, some in a chain whose next line runs whether or not
# the repository was made. A git command there must not find a repository further up instead: the run puts
# git's ceiling at its scratch folder as soon as that exists, and every later git command has it.
nq=$(awk -F'\t' '$1 == "mktemp" { m = 1 } m && $1 == "git" && $4 != "ceil=yes" { n++ } END { print n + 0 }' "$LOG")
[ "$ng" -ge 4 ] && [ "$nq" = 0 ]; check "every git command after the scratch folder is made runs with git's ceiling at that folder ($nq do not)" $?
# And with a git config of the run's own (#395): GIT_CONFIG_GLOBAL a file in that folder, GIT_CONFIG_NOSYSTEM=1.
nk=$(awk -F'\t' '$1 == "mktemp" { m = 1 } m && $1 == "git" && $5 != "cfg=yes" { n++ } END { print n + 0 }' "$LOG")
[ "$ng" -ge 4 ] && [ "$nk" = 0 ]; check "every git command after the scratch folder is made reads the run's own git config, a file in that folder, and no system config ($nk do not)" $?
finish

# The host's git config (#395). The run's git commands read neither the global config (~/.gitconfig, or
# under XDG_CONFIG_HOME) nor the system one: a host with no git identity, or one whose config would make
# every commit fail, gives the same result as any other. user.useConfigOnly with no name and no address is
# a host with no identity on any platform: git then guesses none, from the account or from EMAIL. A commit
# that must be signed with a gpg.program that fails is refused. Each runs as the control above does, with
# HOME and XDG_CONFIG_HOME at a home folder made here, which the run must leave as it was.
# xn_host <what> <name> <the .gitconfig, as printf reads it>
xn_host() {
  local what=$1 h=$X/home-$2 h0 nc
  mkdir -p "$h/.config/git" && printf "$3" > "$h/.gitconfig" && cp "$h/.gitconfig" "$h/.config/git/config" || { check "$what: the test could make a home folder" 1; return; }
  h0=$(cd "$h" && find . -exec ls -ld {} + | LC_ALL=C sort; cat .gitconfig .config/git/config)
  run "$X/tree/test/e2e.sh" pass real HOME="$h" XDG_CONFIG_HOME="$h/.config" EMAIL=someone@example.invalid
  nc=$(grep -c '	sub=commit	' "$LOG")
  ended && [ "$nc" -ge 1 ]; check "$what: the run commits and reaches its end, exit 0 ($nc commit(s), exit $rc)" $?
  [ "$(cd "$h" && find . -exec ls -ld {} + | LC_ALL=C sort; cat .gitconfig .config/git/config)" = "$h0" ]; check "$what: the run writes nothing in the home folder" $?
  finish
}
echo "--- the host's git config: a host with no git identity"
xn_host "a host with no git identity" noid '[user]\n\tuseConfigOnly = true\n'
echo "--- the host's git config: a host that signs every commit with a signer that fails"
xn_host "a host whose config signs every commit, with a signer that fails" sign '[user]\n\tname = Host Name\n\temail = host@example.invalid\n[commit]\n\tgpgsign = true\n[gpg]\n\tprogram = false\n'

# stops <git mode> <what fails> <what the message names> <a sub-command that must not run after it>
stops() {
  echo "--- $2: the run stops there"
  run "$X/tree/test/e2e.sh" pass "$1"
  [ "$rc" != 0 ] && ! printf '%s\n' "$out" | grep -q '^RESULT ' && printf '%s\n' "$out" | grep -qF -- "$3"; check "$2: the run stops, exit not 0, and says so (exit $rc)" $?
  na=$(grep -c "	sub=$4	" "$LOG"); nc=$(grep -c -E '	sub=(commit|push)	' "$LOG")
  [ "$na" = 0 ]; check "$2: no git $4 runs after it" $?
  [ "$nc" = 0 ]; check "$2: no commit and no push" $?
  gone; check "$2: the run removes what it had made" $?
  finish
}
stops failinit "git init fails" "git init" clone
stops failclone "git clone fails" "git clone" commit
stops elsewhere "the new repository's git folder is outside the run's scratch folder" "is not inside" commit

# A narrowed run (#429): E2E_AREAS="<area> ..." runs the areas named and what they need, as E2E_NEEDS in the
# file under test states it. Here in a tree of its own, a copy of the one above, whose stub areas each write
# their name to $X/ran as they are sourced, and whose E2E_NEEDS is a list of this test's: the first four
# areas of AREAS, the fourth needing the third and the third the first. So the cases hold whatever the
# real list says, and on the old code, which reads no E2E_AREAS, they fail.
read -r xa1 xa2 xa3 xa4 _ <<< "$areas"
cp -R "$X/tree" "$X/narrow" || exit 2
for a in $areas; do printf 'echo %s >> "%s/ran"\ne2e_end=%s\n' "$a" "$X" "$a" > "$X/narrow/test/e2e/$a.sh"; done
# xn_needs <the list, one "<area>: <areas>" per line>: the file under test with its E2E_NEEDS replaced.
xn_needs() { ruby -e 's = File.read(ARGV[0]); s.sub!(/^E2E_NEEDS="\n.*?^"\n/m) { "E2E_NEEDS=\"\n#{ARGV[1]}\n\"\n" }; File.write(ARGV[2], s)' "$UNDER" "$1" "$X/narrow/test/e2e.sh"; }
# xn_narrow [NAME=value ...]: one nested run in that tree; sets ran, the areas sourced, in order.
xn_narrow() { rm -f "$X/ran"; run "$X/narrow/test/e2e.sh" pass real ${1+"$@"}; ran=$(cat "$X/ran" 2>/dev/null | tr '\n' ' '); ran=${ran% }; }
xn_needs "$xa3: $xa1
$xa4: $xa3"
echo "--- a narrowed run: E2E_AREAS=$xa4 runs it and what it needs, in the order of AREAS"
xn_narrow E2E_AREAS="$xa4"
[ "$rc" = 0 ] && [ "$ran" = "$xa1 $xa3 $xa4" ]; check "E2E_AREAS=$xa4, which needs $xa3, which needs $xa1: those three run, in the order of AREAS, and $xa2 does not (ran: $ran; exit $rc)" $?
printf '%s\n' "$out" | grep -qxF "test/e2e.sh: a narrowed run (E2E_AREAS=$xa4): the areas $xa1 $xa3 $xa4, of which $xa1 $xa3 only as needed; not the whole suite"; check "the narrowed run names the areas it adds as needed" $?
printf '%s\n' "$out" | grep -qE "^RESULT pass=[1-9][0-9]* fail=0 \(narrowed by E2E_AREAS: ran only $xa1 $xa3 $xa4\)$"; check "its RESULT line says the run was narrowed, and which areas ran" $?
gone; check "the narrowed run removes its scratch folder" $?
finish
echo "--- a narrowed run scans test/e2e.sh and every area file, run or not (#760)"
# A narrowed run sources only some areas, and two checks of every area file's text live in areas it may
# leave out: the scan for a remove of an expansion without quotes (this test's own, which only the live
# area runs) and the scan for a folder or file named by the pid alone (the exclusive area's, #701). A defect
# in a test file then showed first in the whole run. So test/e2e.sh runs both scans itself in a narrowed
# run, each as a case of its own. Each line below is never run (if false): only a scan can see it. It goes
# into an area the run sources, then into one it does not.
xn_scan="a narrowed run scans test/e2e.sh and every area file: no rm, rmdir or git worktree remove takes an expansion without quotes"
xn_scanp="a narrowed run scans test/e2e.sh and every area file: none names a folder or file by the pid without saying why"
xn_narrow E2E_AREAS="$xa1"
[ "$rc" = 0 ] && printf '%s\n' "$out" | grep -qxF "PASS $xn_scan" && printf '%s\n' "$out" | grep -qxF "PASS $xn_scanp"; check "a narrowed run with neither defect runs both scans, as cases that pass (exit $rc)" $?
finish
# xn_defect <area> <the line, never run> <its case> <what that case lists> <what the check says>
xn_defect() {
  cp "$X/narrow/test/e2e/$1.sh" "$X/narrow-keep.sh" || exit 2
  printf 'echo %s >> "%s/ran"\nif false; then %s; fi\ne2e_end=%s\n' "$1" "$X" "$2" "$1" > "$X/narrow/test/e2e/$1.sh"
  xn_narrow E2E_AREAS="$xa1"
  [ "$rc" != 0 ] && printf '%s\n' "$out" | grep -qxF "FAIL $3" && printf '%s\n' "$out" | grep -qF -- "$4" \
    && printf '%s\n' "$out" | grep -qE "^RESULT pass=[0-9]+ fail=1 \(narrowed by E2E_AREAS: ran only $xa1\)$"
  check "E2E_AREAS=$xa1 with $5 in test/e2e/$1.sh: the narrowed run fails, naming the file and line (exit $rc)" $?
  finish
  mv "$X/narrow-keep.sh" "$X/narrow/test/e2e/$1.sh" || exit 2
}
for xs in "$xa1" "$xa2"; do
  xn_defect "$xs" 'rm $xn_gone' "$xn_scan" "test/e2e/$xs.sh:2: rm \$xn_gone" "an rm of an unquoted expansion"
  xn_defect "$xs" 'mkdir -p "$T/x-$$"' "$xn_scanp" "test/e2e/$xs.sh:2:if false; then mkdir -p \"\$T/x-\$\$\"; fi" "a folder named by the pid alone"
done
# The whole run is as it was: its scans are the live and exclusive areas', and test/e2e.sh adds none.
xn_narrow
ended && ! printf '%s\n' "$out" | grep -qF -e "$xn_scan" -e "$xn_scanp"; check "a whole run does not run the narrowed run's scans: the live and exclusive areas scan the same files (exit $rc)" $?
finish
echo "--- without E2E_AREAS, or with it empty, the run is the whole suite"
for xv in unset "E2E_AREAS=" "E2E_AREAS=  "; do
  if [ "$xv" = unset ]; then xn_narrow; else xn_narrow "$xv"; fi
  [ "$ran" = "$(echo $areas)" ] && ended; check "$xv: every area of AREAS runs, in order, and the RESULT line is a whole run's (exit $rc)" $?
  finish
done
xn_narrow E2E_AREAS="$areas"
[ "$ran" = "$(echo $areas)" ] && ended; check "E2E_AREAS naming every area: a whole run, whose RESULT line says nothing more (exit $rc)" $?
finish
# A name that is no area is refused at once: before the lock step (no fabrikito run-exclusive call) and
# before anything is made (no mktemp), so a run that would be refused never waits in the queue. A name in
# upper case is refused in the run's locale and, where the host has it, under en_US.UTF-8 too: there bash
# 3.2's range a-z takes upper-case letters, and on a case-insensitive disk a test for the area's file finds
# platform.sh for PLATFORM, so the old check let the name in (#429).
xu=$(echo "$xa1" | LC_ALL=C tr a-z A-Z) xlc=
locale -a 2>/dev/null | grep -qx 'en_US.UTF-8' && xlc=en_US.UTF-8
for xv in "$xa1 nosuch" "lib" "$xa1 *" "$xu" ${xlc:+"$xu@$xlc" "$xa1 $xu@$xlc"}; do
  xl=; case $xv in *@*) xl=${xv##*@}; xv=${xv%@*} ;; esac
  echo "--- E2E_AREAS=\"$xv\"${xl:+ under LC_ALL=$xl}: refused"
  xn_narrow E2E_AREAS="$xv" ${xl:+LC_ALL=$xl}
  w=${xv##* }; [ "$xv" = "$xa1 *" ] && w="$xa1 *"
  [ "$rc" = 64 ] && [ -z "$ran" ] && ! printf '%s\n' "$out" | grep -q '^RESULT ' && printf '%s\n' "$out" | grep -qF -- "$w"; check "E2E_AREAS=\"$xv\"${xl:+ under LC_ALL=$xl}: exit 64, naming $w, and no area runs (exit $rc)" $?
  [ "$(calls mktemp)" = 0 ] && [ "$(calls fabrikito)" = 0 ]; check "E2E_AREAS=\"$xv\"${xl:+ under LC_ALL=$xl}: refused before the lock step and before anything is made" $?
  finish
done
# The list itself is checked on every run, a whole one too: each name in it an area, each area after what it needs.
for xl in "$xa1: $xa2" "nosuch: $xa1" "$xa2: nosuch"; do
  echo "--- E2E_NEEDS with \"$xl\": the run stops"
  xn_needs "$xl"; xn_narrow
  [ "$rc" = 2 ] && [ -z "$ran" ] && ! printf '%s\n' "$out" | grep -q '^RESULT ' && printf '%s\n' "$out" | grep -qF "E2E_NEEDS in test/e2e.sh"; check "E2E_NEEDS with \"$xl\": exit 2, naming the list, before any area runs (exit $rc)" $?
  gone; check "E2E_NEEDS with \"$xl\": the run removes what it had made" $?
  finish
done

# The refusal at entry is what protects; this is the second line. A remove whose argument is an expansion
# without quotes takes whatever that expansion is cut or globbed into, so no rm, rmdir or git worktree
# remove of the run has one: in the file under test, and in the area files beside it when it is this tree's
# own. test/e2e-removes.sh reads them (#760); test/e2e.sh runs it too, in a narrowed run, as a case of its own.
echo "--- the run's removes: no rm, rmdir or git worktree remove takes an expansion without quotes"
xn_files=("$UNDER"); [ "$UNDER" -ef "$SRC/test/e2e.sh" ] && xn_files+=("$SRC"/test/e2e/*.sh)
xn_loose=$("$SRC/test/e2e-removes.sh" "${xn_files[@]}" 2>&1); xn_rc=$?
xn_n=$(printf '%s' "$xn_loose" | grep -c .)
[ "$xn_rc" = 0 ] && [ "$xn_n" = 0 ]; check "no rm, rmdir or git worktree remove in test/e2e.sh or an area file takes an expansion without quotes ($xn_n do)" $?
[ "$xn_n" = 0 ] || printf '%s\n' "$xn_loose" | head -8 | sed 's/^/  /'

rm -rf "$X"
echo "e2e-entry: $n checks, $f failed"
[ "$f" -eq 0 ]
