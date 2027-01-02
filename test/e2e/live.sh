# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# up and the other commands on the default tmux server; test/live-env.sh (#66); test/e2e.sh's own exit
# trap and cleanup, which may stop no server but the run's (#306, test/e2e-exit-trap.sh).
echo "--- live tests: up refuses the default tmux server for a throwaway team; test/live-env.sh (#66)"
# Every up below runs with a stand-in tmux first on PATH that logs its arguments and fails, so no case
# can reach a real tmux server, the user's default one included, even when the refusal is missing.
mkdir -p $T/notmux $T/ltproj
printf '#!/bin/sh\necho "$*" >> %s/notmux.log\nexit 1\n' $T > $T/notmux/tmux; chmod +x $T/notmux/tmux
printf 'team: lt\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: lt, claude: { wrapper: %s/bin/wrap } }\nroles:\n  x: { title: X, workdir: { type: project, path: %s/ltproj }, prompt_text: "x" }\n' $T $VOL $ROOT $T $T > $T/lt.yaml
DEFSOCK=/tmp/tmux-$(id -u)/default
# lt <env assignments...>: up for lt.yaml through the stand-in tmux; sets out, rc and calls (stand-in calls)
lt() {
  : > $T/notmux.log
  out=$(env -u TMUX -u TMUX_TMPDIR "PATH=$T/notmux:$PATH" TEAM_STATE_DIR=$T/ltstate TEAM_VIEW=0 "$@" 2>&1); rc=$?
  calls=$(wc -l < $T/notmux.log | tr -d ' ')
}
refused_default() { [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "default tmux server" && echo "$out" | grep -qF -- "--real-team"; }
lt $S -c $T/lt.yaml up --no-view
refused_default && echo "$out" | grep -qF "$T/lt.yaml" && ok "up refuses a team file outside teams/ on the default tmux server (TMUX and TMUX_TMPDIR unset), before any tmux call" || { bad "up on the default server, unset (rc=$rc, tmux calls=$calls)"; echo "$out"; }
lt TMUX_TMPDIR=/tmp $S -c $T/lt.yaml up --no-view
refused_default && ok "up refuses TMUX_TMPDIR=/tmp (the default socket's folder)" || { bad "up with TMUX_TMPDIR=/tmp (rc=$rc, calls=$calls)"; echo "$out"; }
lt TMUX_TMPDIR=/private/tmp/ $S -c $T/lt.yaml up --no-view
refused_default && ok "up refuses another spelling of /tmp (/private/tmp/)" || { bad "up with TMUX_TMPDIR=/private/tmp/ (rc=$rc, calls=$calls)"; echo "$out"; }
lt TMUX_TMPDIR= $S -c $T/lt.yaml up --no-view
refused_default && ok "up refuses an empty TMUX_TMPDIR (tmux then uses /tmp)" || { bad "up with an empty TMUX_TMPDIR (rc=$rc, calls=$calls)"; echo "$out"; }
lt TMUX_TMPDIR=$T/no-such-dir $S -c $T/lt.yaml up --no-view
refused_default && ok "up refuses a TMUX_TMPDIR that does not exist (tmux falls back to /tmp)" || { bad "up with a missing TMUX_TMPDIR (rc=$rc, calls=$calls)"; echo "$out"; }
lt TMUX_TMPDIR=$T/tmux TMUX=$DEFSOCK,1,0 $S -c $T/lt.yaml up --no-view
refused_default && ok "up refuses TMUX naming the default socket, even with a private TMUX_TMPDIR (tmux follows TMUX)" || { bad "up with TMUX on the default socket (rc=$rc, calls=$calls)"; echo "$out"; }
# A TMUX whose socket part is empty (it starts with a comma) is ignored by tmux, which then takes
# TMUX_TMPDIR, or /tmp (#469): up must judge that server, not an empty path.
lt TMUX=,1,0 $S -c $T/lt.yaml up --no-view
refused_default && ok "up refuses a TMUX with an empty socket part and TMUX_TMPDIR unset (tmux ignores it and takes the default server)" || { bad "up with TMUX=,1,0 and TMUX_TMPDIR unset (rc=$rc, calls=$calls)"; echo "$out"; }
lt TMUX_TMPDIR=/tmp TMUX=,1,0 $S -c $T/lt.yaml up --no-view
refused_default && ok "up refuses a TMUX with an empty socket part and TMUX_TMPDIR=/tmp" || { bad "up with TMUX=,1,0 and TMUX_TMPDIR=/tmp (rc=$rc, calls=$calls)"; echo "$out"; }
lt TMUX_TMPDIR=$T/tmux TMUX=,1,0 $S -c $T/lt.yaml up --no-view
[ "$calls" -gt 0 ] && ! echo "$out" | grep -qF "default tmux server" && ok "up goes ahead with a TMUX with an empty socket part and a private TMUX_TMPDIR" || { bad "up with TMUX=,1,0 and a private TMUX_TMPDIR was refused (rc=$rc, calls=$calls)"; echo "$out"; }
lt "TMUX=$T/tmux/tmux-$(id -u)/default,1,0" $S -c $T/lt.yaml up --no-view
[ "$calls" -gt 0 ] && ! echo "$out" | grep -qF "default tmux server" && ok "up goes ahead with TMUX naming a private socket and TMUX_TMPDIR unset (tmux follows TMUX)" || { bad "up with TMUX on a private socket was refused (rc=$rc, calls=$calls)"; echo "$out"; }
# Links in the socket path: tmux connects through them, so up must judge where they lead, whether or not
# the default server is running (#418): a link to where its folder or socket will be is a link to it. So
# these run on every host; a counted skip only where the file system cannot make the link.
if mkdir -p $T/lnk1 && ln -s /tmp/tmux-$(id -u) $T/lnk1/tmux-$(id -u); then
  lt TMUX_TMPDIR=$T/lnk1 $S -c $T/lt.yaml up --no-view
  refused_default && ok "up refuses a private TMUX_TMPDIR whose tmux-<uid> links to the default one" || { bad "up with a linked tmux-<uid> (rc=$rc, calls=$calls)"; echo "$out"; }
else
  skip "up refuses a private TMUX_TMPDIR whose tmux-<uid> links to the default one" "this file system made no link"
fi
if mkdir -p -m 700 $T/lnk2/tmux-$(id -u) && ln -s $DEFSOCK $T/lnk2/tmux-$(id -u)/default && ln -s $DEFSOCK $T/lnk3; then
  lt TMUX_TMPDIR=$T/lnk2 $S -c $T/lt.yaml up --no-view
  refused_default && ok "up refuses a private TMUX_TMPDIR whose socket links to the default one" || { bad "up with a linked socket (rc=$rc, calls=$calls)"; echo "$out"; }
  lt TMUX_TMPDIR=$T/tmux TMUX=$T/lnk3,1,0 $S -c $T/lt.yaml up --no-view
  refused_default && ok "up refuses TMUX naming a link to the default socket" || { bad "up with TMUX through a link (rc=$rc, calls=$calls)"; echo "$out"; }
else
  skip "up refuses a private TMUX_TMPDIR whose socket links to the default one" "this file system made no link"
  skip "up refuses TMUX naming a link to the default socket" "this file system made no link"
fi
# The same links with no default server yet, on every host (the cases above meet one on a host where the
# default server runs): a stand-in id answers -u with a uid that has no /tmp/tmux-<uid>, so each link
# leads to a path that is not there. It is still the default socket's path, and refused.
lt_fu=4242420; mkdir -p $T/fakeid
printf '#!/bin/sh\n[ "$#" = 1 ] && [ "$1" = -u ] && { echo %s; exit 0; }\nexec %s "$@"\n' $lt_fu "$(command -v id)" > $T/fakeid/id; chmod +x $T/fakeid/id
if [ -e /tmp/tmux-$lt_fu ]; then
  skip "up refuses a private TMUX_TMPDIR whose socket is a link to the default socket's path, with no default server yet" "/tmp/tmux-$lt_fu is there"
  skip "up refuses TMUX naming a link to the default socket's path, with no default server yet" "/tmp/tmux-$lt_fu is there"
elif mkdir -p -m 700 $T/lnk4/tmux-$lt_fu && ln -s /tmp/tmux-$lt_fu/default $T/lnk4/tmux-$lt_fu/default && ln -s /tmp/tmux-$lt_fu/default $T/lnk5; then
  [ "$($T/fakeid/id -u)" = $lt_fu ] && [ ! -e $T/lnk5 ] && [ -L $T/lnk5 ] && lt_dang=1 || lt_dang=0
  lt "PATH=$T/notmux:$T/fakeid:$PATH" TMUX_TMPDIR=$T/lnk4 $S -c $T/lt.yaml up --no-view
  [ $lt_dang = 1 ] && refused_default && echo "$out" | grep -qF "tmux-$lt_fu/default" \
    && ok "up refuses a private TMUX_TMPDIR whose socket is a link to the default socket's path, with no default server yet" || { bad "up with a dangling link to the default socket's path (dangling=$lt_dang rc=$rc, calls=$calls)"; echo "$out"; }
  lt "PATH=$T/notmux:$T/fakeid:$PATH" TMUX_TMPDIR=$T/tmux TMUX=$T/lnk5,1,0 $S -c $T/lt.yaml up --no-view
  [ $lt_dang = 1 ] && refused_default \
    && ok "up refuses TMUX naming a link to the default socket's path, with no default server yet" || { bad "up with TMUX through a dangling link (dangling=$lt_dang rc=$rc, calls=$calls)"; echo "$out"; }
else
  skip "up refuses a private TMUX_TMPDIR whose socket is a link to the default socket's path, with no default server yet" "this file system made no link"
  skip "up refuses TMUX naming a link to the default socket's path, with no default server yet" "this file system made no link"
fi
# The same path spelt with . and name/.. in its missing part (sec and tl on #462): once the folders are
# made, the kernel resolves those names and tmux reaches the default socket, so up must too. And in the C
# locale, a link whose target and the part below it hold non-ASCII text: real_path must still resolve it,
# where joining the two raised and printed nothing (an empty path is not the default one).
lt_e=$(printf '\303\251'); lt_u=$(printf '\303\274')
if [ -e /tmp/tmux-$lt_fu ]; then
  skip "up refuses a private TMUX_TMPDIR whose socket links to the default socket's path spelt with . and name/.., with no default server yet" "/tmp/tmux-$lt_fu is there"
  skip "up in the C locale refuses TMUX naming a path through a link, both with non-ASCII names, that leads to the default socket's path" "/tmp/tmux-$lt_fu is there"
elif mkdir -p -m 700 $T/lnk6/tmux-$lt_fu && ln -s /tmp/tmux-$lt_fu/./x/../default $T/lnk6/tmux-$lt_fu/default && ln -s "/tmp/tmux-$lt_fu/$lt_e/.." $T/lnk7; then
  lt "PATH=$T/notmux:$T/fakeid:$PATH" TMUX_TMPDIR=$T/lnk6 $S -c $T/lt.yaml up --no-view
  [ "${lt_dang:-0}" = 1 ] && refused_default && echo "$out" | grep -qF "tmux-$lt_fu/default" \
    && ok "up refuses a private TMUX_TMPDIR whose socket links to the default socket's path spelt with . and name/.., with no default server yet" || { bad "up with a link to the default socket's path through . and name/.. (dangling=${lt_dang:-0} rc=$rc, calls=$calls)"; echo "$out"; }
  lt "PATH=$T/notmux:$T/fakeid:$PATH" LC_ALL=C TMUX_TMPDIR=$T/tmux "TMUX=$T/lnk7/$lt_u/../default,1,0" $S -c $T/lt.yaml up --no-view
  [ "${lt_dang:-0}" = 1 ] && refused_default && echo "$out" | grep -qF "tmux-$lt_fu/default" \
    && ok "up in the C locale refuses TMUX naming a path through a link, both with non-ASCII names, that leads to the default socket's path" || { bad "up in the C locale with a non-ASCII link and path (dangling=${lt_dang:-0} rc=$rc, calls=$calls)"; echo "$out"; }
else
  skip "up refuses a private TMUX_TMPDIR whose socket links to the default socket's path spelt with . and name/.., with no default server yet" "this file system made no link"
  skip "up in the C locale refuses TMUX naming a path through a link, both with non-ASCII names, that leads to the default socket's path" "this file system made no link"
fi
# When a socket path cannot be resolved, up cannot tell whether it is the default server's, so it
# refuses (#463): an empty result, read as "not the default server", let it go ahead. A stand-in ruby
# first on PATH fails real_path's script for paths under one prefix only (the other side still resolves,
# and the team file is still parsed); it is checked first. Once for the private socket's path, once for
# the default one's.
mkdir -p $T/norp $T/norpd
printf '#!/bin/sh\ncase "$1 $2" in "-e "*"File.realpath(p).b"*) case "$4" in "%s"*) exit 1 ;; esac ;; esac\nexec %s "$@"\n' "$T/tmux/" "$(command -v ruby)" > $T/norp/ruby; chmod +x $T/norp/ruby
printf '#!/bin/sh\ncase "$1 $2" in "-e "*"File.realpath(p).b"*) case "$4" in /tmp/tmux-*) exit 1 ;; esac ;; esac\nexec %s "$@"\n' "$(command -v ruby)" > $T/norpd/ruby; chmod +x $T/norpd/ruby
# norp_ok <stand-in folder> <path>: the stand-in fails real_path's script for path, and runs it for /
norp_ok() { local s='p = ARGV[0]; (File.realpath(p).b rescue nil); print 1'
  [ -z "$(PATH=$1:$PATH ruby -e "$s" -- "$2" 2>/dev/null)" ] && [ "$(PATH=$1:$PATH ruby -e "$s" -- /)" = 1 ]; }
norp_ok $T/norp "$T/tmux/" && lt_norp=1 || lt_norp=0
lt "PATH=$T/notmux:$T/norp:$PATH" TMUX_TMPDIR=$T/tmux $S -c $T/lt.yaml up --no-view
[ $lt_norp = 1 ] && refused_default && echo "$out" | grep -qF "could not be resolved" && echo "$out" | grep -qF "$T/tmux/tmux-$(id -u)/default" \
  && ok "up refuses when the tmux socket path cannot be resolved, naming the path, before any tmux call" || { bad "up with a socket path real_path cannot resolve (stand-in=$lt_norp rc=$rc, calls=$calls)"; echo "$out"; }
norp_ok $T/norpd /tmp/tmux-x && lt_norp=1 || lt_norp=0
lt "PATH=$T/notmux:$T/norpd:$PATH" TMUX_TMPDIR=$T/tmux $S -c $T/lt.yaml up --no-view
[ $lt_norp = 1 ] && refused_default && echo "$out" | grep -qF "could not be resolved" && echo "$out" | grep -qF "/tmp/tmux-$(id -u)/default" \
  && ok "up refuses when the default tmux socket path cannot be resolved, naming the path, before any tmux call" || { bad "up with a default socket path real_path cannot resolve (stand-in=$lt_norp rc=$rc, calls=$calls)"; echo "$out"; }
lt TMUX_TMPDIR=$T/tmux $S -c $T/lt.yaml up --no-view
[ "$calls" -gt 0 ] && ! echo "$out" | grep -qF "default tmux server" && ok "up goes ahead on a private TMUX_TMPDIR" || { bad "up on a private server was refused (rc=$rc, calls=$calls)"; echo "$out"; }
lt CDPATH=/ TMUX_TMPDIR=tmp sh -c 'cd / && exec "$@"' sh $S -c $T/lt.yaml up --no-view
refused_default && ok "up refuses a relative TMUX_TMPDIR that resolves to /tmp, with CDPATH set" || { bad "up with CDPATH and a relative TMUX_TMPDIR (rc=$rc, calls=$calls)"; echo "$out"; }
lt $S -c $T/lt.yaml up --no-view --real-team
[ "$calls" -gt 0 ] && ! echo "$out" | grep -qF "default tmux server" && ok "up --real-team goes ahead on the default server" || { bad "up --real-team (rc=$rc, calls=$calls)"; echo "$out"; }
# a team file in teams/ next to fabrikito: an install under $T (links to lib, roles and plugin), so nothing is written in the checkout
# fabrikito is copied, not linked: a link to the file is the real install (#263), so a linked file would make $SRC the install.
# Its state folder is its own ($T/ltinst, set on each call): ltstate's record names lt.yaml, and up refuses a
# TEAM_STATE_DIR whose record names another team file (#694).
mkdir -p $T/inst/teams; cp $SRC/fabrikito $T/inst/fabrikito; for p in lib roles plugin; do ln -s $SRC/$p $T/inst/$p; done; cp $T/lt.yaml $T/inst/teams/lt.yaml
lt TEAM_STATE_DIR=$T/ltinst $T/inst/fabrikito -c $T/inst/teams/lt.yaml up --no-view
[ "$calls" -gt 0 ] && ! echo "$out" | grep -qF "default tmux server" && ok "up goes ahead on the default server for a team file in teams/" || { bad "up for a team file in teams/ (rc=$rc, calls=$calls)"; echo "$out"; }
# Two TMUX_TMPDIR layouts tmux reads otherwise than a plain folder (#605). tmux expands TMUX_TMPDIR after it
# splits its list of socket folders on colons, so a value with a colon is one folder to it: used when it is
# there, /tmp when not. And it takes a value that is there but is no folder, then fails every call that names
# no socket ("couldn't create directory <it>/tmux-<uid>"). The launcher follows the first and refuses the
# second, naming it; before #605 it took /tmp for both, so a team in teams/ went to the default server.
lt_tr=$(cd -P -- $T && pwd -P); lt_uid=$(id -u)
mkdir -p "$T/co:lon"
lt "TMUX_TMPDIR=$T/co:lon" $S -c $T/lt.yaml up --no-view
[ "$calls" -gt 0 ] && grep -qF -- "-S $lt_tr/co:lon/tmux-$lt_uid/default " $T/notmux.log && ! echo "$out" | grep -qF "default tmux server" \
  && ok "up follows tmux for a TMUX_TMPDIR folder whose name holds a colon: its socket is in that folder, not under /tmp" || { bad "up with a TMUX_TMPDIR folder whose name holds a colon (rc=$rc, calls=$calls)"; echo "$out"; cat $T/notmux.log; }
lt "TMUX_TMPDIR=$T/co:lon" $S -c $T/lt.yaml check
echo "$out" | grep -qF "socket $lt_tr/co:lon/tmux-$lt_uid/default (sessions.tmux_server: default)" \
  && ok "check shows the socket in a TMUX_TMPDIR folder whose name holds a colon" || { bad "check with a TMUX_TMPDIR folder whose name holds a colon (rc=$rc)"; echo "$out" | grep -F "tmux      :"; }
lt "TMUX_TMPDIR=$T/no:such" $S -c $T/lt.yaml up --no-view
refused_default && ok "up refuses a TMUX_TMPDIR with a colon that names no folder (tmux then uses /tmp)" || { bad "up with a TMUX_TMPDIR with a colon that names no folder (rc=$rc, calls=$calls)"; echo "$out"; }
printf 'x\n' > $T/tmpdir-file
lt_file_refused() { [ $rc -ne 0 ] && echo "$out" | grep -qF "TMUX_TMPDIR ($T/tmpdir-file) is not a folder" && echo "$out" | grep -qF "couldn't create directory $T/tmpdir-file/tmux-$lt_uid"; }
lt TMUX_TMPDIR=$T/tmpdir-file TEAM_STATE_DIR=$T/ltinst $T/inst/fabrikito -c $T/inst/teams/lt.yaml up --no-view
lt_file_refused && [ "$calls" = 0 ] && ok "up refuses a TMUX_TMPDIR that is a file, naming it, before any tmux call, for a team file in teams/ (tmux fails every call then)" || { bad "up with a TMUX_TMPDIR that is a file (rc=$rc, calls=$calls)"; echo "$out"; }
lt TMUX_TMPDIR=$T/tmpdir-file TEAM_STATE_DIR=$T/ltinst $T/inst/fabrikito -c $T/inst/teams/lt.yaml check
lt_file_refused && ok "check refuses a TMUX_TMPDIR that is a file, naming it" || { bad "check with a TMUX_TMPDIR that is a file (rc=$rc)"; echo "$out" | tail -3; }
lt TMUX_TMPDIR=$T/tmpdir-file TEAM_STATE_DIR=$T/ltinst $T/inst/fabrikito -c $T/inst/teams/lt.yaml status
lt_file_refused && [ "$calls" = 0 ] && ok "status refuses a TMUX_TMPDIR that is a file, before any tmux call, instead of saying no server runs" || { bad "status with a TMUX_TMPDIR that is a file (rc=$rc, calls=$calls)"; echo "$out"; }
# The file spelt with a trailing slash, or /.. after it (tl on #626). tmux takes what realpath(3) gives:
# macOS's resolves both (the file, and the folder it is in) where stat fails, glibc's fails on both as stat
# does, so tmux on Linux takes /tmp. The launcher follows each platform: on macOS it refuses the first and
# uses the folder for the second; on Linux both go to /tmp.
lt "TMUX_TMPDIR=$T/tmpdir-file/" TEAM_STATE_DIR=$T/ltinst $T/inst/fabrikito -c $T/inst/teams/lt.yaml up --no-view
if [ "$FAB_OS" = macos ]; then
  [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "TMUX_TMPDIR ($T/tmpdir-file/) is not a folder" && echo "$out" | grep -qF "couldn't create directory $lt_tr/tmpdir-file/tmux-$lt_uid" \
    && ok "up refuses a TMUX_TMPDIR that is a file spelt with a trailing slash, as macOS's realpath resolves it to the file" || { bad "up with a TMUX_TMPDIR of a file and a trailing slash (rc=$rc, calls=$calls)"; echo "$out"; }
else
  [ "$calls" -gt 0 ] && grep -qF -- "-S /tmp/tmux-$lt_uid/default " $T/notmux.log && ok "up takes /tmp for a TMUX_TMPDIR that is a file spelt with a trailing slash, as glibc's realpath fails on it" || { bad "up with a TMUX_TMPDIR of a file and a trailing slash (rc=$rc, calls=$calls)"; echo "$out"; head -2 $T/notmux.log; }
fi
lt "TMUX_TMPDIR=$T/tmpdir-file/.." TEAM_STATE_DIR=$T/ltinst $T/inst/fabrikito -c $T/inst/teams/lt.yaml up --no-view
if [ "$FAB_OS" = macos ]; then lt_want=$lt_tr/tmux-$lt_uid/default; else lt_want=/tmp/tmux-$lt_uid/default; fi
[ "$calls" -gt 0 ] && grep -qF -- "-S $lt_want " $T/notmux.log && ! echo "$out" | grep -qF "is not a folder" \
  && ok "up takes the socket folder tmux takes for a TMUX_TMPDIR of a file with /.. after it (macOS: the file's folder; Linux: /tmp)" || { bad "up with a TMUX_TMPDIR of a file and /.. (rc=$rc, calls=$calls, want $lt_want)"; echo "$out"; head -2 $T/notmux.log; }
lt TMUX_TMPDIR=$T/tmpdir-file TMUX=$T/tmux/tmux-$lt_uid/default,1,0 TEAM_STATE_DIR=$T/ltinst $T/inst/fabrikito -c $T/inst/teams/lt.yaml up --no-view
[ "$calls" -gt 0 ] && ! echo "$out" | grep -qF "is not a folder" && ok "up goes ahead with a TMUX_TMPDIR that is a file when TMUX names the socket (tmux then reads no TMUX_TMPDIR)" || { bad "up with a file TMUX_TMPDIR and TMUX set (rc=$rc, calls=$calls)"; echo "$out"; }
# The same rule for down (with and without --yes), say, attach and view (#105). A team of two
# stand-in seats (fw-fa, fw-fb) runs on the e2e's private server. A copy of its team file outside
# teams/ is then used with TMUX and TMUX_TMPDIR unset, so the launcher takes the default server, and
# a stand-in tmux first on PATH logs each call and passes it to the private server: a command that
# is not refused reaches those seats, and never the user's real default server. Each must be refused
# before any tmux call, and the seats must be as they were: the same sessions, started at the same
# time with the same pane process, and no key typed into either. down --yes comes last, so a red run
# kills them last.
PRIV=$T/tmux/tmux-$(id -u)/default
printf 'team: fw\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: fw, claude: { wrapper: %s/bin/wrap } }\nroles:\n  fa: { title: FA, workdir: { type: project, path: %s/proj }, prompt_text: "fa" }\n  fb: { title: FB, workdir: { type: project, path: %s/proj }, prompt_text: "fb" }\n' $T $VOL $ROOT $T $T $T > $T/fw.yaml
TEAM_STATE_DIR=$T/fwstate TEAM_VIEW=0 $S -c $T/fw.yaml up --no-view >/dev/null 2>&1
# The launcher names the default socket with -S on each call (#319); the stand-in puts the private one in its place.
mkdir -p $T/fwdtmux; printf '#!/bin/sh\necho "$*" >> %s/fwd.log\n[ "$1" = -S ] && shift 2\nexec %s -S %s "$@"\n' $T "$(command -v tmux)" $PRIV > $T/fwdtmux/tmux; chmod +x $T/fwdtmux/tmux
# The copy names its seats differently, so a titles call that is not refused would relabel them.
cp $T/fw.yaml $T/copy.yaml && sed_inplace 's/title: FA,/title: COPY-A,/; s/title: FB,/title: COPY-B,/' $T/copy.yaml
seats() { tmux -S $PRIV list-sessions -F '#{session_name} #{session_created} #{pane_pid}' 2>/dev/null | grep '^fw-' | sort; }
keys() { cat $T/keys-fa.log $T/keys-fb.log 2>/dev/null | cksum; }
ttl() { for s in fw-fa fw-fb; do tmux -S $PRIV show-options -v -t "=$s:" set-titles-string 2>/dev/null; done; }
# fw <command...>: runs it on the stand-in default server; sets out, rc and calls (tmux calls made)
fw() { : > $T/fwd.log; out=$(env -u TMUX -u TMUX_TMPDIR "PATH=$T/fwdtmux:$PATH" TEAM_STATE_DIR=$T/fwstate TEAM_ROLE=fa "$@" 2>&1 </dev/null); rc=$?; calls=$(wc -l < $T/fwd.log | tr -d ' '); }
before=$(seats); kb=$(keys); tb=$(ttl)
echo "$before" | grep -q '^fw-fa ' && echo "$before" | grep -q '^fw-fb ' || bad "test setup: fw-fa and fw-fb did not start on the e2e's tmux server"
echo "$tb" | grep -qxF "fa | FA | fw-fa" || bad "test setup: fw-fa's title is not set ($tb)"
for c in "down" "down fb" "say fb hello-from-a-copy" "say all hello-from-a-copy" "attach fa" "attach" "view" "view --print" "titles" "down --yes fb" "down --yes"; do
  fw $S -c $T/copy.yaml $c
  refused_default && echo "$out" | grep -qF "$T/copy.yaml" && [ "$(seats)" = "$before" ] && [ "$(keys)" = "$kb" ] && [ "$(ttl)" = "$tb" ] \
    && ok "$c, with a copy of the team file on the default server: refused before any tmux call, every seat as it was (titles too)" || { bad "$c with a copy on the default server (rc=$rc, tmux calls=$calls)"; echo "$out" | head -3; }
done
# The owner's real team file (in teams/) works on the default server as before, and --real-team
# lets a team that is meant to run there through. None of these kills a seat or opens iTerm.
cp $T/fw.yaml $T/inst/teams/fw.yaml
fw $T/inst/fabrikito -c $T/inst/teams/fw.yaml down
[ "$calls" -gt 0 ] && echo "$out" | grep -qF "would kill fa (fw-fa)" && [ "$(seats)" = "$before" ] && ok "down for a team file in teams/ goes ahead on the default server (would kill, nothing killed)" || { bad "down for a team file in teams/ (rc=$rc, calls=$calls)"; echo "$out"; }
fw $T/inst/fabrikito -c $T/inst/teams/fw.yaml attach fa
[ "$calls" -gt 0 ] && ! echo "$out" | grep -qF "default tmux server" && ok "attach for a team file in teams/ goes ahead on the default server" || { bad "attach for a team file in teams/ (rc=$rc, calls=$calls)"; echo "$out"; }
fw $S -c $T/copy.yaml down --real-team
[ "$calls" -gt 0 ] && echo "$out" | grep -qF "would kill fa (fw-fa)" && [ "$(seats)" = "$before" ] && ok "down --real-team goes ahead on the default server" || { bad "down --real-team (rc=$rc, calls=$calls)"; echo "$out"; }
fw $S -c $T/copy.yaml attach --real-team fa
[ "$calls" -gt 0 ] && ! echo "$out" | grep -qF "default tmux server" && ok "attach --real-team goes ahead on the default server" || { bad "attach --real-team (rc=$rc, calls=$calls)"; echo "$out"; }
fw $S -c $T/copy.yaml view --print --real-team
[ $rc = 0 ] && echo "$out" | grep -qF "fw-fa" && ok "view --print --real-team goes ahead on the default server" || { bad "view --print --real-team (rc=$rc)"; echo "$out" | head -3; }
fw $S -c $T/copy.yaml say --real-team fb hello-from-the-default-socket
! echo "$out" | grep -qF "default tmux server" && [ "$calls" -gt 0 ] && ok "say --real-team goes ahead on the default server" || { bad "say --real-team (rc=$rc, calls=$calls)"; echo "$out"; }
fw $T/inst/fabrikito -c $T/inst/teams/fw.yaml titles
[ $rc = 0 ] && echo "$out" | grep -qF "set the terminal title of 2 running seat(s)" && [ "$(ttl)" = "$tb" ] && ok "titles for a team file in teams/ goes ahead on the default server" || { bad "titles for a team file in teams/ (rc=$rc, calls=$calls)"; echo "$out"; }
fw $S -c $T/copy.yaml titles --real-team
[ $rc = 0 ] && ttl | grep -qxF "fa | COPY-A | fw-fa" && ok "titles --real-team goes ahead on the default server (the copy's titles are set)" || { bad "titles --real-team (rc=$rc, calls=$calls)"; echo "$out"; ttl; }
TEAM_STATE_DIR=$T/fwstate $S -c $T/fw.yaml down --yes >/dev/null 2>&1
echo "--- every tmux call of a command names one socket, with -S (#319)"
# A team of two stand-in seats (sk-sa, sk-sb), run through a recording stand-in tmux first on PATH: one line
# per call, its arguments separated by tabs. It passes a call on (to the guard, and so to the run's own
# server) only when SK_PASS is set; without it, it records and fails, so a command that works out the
# default server reaches no real one. Each command's calls must all begin with -S and one socket: the one
# the refusal check compares (the socket path, every link resolved), whether TMUX is set or not and
# whatever TMUX_TMPDIR holds. tmux -V reaches no server and is left as it is.
SKSOCK=$(cd "$T/tmux/tmux-$(id -u)" && pwd -P)/default
SKDEF=$(cd /tmp && pwd -P)/tmux-$(id -u)/default
mkdir -p $T/sktmux $T/inst/teams
skg=$(command -v tmux)
cat > $T/sktmux/tmux <<SKEOF
#!/bin/sh
{ for a in "\$@"; do printf '%s\t' "\$a"; done; printf '\n'; } >> "\$SK_LOG"
[ -n "\${SK_PASS:-}" ] || exit 1
exec "$skg" "\$@"
SKEOF
chmod +x $T/sktmux/tmux; : > $T/sk-all.log
printf 'team: sk\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: sk, claude: { wrapper: %s/bin/wrap } }\nroles:\n  sa: { title: SA, workdir: { type: project, path: %s/proj }, prompt_text: "sa" }\n  sb: { title: SB, workdir: { type: project, path: %s/proj }, prompt_text: "sb" }\n' $T $VOL $ROOT $T $T $T > $T/sk.yaml
cp $T/sk.yaml $T/inst/teams/sk.yaml
# skr <env assignments...> <command...>: runs it through the recording stand-in; sets out, rc and calls
skr() { : > $T/sk.log; out=$(env -u TMUX -u TMUX_TMPDIR -u SK_PASS SK_LOG=$T/sk.log "PATH=$T/sktmux:$PATH" TEAM_STATE_DIR=$T/skstate TEAM_ROLE=sa "$@" 2>&1 </dev/null); rc=$?; calls=$(grep -c . $T/sk.log); cat $T/sk.log >> $T/sk-all.log; }
# sk_one <socket>: every recorded call but tmux -V begins with -S <socket>, and there was at least one
sk_one() { [ "$calls" -gt 0 ] && awk -F'\t' -v s="$1" '$1 == "-V" { next } !($1 == "-S" && $2 == s) { n++ } END { exit n > 0 }' $T/sk.log; }
# sk_cmd <command> <socket>: sk_one, but view --print runs no tmux: it prints the command each pane of the
# view will run, and each of those (one per seat) must name the same socket with -S.
sk_cmd() {
  case $1 in
    "view --print") [ "$calls" = 0 ] && [ "$(echo "$out" | grep -o -F "tmux -S '$2' attach -t '=sk-s" | wc -l | tr -d ' ')" = 2 ] ;;
    *) sk_one "$2" ;;
  esac
}
sk_show() { echo "rc=$rc calls=$calls, want -S $1:"; sed 's/\t/ /g' $T/sk.log | head -5; echo "$out" | head -3; }
skr SK_PASS=1 TMUX_TMPDIR=$T/tmux $S -c $T/sk.yaml up --no-view
sk_one "$SKSOCK" && tmux has-session -t '=sk-sa' 2>/dev/null && tmux has-session -t '=sk-sb' 2>/dev/null \
  && ok "up with TMUX unset: every tmux call names the socket the refusal check compared, with -S, and the seats start" || { bad "up's tmux calls with TMUX unset"; sk_show "$SKSOCK"; }
for c in "status" "titles" "view --print" "say sb hello-319" "flush sb" "attach sa" "down sb"; do
  skr SK_PASS=1 TMUX_TMPDIR=$T/tmux $S -c $T/sk.yaml $c
  sk_cmd "$c" "$SKSOCK" && ok "$c with TMUX unset and a private TMUX_TMPDIR: every tmux call names that socket, with -S" || { bad "$c's tmux calls with TMUX unset"; sk_show "$SKSOCK"; }
done
sksrv=$(tmux display-message -p -t '=sk-sa:' '#{pid}' 2>/dev/null)
for d in "" "$T/no-such-dir"; do
  for c in "status" "titles" "view --print" "say sb hello-319" "attach sa" "down sb"; do
    skr SK_PASS=1 "TMUX=$SKSOCK,$sksrv,0" "TMUX_TMPDIR=$d" $S -c $T/sk.yaml $c
    sk_cmd "$c" "$SKSOCK" && ok "$c with TMUX set and TMUX_TMPDIR '${d:+missing}${d:-empty}': every tmux call names TMUX's socket, with -S" || { bad "$c's tmux calls with TMUX set, TMUX_TMPDIR '$d'"; sk_show "$SKSOCK"; }
  done
done
# The default server, through a copy of the team file in teams/ (which the refusal lets through). The
# stand-in records and fails each call: none reaches a real server.
for d in "" "$T/no-such-dir"; do
  for c in "status" "titles" "view --print" "say sb hello-319" "attach sa" "down"; do
    skr "TMUX_TMPDIR=$d" $T/inst/fabrikito -c $T/inst/teams/sk.yaml $c
    sk_cmd "$c" "$SKDEF" && ok "$c on the default server, TMUX unset and TMUX_TMPDIR '${d:+missing}${d:-empty}': every tmux call names the default socket, with -S" || { bad "$c's tmux calls on the default server, TMUX_TMPDIR '$d'"; sk_show "$SKDEF"; }
  done
done
# The SendMessage log hook names its socket too: a uds: address of sk-sb's pane process resolves to sb.
skpid=$(tmux display-message -p -t '=sk-sb:' '#{pane_pid}' 2>/dev/null)
skpay='{"hook_event_name":"PostToolUse","tool_name":"SendMessage","tool_input":{"to":"uds:/x/'$skpid'.sock","message":"hello-319"},"tool_response":{"success":true}}'
for e in "TMUX_TMPDIR=$T/tmux" "TMUX=$SKSOCK,$sksrv,0 TMUX_TMPDIR=$T/no-such-dir"; do
  : > $T/sk.log; : > $T/sk-msg.log
  printf '%s' "$skpay" | env -u TMUX -u TMUX_TMPDIR SK_LOG=$T/sk.log SK_PASS=1 "PATH=$T/sktmux:$PATH" $e $SRC/lib/log_message.sh $T/sk-msg.log sa sk-sa=sa sk-sb=sb
  rc=$?; calls=$(grep -c . $T/sk.log); out=$(cat $T/sk-msg.log)
  sk_one "$SKSOCK" && [ "$(cut -f3 $T/sk-msg.log)" = sb ] \
    && ok "log_message.sh with $(echo "$e" | sed 's/=[^ ]*//g') set: its tmux call names the socket, with -S, and the uds: address resolves to sb" || { bad "log_message.sh's tmux call ($e)"; sk_show "$SKSOCK"; }
done
skr SK_PASS=1 TMUX_TMPDIR=$T/tmux $S -c $T/sk.yaml down --yes
sk_one "$SKSOCK" && ! tmux has-session -t '=sk-sa' 2>/dev/null && ! tmux has-session -t '=sk-sb' 2>/dev/null \
  && ok "down --yes: every tmux call names the socket, with -S, and the seats are gone" || { bad "down --yes's tmux calls"; sk_show "$SKSOCK"; }
# tmux's own folder. Without -S tmux makes tmux-<uid> (0700) under TMUX_TMPDIR before every call, and
# refuses it unless it is a folder, not a link, owned by the user, with no permission for others. With -S
# it does neither, so the launcher does it (#319): the first server starts in a fresh TMUX_TMPDIR, and a
# folder tmux would refuse is refused with tmux's message, with no server started in it.
mkdir -p $T/skf $T/sku/tmux-$(id -u) $T/skl $T/skl-to && chmod 705 $T/sku/tmux-$(id -u) && chmod 700 $T/skl-to
ln -s $T/skl-to $T/skl/tmux-$(id -u)
skfs=$(cd $T/skf && pwd -P)/tmux-$(id -u)/default
skr SK_PASS=1 TMUX_TMPDIR=$T/skf $S -c $T/sk.yaml up --no-view
sk_one "$skfs" && [ "$(fs_mode $T/skf/tmux-$(id -u))" = 700 ] && tmux -S "$skfs" has-session -t '=sk-sa' 2>/dev/null \
  && ok "up with a fresh TMUX_TMPDIR: the launcher makes tmux's folder (0700) as tmux would, and the seats start on its socket" || { bad "up with a fresh TMUX_TMPDIR"; sk_show "$skfs"; ls -ld $T/skf/tmux-$(id -u) 2>&1; }
skr SK_PASS=1 TMUX_TMPDIR=$T/skf $S -c $T/sk.yaml down --yes
! tmux -S "$skfs" has-session 2>/dev/null || bad "test cleanup: the seats on the fresh TMUX_TMPDIR's server are still running"
# The folder check reads the folder's mode with the platform's own stat, so a GNU stat first on PATH (as
# Homebrew's coreutils with gnubin puts it on macOS) does not make it refuse a folder that is fine (tl on
# #513). The stand-in fails the BSD form, as GNU stat does; on Linux it passes the platform's form through.
# The seats start with the usual PATH: up itself also reads the claude copy with the stat on PATH (fs_links,
# fs_size), as before #319, and that is not this check. status and down then run with the stand-in first:
# before the fix the folder check refused their every tmux call, so status made none and down left the seats.
skst=$(command -v stat); mkdir -p $T/gnustat $T/skg
printf '#!/bin/sh\ncase "$1" in -f) exit 1 ;; esac\nexec %s "$@"\n' "$skst" > $T/gnustat/stat; chmod +x $T/gnustat/stat
skgs=$(cd $T/skg && pwd -P)/tmux-$(id -u)/default
skr SK_PASS=1 TMUX_TMPDIR=$T/skg $S -c $T/sk.yaml up --no-view
sk_one "$skgs" && tmux -S "$skgs" has-session -t '=sk-sa' 2>/dev/null || { bad "test setup: up on a fresh TMUX_TMPDIR for the GNU-like stat cases"; sk_show "$skgs"; }
skr SK_PASS=1 TMUX_TMPDIR=$T/skg "PATH=$T/gnustat:$T/sktmux:$PATH" $S -c $T/sk.yaml status
sk_one "$skgs" && ! echo "$out" | grep -q 'unsafe permissions' \
  && ok "status with a GNU-like stat first on PATH: the folder check passes and its tmux calls name the socket" || { bad "status with a GNU-like stat first on PATH"; sk_show "$skgs"; }
skr SK_PASS=1 TMUX_TMPDIR=$T/skg "PATH=$T/gnustat:$T/sktmux:$PATH" $S -c $T/sk.yaml down --yes
sk_one "$skgs" && ! echo "$out" | grep -q 'unsafe permissions' && ! tmux -S "$skgs" has-session 2>/dev/null \
  && ok "down --yes with a GNU-like stat first on PATH: the folder check passes and the seats are gone" || { bad "down --yes with a GNU-like stat first on PATH"; sk_show "$skgs"; }
tmux -S "$skgs" has-session 2>/dev/null && skr SK_PASS=1 TMUX_TMPDIR=$T/skg $S -c $T/sk.yaml down --yes
! tmux -S "$skgs" has-session 2>/dev/null || bad "test cleanup: the seats on the GNU-like stat cases' server are still running"
for w in "sku:has unsafe permissions" "skl:is not a directory"; do
  skr SK_PASS=1 TMUX_TMPDIR=$T/${w%%:*} $S -c $T/sk.yaml up --no-view
  [ $rc != 0 ] && echo "$out" | grep -q "tmux-$(id -u) ${w#*:}" && [ ! -e $T/${w%%:*}/tmux-$(id -u)/default ] && [ ! -e $T/skl-to/default ] \
    && ok "up with tmux's folder refused (${w#*:}): it fails with tmux's message and starts no server there" || { bad "up with tmux's folder that tmux refuses (${w%%:*})"; sk_show "-"; }
  # Seats a failing case started there are stopped. The tmux guard passes a call on with -S, so under it
  # tmux's own check of the folder does not run, and the launcher's is the only one.
  skr SK_PASS=1 TMUX_TMPDIR=$T/${w%%:*} $S -c $T/sk.yaml down --yes
done
# The launcher never runs kill-server (#305, design A): no call above did, and none is in its source, in any
# spelling tmux takes for it (kill-ser to kill-server; kill-se is ambiguous). lib/team_config.rb writes deny
# rules that name it, which run nothing, and is left out.
! awk -F'\t' '{ for (i = 1; i <= NF; i++) if ($i ~ /^kill-ser/) n++ } END { exit n == 0 }' $T/sk-all.log \
  && ! grep -n -E 'kill-ser' $SRC/fabrikito $SRC/lib/*.sh \
  && ok "the launcher runs no tmux kill-server and names none in its source" || { bad "kill-server in the launcher"; grep -n -E 'kill-ser' $SRC/fabrikito $SRC/lib/*.sh; grep 'kill-ser' $T/sk-all.log; }
# No tmux call in fabrikito or lib/*.sh but through the one function that adds -S: a tmux word, as a command
# (at the start, after ; & | ( { ! $( or a backtick, after then do else if elif while until exec command time,
# or after env and its options and assignments), followed by an option or a command, outside comments, is one
# only in that function (command tmux -S "$TMUX_SOCK") or as tmux -V alone on its line. The hook's ruby runs
# tmux with "-S" next.
# sk_bare <file...>: prints each such call that is not one of those.
sk_bare() { awk '{ l = $0; sub(/^[[:space:]]*#.*/, "", l); sub(/[[:space:]]#[^"'"'"'`]*$/, "", l)
  k = l; gsub(/command tmux -S "\$TMUX_SOCK"/, "", k); gsub(/tmux -V[^-[:alnum:]]/, "", k); gsub(/tmux -V$/, "", k) }
  k ~ /(^|[;&|({!`][[:space:]]*|(then|do|else|if|elif|while|until|exec|command|time)[[:space:]]+|env([[:space:]]+[^[:space:];&|]+)*[[:space:]]+|^[[:space:]]*)tmux[[:space:]]+(-|[a-z]+-[a-z]+|attach)/ \
    { print FILENAME ":" FNR ": " $0 }' "$@"; }
skbare=$(sk_bare $SRC/fabrikito $SRC/lib/*.sh)
skrb=$(grep -n -E '"tmux",' $SRC/lib/*.sh $SRC/lib/*.rb | grep -v -E '"tmux", "-S",')
[ -z "$skbare" ] && [ -z "$skrb" ] && ok "every tmux call in fabrikito and lib/ goes through the function that names the socket" || { bad "tmux calls that do not name the socket"; printf '%s\n%s\n' "$skbare" "$skrb" | head -20; }
# The scan itself, on planted lines (tl on #513): each bare form is found, and the one function's call,
# tmux -V and words that are not a call are not.
cat > $T/skbare.sh <<'SKBEOF'
if tmux has-session -t x; then :; fi
while tmux has-session -t x; do :; done
exec tmux attach -t x
env -u TMUX tmux kill-session -t x
FOO=1 env tmux list-sessions
v=`tmux display-message -p x`
command tmux send-keys -t x y
x=$(tmux show-options -g); tmux -V
tmux_call() { command tmux -S "$TMUX_SOCK" "$@"; }
v=$(tmux -V)
echo "run tmux attach yourself"
# tmux has-session in a comment
SKBEOF
skbl=$(sk_bare $T/skbare.sh | sed 's/^[^:]*:\([0-9]*\):.*/\1/' | tr '\n' ' ')
[ "$skbl" = "1 2 3 4 5 6 7 8 " ] && ok "the bare tmux call scan finds if, while, exec, env, backtick, command and a call beside tmux -V, and passes the function's own call, tmux -V and text" || bad "the bare tmux call scan on planted lines (found lines: $skbl, want 1-8)"
# -S wins over TMUX in every tmux command the launcher used above (the design left it unverified): two
# servers of the run's own, A with session swa and B with swb; each command runs with -S A while TMUX
# names B, and must act on A. attach cannot complete here (no terminal), so its message must not be the one
# a server without swa gives (checked against B). switch-client needs a client: one attaches to A's swa
# from a pane of B (session swc), and switch-client must move it to swa2. B has no client, so a call that
# reached B would fail with "no current client", whatever its target.
# The send-keys probe (#658) types a command that writes a file of the run, and reads that file: the file
# holds the word only when the shell of swa's pane ran the command. It does not look at the pane. A look for
# the typed word on a line of the pane passed on the typed line alone, with a command that never ran, and
# failed where the shell's prompt (the user, the host, the name of the folder the run started from) was long
# enough to wrap the typed line inside the word. C-u comes first, to clear what the paste-buffer probe, which
# runs before this one, left on the prompt: with that x in front, the shell ran no echo. The other probes read
# nothing from the pane: paste-buffer and capture-pane give only their exit status, with a target (and, for
# paste-buffer, a buffer) that is on A alone.
SWA=$T/tmux/sw-a/s SWB=$T/tmux/sw-b/s SWKEYS=$T/sw-keys.out
mkdir -p $T/tmux/sw-a $T/tmux/sw-b && chmod 700 $T/tmux/sw-a $T/tmux/sw-b
tmux -S $SWA new-session -d -s swa -x 120 -y 30; tmux -S $SWA new-session -d -s swa2 -x 80 -y 20
tmux -S $SWB new-session -d -s swb -x 120 -y 30
SWBT=$SWB,$(tmux -S $SWB display-message -p -t '=swb:' '#{pid}'),0
tmux -S $SWB new-session -d -s swc -x 80 -y 20 "env -u TMUX tmux -S '$SWA' attach -t '=swa'"
i=0; while [ "$(tmux -S $SWA list-clients -F '#{client_session}' 2>/dev/null)" != swa ] && [ $i -lt 50 ]; do sleep 0.1; i=$((i+1)); done
swt() { env TMUX="$SWBT" tmux -S "$SWA" "$@"; }
swnot() { o=$(env TMUX="$SWBT" tmux -S "$SWB" "$@" 2>&1 </dev/null); echo "$o" | grep -q "can't find"; }
sw_panes() { tmux -S "$1" list-panes -t "=$2:" 2>/dev/null | wc -l | tr -d ' '; } # sw_panes <socket> <session>: its count of panes
sw_probe() {
  case $1 in
    has-session) swt has-session -t '=swa' ;;
    show-environment) swt show-environment -t '=swa' >/dev/null ;;
    # up's set-environment -g -u FABRIKITO_SEAT (#423): the set and the removal both land on the -S server only.
    set-environment) tmux -S $SWB set-environment -g SW319 b && swt set-environment -g SW319 a \
      && [ "$(tmux -S $SWA show-environment -g SW319)" = SW319=a ] && [ "$(tmux -S $SWB show-environment -g SW319)" = SW319=b ] \
      && swt set-environment -g -u SW319 && ! tmux -S $SWA show-environment -g SW319 >/dev/null 2>&1 \
      && [ "$(tmux -S $SWB show-environment -g SW319)" = SW319=b ] && tmux -S $SWB set-environment -g -u SW319 ;;
    list-sessions) l=$(swt list-sessions -F '#{session_name}') && echo "$l" | grep -qx swa && ! echo "$l" | grep -qx swb ;;
    new-session) swt new-session -d -s swn -x 80 -y 20 && tmux -S $SWA has-session -t '=swn' && ! tmux -S $SWB has-session -t '=swn' 2>/dev/null ;;
    send-keys) rm -f "$SWKEYS"; swt send-keys -t '=swa:' C-u "echo sw-319-keys > $SWKEYS" Enter || return 1
      i=0; while [ "$(cat $SWKEYS 2>/dev/null)" != sw-319-keys ] && [ $i -lt 100 ]; do sleep 0.1; i=$((i+1)); done
      [ "$(cat $SWKEYS 2>/dev/null)" = sw-319-keys ] || { echo "send-keys probe: the command typed into swa did not write its word to its file (the file: $(ls $SWKEYS 2>/dev/null | wc -l | tr -d ' ') there, $(cat $SWKEYS 2>/dev/null | wc -c | tr -d ' ') bytes). The last lines of the pane:"
        tmux -S $SWA capture-pane -p -t '=swa:' | grep . | tail -4; return 1; } ;;
    set-option) swt set-option -t '=swa:' set-titles-string sw-319 && [ "$(tmux -S $SWA show-options -v -t '=swa:' set-titles-string)" = sw-319 ] ;;
    show-options) swt show-options -w -v -t '=swa:' window-size >/dev/null ;;
    display-message) [ "$(swt display-message -p -t '=swa:' '#{session_name}')" = swa ] ;;
    resize-window) swt resize-window -t '=swa:' -x 100 -y 30 && [ "$(tmux -S $SWA display-message -p -t '=swa:' '#{window_width}')" = 100 ] ;;
    capture-pane) swt capture-pane -p -t '=swa:' >/dev/null ;;
    load-buffer) printf sw | swt load-buffer -b swl - && tmux -S $SWA show-buffer -b swl >/dev/null && ! tmux -S $SWB show-buffer -b swl >/dev/null 2>&1 ;;
    paste-buffer) printf x | tmux -S $SWA load-buffer -b swp - && swt paste-buffer -p -d -b swp -t '=swa:' ;;
    delete-buffer) printf x | tmux -S $SWA load-buffer -b swd - && printf x | tmux -S $SWB load-buffer -b swd - && swt delete-buffer -b swd \
      && ! tmux -S $SWA show-buffer -b swd >/dev/null 2>&1 && tmux -S $SWB show-buffer -b swd >/dev/null ;;
    list-panes) l=$(swt list-panes -a -F '#{session_name}') && echo "$l" | grep -qx swa && ! echo "$l" | grep -qx swb ;;
    kill-session) tmux -S $SWA new-session -d -s swk && tmux -S $SWB new-session -d -s swk && swt kill-session -t '=swk' \
      && ! tmux -S $SWA has-session -t '=swk' 2>/dev/null && tmux -S $SWB has-session -t '=swk' && tmux -S $SWB kill-session -t '=swk' ;;
    # split-window and kill-pane (#427, a seat's history): a session of the same name on both servers, so a
    # call that reached B would find its target there too, and the count of panes says which server it acted on.
    split-window) tmux -S $SWA new-session -d -s swsp -x 80 -y 20 && tmux -S $SWB new-session -d -s swsp -x 80 -y 20 && swt split-window -d -t '=swsp:' \
      && [ "$(sw_panes $SWA swsp)" = 2 ] && [ "$(sw_panes $SWB swsp)" = 1 ] && tmux -S $SWA kill-session -t '=swsp' && tmux -S $SWB kill-session -t '=swsp' ;;
    kill-pane) tmux -S $SWA new-session -d -s swkp -x 80 -y 20 && tmux -S $SWA split-window -d -t '=swkp:' \
      && tmux -S $SWB new-session -d -s swkp -x 80 -y 20 && tmux -S $SWB split-window -d -t '=swkp:' && swt kill-pane -t '=swkp:' \
      && [ "$(sw_panes $SWA swkp)" = 1 ] && [ "$(sw_panes $SWB swkp)" = 2 ] && tmux -S $SWA kill-session -t '=swkp' && tmux -S $SWB kill-session -t '=swkp' ;;
    switch-client) [ "$(tmux -S $SWA list-clients -F '#{client_session}')" = swa ] && swt switch-client -t '=swa2' </dev/null \
      && sleep 0.3 && [ "$(tmux -S $SWA list-clients -F '#{client_session}')" = swa2 ] ;;
    attach|attach-session) o=$(swt attach -t '=swa' 2>&1 </dev/null); ! echo "$o" | grep -q "can't find" && swnot attach -t '=swa' ;;
    *) return 2 ;;
  esac
}
# The command of each recorded call: the first word after tmux's own options (-S and -f take a value). And
# the command of each tmux_call in fabrikito's source, since a run does not make every one (tl on #513:
# resize-window runs only for a small window, delete-buffer only after a failed paste). A tmux_call_fresh is one
# too (#320), and a tmux_call that passes its own arguments on ("$@", in tmux_call_fresh) names no command itself.
skverbs=$(awk -F'\t' '{ i = 1; while ($i ~ /^-/) { if ($i == "-S" || $i == "-L" || $i == "-f") i += 2; else i++ } if ($i != "") print $i }' $T/sk-all.log | sort -u)
sksrcv=$(awk '{ l = $0; sub(/^[[:space:]]*#.*/, "", l)
  while (match(l, /tmux_call(_fresh)?[[:space:]]+[^;&|)]*/)) { n = split(substr(l, RSTART, RLENGTH), w, /[[:space:]]+/); l = substr(l, RSTART + RLENGTH)
    for (i = 2; i <= n; i++) { if (w[i] == "-S" || w[i] == "-L" || w[i] == "-f") { i++; continue } if (w[i] == "\"$@\"") break; if (w[i] !~ /^-/) { print w[i]; break } } } }' $SRC/fabrikito | sort -u)
skallv=$(printf '%s\n%s\n' "$skverbs" "$sksrcv" | grep . | sort -u)
swfail=
for v in $skallv; do sw_probe "$v" || swfail="$swfail $v($?)"; done
echo "tmux commands the launcher used above or names in a tmux_call: $(echo $skallv)"
echo "$sksrcv" | grep -qx resize-window && echo "$sksrcv" | grep -qx delete-buffer && echo "$sksrcv" | grep -qx send-keys && [ -z "$swfail" ] \
  && ok "-S wins over TMUX in every tmux command the launcher used above or names in a tmux_call" || bad "-S and TMUX: commands not on the -S server, or with no probe (2):$swfail (from the source: $(echo $sksrcv))"
tmux -S $SWA kill-session -t '=swn' 2>/dev/null; tmux -S $SWA kill-session -t '=swa2' 2>/dev/null; tmux -S $SWA kill-session -t '=swa' 2>/dev/null
tmux -S $SWB kill-session -t '=swc' 2>/dev/null; tmux -S $SWB kill-session -t '=swb' 2>/dev/null; sleep 0.3
! tmux -S $SWA has-session 2>/dev/null && ! tmux -S $SWB has-session 2>/dev/null || bad "test cleanup: the -S probe servers are still running"
# test/live-env.sh: new makes a private environment, run runs a command in it, down removes it.
LE=$SRC/test/live-env.sh
# le_new: live-env.sh new, with the folder it made written down in $T/live-envs, which the exit trap of test/e2e.sh
# brings down if the run stops (#345). TERM and INT are ignored from before new runs until the folder is written
# down, so a run stopped here either never made the folder or has it on the list. The subshell's ignored signals
# end with it.
le_new() { (trap '' TERM INT; d=$(env -u TMUX "$LE" new 2>&1); rc=$?; [ -d "$d" ] && printf '%s\n' "$d" >> "$T/live-envs"; printf '%s' "$d"; exit $rc); }
le=$(le_new); rc=$?
[ $rc = 0 ] && [ -d "$le/tmux" ] && [ -d "$le/state" ] && [ -f "$le/.live-env" ] && [ "$(fs_mode "$le")" = 700 ] && ok "live-env new: a private folder (0700) with tmux/ and state/" || { bad "live-env new (rc=$rc)"; echo "$le"; }
lereal=$(cd "$le" 2>/dev/null && pwd -P)
got=$(TMUX=$DEFSOCK,1,0 TMUX_TMPDIR=/tmp TEAM_STATE_DIR=/somewhere $LE run "$le" sh -c 'printf "%s|%s|%s|%s" "${TMUX-unset}" "$TMUX_TMPDIR" "$TEAM_STATE_DIR" "$TEAM_VIEW"' 2>&1)
[ "$got" = "unset|$lereal/tmux|$lereal/state|0" ] && ok "live-env run: TMUX unset, TMUX_TMPDIR and TEAM_STATE_DIR (resolved) in the environment, TEAM_VIEW=0, whatever the caller had" || bad "live-env run environment: $got"
# A seat has its real team in TEAM_CONFIG, which fabrikito uses when -c is missing: run must drop it.
# Its role gives way to the driver label live-test (#115).
got=$(TEAM_CONFIG=$T/team.yaml TEAM_ROLE=em TEAM_SCRIPT=$S $LE run "$le" sh -c 'printf "%s|%s|%s" "${TEAM_CONFIG-unset}" "${TEAM_ROLE-unset}" "${TEAM_SCRIPT-unset}"' 2>&1)
[ "$got" = "unset|live-test|unset" ] && ok "live-env run: TEAM_CONFIG and TEAM_SCRIPT of the calling seat are unset, and TEAM_ROLE is live-test" || bad "live-env run seat variables: $got"
# A calling seat's whole identity stays behind (#329): every TEAM_* and CLAUDE* name but the ones run sets and
# what claude needs to sign in (CLAUDE_CODE_OAUTH_*, CLAUDE_CONFIG_DIR, CLAUDE_CODE_USE_*), the seat's pane,
# and what Claude Code sets in its own process and its Bash tool. seat329 is such a seat's environment, with a
# marker in each name to clear (m329) and in each to keep (keep329); le_seen <file> lists the names in a
# written env that kept a clear marker, and counts the kept ones (4). Checked in the command run runs, and in a
# session on a server that a run started from that environment, which is what a throwaway team's seats inherit.
seat329="TEAM_MARK329=m329 TEAM_GITHUB=m329 TEAM_STATE_REAL=m329 CLAUDECODE=m329 CLAUDE_PID=m329 CLAUDE_MARK329=m329 CLAUDE_CODE_SESSION_ID=m329 CLAUDE_CODE_MESSAGING_TOKEN=m329 CLAUDE_CODE_TMPDIR=m329 TMUX_PANE=m329 DISABLE_AUTOUPDATER=m329 FABRIKITO_RUN_EXCLUSIVE_HELD=m329 FACTORY_RUN_EXCLUSIVE_HELD=m329 AI_AGENT=m329 COREPACK_ENABLE_AUTO_PIN=m329 GIT_EDITOR=true CLAUDE_CODE_OAUTH_TOKEN=keep329 CLAUDE_CONFIG_DIR=keep329 CLAUDE_CODE_USE_BEDROCK=keep329 LE_KEEP329=keep329"
le_seen() { printf '%s|%s' "$(grep -E '(=m329|^GIT_EDITOR=true)$' "$1" | cut -d= -f1 | sort | tr '\n' ' ')" "$(grep -cE '^(CLAUDE_CODE_OAUTH_TOKEN|CLAUDE_CONFIG_DIR|CLAUDE_CODE_USE_BEDROCK|LE_KEEP329)=keep329$' "$1")"; }
env $seat329 $LE run "$le" env > $T/le329.env 2>&1
got=$(le_seen $T/le329.env)
[ "$got" = "|4" ] && grep -qxF TEAM_ROLE=live-test $T/le329.env && grep -qxF "TEAM_STATE_DIR=$lereal/state" $T/le329.env \
  && ok "live-env run from a seat's environment: none of its TEAM_* or CLAUDE* names (a marker in each), its pane or its Claude Code process variables reach the command; the sign-in, config folder, provider and other names do, and run's own TEAM_* are set" \
  || { bad "live-env run passes the calling seat's variables on (#329): $got"; }
le329=$(le_new)
env $seat329 $LE run "$le329" tmux new-session -d -s le329 "env > $T/le329s.env" 2>/dev/null
for _ in $(seq 25); do [ -s $T/le329s.env ] && break; sleep 0.2; done
got=$(le_seen $T/le329s.env)
[ -s $T/le329s.env ] && [ "$got" = "|4" ] && grep -qxF TEAM_ROLE=live-test $T/le329s.env \
  && ok "live-env run from a seat's environment: a session on the server it starts, as a throwaway seat, inherits none of the seat's TEAM_* or CLAUDE* names either" \
  || { bad "a session on a live-env server started from a seat's environment carries the seat's variables (#329): ${got:-nothing written}"; }
$LE down "$le329" >/dev/null 2>&1 || bad "test cleanup: live-env down $le329"
# A run-exclusive inside a live environment takes the environment's own lock (#348), never the host's: a
# throwaway seat that reaches a gate there would otherwise take a ticket in the host's queue and wait behind
# the real team's runs. The host's lock here is a stand-in, held by a run that waits for a mark, and the
# caller names it under both variables (#273). No case here starts a run-exclusive with FABRIKITO_RUN_LOCK
# unset: a lib since 0.5.0 reads no old name (#911), so that run would go to the host's real default lock. lrx [cmd...]: run-exclusive through live-env run (after cmd,
# such as env -u), bounded to 10 seconds; lq is the stand-in's queue count before, at most while it ran, and
# after (0|0|0 when it never queued there), and lheld the lock the inner command was run under.
lrl=$T/le-rl/run-exclusive.lock; mkdir -m 700 $T/le-rl; lle=$lereal/lock/run-exclusive.lock
FABRIKITO_RUN_LOCK=$lrl FACTORY_RUN_LOCK=$lrl $S run-exclusive -- sh -c 'echo held > "$0"; until [ -e "$1" ]; do sleep 0.2; done' $T/le-rl.held $T/le-rl.go 2>/dev/null &
lrh=$!
for _ in $(seq 50); do [ -e $T/le-rl.held ] && break; sleep 0.2; done
lrq() { ls -A "$lrl.queue" 2>/dev/null | wc -l | tr -d ' '; }
lrx() {
  local b m=0 n p
  rm -f "$T/le-rx.ran"; b=$(lrq)
  FABRIKITO_RUN_LOCK=$lrl FACTORY_RUN_LOCK=$lrl $LE run "$le" "$@" $S run-exclusive -- sh -c 'echo "${FABRIKITO_RUN_EXCLUSIVE_HELD%:*}" > "$0"' $T/le-rx.ran 2>$T/le-rx.err &
  p=$!
  for _ in $(seq 50); do n=$(lrq); [ "$n" -le "$m" ] || m=$n; [ -s $T/le-rx.ran ] && break; sleep 0.2; done
  kill $p 2>/dev/null; wait $p 2>/dev/null
  lq="$b|$m|$(lrq)"; lheld=$(cat $T/le-rx.ran 2>/dev/null)
}
got=$(FABRIKITO_RUN_LOCK=$lrl FACTORY_RUN_LOCK=$lrl $LE run "$le" sh -c 'printf "%s|%s" "${FABRIKITO_RUN_LOCK-unset}" "${FACTORY_RUN_LOCK-unset}"' 2>&1)
[ "$got" = "$lle|$lle" ] && ok "live-env run: FABRIKITO_RUN_LOCK and the old FACTORY_RUN_LOCK name the environment's own lock, whatever the caller had" || bad "live-env run lock variables: $got"
if [ -e $T/le-rl.held ]; then
  lrx
  [ "$lq" = "0|0|0" ] && [ "$lheld" = "$lle" ] && ok "live-env run: a run-exclusive inside it runs under the environment's own lock, and never queues in the host's (its queue listed before, during and after: 0|0|0)" \
    || { bad "live-env run-exclusive and the host's lock (queue before|during|after: $lq; run under: ${lheld:-not run})"; cat $T/le-rx.err | tail -3; }
else
  bad "live-env lock cases: the stand-in host lock was not taken"
fi
touch $T/le-rl.go; wait $lrh 2>/dev/null
# up, down and migrate take their team file from -c alone wherever the shell carries a team's variables: a
# seat's shell has its real team in TEAM_CONFIG, and a live test's (TEAM_ROLE=live-test, TEAM_CONFIG
# dropped) would fall back to teams/team.yaml next to the launcher, which is the real team's usual place.
# One left-out -c on a private server would then start a second session for every seat of the real team,
# in the real worktrees, or stop the real seats. The refusal comes before any tmux call (the stand-in
# tmux of lt above fails and logs), names -c and the helper, and leaves the other commands as they were.
seatenv="TMUX_TMPDIR=$T/tmux TEAM_CONFIG=$T/lt.yaml TEAM_SCRIPT=$S"
needs_c() { [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF "pass -c" && echo "$out" | grep -qF "test/live-env.sh run" && echo "$out" | grep -qF "$1"; }
lt $seatenv TEAM_ROLE=x $S up --no-view
needs_c "$T/lt.yaml" && ok "up without -c from a seat's environment (TEAM_ROLE, TEAM_CONFIG, TEAM_SCRIPT) is refused before any tmux call, and says to pass -c or use the helper" || { bad "up without -c from a seat's environment (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
lt $seatenv TEAM_ROLE=x $S down --yes
needs_c "$T/lt.yaml" && ok "down --yes without -c from a seat's environment is refused the same way" || { bad "down --yes without -c from a seat's environment (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
lt $seatenv TEAM_ROLE=x $S migrate
needs_c "$T/lt.yaml" && ok "migrate without -c from a seat's environment is refused the same way" || { bad "migrate without -c from a seat's environment (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
# Not on TEAM_ROLE alone: a script that clears that one name still has the real team in TEAM_CONFIG.
lt $seatenv $S up --no-view
needs_c "$T/lt.yaml" && ok "up without -c is refused when the team file would come from TEAM_CONFIG, with TEAM_ROLE unset" || { bad "up without -c, TEAM_CONFIG set and TEAM_ROLE unset (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
lt $seatenv $S down --yes
needs_c "$T/lt.yaml" && ok "down --yes without -c is refused when the team file would come from TEAM_CONFIG, with TEAM_ROLE unset" || { bad "down --yes without -c, TEAM_CONFIG set and TEAM_ROLE unset (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
# With -c they go ahead (as far as the stand-in tmux lets them: down finds no session and ends well).
lt $seatenv TEAM_ROLE=x $S -c $T/lt.yaml down --yes
[ $rc -eq 0 ] && [ "$calls" -gt 0 ] && ok "down --yes with -c from a seat's environment goes ahead" || { bad "down --yes with -c from a seat's environment (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
lt $seatenv TEAM_ROLE=x $S -c $T/lt.yaml up --no-view
[ "$calls" -gt 0 ] && ! echo "$out" | grep -qF "pass -c" && ok "up with -c from a seat's environment is not refused for its team file (it reaches tmux)" || { bad "up with -c from a seat's environment (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
# The commands a seat runs all day keep the fallback: say, flush, status and check read TEAM_CONFIG.
lt $seatenv TEAM_ROLE=x $S check
[ $rc -eq 0 ] && echo "$out" | grep -qxF "team file : $T/lt.yaml" && ok "check without -c from a seat's environment still reads the team file in TEAM_CONFIG" || { bad "check without -c from a seat's environment (rc=$rc)"; echo "$out" | tail -3; }
# An install whose real team is teams/team.yaml, which is what the launcher falls back to.
mkdir -p $T/inst1/teams $T/inst1/plugin/.claude-plugin && cp $SRC/fabrikito $T/inst1/ && cp -R $SRC/lib $T/inst1/lib && cp $SRC/plugin/.claude-plugin/plugin.json $T/inst1/plugin/.claude-plugin/ && cp $T/lt.yaml $T/inst1/teams/team.yaml
# The owner's shell carries neither name: the fallback works as before.
lt TMUX_TMPDIR=$T/tmux $T/inst1/fabrikito down --yes
[ $rc -eq 0 ] && [ "$calls" -gt 0 ] && ok "down --yes without -c from a shell with no team variables still falls back to teams/team.yaml" || { bad "down --yes without -c from the owner's shell (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
# Through the helper, which drops TEAM_CONFIG and sets TEAM_ROLE=live-test: that team is not started.
: > $T/notmux.log
out=$(PATH=$T/notmux:$PATH $LE run "$le" $T/inst1/fabrikito up --no-view 2>&1); rc=$?; calls=$(wc -l < $T/notmux.log | tr -d ' ')
needs_c "$T/inst1/teams/team.yaml" && ok "up without -c through live-env run does not start the team in teams/team.yaml: refused before any tmux call" || { bad "up without -c through live-env run, with a teams/team.yaml (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
# The state folder under a role's environment. TEAM_STATE_DIR wins over the team file and travels with a
# shell (the helper sets it, up hands it to a team's seats). A team file whose own state folder (its key,
# else the default) holds a team's state is a real team's: up, down and migrate from a shell that carries
# a role refuse it while the variable names another folder, before any tmux call, naming both folders and
# the flag that says the variable is meant. A throwaway file, whose own folder holds no team's state,
# needs no flag: every live test is that case.
mkdir -p $T/sfown/settings $T/sfown/launch $T/sfown/prompts $T/sfempty
sed -e 's/^team: lt/team: sf/' -e 's/prefix: lt/prefix: sf/' $T/lt.yaml > $T/sf.yaml; echo "state: $T/sfown" >> $T/sf.yaml
sed "s#^state: $T/sfown#state: $T/sfempty#" $T/sf.yaml > $T/sf2.yaml
roleenv="TMUX_TMPDIR=$T/tmux TEAM_ROLE=live-test TEAM_STATE_DIR=$T/sfenv"
state_refused() { [ $rc -ne 0 ] && [ "$calls" = 0 ] && echo "$out" | grep -qF -- "--state-from-env" && echo "$out" | grep -qF "$T/sfown" && echo "$out" | grep -qF "$T/sfenv"; }
lt $roleenv $S -c $T/sf.yaml up --no-view
state_refused && ok "up under a role's environment refuses a team file whose own state folder holds a team's state while TEAM_STATE_DIR names another: before any tmux call, naming both folders and --state-from-env" || { bad "up with a real team's file under another TEAM_STATE_DIR (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
[ ! -e $T/sfenv ] && ok "the refused up wrote nothing to the folder TEAM_STATE_DIR names" || { bad "the refused up made $T/sfenv"; ls -A $T/sfenv | head -5; }
lt $roleenv $S -c $T/sf.yaml down --yes
state_refused && ok "down --yes under a role's environment refuses the same team file and variable" || { bad "down --yes with a real team's file under another TEAM_STATE_DIR (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
lt $roleenv $S -c $T/sf.yaml migrate
state_refused && ok "migrate under a role's environment refuses the same team file and variable" || { bad "migrate with a real team's file under another TEAM_STATE_DIR (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
# Either variable is enough, as for the -c refusal above: a script that clears TEAM_ROLE alone still carries
# the real team in TEAM_CONFIG.
lt TMUX_TMPDIR=$T/tmux TEAM_CONFIG=$T/lt.yaml TEAM_STATE_DIR=$T/sfenv $S -c $T/sf.yaml up --no-view
state_refused && ok "up with TEAM_CONFIG set and TEAM_ROLE unset refuses the same team file and variable, before any tmux call" || { bad "up with TEAM_CONFIG and no TEAM_ROLE, a real team's file under another TEAM_STATE_DIR (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
lt $roleenv $S -c $T/sf.yaml down --yes --state-from-env
[ $rc -eq 0 ] && [ "$calls" -gt 0 ] && ok "down --yes --state-from-env goes ahead with the variable's folder" || { bad "down --yes --state-from-env (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
lt $roleenv $S -c $T/sf.yaml migrate --state-from-env
[ $rc -eq 0 ] && echo "$out" | grep -qF "removed 0 worktree(s)." && ok "migrate --state-from-env goes ahead, and the flag is not taken for a role" || { bad "migrate --state-from-env (rc=$rc)"; echo "$out" | tail -3; }
lt $roleenv $S -c $T/sf.yaml up --no-view --state-from-env
[ "$calls" -gt 0 ] && ! echo "$out" | grep -qF "refusing to up" && ok "up --state-from-env is not refused for the state folder (it reaches tmux)" || { bad "up --state-from-env (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
# Not refused: a throwaway file (its own folder holds no team's state), a shell with no role, and one
# folder under two spellings (the variable gives the real path of the key's folder).
lt $roleenv $S -c $T/sf2.yaml down --yes
[ $rc -eq 0 ] && [ "$calls" -gt 0 ] && ok "down --yes under a role's environment goes ahead when the team file's own state folder holds no team's state (a throwaway team)" || { bad "down --yes for a throwaway file under TEAM_STATE_DIR (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
lt TMUX_TMPDIR=$T/tmux TEAM_STATE_DIR=$T/sfenv $S -c $T/sf.yaml down --yes
[ $rc -eq 0 ] && [ "$calls" -gt 0 ] && ok "down --yes from a shell with no role goes ahead with TEAM_STATE_DIR, as before" || { bad "down --yes with TEAM_STATE_DIR and no role (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
lt TMUX_TMPDIR=$T/tmux TEAM_ROLE=live-test TEAM_STATE_DIR=$RT/sfown $S -c $T/sf.yaml down --yes
[ $rc -eq 0 ] && [ "$calls" -gt 0 ] && ok "down --yes under a role's environment goes ahead when TEAM_STATE_DIR is the team file's own folder by its real path" || { bad "down --yes with TEAM_STATE_DIR naming the own folder by its real path (rc=$rc, tmux calls=$calls)"; echo "$out" | tail -3; }
# check says which folder wins when the variable and the key name two folders and the key's holds a team's state.
out=$(TEAM_STATE_DIR=$T/sfenv $S -c $T/sf.yaml check 2>&1); rc=$?
[ $rc -eq 0 ] && echo "$out" | grep -qF "warning: the state folder is $T/sfenv (from TEAM_STATE_DIR in the environment), but the team file's own state folder ($T/sfown, from state: in the team file) holds a team's state and is a different folder." \
  && ok "check warns when TEAM_STATE_DIR names another folder than a key whose folder holds a team's state" || { bad "check with TEAM_STATE_DIR against a key that holds a team's state (rc=$rc)"; echo "$out" | grep -E "^(warning|error)" | cut -c1-200; }
out=$(TEAM_STATE_DIR=$T/sfenv $S -c $T/sf2.yaml check 2>&1); rc=$?
[ $rc -eq 0 ] && ! echo "$out" | grep -qF "holds a team's state and is a different folder" && ok "check does not warn about a key whose folder holds no team's state" || { bad "check warned about an empty key folder (rc=$rc)"; echo "$out" | grep -E "^(warning|error)" | cut -c1-200; }
# up says which state folder it uses and where its name came from, before it writes anything: here up
# stops at its first look at the folder (a link where it would make settings/), and the line is there.
lt TMUX_TMPDIR=$T/tmux $S -c $T/lt.yaml up --no-view
echo "$out" | grep -qxF "state     : $T/ltstate (TEAM_STATE_DIR in the environment)" && ! echo "$out" | grep -qF "not from the team file" \
  && ok "up prints the state folder and where its name came from, with no further line for a team file outside teams/" || { bad "up's state line (rc=$rc)"; echo "$out" | head -3; }
# --state-from-env: stl holds a link and no record, which up refuses first otherwise (#694); this case is
# about the look at the folder that comes after.
mkdir -p $T/stl && ln -s $T/stl-nowhere $T/stl/settings
lt TMUX_TMPDIR=$T/tmux TEAM_STATE_DIR=$T/stl $S -c $T/lt.yaml up --no-view --state-from-env
[ $rc -ne 0 ] && echo "$out" | grep -qxF "state     : $T/stl (TEAM_STATE_DIR in the environment)" && echo "$out" | grep -qF "is not a real folder" && [ ! -e $T/stl/prompts ] && [ ! -e $T/stl/notes ] && [ ! -e $T/stl-nowhere ] \
  && ok "up prints the state line before it writes anything: it is there when up stops at its first look at the folder" || { bad "up's state line before the first write (rc=$rc)"; echo "$out" | head -3; ls -A $T/stl; }
# A team file in teams/ is a real team's: its state folder coming from the environment gets a line of its own.
# A folder of its own (ltinst1): ltstate's record names lt.yaml, which up refuses for this file (#694).
lt TMUX_TMPDIR=$T/tmux TEAM_STATE_DIR=$T/ltinst1 $T/inst1/fabrikito -c $T/inst1/teams/team.yaml up --no-view
echo "$out" | grep -qxF "state     : $T/ltinst1 (TEAM_STATE_DIR in the environment)" && echo "$out" | grep -F "ATTENTION" | grep -F "TEAM_STATE_DIR in the environment, not from the team file $T/inst1/teams/team.yaml" | grep -qF "unset TEAM_STATE_DIR" \
  && ok "up for a team file in teams/ says on a line of its own that the state folder comes from the environment" || { bad "up's line for a teams/ file with TEAM_STATE_DIR (rc=$rc)"; echo "$out" | head -4; }
# A relative folder must reach the command as an absolute one, or a command that changes directory sends tmux to /tmp.
got=$(cd "$(dirname "$le")" && $LE run "$(basename "$le")" sh -c 'cd / && printf "%s|%s" "$TMUX_TMPDIR" "$TEAM_STATE_DIR"' 2>&1)
[ "$got" = "$lereal/tmux|$lereal/state" ] && ok "live-env run: a relative folder is exported as its absolute, resolved path" || bad "live-env run with a relative folder: $got"
got=$($LE run "$le" tmux new-session -d -s le-probe 2>&1 && $LE run "$le" tmux display-message -p -t '=le-probe:' '#{socket_path}' 2>&1)
[ "$got" = "$(cd "$le/tmux" && pwd -P)/tmux-$(id -u)/default" ] && ok "live-env run: tmux uses the private socket" || bad "live-env socket: $got"
# A session on that server, as a throwaway team's seat started there by up is, has the environment's own
# run lock too (#348): its gate is where a run-exclusive would otherwise reach the host's lock.
rm -f "$T/le-env.out"
$LE run "$le" tmux new-session -d -s le-env "printf '%s|%s' \"\${FABRIKITO_RUN_LOCK-unset}\" \"\${FACTORY_RUN_LOCK-unset}\" > $T/le-env.out" 2>/dev/null
for _ in $(seq 25); do [ -s $T/le-env.out ] && break; sleep 0.2; done
got=$(cat $T/le-env.out 2>/dev/null)
[ "$got" = "$lle|$lle" ] && ok "live-env run: a session on the environment's tmux server has its own run lock under both names, as a seat there would" || bad "live-env session lock variables: ${got:-nothing written}"
# Whether that server still runs is asked through live-env run from here on, and not by -S from this
# shell: the tmux guard of this run (#307) knows the run's own folder, and $le is not in it. lepid is the
# server's process, for the one question that cannot be asked through a folder that is gone.
leprobe() { $LE run "$le" tmux has-session -t '=le-probe' 2>/dev/null; }
lepid=$($LE run "$le" tmux display-message -p -t '=le-probe:' '#{pid}' 2>/dev/null)
# refusals: the command must not run at all
leref() { rm -f "$T/le-ran"; out=$($LE run "$1" touch $T/le-ran 2>&1); rc=$?; [ $rc -ne 0 ] && [ ! -e $T/le-ran ] && echo "$out" | grep -qF -- "$2"; }
leref $T/le-missing "does not exist" && ok "live-env run refuses a folder that does not exist" || { bad "live-env missing folder (rc=$rc)"; echo "$out"; }
mkdir -p $T/le-plain/tmux $T/le-plain/state
leref $T/le-plain "not made by" && ok "live-env run refuses a folder that live-env new did not make" || { bad "live-env plain folder (rc=$rc)"; echo "$out"; }
le2=$(le_new 2>/dev/null); [ -d "$le2/tmux" ] || { le2=$T/le2-none; mkdir -p $le2/tmux; }   # never act on an empty path
rmdir "$le2/tmux"; ln -s /tmp "$le2/tmux"
leref "$le2" "default tmux server" && ok "live-env run refuses a folder whose tmux/ resolves to /tmp (the default socket)" || { bad "live-env tmux -> /tmp (rc=$rc)"; echo "$out"; }
out=$($LE down $T/le-plain 2>&1); rc=$?
[ $rc -ne 0 ] && [ -d $T/le-plain/tmux ] && ok "live-env down refuses a folder that live-env new did not make, and leaves it" || { bad "live-env down on a plain folder (rc=$rc)"; echo "$out"; }
out=$($LE down "$le2" 2>&1); rc=$?
[ $rc -ne 0 ] && [ -L "$le2/tmux" ] && ok "live-env down refuses a folder whose tmux/ resolves to /tmp, and leaves it" || { bad "live-env down with tmux -> /tmp (rc=$rc)"; echo "$out"; }
rm "$le2/tmux"; mkdir "$le2/tmux"; $LE down "$le2" >/dev/null 2>&1
# down must not follow a link inside the folder: tmux -S would reach whatever server it points at, and
# a link to /tmp/tmux-<uid> would stop the default one. The links here point at $le's private server only.
le3=$(le_new 2>/dev/null); [ -d "$le3/tmux" ] || { le3=$T/le3-none; mkdir -p $le3/tmux; }   # never act on an empty path
ledir="$(cd "$le/tmux" && pwd -P)/tmux-$(id -u)"
ln -s "$ledir" "$le3/tmux/tmux-$(id -u)"
out=$($LE down "$le3" 2>&1); rc=$?
[ $rc -ne 0 ] && [ -d "$le3" ] && leprobe && ok "live-env down refuses a folder whose tmux-<uid> is a link, and the server it points at keeps running" || { bad "live-env down with a linked tmux-<uid> (rc=$rc)"; echo "$out"; }
rm "$le3/tmux/tmux-$(id -u)"; mkdir -m 700 "$le3/tmux/tmux-$(id -u)"; ln -s "$ledir/default" "$le3/tmux/tmux-$(id -u)/default"
leref "$le3" "is a link" && ok "live-env run refuses a folder whose socket is a link (the command does not run)" || { bad "live-env run with a linked socket (rc=$rc)"; echo "$out"; }
out=$($LE down "$le3" 2>&1); rc=$?
[ $rc -ne 0 ] && [ -d "$le3" ] && leprobe && ok "live-env down refuses a folder whose socket is a link, and the server it points at keeps running" || { bad "live-env down with a linked socket (rc=$rc)"; echo "$out"; }
rm -f "$le3/tmux/tmux-$(id -u)/default"; $LE down "$le3" >/dev/null 2>&1
# ... and a tmux/ that links into another environment's tmux/ (the socket folder then looks like its own)
le5=$(le_new 2>/dev/null); [ -d "$le5/tmux" ] || { le5=$T/le5-none; mkdir -p $le5/tmux; }   # never act on an empty path
rmdir "$le5/tmux"; ln -s "$le/tmux" "$le5/tmux"
out=$($LE down "$le5" 2>&1); rc=$?
[ $rc -ne 0 ] && [ -d "$le5" ] && leprobe && ok "live-env down refuses a folder whose tmux/ links into another one, and that server keeps running" || { bad "live-env down with tmux/ linked elsewhere (rc=$rc)"; echo "$out"; }
rm "$le5/tmux"; mkdir "$le5/tmux"; $LE down "$le5" >/dev/null 2>&1
# The folder is resolved physically, once: <link>/.. is the parent of where the link leads (as the
# kernel and rm see it), not the folder that holds the link (as a logical cd sees it).
le4=$(le_new 2>/dev/null); [ -d "$le4/tmux" ] || { le4=$T/le4-none; mkdir -p $le4/tmux; }   # never act on an empty path
ln -s "$le4/tmux" $T/le4link
out=$($LE down "$T/le4link/.." 2>&1); rc=$?
[ $rc = 0 ] && [ ! -e "$le4" ] && [ -d $T ] && [ -L $T/le4link ] && ok "live-env down resolves <link>/.. physically: it removes the folder the link leads into, and nothing else" || { bad "live-env down with <link>/.. (rc=$rc)"; echo "$out"; }
rm -f "$T/le4link"; [ -e "$le4" ] && $LE down "$le4" >/dev/null 2>&1
case $lepid in ""|*[!0-9]*) lepid=; bad "test setup: the pid of the live-env server is not known" ;; esac
leprobe || bad "test setup: the live-env server is not running before live-env down"
out=$($LE down "$le" 2>&1); rc=$?
# kill-server returns before the server's process has gone, so that is waited for, up to 3 seconds.
for i in $(seq 1 15); do [ -n "$lepid" ] && kill -0 "$lepid" 2>/dev/null || break; sleep 0.2; done
[ $rc = 0 ] && [ ! -e "$le" ] && [ ! -e "$le2" ] && [ -n "$lepid" ] && ! kill -0 "$lepid" 2>/dev/null && ok "live-env down stops the private server and removes the folder" || { bad "live-env down (rc=$rc)"; echo "$out"; ls -la "$le" 2>&1 | head -3; }
# test/e2e.sh refuses a TMPDIR too long for tmux's socket, before it makes anything (#249). The stand-in
# mktemp first on PATH fails and logs: without the refusal, this nested run stops at once instead of
# running the whole test again, and the log shows it got past the check.
E2L=$T/$(printf 'x%.0s' $(seq 1 110)); mkdir -p $E2L $T/nomktemp
printf '#!/bin/sh\necho "$*" >> %s/nomktemp.log\nexit 1\n' $T > $T/nomktemp/mktemp; chmod +x $T/nomktemp/mktemp
out=$(PATH=$T/nomktemp:$PATH TMPDIR=$E2L TEST_VOLUME=$VOL $SRC/test/e2e.sh 2>&1); rc=$?
[ $rc = 64 ] && echo "$out" | grep -qF "TMPDIR is too long" && echo "$out" | grep -qF "takes at most $e2e_max" && [ ! -e $T/nomktemp.log ] && [ -z "$(ls -A $E2L)" ] \
  && ok "test/e2e.sh refuses a TMPDIR too long for tmux's socket, says the longest it takes, and makes nothing" || { bad "test/e2e.sh with a TMPDIR too long (rc=$rc)"; echo "$out" | tail -3; }
# The exit trap and the cleanup of test/e2e.sh itself (#306), by test/e2e-exit-trap.sh: nested runs of
# test/e2e.sh with stub areas, and a stand-in tmux first on PATH that records and runs nothing, so none of
# them can reach a real tmux server. It is a script of its own so that it can run alone, on old code too.
out=$($SRC/test/e2e-exit-trap.sh 2>&1); rc=$?
[ $rc = 0 ] && echo "$out" | grep -qE '^e2e-exit-trap: [1-9][0-9]* checks, 0 failed$' \
  && ok "test/e2e-exit-trap.sh: the exit trap and the cleanup of test/e2e.sh reach no tmux server but the run's own, and a child that exits early cleans up nothing" || { bad "test/e2e-exit-trap.sh (rc=$rc)"; echo "$out"; }
# test/e2e.sh's lanes (#146), by test/e2e-lanes.sh: E2E_JOBS runs of a stub tree, with the same stand-ins, so they
# reach no tmux server either. A script of its own, so that it can run alone, on old code too.
out=$($SRC/test/e2e-lanes.sh 2>&1); rc=$?
[ $rc = 0 ] && echo "$out" | grep -qE '^e2e-lanes: [1-9][0-9]* checks, 0 failed$' \
  && ok "test/e2e-lanes.sh: E2E_JOBS counts each area once, in the lane that owns it, and fails the run for a lane that ends without a RESULT line" || { bad "test/e2e-lanes.sh (rc=$rc)"; echo "$out"; }
# What test/e2e.sh refuses at entry and which repositories its setup may act on, by test/e2e-entry.sh: nested
# runs again, with stand-ins that record what a run makes, removes and hands to git, and a stand-in git that
# acts only inside the test's own folders. A script of its own for the same reason.
# It is started here with git variables that name a repository made for this case, as a run from a git
# hook would start it: the script makes git calls of its own, in its own shell, and they must not land
# there (tl on the change). This run cleared its own GIT_* variables long ago, so they are set for this call.
git init -q "$T/entry-git"; eg0=$(git -C "$T/entry-git" for-each-ref; cat "$T/entry-git/.git/HEAD" "$T/entry-git/.git/config"; ls "$T/entry-git/.git/objects" | wc -l)
out=$(GIT_DIR="$T/entry-git/.git" GIT_WORK_TREE="$T/entry-git" "$SRC/test/e2e-entry.sh" 2>&1); rc=$?
eg1=$(git -C "$T/entry-git" for-each-ref; cat "$T/entry-git/.git/HEAD" "$T/entry-git/.git/config"; ls "$T/entry-git/.git/objects" | wc -l)
[ -d "$T/entry-git/.git" ] && [ "$eg1" = "$eg0" ] && ! git -C "$T/entry-git" rev-parse -q --verify HEAD >/dev/null 2>&1 \
  && ok "test/e2e-entry.sh started with git variables that name another repository leaves it as it was: no commit, no ref, the same config" || { bad "test/e2e-entry.sh wrote to the repository its caller's git variables name"; git -C "$T/entry-git" log --oneline -3 2>&1 | head -3; }
[ $rc = 0 ] && echo "$out" | grep -qE '^e2e-entry: [1-9][0-9]* checks, 0 failed$' \
  && ok "test/e2e-entry.sh: test/e2e.sh refuses an odd volume, temp or checkout path before it makes anything, and its git commands act on its own repositories only" || { bad "test/e2e-entry.sh (rc=$rc)"; echo "$out"; }
e2e_end=live # the last line: test/e2e.sh checks that the file ran to here
