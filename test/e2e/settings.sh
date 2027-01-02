# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# The generated settings files: merged rules, protected paths, auto memory, the seats' claude copy, notes;
# the security-triage record folder (#138); the auto-updater off in every seat and nowhere else.
# Uses the running seats. Restarts em.
echo "--- generated settings"
# The user's rules, in team-then-role order, without duplicates. Rules the launcher adds itself
# (Edit denies on its own files, the Read rules on the log, say's records (#212), the records of the tmux server's stops (#325) and the triage folder, the Read denies
# on the log, triage records, notes and team key (#332) of secstate, the e2e's other team beside $T/state, #197, the
# Bash denies on tmux kill-server and kill-session, #308, with their short forms and pkill and killall tmux, #358, and the Read denies on the team file's own default
# folder <install>/.state/tt (its key folder too, #332), which is not the folder in use: this run names its state folder in TEAM_STATE_DIR)
# are checked separately, so they are left out of these lists.
perms() { ruby -rjson -e 'p = JSON.parse(File.read(ARGV[0]))["permissions"] || {}; %w[deny ask allow].each { |k| l = (p[k] || []).reject { |r| r.start_with?("Edit(//", "Bash(git push ", "Bash(git -C ", "Bash(tmux ", "Bash(env ", "Bash(pkill ", "Bash(killall ") || r =~ %r{\ARead\(//.*/state/(messages\.log|(triage|say|watch/stops)/\*\*)\)\z} || r =~ %r{\ARead\(//.*/secstate/(messages\.log|(triage|notes|key)/\*\*)\)\z} || r =~ %r{\ARead\(//.*/\.state/tt/(messages\.log|(triage|notes|say|key)/\*\*)\)\z} }; puts "#{k}=#{l.join(" | ")}" }; puts "disable=#{p["disableBypassPermissionsMode"]}"' "$1" 2>&1; }
# rules <file> <deny|ask|allow>: one rule per line
rules() { ruby -rjson -e 'puts((JSON.parse(File.read(ARGV[0]))["permissions"] || {})[ARGV[1]] || [])' "$1" "$2"; }
# The deny on mcp__* is fabrikito's, for a seat that is granted no optional tool server (#242): neither role
# of this team has an mcp key. The plain denies on the seven account tools are fabrikito's too, for a seat
# whose role names none of them (#897).
want_em='deny=Read(//**/.env) | Bash(touch tt-deny*) | mcp__* | Artifact | ArtifactData | ArtifactComments | RemoteTrigger | SendToProject | SendToProjectContext | DesignSync
ask=Bash(gh pr merge *)
allow=Bash(npm test)
disable='
want_w1='deny=Read(//**/.env) | Bash(touch tt-deny*) | Bash(gh pr merge *) | mcp__* | Artifact | ArtifactData | ArtifactComments | RemoteTrigger | SendToProject | SendToProjectContext | DesignSync
ask=
allow=Bash(npm test) | Bash(make *)
disable=disable'
[ "$(perms $T/state/settings/em.json)" = "$want_em" ] && ok "em.json: the team rules, and the deny on mcp__* of a seat with no grant" || { bad "em.json rules"; perms $T/state/settings/em.json; }
[ "$(perms $T/state/settings/w1.json)" = "$want_w1" ] && ok "w1.json: team + role merged, duplicate dropped, team ask shadowed by the role deny dropped, bypass disabled for a non-bypass mode" || { bad "w1.json rules"; perms $T/state/settings/w1.json; }
[ "$(fs_mode $T/state/settings/em.json)" = 444 ] && ok "settings file is read-only (0444)" || bad "settings file mode $(fs_mode $T/state/settings/em.json)"
# Edit denies the launcher adds for files that change a seat's next start or its live rules. Paths
# are real paths: $T runs through a link that test/e2e.sh makes, so its real path $RT always differs (#249).
RT=$(cd $T && pwd -P); RSRC=$(cd $SRC && pwd -P); RW1=$(cd $VOL/$ROOT/team-w1 && pwd -P); RH=$(cd ~ && pwd -P)
# ~/.claude as the rules name it: its real path, or as written where it is not there (a CI runner has none).
RHC=$(cd ~/.claude 2>/dev/null && pwd -P) || RHC=$RH/.claude
# /tmp's real path, the second spelling of a rule under /tmp: /private/tmp on macOS, /tmp itself on Linux.
RTMP=$(cd /tmp && pwd -P)
case $RT in "$e2e_real"/*) [ "$T" != "$RT" ] && ok "the scratch path has two spellings, both under TMPDIR" || bad "the scratch path has one spelling: $T" ;; *) bad "the scratch folder's real path $RT is not under TMPDIR $e2e_real" ;; esac
missing=""
for p in "$RT/state/settings/**" "$RT/state/launch/**" "$RT/state/prompts/**" "$RT/state/mcp/**" "$RT/state/messages.log" "$RT/state/messages-trace.log" "$RT/team.yaml" \
  "$RSRC/roles/common.md" "$RSRC/fabrikito" "$RSRC/factory.sh" "$RSRC/lib/**" "$RSRC/roles/**" "$RSRC/plugin/**" "$RT/bin/wrap" \
  "$RT/repo/.claude/settings.json" "$RT/repo/.claude/settings.local.json" "$RT/repo/.claude/skills/**" "$RT/repo/.claude/agents/**" "$RT/repo/.claude/commands/**" \
  "$RT/repo/.mcp.json" "$RT/repo/.claude/hooks/**" "$RT/repo/.claude/CLAUDE.md" "$RT/repo/.claude/rules/**" \
  "$RW1/.claude/settings.json" "$RW1/.claude/settings.local.json" "$RHC/settings.json" "$RH/.claude.json" "$RHC/CLAUDE.md" \
  "$RHC/plugins/**" "$RHC/skills/**" "$RHC/agents/**" "$RHC/commands/**" "$RHC/hooks/**" "$RHC/rules/**"; do
  rules $T/state/settings/w1.json deny | grep -qxF "Edit(/$p)" || missing="$missing $p"
done
[ -z "$missing" ] && ok "w1.json: Edit deny on every protected path" || { bad "protected paths missing:$missing"; rules $T/state/settings/w1.json deny; }
# The memory watcher's log (#423), a record no seat may rewrite, as the message log is: denied to every seat
# (em and w1 here: this up refuses w2, so it writes no w2.json).
missing=""; for r in em w1; do rules $T/state/settings/$r.json deny | grep -qxF "Edit(/$RT/state/resources.log)" || missing="$missing $r"; done
[ -z "$missing" ] && ok "every seat's settings deny Edit on <state>/resources.log, the memory watcher's log" || { bad "resources.log Edit deny missing for:$missing"; rules $T/state/settings/w1.json deny | grep -F state/; }
# The repository's auto-memory folder, which the owner's own sessions load (#108): denied for every
# seat with auto memory off (em, w1), in both spellings of the repo path ($T runs through a link, and
# Claude Code names the folder after the path), and not for w2 (auto_memory: true).
MEMA="$RHC/projects/$(enc "$T/repo")/memory/**"; MEMB="$RHC/projects/$(enc "$RT/repo")/memory/**"
missing=""; for r in em w1; do for p in "$MEMA" "$MEMB"; do rules $T/state/settings/$r.json deny | grep -qxF "Edit(/$p)" || missing="$missing $r:$p"; done; done
[ -z "$missing" ] && [ "$MEMA" != "$MEMB" ] && ok "auto-memory folder: Edit deny for em and w1 (auto memory off), both spellings of the repo path" || { bad "auto-memory folder deny missing:$missing"; rules $T/state/settings/w1.json deny | grep memory; }
w2mem=$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team.yaml settings w2 | grep -c '/memory/\*\*')
[ "$w2mem" = 0 ] && ok "auto-memory folder: no deny for w2 (auto_memory: true)" || bad "auto-memory folder denied for w2 ($w2mem rules)"
# A project seat whose folder is not in repo.path has another memory folder (#409): Claude Code names it
# after the main checkout of the folder's repository, and outside git after the folder itself. mnames
# <settings json on stdin>: the sorted folder names its memory denies cover under ~/.claude (real spelling).
mnames() { ruby -rjson -e 'puts JSON.parse(STDIN.read)["permissions"]["deny"].grep(%r{\AEdit\(/(.*)/projects/([^/]*)/memory/\*\*\)\z}) { ($1 == ARGV[0] ? $2 : nil) }.compact.sort.uniq' "$RHC"; }
srt() { printf '%s\n' "$@" | sort -u; }
if git -C $T/proj rev-parse --git-dir >/dev/null 2>&1; then skip "auto-memory folder: em's own folder outside git" "$T/proj is inside a git repository here"
else [ "$(mnames < $T/state/settings/em.json)" = "$(srt $(enc $T/repo) $(enc $RT/repo) $(enc $T/proj) $(enc $RT/proj))" ] \
  && ok "auto-memory folder: em (a project seat outside git) also gets the deny on the folder named after its own folder, both spellings" || { bad "auto-memory folder: em's own folder"; mnames < $T/state/settings/em.json; }
fi
[ "$(mnames < $T/state/settings/w1.json)" = "$(srt $(enc $T/repo) $(enc $RT/repo))" ] && ok "auto-memory folder: w1 (a worktree seat) is denied the repository's folder only, as before" || { bad "auto-memory folder: w1's folders"; mnames < $T/state/settings/w1.json; }
# A team of project seats in other repositories, every one with auto memory off: a second clone of the project
# (c1), a folder inside it (c2), a worktree of that clone (c3: named after the clone, the main checkout), a
# clone with a separate git folder (c4: the folder holding the .git file), a worktree of a bare repository
# (c5: no main checkout, so check says the deny does not cover it), a folder outside git (c6: itself), a
# worktree of repo.path (c7) and a worktree seat (w): those two get the repository's folder only.
M=$T/m409; RM=$RT/m409
mkdir -p $M/state $M/plain
# The origin's HEAD names git's default branch, which the run never pushes: every clone names main.
git clone -q -b main $T/local/origin.git $M/clone && mkdir -p $M/clone/sub && git -C $M/clone worktree add -q --detach $M/wt main \
  && git clone -q -b main --separate-git-dir $M/sep.git $T/local/origin.git $M/sep && git clone -q --bare $T/local/origin.git $M/b.git \
  && git -C $M/b.git worktree add -q --detach $M/bwt main && git -C $T/repo worktree add -q --detach $M/rwt origin/main || bad "m409: git fixtures"
cat > $M/team.yaml <<Y
team: tm
repo: { path: $T/repo, github: local/origin.git, base: origin/main }
project: { name: TestBoard, url: "https://github.com/users/x/projects/9" }
storage: { volume: $VOL, root: $ROOT }
sessions: { tmux_server: default, prefix: tm }
prompts: { common: $SRC/roles/common.md }
roles:
  c1: { title: C1, workdir: { type: project, path: $M/clone }, prompt_text: "p" }
  c2: { title: C2, workdir: { type: project, path: $M/clone/sub }, prompt_text: "p" }
  c3: { title: C3, workdir: { type: project, path: $M/wt }, prompt_text: "p" }
  c4: { title: C4, workdir: { type: project, path: $M/sep }, prompt_text: "p" }
  c5: { title: C5, workdir: { type: project, path: $M/bwt }, prompt_text: "p" }
  c6: { title: C6, workdir: { type: project, path: $M/plain }, prompt_text: "p" }
  c7: { title: C7, workdir: { type: project, path: $M/rwt }, prompt_text: "p" }
  w: { title: W, workdir: { type: worktree, name: m409-w }, prompt_text: "p" }
Y
mset() { TEAM_STATE_DIR=$M/state ruby $SRC/lib/team_config.rb $M/team.yaml settings $1 | mnames; }
REPO2=$(srt $(enc $T/repo) $(enc $RT/repo))
mm=""
[ "$(mset c1)" = "$(srt $(enc $T/repo) $(enc $RT/repo) $(enc $M/clone) $(enc $RM/clone))" ] || mm="$mm c1"
[ "$(mset c2)" = "$(mset c1)" ] || mm="$mm c2"
[ "$(mset c3)" = "$(srt $(enc $T/repo) $(enc $RT/repo) $(enc $RM/clone))" ] || mm="$mm c3"
[ "$(mset c4)" = "$(srt $(enc $T/repo) $(enc $RT/repo) $(enc $M/sep) $(enc $RM/sep))" ] || mm="$mm c4"
[ "$(mset c5)" = "$REPO2" ] || mm="$mm c5"
[ "$(mset c7)" = "$REPO2" ] || mm="$mm c7"
[ "$(mset w)" = "$REPO2" ] || mm="$mm w"
if git -C $M/plain rev-parse --git-dir >/dev/null 2>&1; then skip "auto-memory folder: a project seat outside git (c6)" "$M/plain is inside a git repository here"
else [ "$(mset c6)" = "$(srt $(enc $T/repo) $(enc $RT/repo) $(enc $M/plain) $(enc $RM/plain))" ] || mm="$mm c6"; fi
[ -z "$mm" ] && ok "auto-memory folder: a project seat in another clone, a folder of it, a worktree of it, a clone with a separate git folder or a folder outside git also gets the deny on its own repository's folder; a worktree seat and a worktree of repo.path do not" \
  || { bad "auto-memory folders of project seats:$mm"; for r in c1 c2 c3 c4 c5 c6 c7 w; do echo "[$r]"; mset $r; done; }
mchk=$(TEAM_STATE_DIR=$M/state $S -c $M/team.yaml check 2>&1)
echo "$mchk" | grep -qF "warning: c5: the auto-memory deny does not cover the memory folder of its folder's repository ($M/bwt" \
  && [ "$(echo "$mchk" | grep -c 'auto-memory deny does not cover')" = 1 ] && ok "check: says the auto-memory deny does not cover c5 (a worktree of a bare repository), and no other seat" \
  || { bad "check: auto-memory coverage warning"; echo "$mchk" | grep -i memory; }
echo "$mchk" | sed -n '/^\[c1\]/,/^\[/p' | grep -qF "Edit deny on the repository's auto-memory folder and on that of $M/clone (" \
  && ! echo "$mchk" | sed -n '/^\[w\]/,/^\[/p' | grep -qF "auto-memory folder and on" && ok "check: c1's added line names its clone's auto-memory folder, w's does not" \
  || { bad "check: c1 auto-memory line"; echo "$mchk" | grep -F "auto-memory"; }
git -C "$T/repo" worktree remove --force "$M/rwt" || bad "m409: remove the worktree of repo.path"
# What a seat folder's git metadata says is read as git reads it, and shown escaped (#434). .git files written by
# hand, no git run: k1's commondir names a folder with an escape sequence and U+2066 in its name, not ending in
# .git (check warns, naming it), and k2's one ending in .git (check names that checkout). U+2066, a bidirectional
# isolate, because Ruby's path functions on macOS drop U+202A-U+202E: those never reach check. k3's commondir is
# an absolute path that is not valid UTF-8 (a relative one already failed inside the rescue; an absolute one reached
# the memory folder's name and raised there) and k4's .git file cannot be read (each: the coverage warning, no
# stack trace). k5's gitdir line starts with ~, which git takes as a folder named ~ next to the .git file, never
# the home folder. k6 is a worktree, its .git file as git writes it (commondir ../..), of a checkout with U+200C in
# its name, which Ruby's File.expand_path and File.absolute_path on macOS leave out: the deny names that checkout's
# folder, and check gives no warning. k7's .git file names a git folder that is not there: the deny keeps the seat's
# own folder, as main gave it (git fails there, and outside a git repository the project root names the memory
# folder), and check warns that the checkout cannot be told.
K=$T/k434; RK=$RT/k434; KE=$'\033[31m\xe2\x81\xa6'; KZ=$'\xe2\x80\x8c'
mkdir -p "$K/c${KZ}o/.git/worktrees/k6" $K/k6 $K/k7 && printf '../..\n' > "$K/c${KZ}o/.git/worktrees/k6/commondir" \
  && printf 'gitdir: %s\n' "$K/c${KZ}o/.git/worktrees/k6" > $K/k6/.git && printf 'gitdir: %s\n' "$K/gone434.git" > $K/k7/.git
mkdir -p $K/state "$K/k5/~/g434.git" && for k in k1 k2 k3 k4; do mkdir -p $K/$k $K/$k.git && printf 'gitdir: %s\n' "$K/$k.git" > $K/$k/.git; done
printf '%s\n' "$K/x${KE}y" > $K/k1.git/commondir; printf '%s\n' "$K/o${KE}p/.git" > $K/k2.git/commondir
printf '%s\377\376/.git\n' "$K/n" > $K/k3.git/commondir; printf 'gitdir: ~/g434.git\n' > $K/k5/.git; printf '%s\n' "$M/clone/.git" > "$K/k5/~/g434.git/commondir"
chmod 000 $K/k4/.git
cat > $K/team.yaml <<Y
team: tm
repo: { path: $T/repo, github: local/origin.git, base: origin/main }
project: { name: TestBoard, url: "https://github.com/users/x/projects/9" }
storage: { volume: $VOL, root: $ROOT }
sessions: { tmux_server: default, prefix: tm }
prompts: { common: $SRC/roles/common.md }
roles:
  k1: { title: K1, workdir: { type: project, path: $K/k1 }, prompt_text: "p" }
  k2: { title: K2, workdir: { type: project, path: $K/k2 }, prompt_text: "p" }
  k3: { title: K3, workdir: { type: project, path: $K/k3 }, prompt_text: "p" }
  k4: { title: K4, workdir: { type: project, path: $K/k4 }, prompt_text: "p" }
  k5: { title: K5, workdir: { type: project, path: $K/k5 }, prompt_text: "p" }
  k6: { title: K6, workdir: { type: project, path: $K/k6 }, prompt_text: "p" }
  k7: { title: K7, workdir: { type: project, path: $K/k7 }, prompt_text: "p" }
Y
kchk=$(TEAM_STATE_DIR=$K/state $S -c $K/team.yaml check 2>&1); krc=$?
echo "$kchk" | grep -qF "warning: k1: the auto-memory deny does not cover the memory folder of its folder's repository ($K/k1: a worktree of a repository with no main checkout ($K/x\\x1B[31m\\xE2\\x81\\xA6y))" \
  && echo "$kchk" | sed -n '/^\[k2\]/,/^\[/p' | grep -qF "and on that of $K/o\\x1B[31m\\xE2\\x81\\xA6p (" \
  && ! printf '%s' "$kchk" | LC_ALL=C grep -q $'\033' && ! printf '%s' "$kchk" | LC_ALL=C grep -qF $'\xe2\x81\xa6' \
  && ok "check: a path read from a commondir file is shown escaped, in the coverage warning and in the added line, never raw" \
  || { bad "check: paths from git metadata escaped"; echo "$kchk" | grep -E "^\[k[12]\]|auto-memory" | LC_ALL=C cat -v; }
# k3 runs everywhere; only its comparison with k4 needs a mode-000 file that cannot be read (not as root).
k3s=$(TEAM_STATE_DIR=$K/state ruby $SRC/lib/team_config.rb $K/team.yaml settings k3 2>&1); k3rc=$?
k4s=$(TEAM_STATE_DIR=$K/state ruby $SRC/lib/team_config.rb $K/team.yaml settings k4 2>&1); k4rc=$?
[ "$k3rc" = 0 ] && [ "$krc" = 0 ] && [ "$(printf '%s' "$k3s" | mnames)" = "$(srt $(enc $T/repo) $(enc $RT/repo))" ] \
  && echo "$kchk" | grep -qF "warning: k3: the auto-memory deny does not cover the memory folder of its folder's repository ($K/k3: " \
  && ! echo "$kchk" | grep -qE "\.rb:[0-9]+:in" && echo "$kchk" | grep -qx "valid." \
  && ok "auto-memory folder: a non-UTF-8 commondir gives the coverage warning and exit code 0, no stack trace" \
  || { bad "auto-memory folder: non-UTF-8 commondir (settings rc $k3rc, check rc $krc)"; printf '%s\n' "$k3s" | tail -3; echo "$kchk" | grep -E "k3|\.rb:" | LC_ALL=C cat -v; }
if [ -r $K/k4/.git ]; then skip "auto-memory folder: a non-UTF-8 commondir is handled as an unreadable .git file" "a file with mode 000 is readable here"
else
  [ "$k4rc" = 0 ] && [ "$(printf '%s' "$k4s" | mnames)" = "$(printf '%s' "$k3s" | mnames)" ] \
    && echo "$kchk" | grep -qF "warning: k4: the auto-memory deny does not cover the memory folder of its folder's repository ($K/k4: " \
    && ok "auto-memory folder: a non-UTF-8 commondir is handled as an unreadable .git file: the same deny and the same warning" \
    || { bad "auto-memory folder: non-UTF-8 commondir against unreadable (settings rc $k4rc)"; echo "$kchk" | grep -E "k4" | LC_ALL=C cat -v; }
fi
chmod 600 $K/k4/.git
[ "$(TEAM_STATE_DIR=$K/state ruby $SRC/lib/team_config.rb $K/team.yaml settings k5 | mnames)" = "$(srt $(enc $T/repo) $(enc $RT/repo) $(enc $M/clone) $(enc $RM/clone))" ] \
  && ok "auto-memory folder: a gitdir line starting with ~ names a folder ~ next to the .git file, as git reads it, not the home folder" \
  || { bad "auto-memory folder: gitdir with a leading ~"; TEAM_STATE_DIR=$K/state ruby $SRC/lib/team_config.rb $K/team.yaml settings k5 | mnames; }
# log_field escapes the zero-width characters and bidi marks too (#613): U+200B to U+200F, U+061C and U+FEFF, which
# would make a path print unlike the folder it names. One project seat per character, its commondir naming a folder
# with that character in its name, as k1's does: check's coverage warning shows it as its bytes, never raw. The path
# is joined as text (#434), so macOS's path functions, which drop some of these characters, never see it.
Q=$T/q613; q613="200B:E2808B 200C:E2808C 200D:E2808D 200E:E2808E 200F:E2808F 061C:D89C FEFF:EFBBBF"
mkdir -p $Q/state && { sed -n '/^team:/,/^roles:/p' $K/team.yaml
  for qc in $q613; do qi=q$(printf '%s' "${qc%%:*}" | tr 'A-F' 'a-f'); qr=$(printf "$(printf '%s' "${qc#*:}" | sed 's/../\\x&/g')")
    mkdir -p $Q/$qi $Q/$qi.git && printf 'gitdir: %s\n' "$Q/$qi.git" > $Q/$qi/.git && printf '%s\n' "$Q/x${qr}y" > $Q/$qi.git/commondir
    echo "  $qi: { title: Q, workdir: { type: project, path: $Q/$qi }, prompt_text: \"p\" }"
  done; } > $Q/team.yaml
qchk=$(TEAM_STATE_DIR=$Q/state $S -c $Q/team.yaml check 2>&1)
for qc in $q613; do qi=q$(printf '%s' "${qc%%:*}" | tr 'A-F' 'a-f'); qr=$(printf "$(printf '%s' "${qc#*:}" | sed 's/../\\x&/g')"); qe=$(printf '%s' "${qc#*:}" | sed 's/../\\x&/g')
  echo "$qchk" | grep -qF "warning: $qi: the auto-memory deny does not cover the memory folder of its folder's repository ($Q/$qi: a worktree of a repository with no main checkout ($Q/x${qe}y))" \
    && ! printf '%s' "$qchk" | LC_ALL=C grep -qF "$qr" \
    && ok "check: a path holding U+${qc%%:*} is shown escaped in the coverage warning, never raw (#613)" \
    || { bad "check: a path holding U+${qc%%:*} escaped (#613)"; echo "$qchk" | grep -F "$qi" | LC_ALL=C cat -v; }
done
# And the other invisible characters (#619): U+00AD, U+034F, the Hangul fillers (U+115F, U+1160, U+3164, U+FFA0),
# and the ranges U+180B-U+180F, U+2060-U+2064, U+206A-U+206F, U+FFF9-U+FFFB and the tags U+E0000-U+E007F, by
# their ends. A variation selector (U+FE0F) and an Arabic prepended mark (U+0600) are left as they are: they show,
# or change the glyph next to them, so they are kept raw. Built as the #613 case is, in a folder of its own.
Q=$T/q619; q619="00AD:C2AD 034F:CD8F 115F:E1859F 1160:E185A0 3164:E385A4 FFA0:EFBEA0 180B:E1A08B 180F:E1A08F 2060:E281A0 2064:E281A4 206A:E281AA 206F:E281AF FFF9:EFBFB9 FFFB:EFBFBB E0000:F3A08080 E007F:F3A081BF"
q619raw="FE0F:EFB88F 0600:D880"
mkdir -p $Q/state && { sed -n '/^team:/,/^roles:/p' $K/team.yaml
  for qc in $q619 $q619raw; do qi=q$(printf '%s' "${qc%%:*}" | tr 'A-F' 'a-f'); qr=$(printf "$(printf '%s' "${qc#*:}" | sed 's/../\\x&/g')")
    mkdir -p $Q/$qi $Q/$qi.git && printf 'gitdir: %s\n' "$Q/$qi.git" > $Q/$qi/.git && printf '%s\n' "$Q/x${qr}y" > $Q/$qi.git/commondir
    echo "  $qi: { title: Q, workdir: { type: project, path: $Q/$qi }, prompt_text: \"p\" }"
  done; } > $Q/team.yaml
qchk=$(TEAM_STATE_DIR=$Q/state $S -c $Q/team.yaml check 2>&1)
for qc in $q619; do qi=q$(printf '%s' "${qc%%:*}" | tr 'A-F' 'a-f'); qr=$(printf "$(printf '%s' "${qc#*:}" | sed 's/../\\x&/g')"); qe=$(printf '%s' "${qc#*:}" | sed 's/../\\x&/g')
  echo "$qchk" | grep -qF "warning: $qi: the auto-memory deny does not cover the memory folder of its folder's repository ($Q/$qi: a worktree of a repository with no main checkout ($Q/x${qe}y))" \
    && ! printf '%s' "$qchk" | LC_ALL=C grep -qF "$qr" \
    && ok "check: a path holding U+${qc%%:*} is shown escaped in the coverage warning, never raw (#619)" \
    || { bad "check: a path holding U+${qc%%:*} escaped (#619)"; echo "$qchk" | grep -F "$qi" | LC_ALL=C cat -v; }
done
for qc in $q619raw; do qi=q$(printf '%s' "${qc%%:*}" | tr 'A-F' 'a-f'); qr=$(printf "$(printf '%s' "${qc#*:}" | sed 's/../\\x&/g')")
  echo "$qchk" | grep -qF "warning: $qi: the auto-memory deny does not cover the memory folder of its folder's repository ($Q/$qi: a worktree of a repository with no main checkout ($Q/x${qr}y))" \
    && ok "check: a path holding U+${qc%%:*} is shown as it is in the coverage warning (#619)" \
    || { bad "check: a path holding U+${qc%%:*} kept as it is (#619)"; echo "$qchk" | grep -F "$qi" | LC_ALL=C cat -v; }
done
# A project seat whose checkout resolves through a link to a folder whose name is not valid UTF-8 (#449): its .git
# file is valid, and so is the commondir it leads to, which names a link to that folder. No memory folder can be
# named after that real path: what Claude Code would make of the bytes is not known, and they cannot go into the
# settings JSON. So settings and check exit 0 with the coverage warning, never a stack trace, and the deny names the
# repository's folder only, with no name guessed for the checkout. A seat folder whose own real path is not valid
# UTF-8 is #472. Linux file systems take such a name; APFS refuses it.
U=$T/u449; UX=$'\xff'
if mkdir -p "$U/y$UX/.git" 2>/dev/null; then
  mkdir -p $U/state $U/u2 $U/u2.git && ln -s "$U/y$UX" $U/l2 \
    && printf 'gitdir: %s\n' "$U/u2.git" > $U/u2/.git && printf '%s\n' "$U/l2/.git" > $U/u2.git/commondir || bad "u449: fixtures"
  cat > $U/team.yaml <<Y
team: tm
repo: { path: $T/repo, github: local/origin.git, base: origin/main }
project: { name: TestBoard, url: "https://github.com/users/x/projects/9" }
storage: { volume: $VOL, root: $ROOT }
sessions: { tmux_server: default, prefix: tm }
prompts: { common: $SRC/roles/common.md }
roles:
  u2: { title: U2, workdir: { type: project, path: $U/u2 }, prompt_text: "p" }
Y
  ubad=
  us=$(TEAM_STATE_DIR=$U/state ruby $SRC/lib/team_config.rb $U/team.yaml settings u2 2>"$U/settings.err"); urc=$?
  [ $urc = 0 ] || ubad="$ubad settings(rc $urc)"
  um=$(printf '%s' "$us" | mnames 2>/dev/null)
  [ "$um" = "$(srt $(enc $T/repo) $(enc $RT/repo))" ] || ubad="$ubad deny"
  uchk=$(TEAM_STATE_DIR=$U/state $S -c $U/team.yaml check 2>&1); urc=$?
  [ $urc = 0 ] || ubad="$ubad check(rc $urc)"
  echo "$uchk" | grep -qF "warning: u2: the auto-memory deny does not cover the memory folder of its folder's repository ($U/u2: its checkout's real path ($RT/u449/y\\xFF) is not valid UTF-8). Only the repository's own folder ($T/repo) is denied." || ubad="$ubad warning"
  cat "$U/settings.err" - <<<"$uchk" | grep -qE "\.rb:[0-9]+:in" && ubad="$ubad stack-trace"
  [ -z "$ubad" ] && ok "auto-memory folder: a checkout reached through a link to a folder whose name is not UTF-8 gives the coverage warning and exit code 0, no stack trace, and only the repository's folder is denied (#449)" \
    || { bad "auto-memory folder: a checkout through a link to a folder whose name is not UTF-8:$ubad"; printf '%s\n' "$um" | LC_ALL=C cat -v; tail -3 "$U/settings.err" | LC_ALL=C cat -v; echo "$uchk" | grep -E "u2|\.rb:" | LC_ALL=C cat -v | head -6; }
else
  skip "auto-memory folder: a checkout reached through a link to a folder whose name is not UTF-8 gives the coverage warning and exit code 0, no stack trace, and only the repository's folder is denied (#449)" "Linux only: APFS refuses a file name that is not valid UTF-8"
fi
# The memory folder's name has one - for U+200C, as for any character that is not a letter or digit.
[ "$(TEAM_STATE_DIR=$K/state ruby $SRC/lib/team_config.rb $K/team.yaml settings k6 | mnames)" = "$(srt $(enc $T/repo) $(enc $RT/repo) "$(enc $K/c)-o" "$(enc $RK/c)-o")" ] \
  && ! echo "$kchk" | grep -qF "warning: k6:" \
  && ok "auto-memory folder: a worktree of a checkout with U+200C in its path is denied that checkout's folder, with no warning" \
  || { bad "auto-memory folder: worktree of a checkout with U+200C"; TEAM_STATE_DIR=$K/state ruby $SRC/lib/team_config.rb $K/team.yaml settings k6 | mnames; echo "$kchk" | grep -F "k6:"; }
[ "$(TEAM_STATE_DIR=$K/state ruby $SRC/lib/team_config.rb $K/team.yaml settings k7 | mnames)" = "$(srt $(enc $T/repo) $(enc $RT/repo) $(enc $K/k7) $(enc $RK/k7))" ] \
  && echo "$kchk" | grep -qF "warning: k7: the checkout of its folder's repository cannot be told ($K/k7: its .git file ($K/k7/.git) names a git folder that is not there ($K/gone434.git)). The auto-memory deny names its own folder's memory folder, as outside a git repository, and the repository's ($T/repo)." \
  && ! echo "$kchk" | grep -qF "warning: k7: the auto-memory deny does not cover" \
  && ok "auto-memory folder: a .git file naming a git folder that is not there keeps the seat's own folder denied, and check warns that its checkout cannot be told" \
  || { bad "auto-memory folder: .git file naming a missing git folder"; TEAM_STATE_DIR=$K/state ruby $SRC/lib/team_config.rb $K/team.yaml settings k7 | mnames; echo "$kchk" | grep -F "k7:"; }
# The coverage warning says what the deny covers (#448). .git files written by hand, no git run. n1 is configured
# through a link (in another folder) to a worktree whose .git file has a relative gitdir line, as
# `git worktree add --relative-paths` writes it: joined to the link's folder it names no git folder, joined to the
# real folder it finds the checkout c. One spelling found the checkout, so the deny names it and check gives no
# warning. n2's folder is below a folder holding a .git file that names a git folder that is not there: git fails
# in n2 (outside a git repository), so the project root, n2 itself, names the memory folder. The deny names n2's
# folder as well as the one holding the .git file, and the warning names both.
N=$T/n448; RN=$RT/n448
mkdir -p $N/state $N/c/.git/worktrees/n1 $N/n1 $N/links $N/d/n2 && printf '../..\n' > $N/c/.git/worktrees/n1/commondir \
  && printf 'gitdir: ../c/.git/worktrees/n1\n' > $N/n1/.git && ln -s $N/n1 $N/links/n1 && printf 'gitdir: %s\n' "$N/gone448.git" > $N/d/.git \
  && mkdir -p $N/b.git/worktrees/bw $N/bw/sub $N/oc/.git && printf '../..\n' > $N/b.git/worktrees/bw/commondir \
  && printf 'gitdir: %s\n' "$N/b.git/worktrees/bw" > $N/bw/.git && ln -s $N/bw/sub $N/la && ln -s $N/bw/sub $N/oc/lb \
  || bad "n448: fixtures"
cat > $N/team.yaml <<Y
team: tm
repo: { path: $T/repo, github: local/origin.git, base: origin/main }
project: { name: TestBoard, url: "https://github.com/users/x/projects/9" }
storage: { volume: $VOL, root: $ROOT }
sessions: { tmux_server: default, prefix: tm }
prompts: { common: $SRC/roles/common.md }
roles:
  n1: { title: N1, workdir: { type: project, path: $N/links/n1 }, prompt_text: "p" }
  n2: { title: N2, workdir: { type: project, path: $N/d/n2 }, prompt_text: "p" }
  n3: { title: N3, workdir: { type: project, path: $N/la }, prompt_text: "p" }
  n4: { title: N4, workdir: { type: project, path: $N/oc/lb }, prompt_text: "p" }
Y
nchk=$(TEAM_STATE_DIR=$N/state $S -c $N/team.yaml check 2>&1)
nset() { TEAM_STATE_DIR=$N/state ruby $SRC/lib/team_config.rb $N/team.yaml settings $1 | mnames; }
# -e: a folder name starts with -, which grep would read as options (macOS grep took -V..., printed its version and passed).
nset n1 | grep -qxF -e "$(enc $RN/c)" && ! echo "$nchk" | grep -qF "warning: n1:" \
  && [ "$(nset n1)" = "$(srt $(enc $T/repo) $(enc $RT/repo) $(enc $RN/c) $(enc $N/links/n1) $(enc $RN/n1))" ] \
  && echo "$nchk" | sed -n '/^\[n1\]/,/^\[/p' | grep -qF "and on that of $RN/c (" \
  && ok "auto-memory folder: a link to a worktree with a relative gitdir line is denied the checkout its real folder finds, and check gives no warning (#448)" \
  || { bad "auto-memory folder: a link to a worktree with a relative gitdir line"; nset n1; echo "$nchk" | grep -F "n1"; }
[ "$(nset n2)" = "$(srt $(enc $T/repo) $(enc $RT/repo) $(enc $N/d) $(enc $RN/d) $(enc $N/d/n2) $(enc $RN/d/n2))" ] \
  && echo "$nchk" | grep -qxF "warning: n2: the checkout of its folder's repository cannot be told ($N/d/n2: its .git file ($N/d/.git) names a git folder that is not there ($N/gone448.git)). The auto-memory deny names its own folder's memory folder, as outside a git repository, that of the folder holding the .git file ($N/d), and the repository's ($T/repo)." \
  && ok "auto-memory folder: a seat below a .git file naming a git folder that is not there is denied its own folder's memory folder and that of the folder holding the .git file, and the warning names both (#448)" \
  || { bad "auto-memory folder: a seat below a .git file naming a missing git folder"; nset n2; echo "$nchk" | grep -F "n2:"; }
# The real spelling is the one git reads, so when it finds no checkout the warning stays, whatever the configured one
# finds (#448). n3 is a link outside any git tree, n4 a link inside a checkout (oc), each to a folder of a worktree of
# a bare repository: the link's spelling is outside git (n3) or finds oc (n4), the real one has no main checkout.
# Each keeps main's warning and main's deny.
nb="a worktree of a repository with no main checkout ($N/b.git)). Only the repository's own folder ($T/repo) is denied."
if git -C $N rev-parse --git-dir >/dev/null 2>&1; then skip "auto-memory folder: a link outside git to a folder of a worktree of a bare repository keeps the warning that the deny does not cover it (#448)" "$N is inside a git repository here"
else [ "$(nset n3)" = "$(srt $(enc $T/repo) $(enc $RT/repo) $(enc $N/la) $(enc $RN/bw/sub))" ] \
  && echo "$nchk" | grep -qxF "warning: n3: the auto-memory deny does not cover the memory folder of its folder's repository ($N/la: $nb" \
  && ok "auto-memory folder: a link outside git to a folder of a worktree of a bare repository keeps the warning that the deny does not cover it (#448)" \
  || { bad "auto-memory folder: a link outside git into a bare repository's worktree"; nset n3; echo "$nchk" | grep -F "n3:"; }
fi
[ "$(nset n4)" = "$(srt $(enc $T/repo) $(enc $RT/repo) $(enc $N/oc) $(enc $RN/oc))" ] \
  && echo "$nchk" | grep -qxF "warning: n4: the auto-memory deny does not cover the memory folder of its folder's repository ($N/oc/lb: $nb" \
  && ok "auto-memory folder: a link inside a checkout to a folder of a worktree of a bare repository keeps the warning that the deny does not cover it (#448)" \
  || { bad "auto-memory folder: a link inside a checkout into a bare repository's worktree"; nset n4; echo "$nchk" | grep -F "n4:"; }
rules $T/state/settings/w1.json deny | grep -qE "state/notes/\*\*|state/notes/w1\.md|Edit\(//$RT/state/\*\*\)|Edit\(//$RHC/\*\*\)" && bad "protected paths are too wide (all notes or the seat's own, whole state dir or whole ~/.claude)" || ok "protected paths leave the seat's own note and the rest of ~/.claude writable"
# Claude Code puts the worktrees it makes (--worktree, subagents with isolation: worktree) under
# <repo>/.claude/worktrees/, so no deny may cover that folder.
# $T is the path as configured; it runs through the link test/e2e.sh makes, so its real path ($RT)
# differs. Both spellings of a protected path are denied.
missing=""
for p in "$T/repo/.mcp.json" "$T/repo/.claude/settings.json" "$T/state/settings/**" "$T/team.yaml" "$T/bin/wrap"; do
  rules $T/state/settings/w1.json deny | grep -qxF "Edit(/$p)" || missing="$missing $p"
done
[ "$T" != "$RT" ] && [ -z "$missing" ] && ok "a protected path reached through a symlink is denied by both spellings" || { bad "configured spellings missing:$missing"; }
rules $T/state/settings/w1.json deny | grep -E "^Edit\(/($RT|$T)/repo/\.claude/(\*\*|worktrees)" && bad "a deny covers <repo>/.claude/worktrees" || ok "no deny covers <repo>/.claude/worktrees (Claude Code's own worktrees stay editable)"
# The team's iTerm2 profile (#427): the view writes it into the user's DynamicProfiles folder, and iTerm2 loads
# every file that folder holds, a command to run and text to send among it; the view names its profile by its
# name, whichever file holds it. So every seat has an Edit deny on the folder and everything in it (sec on
# #843), in both spellings, whether or not the folder is there yet. The home is a throwaway one, so the folder
# is under $T (through the link) and the two spellings differ; lib/platform.rb gives the folder for a home, so
# no path of the user's is spelled here.
mkdir -p $T/hp
hpd=$(ruby "$SRC/lib/platform.rb" iterm-profiles-dir "$T/hp" 2>/dev/null); hpr=$(ruby "$SRC/lib/platform.rb" iterm-profiles-dir "$RT/hp" 2>/dev/null)
missing=""
for r in em w1 w2; do
  HOME=$T/hp ruby $SRC/lib/team_config.rb $T/team.yaml settings $r > $T/hp/$r.json 2>$T/hp/$r.err || missing="$missing $r:settings"
  if [ "$FAB_OS" = macos ]; then
    for p in "$hpd" "$hpr"; do
      case $p in "$T"/hp/*|"$RT"/hp/*) rules $T/hp/$r.json deny | grep -qxF "Edit(/$p/**)" || missing="$missing $r:$p" ;; *) missing="$missing $r:no-folder" ;; esac
    done
  else
    rules $T/hp/$r.json deny | grep -qE "iTerm2|DynamicProfiles|fabrikito-tt\.json" && missing="$missing $r:has-one"
  fi
done
if [ "$FAB_OS" = macos ]; then
  [ -z "$missing" ] && [ "$hpd" != "$hpr" ] && [ ! -e $T/hp/Library ] && ok "every seat has an Edit deny on iTerm2's DynamicProfiles folder and everything in it, the team's profile included, in both spellings, and settings makes no folder for it (#427)" || { bad "the Edit deny on iTerm2's DynamicProfiles folder:$missing"; rules $T/hp/w1.json deny | grep -E "iTerm2|fabrikito-" | head -3; }
else
  [ -z "$missing" ] && [ -z "$(ls -A $T/hp | grep -v '\.json$' | grep -v '\.err$')" ] && ok "on Linux no seat has a deny for an iTerm2 profile: there is none (#427)" || bad "an iTerm2 profile deny on Linux:$missing"
fi
# The main checkout's shared git hooks and config, which git runs or reads in every worktree and in the
# owner's own checkout (#590): an Edit deny on each for every seat, in both spellings. The * in
# worktrees/*/ is a glob over each linked worktree's folder, so it is not escaped. The rest of .git/
# (objects, refs, each worktree's HEAD and index) stays open to the Edit tool, as git itself is.
missing=""
for s in em w1; do
  for r in "$T" "$RT"; do
    for p in "$r/repo/.git/hooks/**" "$r/repo/.git/config" "$r/repo/.git/config.worktree" "$r/repo/.git/worktrees/*/config.worktree"; do
      rules $T/state/settings/$s.json deny | grep -qxF "Edit(/$p)" || missing="$missing $s:$p"
    done
  done
done
[ "$T" != "$RT" ] && [ -z "$missing" ] && ok "em.json, w1.json: Edit deny on the main checkout's .git/hooks, config, config.worktree and worktrees/*/config.worktree, both spellings (#590)" \
  || { bad "the main checkout's .git denies missing:$missing"; rules $T/state/settings/w1.json deny | grep -F '/.git/'; }
rules $T/state/settings/w1.json deny | grep -E "^Edit\(/($RT|$T)/repo/\.git(/\*\*|/worktrees/\*\*|/objects|/refs)?\)$" \
  && bad "a deny covers all of the main checkout's .git/, its worktrees/, objects or refs" || ok "no deny covers all of the main checkout's .git/, its worktrees/, objects or refs (#590)"
# git's other shared files under the main checkout's .git/ (#599): each submodule's hooks and config, at any depth
# under modules/ (a nested submodule's git folder is modules/<a>/modules/<b>), and each linked worktree's commondir
# and gitdir files, which tell git where the shared repository and the worktree are. Every seat, both spellings.
missing=""
for s in em w1; do
  for r in "$T" "$RT"; do
    for p in "$r/repo/.git/modules/**/hooks/**" "$r/repo/.git/modules/**/config" "$r/repo/.git/worktrees/*/commondir" "$r/repo/.git/worktrees/*/gitdir"; do
      rules $T/state/settings/$s.json deny | grep -qxF "Edit(/$p)" || missing="$missing $s:$p"
    done
  done
done
[ "$T" != "$RT" ] && [ -z "$missing" ] && ok "em.json, w1.json: Edit deny on each submodule's hooks and config under .git/modules/, and each worktree's commondir and gitdir, both spellings (#599)" \
  || { bad "the main checkout's submodule and worktree-link denies missing:$missing"; rules $T/state/settings/w1.json deny | grep -F '/.git/'; }
rules $T/state/settings/w1.json deny | grep -E "^Edit\(/($RT|$T)/repo/\.git/modules(/\*\*)?\)$" \
  && bad "a deny covers all of the main checkout's .git/modules/" || ok "no deny covers all of the main checkout's .git/modules/ (#599)"
# A main checkout whose .git is a file (#599): a clone made with --separate-git-dir, or a checkout that is itself a
# worktree or a submodule. The denies name <repo.path>/.git/..., which is not where git keeps that repository, so
# check says so, naming the .git file and the git folder it points to. Written by hand, no git run; the repository
# folder is there, the checkout's seats are project seats, as no worktree is made. A checkout with a .git folder
# (the test team's) gets no such note.
G=$T/g599
mkdir -p $G/state $G/main $G/sep.git $G/p1 && printf 'gitdir: %s\n' "$G/sep.git" > $G/main/.git || bad "g599: fixtures"
cat > $G/team.yaml <<Y
team: tg
repo: { path: $G/main, github: local/origin.git, base: origin/main }
project: { name: TestBoard, url: "https://github.com/users/x/projects/9" }
storage: { volume: $VOL, root: $ROOT }
sessions: { tmux_server: default, prefix: tg }
prompts: { common: $SRC/roles/common.md }
roles:
  p1: { title: P1, workdir: { type: project, path: $G/p1 }, prompt_text: "p" }
Y
gchk=$(TEAM_STATE_DIR=$G/state $S -c $G/team.yaml check 2>&1)
echo "$gchk" | grep -F "note: the main checkout's .git ($G/main/.git) is a file" | grep -qF "($G/sep.git)" \
  && ok "check: a main checkout whose .git is a file gets a note naming it and the git folder it points to (#599)" \
  || { bad "check: no note for a main checkout whose .git is a file"; echo "$gchk" | grep -n -i -E 'note|warning|git'; }
# A main checkout that is itself a linked worktree (tl on #610): its .git file names <repo>/.git/worktrees/<name>,
# whose commondir file names the repository's git folder, where git keeps the hooks and config (as
# `git rev-parse --git-path hooks` shows). The note names that folder, not the worktree's own. And a gitdir line
# with a NUL byte, which no path can hold, gives a note, not a stack trace.
mkdir -p $G/c/.git/worktrees/m $G/m $G/z && printf '../..\n' > $G/c/.git/worktrees/m/commondir \
  && printf 'gitdir: %s\n' "$G/c/.git/worktrees/m" > $G/m/.git && printf 'gitdir: a\000b\n' > $G/z/.git || bad "g599: worktree and NUL fixtures"
for r in m z; do sed "s#^repo: { path: $G/main,#repo: { path: $G/$r,#" $G/team.yaml > $G/team-$r.yaml; done
gchk_m=$(TEAM_STATE_DIR=$G/state $S -c $G/team-m.yaml check 2>&1); gchk_z=$(TEAM_STATE_DIR=$G/state $S -c $G/team-z.yaml check 2>&1)
echo "$gchk_m" | grep -F "note: the main checkout's .git ($G/m/.git) is a file" | grep -qF "($G/c/.git)" \
  && ! echo "$gchk_m" | grep -F "note: the main checkout's .git" | grep -qF "($G/c/.git/worktrees/m)" \
  && ok "check: a main checkout that is a linked worktree gets a note naming the repository's git folder from commondir, not the worktree's (#599)" \
  || { bad "check: the note for a main checkout that is a linked worktree"; echo "$gchk_m" | grep -n -i -E 'note|\.rb:'; }
echo "$gchk_z" | grep -qF "note: the main checkout's .git ($G/z/.git)" && ! echo "$gchk_z" | grep -qE '\.rb:[0-9]+:in' \
  && ok "check: a .git file whose gitdir line holds a NUL byte gives a note and no stack trace (#599)" \
  || { bad "check: a .git file with a NUL byte in its gitdir line"; echo "$gchk_z" | grep -n -i -E 'note|\.rb:|error'; }
rules $T/state/settings/em.json deny | grep -qxF "Edit(/$RT/proj/.claude/settings.json)" && ok "em.json: protects em's own workdir settings" || bad "em.json: workdir settings deny"
esc=$(TEAM_STATE_DIR='/tmp/sf-e2e-no[such]*dir' ruby $SRC/lib/team_config.rb $T/team.yaml settings em | ruby -rjson -e 'puts JSON.parse(STDIN.read)["permissions"]["deny"]' | grep "sf-e2e-no")
echo "$esc" | grep -qxF "Edit(/$RTMP/sf-e2e-no\\[such\\]\\*dir/settings/**)" &&echo "$esc" | grep -qxF 'Edit(//tmp/sf-e2e-no\[such\]\*dir/settings/**)' && ok "glob characters in a protected path are escaped" || { bad "glob escaping"; echo "$esc"; }
base_rules='Bash(git push * main)
Bash(git push * main *)
Bash(git push *:main)
Bash(git push *:main *)
Bash(git push *+main)
Bash(git push *+main *)
Bash(git push */main)
Bash(git push */main *)'
[ "$(rules $T/state/settings/em.json ask | grep '^Bash(git push ')" = "$base_rules" ] && ok "ask on any push to the base branch (main, from origin/main): the 8 patterns" || { bad "base-branch ask"; rules $T/state/settings/em.json ask; }
# The same 8 shapes for a push written from another folder, `git -C <dir> push` (#346): the form the writer
# prompt gives for a docs clone outside the seat's working directory. After the 8 above, which stay as they were.
base_c=$(echo "$base_rules" | sed 's/^Bash(git push /Bash(git -C * push /')
[ "$(rules $T/state/settings/em.json ask | grep -E '^Bash\(git (push|-C) ')" = "$base_rules"$'\n'"$base_c" ] && [ "$(echo "$base_c" | grep -c '^Bash(git -C \* push ')" = 8 ] \
  && ok "ask on a push to the base branch written git -C <dir> push: 8 more patterns, after the 8 kept as they were" || { bad "base-branch ask with git -C"; rules $T/state/settings/em.json ask; }
chk=$($S -c $T/team.yaml check 2>&1)
# The test team's main checkout has a .git folder: no note about it (#599, the case with a .git file is above).
echo "$chk" | grep -qF "note: the main checkout's .git" && bad "check: a note about the main checkout's .git for a .git folder" \
  || ok "check: no note about the main checkout's .git when it is a folder (#599)"
# check names the fabrikito checkout the team runs from and its commit (#189): a team pinned to a
# release runs from its own checkout. Not read from $SRC, which may be an export with no .git (tl on
# #191): a throwaway git checkout of copied files, with a lightweight tag (plain describe skips one),
# then a change to a tracked file (-dirty). The team file in teams/ is untracked, so not dirty.
mkdir -p $T/ginst/teams && cp -R $SRC/fabrikito $SRC/lib $SRC/roles $SRC/plugin $T/ginst/ && echo tracked > $T/ginst/VERSION
gq() { git -C $T/ginst -c user.name=e2e -c user.email=e2e@example.invalid -c commit.gpgsign=false "$@" >/dev/null 2>&1; }
gq init -q && gq add -A && gq commit -q -m release && gq tag v9.8.7 && cp $T/team.yaml $T/ginst/teams/team.yaml
gl=$($T/ginst/fabrikito -c $T/ginst/teams/team.yaml check 2>&1 | grep "^install ")
echo changed >> $T/ginst/VERSION
gd=$($T/ginst/fabrikito -c $T/ginst/teams/team.yaml check 2>&1 | grep "^install ")
[ "$gl" = "install   : $T/ginst at v9.8.7" ] && [ "$gd" = "install   : $T/ginst at v9.8.7-dirty" ] \
  && ok "check: the install line names the fabrikito checkout and its tag (lightweight), with -dirty after a change" || { bad "check: install line in a git checkout"; echo "clean: $gl"; echo "dirty: $gd"; }
# The tag's name is the checkout's to give, and git takes a format character in one (U+202E here; a control
# character it refuses): the install line shows it escaped, as it shows the folder (#778). A second commit
# with a tag of its own, so that describe names that tag and no other.
gi_rlo=$'\342\200\256'; gi_k="check: the install line shows a format character in the tag's name escaped (#778)"
if ! gq add -A || ! gq commit -q -m next; then
  # Not a skip (#790): a setup that cannot make the commit to tag says nothing about what git takes as a tag.
  bad "check: install line with U+202E in the tag's name: the commit to tag could not be made"
elif gq tag "v9${gi_rlo}8"; then
  gu=$($T/ginst/fabrikito -c $T/ginst/teams/team.yaml check 2>&1 | grep "^install ")
  [ "$gu" = "install   : $T/ginst at v9\\xE2\\x80\\xAE8" ] && ok "$gi_k" || { bad "check: install line with U+202E in the tag's name"; echo "$gu" | LC_ALL=C cat -v; }
else
  skip "$gi_k" "git here takes no tag whose name holds U+202E"
fi
# fabrikito is copied, not linked: a link to the file is the real install (#263), so a linked file would make $SRC the install.
mkdir -p $T/linst/teams; cp $SRC/fabrikito $T/linst/fabrikito; for p in lib roles plugin; do ln -s $SRC/$p $T/linst/$p; done; cp $T/team.yaml $T/linst/teams/team.yaml
$T/linst/fabrikito -c $T/linst/teams/team.yaml check 2>&1 | grep -qxF "install   : $T/linst (not a git checkout)" && ok "check: an install outside any git checkout says so" || { bad "check: install line outside git"; $T/linst/fabrikito -c $T/linst/teams/team.yaml check 2>&1 | grep -E "^(install|error)"; }
echo "$chk" | grep -qxF "bootstrap : $T/bin/boot (run in each new worktree before its seat starts)" && echo "$chk" | grep -qxF "copy      : .env.local, conf/dev.json, missing.txt (from the main checkout into each new worktree)" && ok "check: bootstrap and copy lines" || { bad "check: bootstrap and copy lines"; echo "$chk" | grep -E "^(bootstrap|copy) "; }
echo "$chk" | grep -qE "^em +Manager .* bypassPermissions " && echo "$chk" | grep -qE "^w1 +Worker One .* default " && ok "check: MODE column per role" || { bad "check MODE column"; echo "$chk"; }
echo "$chk" | grep -qE "^w1 +Worker One +tt-w1 +sonnet +low " && echo "$chk" | grep -qE "^em +Manager +tt-em +\(inherit\) +\(inherit\) " \
  && ok "check: MODEL and EFFORT columns per role (a role's own, or inherit)" || { bad "check MODEL/EFFORT columns"; echo "$chk"; }
# The held-message warning is read from a check with an empty config folder of its own: check reports a
# crossSessionInbound in the user's settings instead (#826), and the run clears CLAUDE_CONFIG_DIR, not HOME.
hchk=$(CLAUDE_CONFIG_DIR=$T/cfg826-none $S -c $T/team.yaml check 2>&1)
echo "$hchk" | grep -qF "warning: seat-to-seat messages will be held. Prompting for permissions: w1 (default). Bypassing them: em (bypassPermissions), w2 (bypassPermissions)." && ok "check: a team whose seats fall into both message classes is warned, naming each" || { bad "check: held-message warning on the mixed test team"; echo "$hchk" | grep -A2 "^warning"; }
sect() { echo "$chk" | sed -n "/^\[$1\]/,/^\[/p"; }
sect w1 | grep -qF "deny : Read(//**/.env), Bash(touch tt-deny*), Bash(gh pr merge *)" && ok "check: w1's merged deny list" || { bad "check w1 deny"; sect w1; }
sect em | grep -qF "allow rules have no effect in bypassPermissions" && ! sect w1 | grep -qF "no effect in bypassPermissions" && ok "check: bypass note on em only" || { bad "check bypass note"; sect em; }
# What the push asks catch, through matching_rules (the launcher's reading of a rule; Claude Code's own is
# a live check), #346: a push of main written with git -C, in each shape, and the plain form as before.
pa() { TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team.yaml matching_rules w1 "$1"; }
pa_asked() { local c=$1 want=$2; [ "$(pa "$c")" = "ask Bash($want)" ] && ok "push ask: $c" || { bad "push ask not as expected: $c"; pa "$c"; }; }
pa_asked 'git -C /tmp/docs.x push origin main' 'git -C * push * main'
pa_asked 'git -C /tmp/docs.x push origin main --tags' 'git -C * push * main *'
pa_asked 'git -C /tmp/docs.x push origin HEAD:main' 'git -C * push *:main'
pa_asked 'git -C /tmp/docs.x push -f origin +main' 'git -C * push *+main'
pa_asked 'git -C /tmp/docs.x push origin feature:refs/heads/main' 'git -C * push */main'
pa_asked 'git push origin main' 'git push * main'
pa_asked 'git push origin HEAD:main' 'git push *:main'
# A known false match (docs/safety.md): a commit in a -C clone whose message names a push to main, with more
# text after, is asked too; the writer prompt commits there with -F <file>.
pa_asked 'git -C /tmp/docs.x commit -m "docs: say how to push to main and why"' 'git -C * push * main *'
# The same for any git -C command with push and then main later in it (tl on #413), written instead as docs/safety.md says.
pa_asked 'git -C /tmp/docs.x stash push -m "wip before merging main into it"' 'git -C * push * main *'
pa_asked 'git -C /tmp/docs.x log --grep push origin/main' 'git -C * push */main'
# Not asked: another branch, a branch whose name only ends in main, and the commands a writer runs in a clone.
# A bare git -C <dir> push names no branch, and is not caught (docs/safety.md).
for c in 'git -C /tmp/docs.x push origin issue-12-docs:issue-12-docs' 'git -C /tmp/docs.x push origin maintenance' 'git -C /tmp/docs.x push origin domain' \
  'git -C /tmp/docs.x remote -v' 'git -C /tmp/docs.x commit -F /tmp/docs.x.msg' 'git -C /tmp/docs.x push' \
  'git -C /tmp/docs.x stash push -m "wip"' "git -C /tmp/docs.x log --grep '[p]ush' origin/main" 'git -C /tmp/docs.x log origin/main --grep push'; do
  [ -z "$(pa "$c")" ] && ok "no push ask: $c" || { bad "push ask on: $c"; pa "$c"; }
done
# The example team file's em asks on a force push written with git -C too (sec on #413); a plain -C push is not asked.
exfp() { TEAM_STATE_DIR=$T/exfp ruby $SRC/lib/team_config.rb $SRC/teams/example.yaml matching_rules em "$1"; }
mkdir -p $T/exfp
[ "$(exfp 'git -C /tmp/d push --force origin x')" = 'ask Bash(git -C * push --force*)' ] && [ "$(exfp 'git -C /tmp/d push -f origin x')" = 'ask Bash(git -C * push -f*)' ] \
  && [ "$(exfp 'git -C /tmp/d push origin x --force-with-lease')" = 'ask Bash(git -C * push * --force*)' ] && [ "$(exfp 'git -C /tmp/d push origin +x')" = 'ask Bash(git -C * push * +*)' ] \
  && [ -z "$(exfp 'git -C /tmp/d push origin x')" ] && [ "$(exfp 'git push --force origin x')" = 'ask Bash(git push --force*)' ] \
  && ok "the example team file's em asks on a force push written git -C <dir> push, and not on a plain one" || { bad "example em force-push asks with git -C"; exfp 'git -C /tmp/d push --force origin x'; }
sect em | grep -F "added: " | grep -qF ", ask on 16 push-to-main patterns" && ok "check: the added line counts the 16 push-to-main asks" || { bad "check: push-to-main ask count"; sect em | grep -F "added: "; }
echo "--- generated settings: a deny on a typed tmux kill-server or kill-session (#308), its short forms and pkill and killall tmux (#358)"
# Either command, typed by a seat, can end other seats, or every team on the machine. Every seat gets
# a deny on both, whatever its mode (em bypasses, w1 prompts): in the settings up wrote, and in what
# the builder gives w2, which has not started yet. The patterns: the command alone or with arguments
# after it (-t), with options before it (-S, -L), and each of those behind env, which Claude Code does
# not strip before it matches. All start at the command word. Each command is listed with every short
# form tmux takes for it (#358): kill-ser to kill-server, kill-ses to kill-session.
tk_spell='kill-server kill-serve kill-serv kill-ser kill-session kill-sessio kill-sessi kill-sess kill-ses'
tk_want=$(for p in 'tmux' 'env tmux' 'env * tmux'; do for k in $tk_spell; do printf 'Bash(%s %s)\nBash(%s %s *)\nBash(%s * %s)\nBash(%s * %s *)\n' "$p" "$k" "$p" "$k" "$p" "$k" "$p" "$k"; done; done)
tk_rules() { grep -E '^Bash\((tmux|env) '; }
tk_miss=""
for r in em w1; do [ "$(rules $T/state/settings/$r.json deny | tk_rules)" = "$tk_want" ] || tk_miss="$tk_miss $r"; done
[ "$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team.yaml settings w2 | ruby -rjson -e 'puts JSON.parse(STDIN.read)["permissions"]["deny"]' | tk_rules)" = "$tk_want" ] || tk_miss="$tk_miss w2"
[ -z "$tk_miss" ] && [ "$(echo "$tk_want" | wc -l | tr -d ' ')" = 108 ] && ok "deny on tmux kill-server and kill-session in every seat's settings: the 108 patterns, short forms included" || { bad "tmux kill deny missing or different for:$tk_miss"; rules $T/state/settings/em.json deny | tk_rules; }
# The 24 patterns of #308, written out as they were, each still in every seat's deny: the short forms
# are added to them, and none is dropped or reworded.
tk_old=$(for p in 'tmux' 'env tmux' 'env * tmux'; do for k in kill-server kill-session; do printf 'Bash(%s %s)\nBash(%s %s *)\nBash(%s * %s)\nBash(%s * %s *)\n' "$p" "$k" "$p" "$k" "$p" "$k" "$p" "$k"; done; done)
tk_lost=""; for r in em w1; do d=$(rules $T/state/settings/$r.json deny); while IFS= read -r x; do printf '%s\n' "$d" | grep -qxF "$x" || tk_lost="$tk_lost $r:$x"; done <<< "$tk_old"; done
[ -z "$tk_lost" ] && [ "$(echo "$tk_old" | wc -l | tr -d ' ')" = 24 ] && ok "each of the 24 tmux kill patterns of #308 is still in every seat's deny" || bad "a #308 tmux kill pattern is gone:$tk_lost"
# A signal to the tmux process ends the same server (#358): pkill and killall with tmux as a whole word,
# at the command word, with no env forms. Both take other patterns or names, and options, after tmux too.
pk_want='Bash(pkill tmux)
Bash(pkill tmux *)
Bash(pkill * tmux)
Bash(pkill * tmux *)
Bash(killall tmux)
Bash(killall tmux *)
Bash(killall * tmux)
Bash(killall * tmux *)'
pk_miss=""; for r in em w1; do [ "$(rules $T/state/settings/$r.json deny | grep -E '^Bash\((pkill|killall) ')" = "$pk_want" ] || pk_miss="$pk_miss $r"; done
[ -z "$pk_miss" ] && ok "deny on pkill and killall tmux in every seat's settings: the 8 patterns" || { bad "pkill or killall tmux deny missing or different for:$pk_miss"; rules $T/state/settings/em.json deny | grep -E '^Bash\((pkill|killall) '; }
tk_soft=""; for r in em w1; do for l in ask allow; do rules $T/state/settings/$r.json $l | grep -qE 'kill-se[rs]|^Bash\((pkill|killall) ' && tk_soft="$tk_soft $r.$l"; done; done
[ -z "$tk_soft" ] && ok "no seat has an ask or an allow on tmux kill-server or kill-session, or on pkill or killall" || bad "tmux kill rule in a weaker list:$tk_soft"
# What the patterns catch, through matching_rules (the launcher's reading of a rule, as the
# permissions docs describe it; how Claude Code itself reads a typed command is a live check).
tk_nl=$'\n'
tk() { TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team.yaml matching_rules w1 "$1"; }
tk_caught() { local c=$1 want="" r; shift; for r in "$@"; do want="$want${want:+$tk_nl}deny Bash($r)"; done
  [ "$(tk "$c")" = "$want" ] && ok "tmux kill caught: $c" || { bad "tmux kill not caught as expected: $c"; tk "$c"; }; }
tk_caught 'tmux kill-server' 'tmux kill-server' 'tmux kill-server *'
tk_caught 'tmux kill-session' 'tmux kill-session' 'tmux kill-session *'
tk_caught 'tmux kill-session -t =tt-em' 'tmux kill-session *'
tk_caught 'tmux -L other kill-server' 'tmux * kill-server'
tk_caught 'tmux -S /tmp/x/sock kill-server' 'tmux * kill-server'
tk_caught 'tmux -S /tmp/x/sock kill-session -t a' 'tmux * kill-session *'
tk_caught 'tmux -L other kill-session' 'tmux * kill-session'
tk_caught 'env tmux kill-server' 'env tmux kill-server' 'env tmux kill-server *'
tk_caught 'env -u TMUX tmux kill-server' 'env * tmux kill-server'
tk_caught 'env -u TMUX tmux kill-session -t a' 'env * tmux kill-session *'
tk_caught 'env TMUX_TMPDIR=/tmp/x tmux -L y kill-server' 'env * tmux * kill-server'
tk_caught 'env TMUX_TMPDIR=/tmp/x tmux -L y kill-session -t z' 'env * tmux * kill-session *'
# Each short form, alone, with options before it, and with options and arguments behind env (#358).
for k in kill-serve kill-serv kill-ser kill-sessio kill-sessi kill-sess kill-ses; do
  tk_caught "tmux $k" "tmux $k" "tmux $k *"
  tk_caught "tmux -L other $k" "tmux * $k"
  tk_caught "env -u TMUX tmux -S /tmp/x/sock $k -t a" "env * tmux * $k *"
done
tk_caught 'env tmux kill-ses -t a' 'env tmux kill-ses *'
tk_caught 'pkill tmux' 'pkill tmux' 'pkill tmux *'
tk_caught 'pkill tmux node' 'pkill tmux *'
tk_caught 'pkill tmux -f' 'pkill tmux *'
tk_caught 'pkill -9 tmux node' 'pkill * tmux *'
tk_caught 'pkill -f tmux' 'pkill * tmux'
tk_caught 'pkill -9 -x tmux' 'pkill * tmux'
tk_caught 'killall tmux' 'killall tmux' 'killall tmux *'
tk_caught 'killall tmux -v' 'killall tmux *'
tk_caught 'killall -9 tmux' 'killall * tmux'
tk_caught 'killall -s KILL tmux -v' 'killall * tmux *'
# A known false match (docs/safety.md): behind env, a command that only names tmux and a covered word is
# denied too, as live-env's run with tmux kill-session after it is. Without env it is not (below).
tk_caught 'env -u TMUX test/live-env.sh run /tmp/sf-live.abc tmux kill-session -t =lt-em' 'env * tmux kill-session *'
# A deny with a wildcard before the command word would also stop a seat from reading or writing about
# these commands, and from the ways it is told to use instead (tl on #308). tmux is a whole word to
# pkill and killall: another program whose name starts with it is not caught (#358). tmux refuses
# kill-s and kill-se as ambiguous, so they are not listed.
for c in 'grep -rn "tmux kill-server" docs test' 'git log --grep "tmux kill-session"' 'git commit -m "docs: tmux kill-server is denied for a seat"' \
  '# tmux kill-server' 'echo "tmux kill-session -t a"' 'tmux ls' 'tmux has-session -t =tt-em' 'env -u TMUX tmux -L y ls' \
  'test/live-env.sh down /tmp/sf-live.abc' 'test/live-env.sh run /tmp/sf-live.abc tmux kill-session -t =lt-em' './fabrikito -c /tmp/t.yaml down --yes' \
  'pkill node' 'pkill -f tmuxinator' 'killall tmuxinator' 'killall -9 tmuxinator' 'grep -rn pkill lib' 'grep -n "killall tmux" docs/safety.md' \
  'git commit -m "fix: pkill tmux and killall tmux and tmux kill-ser are denied"' 'tmux kill-s' 'tmux kill-se' 'env -u TMUX TEST_VOLUME=/Volumes/x test/e2e.sh'; do # portable-ok: a command line as text, matched against the rules
  [ -z "$(tk "$c")" ] && ok "not caught by a tmux kill deny: $c" || { bad "caught by a rule: $c"; tk "$c"; }
done
# A team's own ask or allow on one of these patterns would do nothing under the deny, so it is refused,
# like any rule a stronger one makes useless. Its own deny on one is the same rule twice, and is accepted.
reject "a team ask on a tmux kill pattern, which the launcher's deny makes useless" 'permission rule "Bash(tmux kill-server *)" in team ask has no effect: fabrikito deny has the same rule' "" "$(rule ask '"Bash(tmux kill-server *)"')"
reject "a role allow on a tmux kill pattern, which the launcher's deny makes useless" 'permission rule "Bash(tmux * kill-session *)" in roles.em allow has no effect: fabrikito deny has the same rule' "" "" ', permissions: { allow: ["Bash(tmux * kill-session *)"] }'
reject "a team ask on pkill tmux, which the launcher's deny makes useless" 'permission rule "Bash(pkill tmux)" in team ask has no effect: fabrikito deny has the same rule' "" "$(rule ask '"Bash(pkill tmux)"')"
accept "a team deny on a tmux kill pattern the launcher adds too" "" "$(rule deny '"Bash(tmux kill-session *)"')"
tk_chk=""; for r in em w1 w2; do sect $r | grep -F "added: " | grep -qF ", deny on 108 tmux kill-server and kill-session patterns, short forms included, and 8 pkill and killall tmux patterns" || tk_chk="$tk_chk $r"; done
[ -z "$tk_chk" ] && ok "check: every seat's added line names the tmux kill deny, and pkill and killall" || { bad "check: no tmux kill deny in the added line of:$tk_chk"; sect em | grep -F "added: "; }
# Claude Code's auto-updater reinstalls its package under running seats, and macOS then loses
# track of the seat's process (#50): every seat starts with it off, in the launch script and in its
# settings, and nothing else in the tmux server gets the variable.
grep -qx "em DISABLE_AUTOUPDATER=1" $T/env.log && grep -qx "w1 DISABLE_AUTOUPDATER=1" $T/env.log && ok "seats run with DISABLE_AUTOUPDATER=1 in their environment" || { bad "seat environment"; cat $T/env.log; }
noenv=""; for r in em w1; do ruby -rjson -e 'exit(JSON.parse(File.read(ARGV[0])).dig("env", "DISABLE_AUTOUPDATER") == "1" ? 0 : 1)' $T/state/settings/$r.json || noenv="$noenv $r"; done
[ -z "$noenv" ] && ok "every seat's settings set env DISABLE_AUTOUPDATER=1" || bad "settings without env DISABLE_AUTOUPDATER=1:$noenv"
! tmux show-environment -g DISABLE_AUTOUPDATER >/dev/null 2>&1 && ! tmux show-environment -t '=tt-em:' DISABLE_AUTOUPDATER >/dev/null 2>&1 && ok "the variable is not in the tmux server's or the session's environment (other programs there are unaffected)" || bad "DISABLE_AUTOUPDATER leaked into tmux's environment"
# Auto memory is shared by every worktree of the repo and loads into every session there (#71): it
# is off in every seat unless the team file turns it on (w2 has auto_memory: true).
grep -qx "em CLAUDE_CODE_DISABLE_AUTO_MEMORY=1" $T/env.log && grep -qx "w1 CLAUDE_CODE_DISABLE_AUTO_MEMORY=1" $T/env.log && ok "auto memory: em and w1 run with CLAUDE_CODE_DISABLE_AUTO_MEMORY=1" || { bad "auto memory: seat environment"; grep AUTO_MEMORY $T/env.log; }
[ "$(am < $T/state/settings/em.json)" = 'false "1"' ] && [ "$(am < $T/state/settings/w1.json)" = 'false "1"' ] && ok "auto memory: off by default in the generated settings (autoMemoryEnabled false, env CLAUDE_CODE_DISABLE_AUTO_MEMORY=1)" || { bad "auto memory: default settings"; am < $T/state/settings/em.json; am < $T/state/settings/w1.json; }
# Agent teams (#12) are off in every seat the team file does not turn them on for: the variable is 0 in the seat's
# settings, which outrank the owner's, so a 1 in the owner's settings or shell does not reach the seat; no teammateMode.
at12f=""; for r in em w1; do
  [ "$(ruby -rjson -e 's = JSON.parse(File.read(ARGV[0])); puts [s.dig("env", "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS").inspect, s.key?("teammateMode")].join(" ")' $T/state/settings/$r.json)" = '"0" false' ] || at12f="$at12f $r"
done
[ -z "$at12f" ] && ok "agent teams: off by default in em's and w1's generated settings (env CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=0, no teammateMode) (#12)" || bad "agent teams: default settings (#12):$at12f"
$S -c $T/team.yaml check >/dev/null 2>&1 && [ "$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team.yaml settings w2 | am)" = 'nil nil' ] && ok "auto memory: auto_memory: true leaves both unset, so Claude Code's own settings decide" || { bad "auto memory: w2 settings"; TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team.yaml settings w2; }
grep -qx "export CLAUDE_CODE_DISABLE_AUTO_MEMORY=1" $T/state/launch/em.sh && grep -qx "export CLAUDE_CODE_DISABLE_AUTO_MEMORY=1" $T/state/launch/w1.sh && ok "auto memory: the launch script exports the variable" || { bad "auto memory: launch scripts"; grep -H AUTO_MEMORY $T/state/launch/*.sh; }
echo "$chk" | grep -qE "^em .* off +- " && echo "$chk" | grep -qE "^w1 .* off +on-stop " && echo "$chk" | grep -qE "^w2 .* \(inherit\) +- " && ok "check: MEMORY column (off for em and w1, (inherit) for w2)" || { bad "check MEMORY column"; echo "$chk" | grep -E "^(ROLE|em|w1|w2) "; }
# Seats run the team's own copy of claude, made by up, never the shared install (#50).
# Its folder names the version and the platform, the os and the machine (#704): a copy carried from a host of
# another platform has a folder of its own, never the path of this host's copy.
CK=claude-9.9.9-$FAB_OS-$FAB_ARCH
CP=$T/state/bin/$CK/claude
[ -x $CP ] && grep -qx "em $CP" $T/bin.log && grep -qx "w1 $CP" $T/bin.log && ok "seats run the team's copy of claude ($CP), made by up" || { bad "seats' claude copy"; cat $T/bin.log; ls -la $T/state/bin 2>&1; }
! grep -qF -e "$T/bin/claude" -e "$RT/bin/claude" $T/state/launch/em.sh $T/state/launch/w1.sh && grep -qF "$CP" $T/state/launch/em.sh && ok "the launch script names the copy, never the shared install" || { bad "launch script claude path"; grep claude_bin $T/state/launch/em.sh; }
# How up made the copy: an APFS clone on macOS; a copy on Linux, where check cannot tell a reflink (lib/platform.sh).
[ "$FAB_OS" = macos ] && cpy=clone || cpy=copy
echo "$chk" | grep -qF "claude    : $RT/bin/claude, version 9.9.9" && echo "$chk" | grep -qF "$T/state/bin/$CK ($cpy): em w1" && ok "check: the shared claude, its version, and each copy with the seats running it" || { bad "check: claude lines"; echo "$chk" | grep -A3 "^claude"; }
# The shared install is replaced the way npm does it (a new file in its place): the seats keep theirs.
# The new file is built under the name claude, so its bytes are the old one's, as a reinstall of the
# same version brings: cc writes the output's name into the binary's ad hoc signature, and up refuses a
# copy that differs from the shared file (#208).
mkdir -p $T/cc && cc -o $T/cc/claude $T/c.c && mv $T/cc/claude $T/bin/claude
$S -c $T/team.yaml status | grep -E "^em " | grep -qF "$RT/state/bin/$CK/claude" && ok "status: after the shared claude is replaced, em still runs its intact copy" || { bad "status after shared replace"; $S -c $T/team.yaml status; }
echo "$chk" | grep -qF "updates   : Claude Code's auto-updater is off in every seat (DISABLE_AUTOUPDATER=1)" && ok "check: says the auto-updater is off in seats" || bad "check: updater line"
# check shows how many heavy runs may hold the run lock at once, and where that number came from (#559):
# the host file run-exclusive.slots in the lock's folder, lowered by FABRIKITO_RUN_SLOTS, or the default.
ck_sf=$(dirname "$FABRIKITO_RUN_LOCK")/run-exclusive.slots; rm -f "$ck_sf"; mkdir -p -m 700 "$(dirname "$ck_sf")" # the lock folder: no run has made it before this area
echo "$chk" | grep -qxF "run lock  : 1 at once (the default: there is no $ck_sf)" \
  && ok "check: the run lock line shows 1 at once by default, naming the host file that would set it" || { bad "check: the run lock line by default"; echo "$chk" | grep "^run lock"; }
echo 2 > "$ck_sf"
ck2=$($S -c $T/team.yaml check 2>&1 | grep '^run lock'); ck1=$(FABRIKITO_RUN_SLOTS=1 $S -c $T/team.yaml check 2>&1 | grep '^run lock')
rm -f "$ck_sf"
[ "$ck2" = "run lock  : 2 at once (from $ck_sf)" ] && [ "$ck1" = "run lock  : 1 at once (FABRIKITO_RUN_SLOTS=1, lowering 2 in $ck_sf)" ] \
  && ok "check: the run lock line shows the number from the host file, and the environment's lower one with what it lowers" || { bad "check: the run lock line with the host file"; echo "$ck2"; echo "$ck1"; }
# In a lock folder its group can write, every run refuses the folder, so check shows that refusal and
# not the file's number (sec on #568).
(umask 077; echo 2 > "$ck_sf"); chmod 770 "$(dirname "$ck_sf")"
ckg=$($S -c $T/team.yaml check 2>&1 | grep '^run lock')
chmod 700 "$(dirname "$ck_sf")"; rm -f "$ck_sf"
echo "$ckg" | grep -qF "$(dirname "$ck_sf") can be written by its group or by others (mode 770), and the lock is never taken in it" && ! echo "$ckg" | grep -qF "at once" \
  && ok "check: the run lock line shows the refusal of a lock folder its group can write, not the number in it" || { bad "check: the run lock line in a folder its group can write"; echo "$ckg"; }
echo "$chk" | grep -qF "add to" && ok "check: says the rules add to the user's and the repo's own settings" || bad "check: add-to note"
# The gate runs as a Stop hook for roles with gate_on_stop (w1) and for no other role. Its group comes first; the
# turn-state recorder (#315) and the access check (#213) are Stop groups of their own after it, checked below.
hook=$(ruby -rjson -e 'j = JSON.parse(File.read(ARGV[0])); h = j.dig("hooks", "Stop", 0, "hooks", 0) || {}; puts [j["hooks"]["Stop"].size, h["type"], h["command"], *h["args"], h["timeout"], j["disableAllHooks"].inspect].join(" | ")' $T/state/settings/w1.json 2>&1)
[ "$hook" = "3 | command | $RSRC/lib/stop_gate.sh | $T/state | w1 | $VOL/$ROOT/team-w1 | make check | 120 | 2 | 150 | false" ] && ok "w1.json: the first Stop group runs stop_gate.sh with state, role, workdir, gate, timeout, max blocks; disableAllHooks false" || { bad "w1 Stop hook"; echo "$hook"; }
# w2 has not started yet at this point (its legacy worktree is refused above): ask the builder.
nostop() { ruby -rjson -e 'j = JSON.parse(STDIN.read); exit(((j["hooks"] || {})["Stop"] || []).flat_map { |g| g["hooks"] || [] }.any? { |h| h["command"].to_s.end_with?("/stop_gate.sh") } ? 1 : 0)'; }
nostop < $T/state/settings/em.json && TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team.yaml settings w2 | nostop && ok "roles without gate_on_stop (em, w2) get no stop gate in their Stop hooks" || bad "a role without gate_on_stop got the stop gate"
# The turn-state recorder (#315): every seat runs lib/turn_state.sh with state, role and the event's own name, on
# SessionStart, UserPromptSubmit, PostToolUse and PostToolUseFailure (no matcher: every tool call of the main
# conversation, failed or not) and Stop and StopFailure (a turn that ends on an API error, tl2 on #869), each a group
# of its own beside the seat's other groups, so one failing costs the other nothing. tshook <event> <index>:
# the event's group count, whether that group has a matcher, its hook count, then its first hook.
tshook() { ruby -rjson -e 'j = JSON.parse(STDIN.read); a = (j["hooks"] || {})[ARGV[0]] || []; g = a[ARGV[1].to_i] || {}; h = g.fetch("hooks", []); x = h[0] || {}
  puts [a.size, g.key?("matcher"), h.size, x["type"], x["command"], *(x["args"] || []), x["timeout"]].join(" | ")' "$1" "$2" 2>&1; }
tsw2=$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team.yaml settings w2)
tsbad=""
for r in em w1 w2; do
  for ev in SessionStart:1:3:start UserPromptSubmit:0:1:prompt PostToolUse:1:2:tool PostToolUseFailure:1:2:tool Stop:0:2:stop StopFailure:0:1:stop Notification:0:1:wait; do
    e=${ev%%:*} rest=${ev#*:}; i=${rest%%:*} rest=${rest#*:}; n=${rest%%:*} name=${rest#*:}
    [ "$r:$e" = w1:Stop ] && i=1 n=3
    if [ $r = w2 ]; then got=$(printf '%s' "$tsw2" | tshook "$e" "$i"); else got=$(tshook "$e" "$i" < $T/state/settings/$r.json); fi
    [ "$got" = "$n | false | 1 | command | $RSRC/lib/turn_state.sh | $T/state | $r | $name | 5" ] || tsbad="$tsbad [$r $e: $got]"
  done
done
[ -z "$tsbad" ] && ok "every seat (em, w1, w2): the turn-state recorder on SessionStart, UserPromptSubmit, PostToolUse, PostToolUseFailure, Stop, StopFailure and Notification (#863), each a group of its own with no matcher, and a gated seat keeps its stop gate beside it (#315)" \
  || bad "the turn-state recorder's hooks (#315):$tsbad"
# The access check (#213): every seat runs lib/access_check.sh on SessionStart (every source) and Stop, with state,
# role, start or stop, and its working folder, each a group of its own after the turn-state recorder's, so a gated
# seat keeps its stop gate's group unchanged and each works without the other.
acbad=""
for r in em w1 w2; do
  case $r in em) wd=$T/proj ;; *) wd=$VOL/$ROOT/team-$r ;; esac
  for ev in SessionStart:2:3:start Stop:1:2:stop; do
    e=${ev%%:*} rest=${ev#*:}; i=${rest%%:*} rest=${rest#*:}; n=${rest%%:*} name=${rest#*:}
    [ "$r:$e" = w1:Stop ] && i=2 n=3
    if [ $r = w2 ]; then got=$(printf '%s' "$tsw2" | tshook "$e" "$i"); else got=$(tshook "$e" "$i" < $T/state/settings/$r.json); fi
    [ "$got" = "$n | false | 1 | command | $RSRC/lib/access_check.sh | $T/state | $r | $name | $wd | 5" ] || acbad="$acbad [$r $e: $got]"
  done
done
# A seat with a temp folder (roles.<id>.tmpdir) has it checked too: the folder is the hook's fifth argument.
sed "s#  w2: { title: Worker Two, #  w2: { title: Worker Two, tmpdir: $VOL/$ROOT/tmp-w2, #" $T/team.yaml > $T/team213.yaml
grep -qF "tmpdir: $VOL/$ROOT/tmp-w2" $T/team213.yaml || acbad="$acbad [the team file with a tmpdir was not made]"
got=$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team213.yaml settings w2 | tshook Stop 1)
[ "$got" = "2 | false | 1 | command | $RSRC/lib/access_check.sh | $T/state | w2 | stop | $VOL/$ROOT/team-w2 | $VOL/$ROOT/tmp-w2 | 5" ] || acbad="$acbad [w2 with a tmpdir: $got]"
[ -z "$acbad" ] && ok "every seat (em, w1, w2): the access check on SessionStart and Stop with state, role, event and working folder (and the temp folder when set), each a group of its own, and a gated seat keeps its stop gate beside it (#213)" \
  || bad "the access check's hooks (#213):$acbad"
# Every seat gets one SessionStart hook (#5), for every start source (no matcher: startup, resume,
# clear and compact), that shows it its progress note, branch and recent commits.
sshook() { ruby -rjson -e 'j = JSON.parse(STDIN.read); a = (j["hooks"] || {})["SessionStart"] || []; h = (a[0] || {}).fetch("hooks", [])[0] || {}
  puts [a.size, (a[0] || {}).key?("matcher"), h["type"], h["command"], *h["args"], h["timeout"]].join(" | ")' 2>&1; }
ss_em=$(sshook < $T/state/settings/em.json); ss_w1=$(sshook < $T/state/settings/w1.json); ss_w2=$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team.yaml settings w2 | sshook)
# The disableAllHooks key is not compared here: for a seat without a gate it follows the settings file
# of whoever runs this, which the settings `up` wrote above were made under. The cases further down
# compare it with a config folder of the run's own named.
[ "$ss_em" = "3 | false | command | $RSRC/lib/session_start.sh | $T/state | em | $T/proj | 10" ] \
  && [ "$ss_w1" = "3 | false | command | $RSRC/lib/session_start.sh | $T/state | w1 | $VOL/$ROOT/team-w1 | 10" ] \
  && [ "$ss_w2" = "3 | false | command | $RSRC/lib/session_start.sh | $T/state | w2 | $VOL/$ROOT/team-w2 | 10" ] \
  && ok "every seat (em, w1, w2): the first SessionStart group runs session_start.sh with state, role, workdir (the second is the turn-state recorder, the third the access check)" || { bad "SessionStart hook"; echo "$ss_em"; echo "$ss_w1"; echo "$ss_w2"; }
# Every seat logs its SendMessage traffic to messages.log (#39): a PostToolUse hook for a message that
# went out and a PostToolUseFailure hook for one that failed, both on SendMessage only, with the log,
# the sender's role, the roles that hold the triage folder (#492: none in this team, which has no sec)
# and the roster's session-to-role map as arguments.
smhook() { ruby -rjson -e 'j = JSON.parse(STDIN.read); h = j["hooks"] || {}
  puts(%w[PostToolUse PostToolUseFailure].map { |e| a = h[e] || []; x = (a[0] || {}).fetch("hooks", [])[0] || {}
    [e, a.size, (a[0] || {})["matcher"], x["type"], x["command"], *x["args"], x["timeout"]].join(" | ") })' 2>&1; }
# PostToolUse and PostToolUseFailure each have a second group, the turn-state recorder's (#315), checked above; the
# SendMessage group stays first.
smwant() { echo "PostToolUse | 2 | SendMessage | command | $RSRC/lib/log_message.sh | $T/state/messages.log | $1 | --triage= | tt-em=em | tt-w1=w1 | tt-w2=w2 | 5"
  echo "PostToolUseFailure | 2 | SendMessage | command | $RSRC/lib/log_message.sh | $T/state/messages.log | $1 | --triage= | tt-em=em | tt-w1=w1 | tt-w2=w2 | 5"; }
sm_em=$(smhook < $T/state/settings/em.json); sm_w1=$(smhook < $T/state/settings/w1.json); sm_w2=$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team.yaml settings w2 | smhook)
[ "$sm_em" = "$(smwant em)" ] && [ "$sm_w1" = "$(smwant w1)" ] && [ "$sm_w2" = "$(smwant w2)" ] \
  && ok "every seat (em, w1, w2): SendMessage logging hooks on PostToolUse and PostToolUseFailure, with log, role and the session map" || { bad "SendMessage logging hooks"; echo "$sm_em"; echo "$sm_w1"; }
# The log holds every native message in full, private reports to the EM included (owner decision on
# #110): every seat but em has a Read deny on it, in both spellings. An accident guard only.
lr=""; w2deny=$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team.yaml settings w2 | ruby -rjson -e 'puts JSON.parse(STDIN.read)["permissions"]["deny"]')
for sp in "$RT" "$T"; do
  rules $T/state/settings/em.json deny | grep -qxF "Read(/$sp/state/messages.log)" && lr="$lr em-denied($sp)"
  rules $T/state/settings/w1.json deny | grep -qxF "Read(/$sp/state/messages.log)" || lr="$lr w1-not-denied($sp)"
  echo "$w2deny" | grep -qxF "Read(/$sp/state/messages.log)" || lr="$lr w2-not-denied($sp)"
done
[ -z "$lr" ] && ok "messages.log: Read denied to w1 and w2 (both spellings), readable by em" || { bad "messages.log read rules:$lr"; rules $T/state/settings/w1.json deny | grep messages; }
# say's records (#212) hold a pasted message until it is submitted: the folder has the log's deny, for the same seats.
sd=""
for sp in "$RT" "$T"; do
  rules $T/state/settings/em.json deny | grep -qxF "Read(/$sp/state/say/**)" && sd="$sd em-denied($sp)"
  rules $T/state/settings/w1.json deny | grep -qxF "Read(/$sp/state/say/**)" || sd="$sd w1-not-denied($sp)"
  echo "$w2deny" | grep -qxF "Read(/$sp/state/say/**)" || sd="$sd w2-not-denied($sp)"
done
[ -z "$sd" ] && ok "say's record folder: Read denied to w1 and w2 (both spellings), readable by em" || { bad "say record read rules:$sd"; }
# The state folder's records no seat writes (#325): the watcher's folder, the team's own tmux folder (socket and
# server.pid), say's records and its refusal log get an Edit deny on every seat, em included, in both spellings.
# The record of a stop (watch/stops/) holds cut command lines of the user's processes (owner decision on #325): a
# Read deny on it for every seat but em, as for the message log.
srd=""
for sp in "$RT" "$T"; do
  for r in em w1 w2; do
    srdd=$(if [ $r = w2 ]; then echo "$w2deny"; else rules $T/state/settings/$r.json deny; fi)
    for rule in "Edit(/$sp/state/watch/**)" "Edit(/$sp/state/tmux/**)" "Edit(/$sp/state/say/**)" "Edit(/$sp/state/say-refusals.log)"; do
      printf '%s\n' "$srdd" | grep -qxF "$rule" || srd="$srd $r-lacks:$rule"
    done
    case $r in
      em) printf '%s\n' "$srdd" | grep -qxF "Read(/$sp/state/watch/stops/**)" && srd="$srd em-denied-stops($sp)" ;;
      *) printf '%s\n' "$srdd" | grep -qxF "Read(/$sp/state/watch/stops/**)" || srd="$srd $r-not-denied-stops($sp)" ;;
    esac
  done
done
[ -z "$srd" ] && ok "watch/, tmux/, say/ and say-refusals.log: Edit denied to every seat (both spellings); the stop records in watch/stops/: Read denied to w1 and w2, readable by em (#325)" \
  || bad "the state records' denies (#325):$srd"
# check names the Read deny for the seats that have it, and keeps it out of the protected-path count.
# w1's team and role denies hold no Edit rule, so its protected paths are its Edit denies but the notes
# and the auto-memory folder (#112) and the triage folder (#138), which check names on their own, and the one
# on the team file's own default state folder (.state/tt under the install), which check names too.
nw1=$(sect w1 | sed -n 's/.*added: Edit deny on \([0-9]*\) protected paths.*/\1/p')
ew1=$(rules $T/state/settings/w1.json deny | grep '^Edit(' | grep -v -e '/state/notes/' -e '/memory/\*\*' -e '/state/triage/\*\*' -e '/\.state/tt/\*\*' | wc -l | tr -d ' ')
sect w1 | grep -F "added: " | grep -qF ", Read deny on the message log" && ! sect em | grep -qF "Read deny on the message log" && [ -n "$nw1" ] && [ "$nw1" = "$ew1" ] \
  && ok "check: w1's added line names the message log Read deny (not counted among its $nw1 protected paths), em's does not" || { bad "check: message log Read deny line (counted $nw1, Edit denies $ew1)"; sect w1; sect em; }
# A seat may write its own note without a prompt (it is outside its working directory), and only its
# own: every other seat's note is denied, as exact paths in both spellings, since a note is put into
# its seat's context at each start.
na=""; for f in em w1; do for o in em w1 w2; do for sp in "$RT" "$T"; do
  if [ $f = $o ]; then rules $T/state/settings/$f.json allow | grep -qxF "Edit(/$sp/state/notes/$o.md)" || na="$na $f-allows-$o($sp)"
    rules $T/state/settings/$f.json deny | grep -qxF "Edit(/$sp/state/notes/$o.md)" && na="$na $f-denies-own($sp)"
  else rules $T/state/settings/$f.json deny | grep -qxF "Edit(/$sp/state/notes/$o.md)" || na="$na $f-denies-$o($sp)"
    rules $T/state/settings/$f.json allow | grep -qF "notes/$o.md" && na="$na $f-allows-other-$o"; fi
done; done; done
rules $T/state/settings/w1.json deny | grep -qF "state/notes/**" && na="$na notes/**-denied"
[ -z "$na" ] && ok "em.json, w1.json: Edit allowed on the seat's own note, denied on every other seat's (both spellings, exact paths)" || { bad "note rules:$na"; rules $T/state/settings/w1.json deny | grep notes; rules $T/state/settings/w1.json allow; }
sect em | grep -qF "Edit deny on the repository's auto-memory folder" && sect w1 | grep -qF "Edit deny on the repository's auto-memory folder" && ! sect w2 | grep -qF "auto-memory folder" && ok "check: names the auto-memory folder deny for em and w1, not for w2" || { bad "check: auto-memory folder"; sect w2; }
sect em | grep -qF "added: Edit deny on" && sect em | grep -qF ", Edit allow on its own progress note and deny on the other seats'" && ! sect em | grep -E "^ +(allow|deny) *:" | grep -qF notes \
  && ok "check: the note allow is listed as added by the launcher, not among the team's allow rules" || { bad "check: note allow line"; sect em; }
echo "--- security-triage record folder (#138)"
# Only the role with id sec writes triage records, in <state>/triage/: it may edit and read the
# folder (outside its working directory, so it would prompt otherwise), em may read it, and every
# other seat is denied both, in both spellings. This team is the test team plus a sec role, and w2
# lists the security-triage skill, which check warns about.
sed 's/^  w2: { title: Worker Two, /  w2: { title: Worker Two, skills: ["fabrikito:security-triage"], /' $T/team.yaml > $T/sec.yaml
echo '  sec: { title: Security, workdir: { type: worktree }, prompt_text: "sec prompt" }' >> $T/sec.yaml
# tset <team file> <role> <list>: that list of the role's generated settings, one rule a line.
tset() { TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb "$1" settings "$2" | ruby -rjson -e 'puts((JSON.parse(STDIN.read)["permissions"] || {})[ARGV[0]] || [])' "$3"; }
tr=""
for r in sec em w1 w2; do
  al=$(tset $T/sec.yaml $r allow); dn=$(tset $T/sec.yaml $r deny)
  for sp in "$RT" "$T"; do
    E="Edit(/$sp/state/triage/**)"; R="Read(/$sp/state/triage/**)"
    has() { printf '%s\n' "$1" | grep -qxF "$2"; }
    case $r in
      sec) has "$al" "$E" && has "$al" "$R" && ! has "$dn" "$E" && ! has "$dn" "$R" || tr="$tr sec($sp)" ;;
      em) has "$al" "$R" && ! has "$al" "$E" && has "$dn" "$E" && ! has "$dn" "$R" || tr="$tr em($sp)" ;;
      *) has "$dn" "$E" && has "$dn" "$R" && ! has "$al" "$E" && ! has "$al" "$R" || tr="$tr $r($sp)" ;;
    esac
  done
done
[ -z "$tr" ] && [ "$T" != "$RT" ] && ok "triage folder: Edit and Read allowed to sec, Read to em (Edit denied), both denied to w1 and w2, both spellings" || { bad "triage folder rules:$tr"; tset $T/sec.yaml sec allow | grep triage; tset $T/sec.yaml w1 deny | grep triage; }
# No deny of sec's (team, role or launcher) covers a file in the folder, nor any of em's Read denies:
# a deny wins over an allow, so one would make the allow do nothing. Each Edit or Read path rule is
# matched as a glob against a record's path, * crossing folders (wider than Claude Code's matching,
# so it errs towards finding a shadow).
shadow() { ruby -e 'tool = ARGV.shift; path = ARGV.shift
  STDIN.read.split("\n").each { |r| m = r.match(/\A(Edit|Read)\(\/(.*)\)\z/) or next
    next if tool == "Read" && m[1] != "Read"
    puts r if File.fnmatch(m[2], path, File::FNM_DOTMATCH) }' "$@"; }
sh=""; for sp in "$RT" "$T"; do
  sh="$sh$(tset $T/sec.yaml sec deny | shadow Any "$sp/state/triage/pr-1.md")$(tset $T/sec.yaml em deny | shadow Read "$sp/state/triage/pr-1.md")"
done
probe=$(printf '%s\n' "Edit(/$RT/state/**)" "Read(//**/.env)" | shadow Any "$RT/state/triage/pr-1.md")
[ -z "$sh" ] && [ "$probe" = "Edit(/$RT/state/**)" ] && ok "triage folder: no deny shadows sec's allows or em's Read allow (the matcher finds a shadow when there is one)" || { bad "triage folder: shadowed allow"; echo "$sh"; echo "probe: $probe"; }
# A team with no sec role has no record folder, and no seat may write one.
nt=""; for r in em w1 w2; do
  al=$(tset $T/team.yaml $r allow); dn=$(tset $T/team.yaml $r deny)
  printf '%s\n' "$al" | grep -qF "Edit(/$RT/state/triage/**)" && nt="$nt $r-edit-allowed"
  printf '%s\n' "$dn" | grep -qxF "Edit(/$RT/state/triage/**)" || nt="$nt $r-edit-not-denied"
  [ $r = em ] || printf '%s\n' "$dn" | grep -qxF "Read(/$RT/state/triage/**)" || nt="$nt $r-read-not-denied"
done
[ -z "$nt" ] && [ -z "$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team.yaml get state.triage_dir)" ] && [ ! -e $T/state/triage ] \
  && ok "triage folder: a team with no sec role gets none (up made none), and every seat is denied writing there" || { bad "triage folder without a sec role:$nt"; ls -la $T/state; }
# The folder is glob-escaped and the ** after it is not.
tesc=$(TEAM_STATE_DIR='/tmp/sf-e2e-no[such]*dir' ruby $SRC/lib/team_config.rb $T/sec.yaml settings sec | ruby -rjson -e 'puts JSON.parse(STDIN.read)["permissions"]["allow"]' | grep triage)
printf '%s\n' "$tesc" | grep -qxF 'Edit(//tmp/sf-e2e-no\[such\]\*dir/triage/**)' && printf '%s\n' "$tesc" | grep -qxF "Read(/$RTMP/sf-e2e-no\\[such\\]\\*dir/triage/**)" \
  && ok "triage folder: glob characters in the state path are escaped, the trailing ** is not" || { bad "triage folder glob escaping"; echo "$tesc"; }
# The skill keeps sec on the tools its allows cover: a Bash write or read of a record would prompt
# outside bypass, which is what the folder's rules exist to prevent (#138, as #90 for the notes).
tr '\n' ' ' < $SRC/plugin/skills/security-triage/SKILL.md | tr -s ' ' | grep -qF "Write and update the record with the Write or Edit tool, and read it with the Read tool, not Bash" \
  && ok "the security-triage skill says to write and read the record with the file tools, not Bash" || bad "the security-triage skill does not say which tools write and read the record"
# check names the rules on each seat's added line, and warns about a role other than sec that lists the skill.
schk=$($S -c $T/sec.yaml check 2>&1); ssect() { echo "$schk" | sed -n "/^\[$1\]/,/^\[/p"; }
ssect sec | grep -F "added: " | grep -qF ", Edit and Read allow on the triage record folder" && ssect em | grep -F "added: " | grep -qF ", Read allow and Edit deny on the triage record folder" \
  && ssect w1 | grep -F "added: " | grep -qF ", Edit and Read deny on the triage record folder" \
  && echo "$schk" | grep -qxF "warning: w2 lists fabrikito:security-triage, but does not hold the triage record folder ($T/state/triage/), so it may not write records there. If it is a security seat, set roles.w2.triage: true." \
  && ! echo "$schk" | grep -q "warning: sec lists fabrikito:security-triage" \
  && echo "$schk" | grep -qxF "triage    : $T/state/triage/ held by sec; em may read it" \
  && ok "check: the triage folder rules on each seat's added line, who holds the folder, and a warning for w2, which lists the skill and does not hold it" || { bad "check: triage folder"; ssect sec; ssect em; echo "$schk" | grep -E "^triage|warning"; }
echo "--- roles that hold the triage folder (#343)"
# roles.<id>.triage names the roles that hold the record folder, sec by default. In sec2.yaml a second
# security seat, sec2, is named and lists the skill; w2 lists it and is not named. Each holder gets the
# rules sec has, em keeps its Read allow, and every other seat keeps both denies, in both spellings.
cp $T/sec.yaml $T/sec2.yaml
echo '  sec2: { title: Security Two, workdir: { type: worktree }, triage: true, skills: ["fabrikito:security-triage"], prompt_text: "sec2 prompt" }' >> $T/sec2.yaml
# trules <team file> <holders> <readers> <denied>: what is wrong with the triage rules of each role, both spellings.
trules() {
  local f=$1 r al dn sp E R out=""
  has() { printf '%s\n' "$1" | grep -qxF "$2"; }
  for r in $2 $3 $4; do
    al=$(tset $f $r allow); dn=$(tset $f $r deny)
    for sp in "$RT" "$T"; do
      E="Edit(/$sp/state/triage/**)"; R="Read(/$sp/state/triage/**)"
      case " $2 " in *" $r "*) has "$al" "$E" && has "$al" "$R" && ! has "$dn" "$E" && ! has "$dn" "$R" || out="$out $r-holder($sp)"; continue ;; esac
      case " $3 " in *" $r "*) has "$al" "$R" && ! has "$al" "$E" && has "$dn" "$E" && ! has "$dn" "$R" || out="$out $r-reader($sp)"; continue ;; esac
      has "$dn" "$E" && has "$dn" "$R" && ! has "$al" "$E" && ! has "$al" "$R" || out="$out $r-denied($sp)"
    done
  done
  printf '%s' "$out"
}
t2=$(trules $T/sec2.yaml "sec sec2" em "w1 w2")
t2chk=$($S -c $T/sec2.yaml check 2>&1); t2sect() { echo "$t2chk" | sed -n "/^\[$1\]/,/^\[/p"; }
# The log hook of every seat gets the same set, so the log keeps no body of sec2's messages either (#492);
# with sec alone it is --triage=sec, and get triage.roles, which say reads, prints the same set.
t2hook=""
for r in em sec sec2 w1; do
  TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/sec2.yaml settings $r | smhook | grep -qF " | $r | --triage=sec,sec2 | " || t2hook="$t2hook $r"
done
TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/sec.yaml settings w1 | smhook | grep -qF " | w1 | --triage=sec | " || t2hook="$t2hook sec.yaml-w1"
[ "$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/sec2.yaml get triage.roles)" = "sec sec2" ] || t2hook="$t2hook get-triage.roles"
[ -z "$t2hook" ] && ok "triage roles: every seat's log hook gets --triage= with the roles that hold the folder (sec and sec2; sec alone by default), the set say reads too (#492)" \
  || bad "triage roles: the log hook's --triage= set:$t2hook"
[ -z "$t2" ] && [ "$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/sec2.yaml get state.triage_dir)" = "$T/state/triage" ] \
  && ok "triage roles: sec2, named with triage: true, gets the Edit and Read allow sec has; sec keeps them, em keeps Read only, and w1 and w2 (not named) keep both denies, both spellings (#343)" \
  || { bad "triage roles: a second named role:$t2"; tset $T/sec2.yaml sec2 allow | grep triage; tset $T/sec2.yaml sec2 deny | grep triage; }
t2sect sec2 | grep -F "added: " | grep -qF ", Edit and Read allow on the triage record folder" \
  && t2sect w2 | grep -F "added: " | grep -qF ", Edit and Read deny on the triage record folder" \
  && echo "$t2chk" | grep -qxF "triage    : $T/state/triage/ held by sec, sec2; em may read it" \
  && ! echo "$t2chk" | grep -q "warning: sec2 lists fabrikito:security-triage" \
  && echo "$t2chk" | grep -qxF "warning: w2 lists fabrikito:security-triage, but does not hold the triage record folder ($T/state/triage/), so it may not write records there. If it is a security seat, set roles.w2.triage: true." \
  && ok "triage roles: check names sec and sec2 as holders, gives sec2 the allow on its added line and no warning, and still warns about w2 (#343)" \
  || { bad "triage roles: check with a second named role"; echo "$t2chk" | grep -E "^triage|warning"; t2sect sec2 | grep added; }
# sec may give the folder up with triage: false. With no other holder no folder is made, as for a team with
# no sec role, and sec, which lists the skill, is warned about.
sed 's/^  sec: { title: Security, /  sec: { title: Security, triage: false, skills: ["fabrikito:security-triage"], /' $T/sec.yaml > $T/sec0.yaml
t0=$(trules $T/sec0.yaml "" em "sec w1 w2")
t0chk=$($S -c $T/sec0.yaml check 2>&1)
[ -z "$t0" ] && grep -qF 'triage: false' $T/sec0.yaml && [ -z "$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/sec0.yaml get state.triage_dir)" ] \
  && echo "$t0chk" | grep -qxF "triage    : no role holds the record folder (roles.<id>.triage), so none is made" \
  && echo "$t0chk" | grep -qxF "warning: sec lists fabrikito:security-triage, but does not hold the triage record folder ($T/state/triage/), so it may not write records there. If it is a security seat, set roles.sec.triage: true." \
  && ok "triage roles: sec with triage: false holds nothing: no folder, both denies, em still reads, check says no role holds it and warns about sec (#343)" \
  || { bad "triage roles: sec opted out:$t0"; echo "$t0chk" | grep -E "^triage|warning|error"; }
# With no holder at all the shared rules still name sec (the fallback of @@TRIAGE@@, #554), so a finding goes
# to a seat that cannot write a triage record, and merge-train counts that seat's clearance. check warns, for
# sec opted out and for a team with no sec role, and names the fix; not when sec or sec2 holds (#616).
nh="warning: no role holds the triage record folder, so the shared rules still name \`sec\` as the seat a possible security finding goes to and that rates it, though no seat can write a triage record. Name a security seat with roles.<id>.triage: true."
nhchk=$($S -c $T/team.yaml check 2>&1)
echo "$t0chk" | grep -qxF "$nh" && echo "$nhchk" | grep -qxF "$nh" && ! grep -qE '^  sec:' $T/team.yaml \
  && ! echo "$t2chk" | grep -qF "warning: no role holds" && ! $S -c $T/sec.yaml check 2>&1 | grep -qF "warning: no role holds" \
  && ok "triage roles: check warns when no role holds the triage folder (sec with triage: false, or no sec role), naming the fix, and not when sec or sec2 holds it (#616)" \
  || { bad "triage roles: the warning for no triage holder (#616)"; echo "$t0chk" | grep -F "no role holds"; echo "$nhchk" | grep -F "no role holds"; }
# triage is a strict boolean, as may_merge is: a string is refused, naming the key.
tbad=""
for v in '"true"' 'sec'; do
  sed "s/^  sec2: { title: Security Two, workdir: { type: worktree }, triage: true,/  sec2: { title: Security Two, workdir: { type: worktree }, triage: $v,/" $T/sec2.yaml > $T/secb.yaml
  grep -qF "triage: $v," $T/secb.yaml || tbad="$tbad fixture($v)"
  tb=$($S -c $T/secb.yaml check 2>&1) && tbad="$tbad rc0($v)"
  echo "$tb" | grep -qF "roles.sec2.triage must be true or false" || { tbad="$tbad message($v)"; echo "$tb" | tail -2; }
done
[ -z "$tbad" ] && ok "triage roles: a triage value that is not true or false is refused, naming the key (#343)" || bad "triage roles: a non-boolean triage is not refused:$tbad"
# em reads the records and never holds them: triage: true on em is refused, and triage: false on em changes nothing.
sed 's/^  em: { /  em: { triage: true, /' $T/sec.yaml > $T/sece.yaml; sed 's/^  em: { /  em: { triage: false, /' $T/sec.yaml > $T/secf.yaml
te=$($S -c $T/sece.yaml check 2>&1); terc=$?
tf=$(trules $T/secf.yaml sec em "w1 w2")
[ $terc -ne 0 ] && grep -qF 'em: { triage: true, ' $T/sece.yaml && echo "$te" | grep -qF "roles.em.triage: the EM (the log reader, em) keeps read-only access to the triage records" \
  && grep -qF 'em: { triage: false, ' $T/secf.yaml && [ -z "$tf" ] \
  && ok "triage roles: triage: true on em is refused, as em only reads the records; triage: false on em keeps its Read allow (#343)" \
  || { bad "triage roles: em (rc $terc):$tf"; echo "$te" | tail -2; }
# em that lists the skill is warned, but not told to set the key validate refuses on em (tl on #549).
sed 's/^  em: { /  em: { skills: ["fabrikito:security-triage"], /' $T/sec.yaml > $T/secs.yaml
ts=$($S -c $T/secs.yaml check 2>&1); tsrc=$?
[ $tsrc = 0 ] && echo "$ts" | grep -qxF "warning: em lists fabrikito:security-triage, but does not hold the triage record folder ($T/state/triage/), so it may not write records there. The EM keeps read-only access to the records and may not hold the folder (roles.em.triage: true is refused): take the skill off em, and name a security seat." \
  && ! echo "$ts" | grep -qF "set roles.em.triage: true" \
  && ok "triage roles: em listing the security-triage skill is warned without the advice to set triage: true, which validate refuses on em" \
  || { bad "triage roles: the warning for em listing the skill (rc $tsrc)"; echo "$ts" | grep -E "warning: em|error"; }
echo "--- other teams' state folders (#197)"
# Two teams on one fabrikito checkout, their state folders side by side in one state root ($X): each
# team's seats get Read denies on the other's triage records, log and notes and an Edit deny on all
# of it, in both spellings ($T and its real path), and none of these on their own. A team's state
# folder is one holding settings/, launch/ and prompts/, which up makes. In the root, a link is
# skipped and named (one leads to our own state), and a folder without team state is passed over
# quietly. A folder elsewhere is listed under other_teams, where an observer role (w1) may read its
# log and notes, never its triage records. em, which reads its own team's log, is denied the other's.
X=$T/xroot
for d in $X/xa $X/xb $T/far/elsewhere $T/far/xc; do mkdir -p $d/settings $d/launch $d/prompts; done
mkdir -p $X/junk/notes && ln -s $X/xa $X/xlink && ln -s $T/far/elsewhere $X/xlink2
sed 's/^team: tt$/team: xa/' $T/sec.yaml > $T/xa.yaml && printf 'other_teams:\n  - { state: %s/far/xc, observers: [w1] }\n' $T >> $T/xa.yaml
sed 's/^team: tt$/team: xb/' $T/sec.yaml > $T/xb.yaml
xset() { TEAM_STATE_DIR=$X/$1 ruby $SRC/lib/team_config.rb $T/$1.yaml settings $2 | ruby -rjson -e 'puts((JSON.parse(STDIN.read)["permissions"] || {})[ARGV[0]] || [])' "$3"; }
xhas() { printf '%s\n' "$1" | grep -qxF "$2"; }
xr=""
for r in em sec w1 w2; do
  dn=$(xset xa $r deny); al=$(xset xa $r allow)
  for sp in "$T" "$RT"; do
    B=$sp/xroot/xb; C=$sp/far/xc
    for rule in "Read(/$B/triage/**)" "Read(/$B/messages.log)" "Read(/$B/notes/**)" "Edit(/$B/**)" "Read(/$C/triage/**)" "Edit(/$C/**)"; do xhas "$dn" "$rule" || xr="$xr $r-lacks:$rule"; done
    for rule in "Read(/$C/messages.log)" "Read(/$C/notes/**)"; do
      if [ $r = w1 ]; then xhas "$dn" "$rule" && xr="$xr w1-observer-denied:$rule"; else xhas "$dn" "$rule" || xr="$xr $r-lacks:$rule"; fi
    done
    for rule in "Edit(/$sp/xroot/xa/**)" "Read(/$sp/xroot/xa/notes/**)"; do xhas "$dn" "$rule" && xr="$xr $r-denied-own:$rule"; done
    printf '%s\n' "$dn" "$al" | grep -qE "/xroot/(xlink|xlink2|junk)[/)]" && xr="$xr $r-names-a-skipped-folder($sp)"
  done
  xhas "$al" "Edit(/$T/xroot/xa/triage/**)" || [ $r != sec ] || xr="$xr sec-lost-own-triage"
done
for r in em sec; do dn=$(xset xb $r deny)
  for sp in "$T" "$RT"; do xhas "$dn" "Read(/$sp/xroot/xa/triage/**)" && xhas "$dn" "Read(/$sp/xroot/xa/messages.log)" && xhas "$dn" "Edit(/$sp/xroot/xa/**)" || xr="$xr xb-$r-lacks-xa($sp)"; done
done
[ -z "$xr" ] && [ "$T" != "$RT" ] && ok "other teams: each team's seats are denied the other's triage, log and notes (Read) and all of it (Edit), both spellings; an observer may read the listed team's log and notes; nothing for links, folders without state, or our own state" || bad "other teams' rules:$xr"
# A role this team names to hold its own triage folder (#343) holds no other team's: sec2 keeps the Read deny
# on xb's and xc's records and the Edit deny on all of their folders, beside its allow on its own.
sed 's/^team: tt$/team: xa/' $T/sec2.yaml > $T/xa2.yaml
x2dn=$(TEAM_STATE_DIR=$X/xa ruby $SRC/lib/team_config.rb $T/xa2.yaml settings sec2 | ruby -rjson -e 'puts JSON.parse(STDIN.read)["permissions"]["deny"]')
x2al=$(TEAM_STATE_DIR=$X/xa ruby $SRC/lib/team_config.rb $T/xa2.yaml settings sec2 | ruby -rjson -e 'puts JSON.parse(STDIN.read)["permissions"]["allow"]')
x2=""; for sp in "$T" "$RT"; do
  for rule in "Read(/$sp/xroot/xb/triage/**)" "Edit(/$sp/xroot/xb/**)"; do xhas "$x2dn" "$rule" || x2="$x2 lacks:$rule"; done
  xhas "$x2al" "Edit(/$sp/xroot/xa/triage/**)" || x2="$x2 no-own-allow($sp)"
  printf '%s\n' "$x2al" | grep -qF "/xroot/xb/" && x2="$x2 allowed-xb($sp)"
done
[ -z "$x2" ] && ok "other teams: a role named to hold this team's triage folder (#343) is still denied another team's triage records and folder" || bad "other teams: a named triage role and another team's folder:$x2"
xchk=$(TEAM_STATE_DIR=$X/xa $S -c $T/xa.yaml check 2>&1); xsect() { echo "$xchk" | sed -n "/^\[$1\]/,/^\[/p"; }
echo "$xchk" | grep -qxF "other teams: $X/xb (found), $T/far/xc (listed; observers: w1)" \
  && echo "$xchk" | grep -qxF "skipped   : $X/xlink (a symlink to this team's own state folder, or to a folder holding it)" \
  && echo "$xchk" | grep -qxF "skipped   : $X/xlink2 (a symlink: list it under other_teams if it is another team's state folder)" \
  && ! echo "$xchk" | grep -qF "$X/junk" \
  && xsect em | grep -F "added: " | grep -qF ", Read and Edit deny on 2 other teams' state folders" \
  && xsect w1 | grep -F "added: " | grep -qF ", Read and Edit deny on 2 other teams' state folders (observer of $T/far/xc: may read its log and notes; its log can carry private security reports: never quote it, only a pointer to the EM and \`sec\`)" \
  && ! xsect em | grep -qF "private security reports" \
  && ok "check: lists the other teams found and listed, the links it skipped and why (not a folder without team state), and the denies on each seat's added line" || { bad "check: other teams"; echo "$xchk" | grep -E "^(other teams|skipped)"; xsect w1 | grep added; }
# A state root inside the team's own repository (a team working on fabrikito keeps .state/ in
# its checkout, tl on #200): a team found there, or listed there before it exists, is not "inside the
# repository", so it still gets its denies.
# The folder TEAM_STATE_DIR names is held to the key's rule now: inside a repository only under the .state of a
# fabrikito checkout. So the repository here gets the two files a checkout is known by, for this case only.
mkdir -p $T/repo/.state/me $T/repo/.state/other/settings $T/repo/.state/other/launch $T/repo/.state/other/prompts $T/repo/lib
: > $T/repo/fabrikito; : > $T/repo/lib/team_config.rb
printf 'other_teams:\n  - { state: %s/repo/.state/later }\n' $T | cat $T/sec.yaml - > $T/inrepo.yaml
idn=$(TEAM_STATE_DIR=$T/repo/.state/me ruby $SRC/lib/team_config.rb $T/inrepo.yaml settings w1 2>&1 | ruby -rjson -e 'puts JSON.parse(STDIN.read)["permissions"]["deny"]' 2>&1)
ichk=$(TEAM_STATE_DIR=$T/repo/.state/me $S -c $T/inrepo.yaml check 2>&1)
printf '%s\n' "$idn" | grep -qxF "Edit(/$T/repo/.state/other/**)" && printf '%s\n' "$idn" | grep -qxF "Read(/$T/repo/.state/other/triage/**)" && printf '%s\n' "$idn" | grep -qxF "Edit(/$T/repo/.state/later/**)" \
  && echo "$ichk" | grep -qxF "other teams: $T/repo/.state/other (found), $T/repo/.state/later (listed; not found yet)" \
  && ok "other teams: a state root inside the repository still finds and lists the teams there" || { bad "other teams: state root inside the repository"; echo "$idn" | grep -F ".state/" | head -4; echo "$ichk" | grep -E "^(other teams|skipped|error)"; }
# The exemption asks the disk (tl and qa on #388), where the refusals fold. On a case-sensitive disk
# <repo>/.State/x is another folder than <repo>/.state/x, inside the repository, so it is refused; on
# a case-insensitive one it is the state root's own folder, exempt as before, so it is accepted (tl on #388).
printf 'other_teams:\n  - { state: %s/repo/.State/x }\n' $T | cat $T/sec.yaml - > $T/incase.yaml
cout=$(TEAM_STATE_DIR=$T/repo/.state/me $S -c $T/incase.yaml check 2>&1); rc=$?
if [ -d "$T/repo/.State" ]; then
  skip "other teams: a listed folder in the repository whose name differs from the state root's only in case is not exempt" "case-insensitive disk: <repo>/.State is the state root itself"
  [ $rc = 0 ] && echo "$cout" | grep -qxF "other teams: $T/repo/.state/other (found), $T/repo/.State/x (listed; not found yet)" \
    && ok "other teams: a listed folder in the state root spelt in another case keeps the exemption where the disk is case-insensitive" || { bad "other teams: miscased state root, case-insensitive disk (rc=$rc)"; echo "$cout" | grep -E "^(other teams|skipped|error)|other_teams:" | head -3; }
else
  [ $rc != 0 ] && echo "$cout" | grep -qF "other_teams: $T/repo/.State/x is, holds or sits inside this team's repository (repo.path)" \
    && ok "other teams: a listed folder in the repository whose name differs from the state root's only in case is not exempt" || { bad "other teams: miscased state root in the repository (rc=$rc)"; echo "$cout" | tail -2; }
  skip "other teams: a listed folder in the state root spelt in another case keeps the exemption where the disk is case-insensitive" "case-sensitive disk: <repo>/.State is another folder"
fi
# A repo.path spelt in another case than the state root (qa on #388) still holds it where the disk is
# case-insensitive, so the teams there keep the exemption. On a case-sensitive disk that spelling is
# another folder, which this case cannot make stand for the repository.
if [ -d "$T/REPO" ]; then
  sed "s#path: $T/repo,#path: $T/REPO,#" $T/inrepo.yaml > $T/uprepo.yaml
  ucase=$(TEAM_STATE_DIR=$T/repo/.state/me $S -c $T/uprepo.yaml check 2>&1); rc=$?
  grep -qF "path: $T/REPO," $T/uprepo.yaml && [ $rc = 0 ] && echo "$ucase" | grep -qxF "other teams: $T/repo/.state/other (found), $T/repo/.state/later (listed; not found yet)" \
    && ok "other teams: a repo.path spelt in another case than the state root keeps the exemption" || { bad "other teams: repo.path in another case (rc=$rc)"; echo "$ucase" | grep -E "^(other teams|skipped|error)|team config error" | head -3; }
else
  skip "other teams: a repo.path spelt in another case than the state root keeps the exemption" "case-sensitive disk: $T/REPO is not the repository"
fi
rm -r "$T/repo/.state"; rm "$T/repo/fabrikito" "$T/repo/lib/team_config.rb"; rmdir "$T/repo/lib"
# A found folder is skipped, with no denies, when it is, holds or sits inside this team's own state or
# work, and that skip asks the disk, not the folded spellings (sec and tl on #388): on a case-sensitive
# disk <root>/ME and <root>/WD beside this team's <root>/me and its seat's <root>/wd are other teams'
# folders, and get their denies. On a case-insensitive disk they are this team's own, and are skipped.
mkdir -p "$T/csroot/me" "$T/csroot/wd"
sed "s#path: $T/proj }#path: $T/csroot/wd }#" $T/sec.yaml > $T/csfound.yaml
if [ -d "$T/csroot/ME" ]; then
  skip "other teams: a found folder whose name differs from this team's own state folder or a seat's working directory only in case gets its denies" "case-insensitive disk: the spellings are one folder, this team's own"
else
  for d in ME WD; do mkdir -p "$T/csroot/$d/settings" "$T/csroot/$d/launch" "$T/csroot/$d/prompts"; done
  cdn=$(TEAM_STATE_DIR=$T/csroot/me ruby $SRC/lib/team_config.rb $T/csfound.yaml settings w1 2>&1 | ruby -rjson -e 'puts JSON.parse(STDIN.read)["permissions"]["deny"]' 2>&1)
  cchk=$(TEAM_STATE_DIR=$T/csroot/me $S -c $T/csfound.yaml check 2>&1)
  grep -qF "path: $T/csroot/wd }" $T/csfound.yaml && printf '%s\n' "$cdn" | grep -qxF "Edit(/$T/csroot/ME/**)" && printf '%s\n' "$cdn" | grep -qxF "Edit(/$T/csroot/WD/**)" \
    && echo "$cchk" | grep -qxF "other teams: $T/csroot/ME (found), $T/csroot/WD (found)" && ! echo "$cchk" | grep -qF "skipped   : $T/csroot/" \
    && ok "other teams: a found folder whose name differs from this team's own state folder or a seat's working directory only in case gets its denies" || { bad "other teams: found folder differing only in case"; printf '%s\n' "$cdn" | grep -F csroot; echo "$cchk" | grep -E "^(other teams|skipped|error)"; }
fi
# A listed folder that differs only in case from this team's own work is refused on both platforms,
# even where that work is not made yet (here a worktree folder): the refusals fold, erring toward
# refusing (tl on #388). Asking the disk would pass it, as a missing folder compares by spelling.
sed "s#root: $ROOT }#root: $ROOT-cs }#" $T/sec.yaml > $T/cslisted.yaml
printf 'other_teams:\n  - { state: %s/%s-CS/st }\n' "$VOL" "$ROOT" >> $T/cslisted.yaml
lout=$(TEAM_STATE_DIR=$T/csroot/me $S -c $T/cslisted.yaml check 2>&1); rc=$?
grep -qF "root: $ROOT-cs }" $T/cslisted.yaml && [ ! -e "$VOL/$ROOT-cs" ] && [ $rc != 0 ] \
  && echo "$lout" | grep -qF "other_teams: $VOL/$ROOT-CS/st is, holds or sits inside this team's worktree folder ($VOL/$ROOT-cs)" \
  && ok "other teams: a listed folder that differs only in case from this team's worktree folder, not yet made, is refused" || { bad "other teams: listed folder differing in case from own work (rc=$rc)"; echo "$lout" | tail -2; }
# A state root that is the repository itself exempts nothing (sec on #200): a folder there is inside the repository.
mkdir -p $T/repo/me
rout=$(TEAM_STATE_DIR=$T/repo/me $S -c $T/inrepo.yaml check 2>&1); rc=$?
[ $rc != 0 ] && echo "$rout" | grep -qF "other_teams: $T/repo/.state/later is, holds or sits inside this team's repository (repo.path)" \
  && ok "other teams: a state root that is the repository itself exempts nothing" || { bad "other teams: state root = repository (rc=$rc)"; echo "$rout" | tail -2; }
rmdir "$T/repo/me"
# A team alone in its state root gets no rule of these, and a link or a folder without state beside it adds none.
mkdir -p $T/aroot/solo/settings $T/aroot/solo/launch $T/aroot/solo/prompts; s0=$(TEAM_STATE_DIR=$T/aroot/solo ruby $SRC/lib/team_config.rb $T/sec.yaml settings w1)
mkdir -p $T/aroot/stuff/notes && ln -s $T/aroot/solo $T/aroot/solink; s1=$(TEAM_STATE_DIR=$T/aroot/solo ruby $SRC/lib/team_config.rb $T/sec.yaml settings w1)
[ -n "$s0" ] && [ "$s0" = "$s1" ] && ! echo "$s0" | grep -qE "/aroot/(stuff|solink)" && ok "other teams: a team alone gets none of these rules, and a link or a folder without state beside it adds none" || { bad "other teams: a team alone"; diff <(echo "$s0") <(echo "$s1"); }
reject "other_teams: this team's own state folder" "other_teams: $T/state is this team's own state folder, holds it or sits inside it" "" "other_teams: [{ state: $T/state }]"
reject "other_teams: a folder that holds this team's state (/)" "other_teams: / is this team's own state folder, holds it or sits inside it" "" "other_teams: [{ state: / }]"
reject "other_teams: a folder inside this team's state" "other_teams: $T/state/sub is this team's own state folder, holds it or sits inside it" "" "other_teams: [{ state: $T/state/sub }]"
reject "other_teams: an observer that is not a role" "other_teams: observer nope of $T/far/xc is not a role of this team" "" "other_teams: [{ state: $T/far/xc, observers: [nope] }]"
reject "other_teams: an unknown key" "unknown key(s) under 'other_teams' entry 1: bogus (allowed: state, observers)" "" "other_teams: [{ state: $T/far/xc, bogus: 1 }]"
reject "other_teams: not a list" "other_teams must be a list of { state, observers } entries" "" "other_teams: $T/far/xc"
# A miscased spelling of this team's own state folder is refused on a case-insensitive disk (sec on #200).
if [ -d "$(dirname $T/state)/STATE" ]; then
  reject "other_teams: this team's own state folder, miscased" "other_teams: $T/STATE is this team's own state folder, holds it or sits inside it" "" "other_teams: [{ state: $T/STATE }]"
else ok "other_teams: miscased own state folder (case-sensitive disk: the spellings are different folders)"; fi
# A listed folder that exists must be a team's state folder (tl on #200): home, the repo or a state
# root one level too high would deny this team's own work or protect nothing. A missing one is noted.
reject "other_teams: the home folder" "other_teams: $HOME is or holds the home folder" "" "other_teams: [{ state: \"~\" }]"
reject "other_teams: a folder holding the home folder" "other_teams: $(dirname $HOME) is or holds the home folder" "" "other_teams: [{ state: $(dirname $HOME) }]"
reject "other_teams: the repo" "other_teams: $T/repo is, holds or sits inside this team's repository (repo.path)" "" "other_teams: [{ state: $T/repo }]"
reject "other_teams: a state root one level too high" "other_teams: $X is not a team's state folder" "" "other_teams: [{ state: $X }]"
# Nor, existing or not, this team's own work: a future worktree would get an Edit deny once up made it (qa on #200).
reject "other_teams: this team's storage root" "other_teams: $VOL/$ROOT is, holds or sits inside this team's worktree folder" "" "other_teams: [{ state: $VOL/$ROOT }]"
reject "other_teams: a future worktree of this team" "other_teams: $VOL/$ROOT/team-zz is, holds or sits inside this team's worktree folder" "" "other_teams: [{ state: $VOL/$ROOT/team-zz }]"
reject "other_teams: a folder not yet made in the repo" "other_teams: $T/repo/later/st is, holds or sits inside this team's repository (repo.path)" "" "other_teams: [{ state: $T/repo/later/st }]"
reject "other_teams: a folder not yet made in a seat's working directory" "other_teams: $T/proj/later/st is, holds or sits inside seat em's working directory" "" "other_teams: [{ state: $T/proj/later/st }]"
mk "" "other_teams: [{ state: $T/nowhere/st, observers: [em] }]"; nchk=$($S -c $T/v.yaml check 2>&1); rc=$?
[ $rc = 0 ] && echo "$nchk" | grep -qF "other teams: $T/nowhere/st (listed; not found yet; observers: em)" && ok "other_teams: a folder that does not exist yet is accepted, and check says so" || { bad "other_teams: a missing folder (rc=$rc)"; echo "$nchk" | grep -E "^(other teams|error)"; }
# An existing but empty folder (that team has not run up yet) is handled like a missing one (#204):
# it loads, check names it, and check, status and say keep working. Only a lone .DS_Store is
# ignored: any other entry makes it a folder that must hold team state (tl on #204).
mkdir -p $T/far/empty $T/far/dsonly $T/far/hidden && : > $T/far/dsonly/.DS_Store && : > $T/far/hidden/.keep
mk "" "other_teams: [{ state: $T/far/empty, observers: [em] }, { state: $T/far/dsonly }]"
echk=$($S -c $T/v.yaml check 2>&1); rc=$?; est=$($S -c $T/v.yaml status 2>&1); erc=$?; esay=$($S -c $T/v.yaml say em hello 2>&1)
edn=$(ruby $SRC/lib/team_config.rb $T/v.yaml settings em 2>&1 | ruby -rjson -e 'puts JSON.parse(STDIN.read)["permissions"]["deny"]' 2>&1)
[ $rc = 0 ] && [ $erc = 0 ] && echo "$echk" | grep -qF "other teams: $T/far/empty (listed; empty, not a team's state yet; observers: em), $T/far/dsonly (listed; empty, not a team's state yet)" \
  && ! printf '%s\n' "$est" "$esay" | grep -qF "other_teams:" && printf '%s\n' "$edn" | grep -qxF "Edit(/$T/far/empty/**)" && printf '%s\n' "$edn" | grep -qxF "Read(/$T/far/dsonly/messages.log)" \
  && ok "other_teams: an empty folder (or one with only .DS_Store) is accepted like a missing one; check names it, and status and say still load" || { bad "other_teams: an empty folder (rc=$rc status=$erc)"; printf '%s\n' "$echk" "$est" "$esay" | grep -E "^(other teams|error)|other_teams:" | head -4; }
reject "other_teams: a folder holding only a hidden file other than .DS_Store" "other_teams: $T/far/hidden is not a team's state folder" "" "other_teams: [{ state: $T/far/hidden }]"
# .DS_Store is ignored only as a regular file (#229): a sub-folder or a link of that name is content.
mkdir -p $T/far/dsdir/.DS_Store $T/far/dslink && : > $T/far/dslink-target && ln -s ../dslink-target $T/far/dslink/.DS_Store
reject "other_teams: a folder whose only entry is a sub-folder named .DS_Store" "other_teams: $T/far/dsdir is not a team's state folder" "" "other_teams: [{ state: $T/far/dsdir }]"
reject "other_teams: a folder whose only entry is a link named .DS_Store" "other_teams: $T/far/dslink is not a team's state folder" "" "other_teams: [{ state: $T/far/dslink }]"
# An empty folder inside this team's own work is still refused, as a missing one is (tl on #204).
mkdir -p $T/repo/emptyst
reject "other_teams: an empty folder in the repo" "other_teams: $T/repo/emptyst is, holds or sits inside this team's repository (repo.path)" "" "other_teams: [{ state: $T/repo/emptyst }]"
rmdir "$T/repo/emptyst"
# A team pinned to a release whose repo.path is the fabrikito checkout lists the checkout's
# <repo>/.state/<team> (#205): a real team state folder whose real parent is named .state is exempt
# from "sits inside" the repository, and gets every rule. Spelled through a link, the real path
# decides, and the parent's name is read from the disk. Without team state, without a real .state parent (a link named .state, or a source folder
# holding settings/, launch/ and prompts/), or the .state root itself, it is still refused.
mkdir -p $T/pinst/pin $T/repo/srclike/like $T/repo/realdir/t $T/repo/mc/.State/o
for d in $T/repo/.state/other $T/repo/srclike/like $T/repo/realdir/t $T/repo/mc/.State/o; do mkdir -p $d/settings $d/launch $d/prompts; done
ln -s $T/repo/.state $T/repo/alias && mkdir -p $T/repo/lnk && ln -s $T/repo/realdir $T/repo/lnk/.state
mk "" "other_teams: [{ state: $T/repo/.state/other }, { state: $T/repo/alias/other }]"
pchk=$(TEAM_STATE_DIR=$T/pinst/pin $S -c $T/v.yaml check 2>&1); rc=$?
pdn=$(TEAM_STATE_DIR=$T/pinst/pin ruby $SRC/lib/team_config.rb $T/v.yaml settings em 2>&1 | ruby -rjson -e 'puts JSON.parse(STDIN.read)["permissions"]["deny"]' 2>&1)
pr=""; for sp in "$T" "$RT"; do for rule in "Read(/$sp/repo/.state/other/triage/**)" "Read(/$sp/repo/.state/other/messages.log)" "Read(/$sp/repo/.state/other/notes/**)" "Edit(/$sp/repo/.state/other/**)"; do printf '%s\n' "$pdn" | grep -qxF "$rule" || pr="$pr lacks:$rule"; done; done
# Listed only through the link, the rules name that spelling as well as the real one (tl on #223).
mk "" "other_teams: [{ state: $T/repo/alias/other }]"
adn=$(TEAM_STATE_DIR=$T/pinst/pin ruby $SRC/lib/team_config.rb $T/v.yaml settings em 2>&1 | ruby -rjson -e 'puts JSON.parse(STDIN.read)["permissions"]["deny"]' 2>&1)
for rule in "Read(/$T/repo/alias/other/triage/**)" "Edit(/$T/repo/alias/other/**)" "Edit(/$RT/repo/.state/other/**)"; do printf '%s\n' "$adn" | grep -qxF "$rule" || pr="$pr link-lacks:$rule"; done
[ $rc = 0 ] && [ -z "$pr" ] && echo "$pchk" | grep -qF "other teams: $T/repo/.state/other (listed)" \
  && ok "other_teams: a pinned team whose repo is the fabrikito checkout lists <repo>/.state/<team>, with every rule, and through a link with that spelling's rules too" || { bad "other_teams: pinned fabrikito layout (rc=$rc)$pr"; echo "$pchk" | grep -E "^(other teams|error)|other_teams:" | head -3; }
export TEAM_STATE_DIR=$T/pinst/pin
reject "other_teams: a missing folder in the repo's .state" "other_teams: $T/repo/.state/later is, holds or sits inside this team's repository (repo.path)" "" "other_teams: [{ state: $T/repo/.state/later }]"
reject "other_teams: a team-state-like source folder in the repo" "other_teams: $T/repo/srclike/like is, holds or sits inside this team's repository (repo.path)" "" "other_teams: [{ state: $T/repo/srclike/like }]"
reject "other_teams: a team folder under a link named .state" "other_teams: $T/repo/lnk/.state/t is, holds or sits inside this team's repository (repo.path)" "" "other_teams: [{ state: $T/repo/lnk/.state/t }]"
# The parent's name as stored on disk decides, not the entry's spelling: File.realpath keeps the typed
# case on a case-insensitive disk (tl on #223). On a case-sensitive disk .state/o does not exist, and
# a missing folder in the repo is refused the same way.
reject "other_teams: a team folder under .State on disk, listed as .state" "other_teams: $T/repo/mc/.state/o is, holds or sits inside this team's repository (repo.path)" "" "other_teams: [{ state: $T/repo/mc/.state/o }]"
reject "other_teams: the repo's .state root" "other_teams: $T/repo/.state is, holds or sits inside this team's repository (repo.path)" "" "other_teams: [{ state: $T/repo/.state }]"
reject "other_teams: the repo, for a pinned team" "other_teams: $T/repo is, holds or sits inside this team's repository (repo.path)" "" "other_teams: [{ state: $T/repo }]"
export TEAM_STATE_DIR=$T/state
rm "$T/repo/alias" "$T/repo/lnk/.state" && rmdir "$T/repo/lnk" && rm -r "$T/repo/.state" "$T/repo/srclike" "$T/repo/realdir" "$T/repo/mc" "$T/pinst"
# A state root that cannot be listed finds no other teams, without a stack trace, and check says so.
mkdir -p $T/uroot/u/settings $T/uroot/u/launch $T/uroot/u/prompts && chmod 300 $T/uroot
uchk=$(TEAM_STATE_DIR=$T/uroot/u $S -c $T/sec.yaml check 2>&1); rc=$?; chmod 700 $T/uroot
[ $rc = 0 ] && echo "$uchk" | grep -qxF "other teams: none" && echo "$uchk" | grep -qF "skipped   : $T/uroot (could not be listed (" && ! echo "$uchk" | grep -qF ".rb:" \
  && ok "other teams: a state root that cannot be listed finds none, and check says so" || { bad "other teams: unreadable state root (rc=$rc)"; echo "$uchk" | grep -E "^(other teams|skipped|error)|\.rb:" | head -5; }
# up makes the folder, owner-only, for a team with a sec role. up writes every seat's settings, so
# this runs in a state folder and session prefix of its own, leaving the test team's alone. Only sec
# is started; its session and worktree are removed afterwards.
sed 's/^  prefix: tt$/  prefix: ts/' $T/sec.yaml > $T/sec2.yaml
(umask 022; TEAM_STATE_DIR=$T/secstate $S -c $T/sec2.yaml up --no-view sec >/dev/null 2>&1)
[ -d $T/secstate/triage ] && [ "$(fs_mode $T/secstate/triage)" = 700 ] && ok "up makes the triage folder (mode 700) for a team with a sec role" || { bad "up: triage folder"; ls -la $T/secstate; }
# State files are created for the owner only, whatever the umask (022 for the up above and the say here):
# the state folder, the notes folder and every generated folder are 700, and the message log, which the
# first say makes, is 600. The say is one that is refused (an empty message), so no seat is typed into.
(umask 022; TEAM_ROLE=sec TEAM_STATE_DIR=$T/secstate $S -c $T/sec2.yaml say em " " >/dev/null 2>&1)
# loose_state <state folder>: each of those paths that has a group or other permission bit, or is missing.
loose_state() { local p m a
  for p in "$1" "$1/notes" $(for a in $(TEAM_STATE_DIR=$1 ruby $SRC/lib/team_config.rb $T/sec2.yaml get state.generated_dirs); do echo "$1/$a"; done) "$1/messages.log"; do
    m=$(fs_mode "$p"); case $m in [0-7]00) ;; *) printf ' %s:%s' "${p#$1}" "${m:-missing}" ;; esac
  done; }
loose=$(loose_state $T/secstate)
[ -d $T/secstate/settings ] && [ -z "$loose" ] && ok "up and say under umask 022 make the state folder, notes, the generated folders and messages.log with no group or other permission" || bad "state paths open to group or other (path:mode):$loose"
# An existing folder with a looser mode gets 700 too, and its records are left alone. sec is still
# running, so this up only writes settings and folders and skips the seat.
chmod 755 $T/secstate/triage; echo record > $T/secstate/triage/pr-1.md
chmod 755 $T/secstate $T/secstate/notes $T/secstate/settings; chmod 644 $T/secstate/messages.log; cp $T/secstate/messages.log $T/secstate-log.want
TEAM_STATE_DIR=$T/secstate $S -c $T/sec2.yaml up --no-view sec >/dev/null 2>&1
[ "$(fs_mode $T/secstate/triage)" = 700 ] && [ "$(cat $T/secstate/triage/pr-1.md 2>/dev/null)" = record ] \
  && ok "up gives an existing triage folder mode 700 and leaves its records" || { bad "up: existing triage folder"; ls -la $T/secstate/triage; }
loose=$(loose_state $T/secstate)
[ -z "$loose" ] && cmp -s $T/secstate/messages.log $T/secstate-log.want && ok "up takes group and other permission off a state folder, its folders and a message log that were there already, and leaves the log's lines" || bad "existing state paths left open to group or other (path:mode):$loose"
# up refuses a symlink, or anything else that is not a real folder, at every folder it makes or
# writes under the state folder, naming it: triage and notes (#148), the generated folders, the
# hooks' gate folder and the folder of the team's claude copy (#168). It makes, writes or chmods
# nothing through it and starts no seat: sec's session is stopped first, so an up that went on would
# start it. Each link points at a sentinel folder (mode 755, one file) whose mode, size, mtime and
# contents must come out unchanged. A folder that was not there (gate, which a gated seat's hook
# makes) is linked all the same, and the link is removed afterwards.
# snap <dir>: each entry's path, mode, size and mtime, then each file's checksum.
snap() { (cd "$1" && find . -exec perl -e 'for (@ARGV) { my @s = lstat; printf "%s %o %d %d\n", $_, $s[2] & 0777, $s[7], $s[9] }' {} + | sort && find . -type f -exec perl -MDigest::SHA -e 'print Digest::SHA->new(256)->addfile($_)->hexdigest, "  $_\n" for @ARGV' {} + | sort); }
tmux kill-session -t '=ts-sec' 2>/dev/null
cpd=$(cd $T/secstate && ls -d bin/claude-*/ 2>/dev/null | head -1); cpd=${cpd%/}
[ -n "$cpd" ] || bad "no claude copy folder under $T/secstate/bin to test"
# The folders (#958): the launcher's own lists, state.generated_dirs and state.hook_dirs, which up's refusal
# reads, so a folder added to them later has its case with no edit here; and every folder named below, so a
# name dropped from those lists keeps its case, which then fails (a test that read the lists alone would lose
# the case, and pass). Each folder once, in that order, the claude copy's folder last.
sdl=$(for k in generated_dirs hook_dirs; do TEAM_STATE_DIR=$T/secstate ruby $SRC/lib/team_config.rb $T/sec2.yaml get state.$k; done)
[ -n "$sdl" ] || bad "no state folders from the launcher's state.generated_dirs and state.hook_dirs to test"
for sd in $(printf '%s\n' triage notes $sdl settings launch prompts bin setup started notify mcp gate turns idle access $cpd | awk 'NF && !s[$0]++'); do
  sn=$T/sentinel-${sd//\//-}; mkdir -p $sn && echo keep > $sn/kept.md && chmod 755 $sn; before=$(snap $sn)
  had=; if [ -e $T/secstate/$sd ]; then had=1; mv $T/secstate/$sd $T/secstate/$sd.real; fi
  ln -s $sn $T/secstate/$sd
  sout=$(TEAM_STATE_DIR=$T/secstate $S -c $T/sec2.yaml up --no-view sec 2>&1); src=$?
  [ $src != 0 ] && echo "$sout" | grep -qxF "error: $T/secstate/$sd is not a real folder (a symlink, or not a folder): remove it, then run up again" \
    && [ "$(snap $sn)" = "$before" ] && [ -L $T/secstate/$sd ] && ! tmux has-session -t '=ts-sec' 2>/dev/null \
    && ok "up refuses a symlink at <state>/$sd, naming it, leaves the folder it points at unchanged and starts no seat" || { bad "up: symlink at <state>/$sd (rc=$src)"; echo "$sout" | tail -3; diff <(echo "$before") <(snap $sn); }
  tmux kill-session -t '=ts-sec' 2>/dev/null
  rm "$T/secstate/$sd"; [ -z "$had" ] || mv $T/secstate/$sd.real $T/secstate/$sd
done
# A plain file at the name is refused the same way, and left as it was.
for sd in notes settings; do
  mv $T/secstate/$sd $T/secstate/$sd.real && echo plain > $T/secstate/$sd
  sout=$(TEAM_STATE_DIR=$T/secstate $S -c $T/sec2.yaml up --no-view sec 2>&1); src=$?
  [ $src != 0 ] && echo "$sout" | grep -qxF "error: $T/secstate/$sd is not a real folder (a symlink, or not a folder): remove it, then run up again" && [ "$(cat $T/secstate/$sd)" = plain ] \
    && ! tmux has-session -t '=ts-sec' 2>/dev/null && ok "up refuses a plain file at <state>/$sd, naming it, and starts no seat" || { bad "up: plain file at <state>/$sd (rc=$src)"; echo "$sout" | tail -3; }
  tmux kill-session -t '=ts-sec' 2>/dev/null
  rm "$T/secstate/$sd" && mv $T/secstate/$sd.real $T/secstate/$sd
done
tmux kill-session -t '=ts-sec' 2>/dev/null; git -C $T/repo worktree remove --force "$VOL/$ROOT/team-sec" 2>/dev/null
# A user who switched every hook off keeps that choice in seats without a gate, which then get no
# note: check says which. Throwaway config folders, so the owner's own settings play no part.
mkdir -p $T/cfgoff $T/cfgon && echo '{"disableAllHooks": true}' > $T/cfgoff/settings.json && echo '{}' > $T/cfgon/settings.json
hk=$(CLAUDE_CONFIG_DIR=$T/cfgoff $S -c $T/team.yaml check 2>&1 | grep "^hooks ")
[ "$hk" = "hooks     : disableAllHooks is true in $T/cfgoff/settings.json, so em, w2 get no session-start note, no SendMessage logging, no turn state in status and no access check from the next up (a gated seat turns hooks back on for its gate)" ] \
  && ! CLAUDE_CONFIG_DIR=$T/cfgon $S -c $T/team.yaml check 2>&1 | grep -q "^hooks " && ! CLAUDE_CONFIG_DIR=$T/no-such-cfg $S -c $T/team.yaml check 2>&1 | grep -q "^hooks " \
  && ok "check: a hooks line naming the ungated seats when the user's settings disable all hooks, none otherwise" || { bad "check: hooks line"; echo "$hk"; }
# The key in each seat's settings, with a config folder of the run's own named each time, so that no
# case reads the settings file of whoever runs this. With the user's hooks on (or no settings file),
# every seat pins disableAllHooks: false: --settings outranks the settings files of a seat's folder,
# so one there (the seat's own, or one a branch tracks) cannot switch the note and the message log off.
dah() { CLAUDE_CONFIG_DIR=$1 TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/team.yaml settings $2 | ruby -rjson -e 'puts JSON.parse(STDIN.read)["disableAllHooks"].inspect'; }
[ "$(dah $T/cfgon em)" = false ] && [ "$(dah $T/cfgon w1)" = false ] && [ "$(dah $T/cfgon w2)" = false ] && [ "$(dah $T/no-such-cfg em)" = false ] && [ "$(dah $T/no-such-cfg w2)" = false ] \
  && ok "settings: a settings file in a seat's folder cannot switch its hooks off (disableAllHooks false for em, w1 and w2 when the user's own settings leave hooks on)" || { bad "settings: disableAllHooks with the user's hooks on"; for x in em w1 w2; do echo "$x on=$(dah $T/cfgon $x) none=$(dah $T/no-such-cfg $x)"; done; }
# With the user's hooks switched off, the settings follow what check says: a seat without a gate keeps
# that choice (no key), and a gated seat still turns hooks on for its gate.
[ "$(dah $T/cfgoff em)" = nil ] && [ "$(dah $T/cfgoff w2)" = nil ] && [ "$(dah $T/cfgoff w1)" = false ] \
  && ok "settings: the user's own switch-off of all hooks is kept for seats without a gate (em, w2), and a gated seat (w1) turns hooks on" || { bad "settings: disableAllHooks against the user's own setting"; for x in em w1 w2; do echo "$x off=$(dah $T/cfgoff $x)"; done; }
[ -d $T/state/notes ] && ok "up makes the notes folder under the state folder" || bad "no $T/state/notes after up"
grep -qF "$RT/state/notes/em.md" $T/state/prompts/em.md && ok "the rendered prompt names the seat's own note by its real path (#264)" || bad "the prompt does not name $RT/state/notes/em.md"
# The allow covers Edit (and Write), not a Bash redirect, which prompts outside bypass (qa, live on #90).
grep -qF "Write it with the Write or Edit tool, not Bash" $T/state/prompts/em.md && ok "the prompt says to write the note with Write or Edit, not Bash" || bad "the prompt does not say how to write the note"
# Seats are told their SendMessage traffic is logged too (#39), not that only say is.
tr '\n' ' ' < $T/state/prompts/em.md | tr -s ' ' | grep -qF 'Every `say` and every `SendMessage` you send is logged, message included,' \
  && ! grep -qF "traffic is not, and is only in each session's transcript" $T/state/prompts/em.md && ok "the prompt says SendMessage traffic is logged as say's is" || bad "the prompt still says SendMessage is not logged"
grep -qF "progress note" $T/state/prompts/em.kickoff && ok "the default kickoff asks for the note's task and next step" || { bad "kickoff and the note"; cat $T/state/prompts/em.kickoff; }
echo "Task: survive a restart" > $T/state/notes/em.md
rules $T/state/settings/w1.json deny | grep -qxF "Edit(/$RT/state/gate/**)" && ok "the gate's own state (its failure counter) is Edit-protected" || bad "gate state not protected"
tsd=""; for r in em w1; do for sp in "$RT" "$T"; do rules $T/state/settings/$r.json deny | grep -qxF "Edit(/$sp/state/turns/**)" || tsd="$tsd $r($sp)"; done; done
[ -z "$tsd" ] && ok "the turn-state records (<state>/turns/) are Edit-protected for every seat, in both spellings (#315)" || bad "the turn-state records are not Edit-protected:$tsd"
acd=""; for r in em w1; do for sp in "$RT" "$T"; do rules $T/state/settings/$r.json deny | grep -qxF "Edit(/$sp/state/access/**)" || acd="$acd $r($sp)"; done; done
[ -z "$acd" ] && ok "the access records (<state>/access/) are Edit-protected for every seat, in both spellings (#213)" || bad "the access records are not Edit-protected:$acd"
# The EM's reminder (#317): roles.<id>.idle_on_stop: true runs lib/idle_stop.sh as a Stop group of its own, after the
# gate's when the role has one and before the turn-state recorder's, told fabrikito, the team file, the state folder,
# the role and display.idle_recheck in seconds (60 minutes by default). Off by default: no role of the main team has
# it. What it shows is kept in <state>/idle/, which every seat is denied Edit on.
sed -e 's#^  em: { title: Manager,#  em: { title: Manager, idle_on_stop: true,#' -e 's#^  w1: { title: Worker One,#  w1: { title: Worker One, idle_on_stop: true,#' $T/team.yaml > $T/is317.yaml
sed 's#^storage:#display: { idle_recheck: 2h }\nstorage:#' $T/is317.yaml > $T/is317b.yaml
isd=""
isem=$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/is317.yaml settings em)
isw1=$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/is317.yaml settings w1)
isemb=$(TEAM_STATE_DIR=$T/state ruby $SRC/lib/team_config.rb $T/is317b.yaml settings em)
[ "$(printf '%s' "$isem" | tshook Stop 0)" = "3 | false | 1 | command | $RSRC/lib/idle_stop.sh | $RSRC/fabrikito | $T/is317.yaml | $T/state | em | 3600 | 15" ] || isd="$isd [em: $(printf '%s' "$isem" | tshook Stop 0)]"
[ "$(printf '%s' "$isem" | tshook Stop 1)" = "3 | false | 1 | command | $RSRC/lib/turn_state.sh | $T/state | em | stop | 5" ] || isd="$isd [em's turn state after it]"
printf '%s' "$isw1" | tshook Stop 0 | grep -qF " | $RSRC/lib/stop_gate.sh | " || isd="$isd [w1's gate first: $(printf '%s' "$isw1" | tshook Stop 0)]"
[ "$(printf '%s' "$isw1" | tshook Stop 1)" = "4 | false | 1 | command | $RSRC/lib/idle_stop.sh | $RSRC/fabrikito | $T/is317.yaml | $T/state | w1 | 3600 | 15" ] || isd="$isd [w1: $(printf '%s' "$isw1" | tshook Stop 1)]"
printf '%s' "$isemb" | tshook Stop 0 | grep -qF " | em | 7200 | 15" || isd="$isd [idle_recheck 2h: $(printf '%s' "$isemb" | tshook Stop 0)]"
for r in em w1 w2; do grep -qF idle_stop.sh $T/state/settings/$r.json && isd="$isd [$r has it with the key absent]"; done
for r in em w1; do for sp in "$RT" "$T"; do rules $T/state/settings/$r.json deny | grep -qxF "Edit(/$sp/state/idle/**)" || isd="$isd [deny $r($sp)]"; done; done
[ -z "$isd" ] && ok "idle_on_stop (#317): a Stop group of its own running lib/idle_stop.sh with fabrikito, the team file, the state folder, the role and display.idle_recheck (3600 by default), beside a gate and the turn-state recorder; off without the key; <state>/idle/ Edit-protected for every seat" \
  || bad "idle_on_stop's settings (#317):$isd"
rm -f "$T/is317.yaml" "$T/is317b.yaml"
echo "$chk" | grep -qE "^w1 .* on-stop " && echo "$chk" | grep -qE "^em .* - +[^ ]" && ok "check: GATE column (on-stop for w1 only)" || { bad "check GATE column"; echo "$chk" | head -14; }
echo "$chk" | grep -qF "make check (timeout 120s; a seat may stop after 2 failed gates in a row)" && ok "check: gate command, timeout and limit in the header" || bad "check: gate header"
# Each start rewrites the file: a stale or edited one is replaced, not reused.
chmod u+w $T/state/settings/em.json && echo '{"permissions":{}}' > $T/state/settings/em.json && chmod 444 $T/state/settings/em.json
# A turn record from before the restart too (#315), and w1's, a seat this up does not start.
mkdir -p -m 700 $T/state/turns && printf 'working\t1000\tab-12\t1000\n' > $T/state/turns/em && printf 'idle\t1000\t\t1000\n' > $T/state/turns/w1
# And an access record (#213), em's and w1's: a notice from before a restart must not outlive the fix.
mkdir -p -m 700 $T/state/access && printf '1000\tstop\tdenied\t-\n' > $T/state/access/em && printf '1000\tstop\tdenied\t-\n' > $T/state/access/w1
$S -c $T/team.yaml down --yes em >/dev/null; TEAM_VIEW=0 $S -c $T/team.yaml up --no-view em >/dev/null 2>&1
[ "$(perms $T/state/settings/em.json)" = "$want_em" ] && [ "$(fs_mode $T/state/settings/em.json)" = 444 ] && ok "up rewrites a stale settings file" || { bad "up rewrites settings"; perms $T/state/settings/em.json; }
[ ! -e $T/state/turns/em ] && [ -f $T/state/turns/w1 ] && tmux has-session -t '=tt-em:' 2>/dev/null \
  && ok "up removes the turn record of the seat it starts, and no other seat's (#315)" || { bad "up and the turn records (#315)"; ls -la $T/state/turns; }
rm -f "$T/state/turns/em" "$T/state/turns/w1"; rmdir "$T/state/turns" 2>/dev/null
[ ! -e $T/state/access/em ] && [ -f $T/state/access/w1 ] && ok "up removes the access record of the seat it starts, and no other seat's (#213)" || { bad "up and the access records (#213)"; ls -la $T/state/access; }
rm -f "$T/state/access/em" "$T/state/access/w1"; rmdir "$T/state/access" 2>/dev/null
# A folder at the record of a seat up is to start is refused before any seat starts (rm -f cannot remove it).
mkdir -p "$T/state/turns/w2"; tsu=$(TEAM_VIEW=0 $S -c $T/team.yaml up --no-view w2 2>&1); tsurc=$?
[ $tsurc != 0 ] && echo "$tsu" | grep -qF "$T/state/turns/w2 is not a file (a folder, or something else): up removes a seat's turn record when it starts the seat" \
  && ! tmux has-session -t '=tt-w2:' 2>/dev/null && ok "up refuses a folder at the turn record of a seat it would start, before any seat starts (#315)" || { bad "up and a folder at a turn record (#315, rc=$tsurc)"; echo "$tsu" | tail -2; }
rmdir "$T/state/turns/w2" "$T/state/turns" 2>/dev/null
mkdir -p "$T/state/access/w2"; acu=$(TEAM_VIEW=0 $S -c $T/team.yaml up --no-view w2 2>&1); acurc=$?
[ $acurc != 0 ] && echo "$acu" | grep -qF "$T/state/access/w2 is not a file (a folder, or something else): up removes a seat's access record when it starts the seat" \
  && ! tmux has-session -t '=tt-w2:' 2>/dev/null && ok "up refuses a folder at the access record of a seat it would start, before any seat starts (#213)" || { bad "up and a folder at an access record (#213, rc=$acurc)"; echo "$acu" | tail -2; }
rmdir "$T/state/access/w2" "$T/state/access" 2>/dev/null
[ "$(cat $T/state/notes/em.md 2>&1)" = "Task: survive a restart" ] && ok "a seat's progress note survives down and up" || { bad "progress note after down/up"; ls -la $T/state/notes 2>&1; }
echo "--- state: key (#264)"
# The team file names the state folder: check, up, say and the prompts agree, with no link and no
# TEAM_STATE_DIR in a seat. This whole run exports TEAM_STATE_DIR, so each case that must not have it drops it.
nos() { env -u TEAM_STATE_DIR "$@"; }
TC="ruby $SRC/lib/team_config.rb $T/v.yaml"
mkdir -p $T/ks && mk "" "state: $T/ks"
chk=$(nos $S -c $T/v.yaml check 2>&1); rc=$?
[ $rc = 0 ] && echo "$chk" | grep -qxF "state     : $T/ks (state: in the team file)" && [ "$(nos $TC get state.dir)" = "$T/ks" ] \
  && ok "state: check prints the key's folder and says where it came from" || { bad "state: check output (rc=$rc)"; echo "$chk" | grep -E "^(state|error)"; }
[ "$(TEAM_STATE_DIR=$T/envst $TC get state.dir)" = "$T/envst" ] && [ "$(TEAM_STATE_DIR=$T/envst $TC get state.source)" = "TEAM_STATE_DIR in the environment" ] \
  && ok "state: TEAM_STATE_DIR wins over the key" || bad "state: precedence of the environment over the key"
mk ""; [ "$(nos $TC get state.dir)" = "$SRC/.state/tv" ] && [ "$(nos $TC get state.source)" = "the default <install>/.state/<team>" ] \
  && ok "state: a team file without the key still gets <install>/.state/<team>" || bad "state: no key, default folder"
# The prompt tells the seat the note's real path ($RT/ks, not the link $T/ks): a deny on the way a link spells it beats the allow.
mk "" "state: $T/ks
prompts: { common: $SRC/roles/common.md }"; rnd=$(nos $TC render em 2>&1)
echo "$rnd" | grep -qF "Keep a progress note at \`$RT/ks/notes/em.md\`" && ! echo "$rnd" | grep -qF "$T/ks/notes/em.md" \
  && ok "state: the prompt prints the note's real path" || { bad "state: note path in the prompt"; echo "$rnd" | grep -F "progress note"; }
nos $TC settings em | ruby -rjson -e 'p = JSON.parse(STDIN.read)["permissions"]; exit(1) unless p["allow"].include?("Edit(/'"$RT"'/ks/notes/em.md)") && p["allow"].include?("Edit(/'"$T"'/ks/notes/em.md)")' \
  && ok "state: the Edit allow on the note names the real path and the configured one" || bad "state: note allow rules"
# What check refuses, each naming the key.
touch $T/ksfile; mkdir -p $T/far/ksx $T/ks2/other/settings $T/ks2/other/launch $T/ks2/other/prompts; ln -s $T/repo $T/kslink
reject "state: a relative path" "state must be an absolute path" "" "state: rel/st"
reject "state: a non-string" "state must be a path" "" "state: [a, b]"
reject "state: a path with .." "state must not contain .." "" "state: $T/ks/../x"
reject "state: the filesystem root" "state: / is or holds the home folder" "" "state: /"
reject "state: the home folder" "state: $HOME is or holds the home folder" "" "state: \"~\""
reject "state: a folder holding the home folder" "state: $(dirname $HOME) is or holds the home folder" "" "state: $(dirname $HOME)"
reject "state: a file" "state: $T/ksfile is a file, not a folder" "" "state: $T/ksfile"
# A removable volume's mount point that is not mounted (#378, Platform.removable_root): /Volumes/<name> on
# macOS, /mnt/<name> on Linux. Then one that is, on platforms where the test volume is under such a folder.
[ "$FAB_OS" = macos ] && nv=/Volumes/NoSuchVolume-e2e || nv=/mnt/NoSuchVolume-e2e # portable-ok: each platform's own removable root
reject "state: a volume that is not mounted" "state: $nv/st is on $nv, which is not mounted" "" "state: $nv/st"
if vr=$(ruby $SRC/lib/platform.rb removable-root "$VOL"); then
  accept "state: on the test volume ($vr), a mounted removable volume" "" "state: $VOL/e2e-ks-$e2e_vname"
  rmdir "$VOL/e2e-ks-$e2e_vname" 2>/dev/null
else
  skip "accepts state: on the test volume, a mounted removable volume" "the test volume $VOL is not under a removable root"
fi
# Two paths that differ only in case are one folder on a case-insensitive drive (APFS by default, exFAT or vfat
# on Linux), so state: and other_teams compare them folded on both platforms (#378): the overlap is refused.
mk "" "state: $T/far/KSX/sub
other_teams: [{ state: $T/far/ksx }]"; ko=$($S -c $T/v.yaml check 2>&1); rc=$?
[ $rc != 0 ] && echo "$ko" | grep -qF "state: $T/far/KSX/sub is, holds or sits inside the state folder of another team (other_teams: $T/far/ksx)" \
  && ok "rejects state: inside another team's listed state folder whose name differs only in case" || { bad "rejects state: inside a listed state, differing in case (rc=$rc)"; echo "$ko" | tail -2; }
mkdir -p $T/ksc; mk "" "other_teams: [{ state: $T/KSC }]"; ko=$(TEAM_STATE_DIR=$T/ksc $S -c $T/v.yaml check 2>&1); rc=$?
[ $rc != 0 ] && echo "$ko" | grep -qF "other_teams: $T/KSC is this team's own state folder, holds it or sits inside it" \
  && ok "rejects an other_teams entry that is this team's own state folder spelt in another case" || { bad "rejects other_teams: own state in another case (rc=$rc)"; echo "$ko" | tail -2; }
# The same two refusals with paths that do not exist yet, in a folder that exists and is empty (#401). The
# refusals fold on every platform (path_overlap?), while the disk's comparison (inside_on_disk?) compares a
# missing part by spelling wherever its folder shows no case-insensitive lookup: an empty folder shows
# none, on macOS too. So these fail on every platform if a refusal stops folding, unlike the cases above,
# which pass on a case-insensitive disk either way (qa on #388). The folder must stay empty for that:
# checked before and after.
mkdir -p $T/cs401a $T/cs401b
mk "" "state: $T/cs401a/KSX/sub
other_teams: [{ state: $T/cs401a/ksx }]"; e0=$(ls -A $T/cs401a); ko=$($S -c $T/v.yaml check 2>&1); rc=$?
[ -z "$e0" ] && [ -z "$(ls -A $T/cs401a)" ] && [ $rc != 0 ] && echo "$ko" | grep -qF "state: $T/cs401a/KSX/sub is, holds or sits inside the state folder of another team (other_teams: $T/cs401a/ksx)" \
  && ok "rejects state: inside another team's listed state folder whose name differs only in case, neither made yet, on any disk" || { bad "rejects state: inside a listed state, differing in case, neither made (rc=$rc)"; echo "$ko" | tail -2; ls -A $T/cs401a; }
mk "" "other_teams: [{ state: $T/cs401b/ST }]"; e0=$(ls -A $T/cs401b); ko=$(TEAM_STATE_DIR=$T/cs401b/st $S -c $T/v.yaml check 2>&1); rc=$?
[ -z "$e0" ] && [ -z "$(ls -A $T/cs401b)" ] && [ $rc != 0 ] && echo "$ko" | grep -qF "other_teams: $T/cs401b/ST is this team's own state folder, holds it or sits inside it" \
  && ok "rejects an other_teams entry that is this team's own state folder spelt in another case, neither made yet, on any disk" || { bad "rejects other_teams: own state in another case, neither made (rc=$rc)"; echo "$ko" | tail -2; ls -A $T/cs401b; }
# Each overlap both ways round, spelt the same or in another case, neither made (#477). The refusals compare
# folded paths each way (path_overlap?). One that compared one way only would still refuse a state: key
# that holds a listed folder, but under the other_teams message, since that refusal asks the same question
# with the paths swapped; and it would accept an other_teams entry that holds this team's state folder
# (qa on #474). So each case checks its own message, in a folder that stays empty, as above.
ovl() { # ovl <what> <key|env> <state folder> <listed folder>: the state folder named by state: or TEAM_STATE_DIR
  local ko rc msg e0; e0=$(ls -A $T/ov477)
  if [ "$2" = key ]; then
    mk "" "state: $3
other_teams: [{ state: $4 }]"; ko=$($S -c $T/v.yaml check 2>&1); rc=$?
    msg="state: $3 is, holds or sits inside the state folder of another team (other_teams: $4)"
  else
    mk "" "other_teams: [{ state: $4 }]"; ko=$(TEAM_STATE_DIR=$3 $S -c $T/v.yaml check 2>&1); rc=$?
    msg="other_teams: $4 is this team's own state folder, holds it or sits inside it"
  fi
  [ -z "$e0" ] && [ -z "$(ls -A $T/ov477)" ] && [ $rc != 0 ] && echo "$ko" | grep -qF -- "$msg" \
    && ok "rejects $1, neither made yet" || { bad "rejects $1, neither made (rc=$rc)"; echo "$ko" | tail -2; ls -A $T/ov477; }
}
mkdir -p $T/ov477
ovl "state: a folder holding another team's listed state folder" key $T/ov477/a $T/ov477/a/sub
ovl "state: a folder holding another team's listed state folder spelt in another case" key $T/ov477/B $T/ov477/b/sub
ovl "state: inside another team's listed state folder spelt the same" key $T/ov477/c/sub $T/ov477/c
ovl "an other_teams entry holding this team's own state folder" env $T/ov477/d/me $T/ov477/d
ovl "an other_teams entry holding this team's own state folder spelt in another case" env $T/ov477/e/me $T/ov477/E
ovl "an other_teams entry inside this team's own state folder" env $T/ov477/f $T/ov477/f/sub
ovl "an other_teams entry inside this team's own state folder spelt in another case" env $T/ov477/g $T/ov477/G/sub
# storage.volume's example names a mount point of this platform (#378).
[ "$FAB_OS" = macos ] && vx="such as /Volumes/MyDrive" || vx="such as /mnt/data" # portable-ok: each platform's own example
mk; sed 's|volume: [^,]*,|volume: "",|' $T/v.yaml > $T/novol.yaml
ko=$(nos ruby $SRC/lib/team_config.rb $T/novol.yaml validate 2>&1); rc=$?
[ $rc = 1 ] && echo "$ko" | grep -qF "storage.volume is required (an absolute path $vx)" \
  && ok "storage.volume missing: the message's example is a mount point of this platform" || { bad "storage.volume example (rc=$rc)"; echo "$ko"; }
# cfg mounted <path> (#378): the launcher's question, through Platform.mounted?. The test volume is mounted;
# a folder inside it, and a path that is not there, are not mount points.
nos $TC mounted "$VOL"; r1=$?; nos $TC mounted "$T"; r2=$?; nos $TC mounted "$T/no-such-folder"; r3=$?; out=$(nos $TC mounted 2>&1); r4=$?
[ $r1 = 0 ] && [ $r2 = 1 ] && [ $r3 = 1 ] && [ $r4 = 1 ] && echo "$out" | grep -qF "mounted needs a path" \
  && ok "team_config mounted: 0 for the test volume, 1 for a folder and a missing path, and an error with no path" || { bad "team_config mounted (rc $r1 $r2 $r3 $r4)"; echo "$out"; }
reject "state: inside the repository" "state: $T/repo/st is, holds or sits inside this team's repository (repo.path)" "" "state: $T/repo/st"
reject "state: inside the repository by a link" "state: $T/kslink/st is, holds or sits inside this team's repository (repo.path)" "" "state: $T/kslink/st"
reject "state: a seat's working directory itself" "state: $T/proj is, holds or sits inside seat em's working directory" "" "state: $T/proj"
reject "state: inside a seat's working directory" "state: $T/proj/st is, holds or sits inside seat em's working directory" "" "state: $T/proj/st"
reject "state: inside the worktree folder" "state: $VOL/$ROOT/st is, holds or sits inside this team's worktree folder" "" "state: $VOL/$ROOT/st"
reject "state: inside the fabrikito checkout" "state: $SRC/lib/st is, holds or sits inside this fabrikito checkout" "" "state: $SRC/lib/st"
accept "state: a folder under <checkout>/.state/" "" "state: $SRC/.state/e2e-ks-$e2e_vname"
mk "" "state: $T/far/ksx/sub
other_teams: [{ state: $T/far/ksx }]"; ko=$($S -c $T/v.yaml check 2>&1); rc=$?
[ $rc != 0 ] && echo "$ko" | grep -qF "state: $T/far/ksx/sub is, holds or sits inside the state folder of another team (other_teams: $T/far/ksx)" && ok "rejects state: inside another team's listed state folder" || { bad "rejects state: inside a listed state (rc=$rc)"; echo "$ko" | tail -2; }
mk "" "state: $T/far
other_teams: [{ state: $T/far/ksx }]"; ko=$($S -c $T/v.yaml check 2>&1); rc=$?
[ $rc != 0 ] && echo "$ko" | grep -qF "state: $T/far is, holds or sits inside the state folder of another team (other_teams: $T/far/ksx)" && ok "rejects state: a folder holding another team's listed state" || { bad "rejects state: holding a listed state (rc=$rc)"; echo "$ko" | tail -2; }
reject "state: inside a team's state folder that is not listed" "state: $T/ks2/other/mine sits inside a team's state folder ($RT/ks2/other)" "" "state: $T/ks2/other/mine"
reject "state: a folder holding a team's state folder" "state: $T/ks2 holds another team's state folder ($T/ks2/other)" "" "state: $T/ks2"
# The same refusals hold for the folder in use when TEAM_STATE_DIR names it (it wins over the key): the
# launcher writes settings, prompts, notes and the log there, and computes every seat's rules from it,
# whichever way it was named. Each names the variable. An empty value is refused too: it would make the
# folder the command runs in the state folder.
rejenv() { # rejenv <what> <expected message> <value>
  local what=$1 msg=$2 out rc; mk ""
  out=$(TEAM_STATE_DIR="$3" $S -c $T/v.yaml check 2>&1); rc=$?
  if [ $rc -ne 0 ] && echo "$out" | grep -qF -- "$msg"; then ok "rejects $what"; else bad "rejects $what (rc=$rc)"; echo "$out" | tail -2; fi
}
rejenv "TEAM_STATE_DIR: the empty string" "TEAM_STATE_DIR is set but empty" ""
rejenv "TEAM_STATE_DIR: a relative path" "TEAM_STATE_DIR must be an absolute path" "rel/st"
rejenv "TEAM_STATE_DIR: a path with .." "TEAM_STATE_DIR must not contain .." "$T/ks/../x"
rejenv "TEAM_STATE_DIR: the filesystem root" "TEAM_STATE_DIR: / is or holds the home folder" "/"
rejenv "TEAM_STATE_DIR: the home folder" "TEAM_STATE_DIR: $HOME is or holds the home folder" "$HOME"
rejenv "TEAM_STATE_DIR: a file" "TEAM_STATE_DIR: $T/ksfile is a file, not a folder" "$T/ksfile"
rejenv "TEAM_STATE_DIR: a volume that is not mounted" "TEAM_STATE_DIR: $nv/st is on $nv, which is not mounted" "$nv/st"
rejenv "TEAM_STATE_DIR: inside the repository" "TEAM_STATE_DIR: $T/repo/st is, holds or sits inside this team's repository (repo.path)" "$T/repo/st"
rejenv "TEAM_STATE_DIR: inside a seat's working directory" "TEAM_STATE_DIR: $T/proj/st is, holds or sits inside seat em's working directory" "$T/proj/st"
rejenv "TEAM_STATE_DIR: inside the worktree folder" "TEAM_STATE_DIR: $VOL/$ROOT/st is, holds or sits inside this team's worktree folder" "$VOL/$ROOT/st"
rejenv "TEAM_STATE_DIR: inside the fabrikito checkout" "TEAM_STATE_DIR: $SRC/lib/st is, holds or sits inside this fabrikito checkout" "$SRC/lib/st"
rejenv "TEAM_STATE_DIR: inside a team's state folder" "TEAM_STATE_DIR: $T/ks2/other/mine sits inside a team's state folder ($RT/ks2/other)" "$T/ks2/other/mine"
rejenv "TEAM_STATE_DIR: a folder holding a team's state folder" "TEAM_STATE_DIR: $T/ks2 holds another team's state folder ($T/ks2/other)" "$T/ks2"
mk ""; TEAM_STATE_DIR=$SRC/.state/e2e-ks-$e2e_vname $S -c $T/v.yaml check >/dev/null 2>&1 && TEAM_STATE_DIR=$T/envst $S -c $T/v.yaml check >/dev/null 2>&1 \
  && ok "accepts TEAM_STATE_DIR: a folder under <checkout>/.state/, and a folder outside every checkout" || bad "accepts TEAM_STATE_DIR in a well-formed place"
# The key is still checked when the variable wins, and the other commands refuse a bad variable as check does.
mk "" "state: rel/st"; out=$(TEAM_STATE_DIR=$T/envst $S -c $T/v.yaml check 2>&1); rc=$?
[ $rc -ne 0 ] && echo "$out" | grep -qF "state must be an absolute path" && ok "state: a bad key is refused even while TEAM_STATE_DIR names the folder in use" || { bad "a bad key under TEAM_STATE_DIR (rc=$rc)"; echo "$out" | tail -2; }
mk ""; out=$(TEAM_STATE_DIR= TEAM_ROLE=em $S -c $T/v.yaml say em "must-not-be-sent" 2>&1); rc=$?
[ $rc -ne 0 ] && echo "$out" | grep -qF "TEAM_STATE_DIR is set but empty" && ok "say refuses an empty TEAM_STATE_DIR instead of logging into the folder it runs in" || { bad "say with an empty TEAM_STATE_DIR (rc=$rc)"; echo "$out" | tail -2; }
# A control character in the state folder's path is refused (#744), in TEAM_STATE_DIR and in state:, as one in
# the team file's path is (#708): fabrikito prints that path in messages and in records that hold one value to
# a line. By code point: U+0000 to U+001F, U+007F, and the C1 controls U+0080 to U+009F. The refusal names the
# variable or the key and shows the value escaped, so the output holds none of those bytes.
# rejctl <what> <the message, with the value as it is shown> <the raw bytes the output must not hold, or "">:
# reads out and rc. A failed case prints the output with its control bytes made visible.
rejctl() {
  if [ $rc -ne 0 ] && echo "$out" | grep -qF -- "$2" && { [ -z "$3" ] || ! printf '%s' "$out" | LC_ALL=C grep -qF -- "$3"; }; then ok "rejects $1"
  else bad "rejects $1 (rc=$rc)"; echo "$out" | tail -2 | LC_ALL=C cat -v | LC_ALL=C cut -c1-400; fi
}
# ctlenv <what> <the value as it is shown, after $T/> <the value, after $T/> <the raw bytes>
ctlenv() {
  mk ""; out=$(TEAM_STATE_DIR="$T/$3" $S -c $T/v.yaml check 2>&1); rc=$?
  rejctl "TEAM_STATE_DIR: $1 (#744)" "TEAM_STATE_DIR holds a control character (shown escaped): $T/$2" "$4"
}
ctlenv "an ESC" 'ce\x1B[31mx' $'ce\033[31mx' $'\033'
ctlenv "a tab" 'ce\tx' $'ce\tx' $'\t'
ctlenv "a DEL (U+007F)" 'ce\x7Fx' $'ce\177x' $'\177'
ctlenv "a C0 control (U+0001)" 'ce\x01x' $'ce\001x' $'\001'
ctlenv "a C1 control (U+009B, which a terminal takes as CSI)" 'ce\xC2\x9Bx' $'ce\302\233x' $'\302\233'
ctlenv "a line break, shown escaped as the other control characters are" 'ce\nx' $'ce\nx' ""
ctlenv "a carriage return" 'ce\rx' $'ce\rx' $'\r'
# ctlkey <what> <the value as it is shown, after $T/> <the value as YAML writes it, after $T/> <the raw bytes>
ctlkey() {
  mk "" "state: \"$T/$3\""; out=$($S -c $T/v.yaml check 2>&1); rc=$?
  rejctl "state: $1 (#744)" "state holds a control character (shown escaped): $T/$2" "$4"
}
ctlkey "an ESC" 'ck\x1B[31mx' 'ck\e[31mx' $'\033'
ctlkey "a tab" 'ck\tx' 'ck\tx' $'\t'
ctlkey "a DEL (U+007F)" 'ck\x7Fx' 'ck\x7Fx' $'\177'
ctlkey "a C0 control (U+0001)" 'ck\x01x' 'ck\x01x' $'\001'
ctlkey "a C1 control (U+009B)" 'ck\xC2\x9Bx' 'ck\u009Bx' $'\302\233'
ctlkey "a line break" 'ck\nx' 'ck\nx' ""
ctlkey "a NUL" 'ck\x00x' 'ck\0x' ""
# The key is refused while the variable names the folder in use, as its other forms are.
mk "" "state: \"$T/ck\\e[31mx\""; out=$(TEAM_STATE_DIR=$T/envst $S -c $T/v.yaml check 2>&1); rc=$?
rejctl "state: an ESC, while TEAM_STATE_DIR names the folder in use (#744)" "state holds a control character (shown escaped): $T/ck\\x1B[31mx" $'\033'
# A TEAM_STATE_DIR that is not valid UTF-8 was refused before, with the bad byte shown as "?": a stray 0x9B,
# which a terminal that reads bytes takes as CSI, does not reach the output either.
mk ""; out=$(TEAM_STATE_DIR="$T/ce"$'\233'"x" $S -c $T/v.yaml check 2>&1); rc=$?
rejctl "TEAM_STATE_DIR: a stray byte 0x9B that is part of no character, without printing it (#744)" "TEAM_STATE_DIR is not valid UTF-8" $'\233'
# By code point, not by byte: U+201B is E2 80 9B, and holds no control character. It stays a state folder's name.
mk ""; TEAM_STATE_DIR="$T/ce"$'\342\200\233'"x" $S -c $T/v.yaml check >/dev/null 2>&1 && mk "" "state: \"$T/ck\\u201Bx\"" && $S -c $T/v.yaml check >/dev/null 2>&1 \
  && ok "accepts TEAM_STATE_DIR and state: with U+201B in the name: its bytes E2 80 9B are no control character (#744)" || bad "accepts a state folder with U+201B in its name"
# A seat started while TEAM_STATE_DIR names another folder than the team file's own (its key, else the
# default) has rules computed from the folder in use. Its settings also deny the team file's own folder,
# in both spellings, as another team's is denied: the triage records, notes, message log and say records
# there are the real team's, and a seat started under a wrong variable must not reach them by accident.
sdeny() { ruby -rjson -e 'puts JSON.parse(STDIN.read)["permissions"]["deny"]'; }
owndeny() { # owndeny <deny list> <folder as configured> <its real path>
  local sp r
  for sp in "$2" "$3"; do for r in "Read(/$sp/triage/**)" "Edit(/$sp/**)" "Read(/$sp/messages.log)" "Read(/$sp/notes/**)" "Read(/$sp/say/**)"; do
    echo "$1" | grep -qxF "$r" || { echo "  missing: $r"; return 1; }
  done; done
}
mk "" "state: $T/ks"; od=$(TEAM_STATE_DIR=$T/envst $TC settings em | sdeny)
owndeny "$od" $T/ks $RT/ks && ok "settings under a TEAM_STATE_DIR that is not the key's folder also deny the key's folder: triage, notes, log, say records and every edit, in both spellings" || { bad "denies for the key's own folder under another TEAM_STATE_DIR"; echo "$od" | grep -F "/ks/" | head -5; }
mk ""; od=$(TEAM_STATE_DIR=$T/envst $TC settings em | sdeny); rsrc=$(cd $SRC && pwd -P)
owndeny "$od" $SRC/.state/tv $rsrc/.state/tv && ok "settings under a TEAM_STATE_DIR also deny the team's default state folder when the team file has no key" || { bad "denies for the default state folder under TEAM_STATE_DIR"; echo "$od" | grep -F "/.state/tv" | head -5; }
# With a key that names a new folder, the default one can still hold the records made before it (a
# team's state there: settings/, launch/, prompts/), and is denied too. The folder is made in a copy of the
# install under $T, never in the tree under test (#701): two runs from one checkout would make and remove the
# same <checkout>/.state/tv. The install is where lib/ really is (team_config.rb takes it from its own real
# path), so lib is copied; roles and plugin are only read, by path, and are links.
ksi=$T/ks-install; mkdir -p $ksi && cp -R $SRC/lib $ksi/lib && ln -s $SRC/roles $ksi/roles && ln -s $SRC/plugin $ksi/plugin \
  && mkdir -p $ksi/.state/tv/settings $ksi/.state/tv/launch $ksi/.state/tv/prompts || bad "test setup: the install copy $ksi"
# The install is named by its real path ($T is reached through a link), so that is the one spelling the
# rules have, as for a checkout that no link leads to.
rksi=$(cd $ksi && pwd -P)
mk "" "state: $T/ks"; od=$(nos ruby $ksi/lib/team_config.rb $T/v.yaml settings em | sdeny)
owndeny "$od" $rksi/.state/tv $rksi/.state/tv &&! echo "$od" | grep -qF "/ks/notes/**)" \
  && ok "settings deny the default state folder when it holds a team's state and the key names another folder, the one in use" || { bad "denies for a default state folder left behind by a key"; echo "$od" | grep -F "/.state/tv" | head -5; }
mk "" "state: $T/ks"; od=$(TEAM_STATE_DIR=$RT/ks $TC settings em | sdeny); on=$(nos $TC settings em | sdeny)
! echo "$od" | grep -qF "/ks/notes/**)" && ! echo "$od" | grep -qxF "Edit(/$T/ks/**)" && ! echo "$od" | grep -qxF "Edit(/$RT/ks/**)" && ! echo "$on" | grep -qF "/ks/notes/**)" \
  && ok "settings add no deny on the team's own state folder when it is the folder in use (TEAM_STATE_DIR naming it by its real path, or no variable)" || { bad "own-folder denies when the folder in use is the team's own"; echo "$od" | grep -F "/ks/" | head -5; }
# A TEAM_STATE_DIR that differs from the team file's own folder only in case (here in a parent folder's
# name, so the two are not side by side) is that folder or another one as the disk says (sec on #388).
mkdir -p "$T/kc/own/settings" "$T/kc/own/launch" "$T/kc/own/prompts"; mk "" "state: $T/kc/own"
od=$(TEAM_STATE_DIR=$T/KC/own $TC settings em | sdeny); kw=$(TEAM_STATE_DIR=$T/KC/own $TC warnings 2>&1)
if [ -d "$T/KC" ]; then
  ! echo "$od" | grep -qF "/kc/own/" && ! echo "$kw" | grep -qF "holds a team's state and is a different folder" \
    && ok "a TEAM_STATE_DIR that differs from the team file's own folder only in case is that folder on a case-insensitive disk" || { bad "TEAM_STATE_DIR in another case, case-insensitive disk"; echo "$od" | grep -F "/kc/own/" | head -3; echo "$kw" | grep -F "different folder"; }
  skip "a TEAM_STATE_DIR that differs from the team file's own folder only in case is another folder on a case-sensitive disk" "case-insensitive disk: $T/KC is $T/kc"
else
  owndeny "$od" $T/kc/own $RT/kc/own && echo "$kw" | grep -qF "warning: the state folder is $T/KC/own (from TEAM_STATE_DIR in the environment), but the team file's own state folder ($T/kc/own, from state: in the team file) holds a team's state and is a different folder." \
    && ok "a TEAM_STATE_DIR that differs from the team file's own folder only in case is another folder on a case-sensitive disk" || { bad "TEAM_STATE_DIR in another case, case-sensitive disk"; echo "$od" | grep -F "/kc/own/" | head -3; echo "$kw" | grep -E "^warning" | cut -c1-200; }
  skip "a TEAM_STATE_DIR that differs from the team file's own folder only in case is that folder on a case-insensitive disk" "case-sensitive disk: $T/KC is another folder"
fi
# check warns when a deny covers a seat's own note (the allow cannot win), and says nothing otherwise.
mk "" "state: $T/ks
$(rule deny "\"Edit(/$RT/ks/**)\"")"; dw=$(nos $S -c $T/v.yaml check 2>&1)
echo "$dw" | grep -qF "warning: em: the deny Edit(/$RT/ks/**) covers its own progress note ($RT/ks/notes/em.md)" && ok "state: check warns when a deny covers a seat's own note" || { bad "state: deny over the note"; echo "$dw" | grep -E "^(warning|error)" | cut -c1-200; }
# A denied folder that holds the note under a dot folder (the default layout, .state/<team>/notes/): * and ** match it (tl on #270).
mkdir -p $T/dk/.state; mk "" "state: $T/dk/.state/tk
$(rule deny "\"Edit(/$RT/dk/**)\"")"; dw=$(nos $S -c $T/v.yaml check 2>&1)
echo "$dw" | grep -qF "the deny Edit(/$RT/dk/**) covers its own progress note ($RT/dk/.state/tk/notes/em.md)" && ok "state: a deny on a folder covers a note under its .state folder" || { bad "state: deny over a note under .state"; echo "$dw" | grep -E "^(warning|error)" | cut -c1-200; }
reject "state: .state of a repository that is not a fabrikito checkout" "state: $T/repo/.state/st is, holds or sits inside this team's repository (repo.path)" "" "state: $T/repo/.state/st"
mk "" "state: $T/ks
$(rule deny "\"Edit(/$RT/elsewhere/**)\", \"Read(/$RT/ks/**)\"")"; dw=$(nos $S -c $T/v.yaml check 2>&1)
! echo "$dw" | grep -qF "covers its own progress note" && ok "state: no warning for a deny elsewhere or on another tool" || { bad "state: a false warning"; echo "$dw" | grep -F "covers its own" | cut -c1-200; }
# The key does not move anything: the old folder, or a link to the same one, is named by check. A throwaway install
# folder holds the default state, which fabrikito's own checkout must not.
IN=$T/kinst; mkdir -p $IN && cp -R $SRC/lib $SRC/roles $IN/ && IC="ruby $IN/lib/team_config.rb $T/v.yaml"
mk "plugin: false" "state: $T/ks"; mkdir -p $IN/.state/tv/notes && echo old > $IN/.state/tv/notes/em.md
dw=$(nos $IC warnings 2>&1)
echo "$dw" | grep -qF "warning: the state folder is $T/ks (from state: in the team file), but the default $RT/kinst/.state/tv also exists (a folder with content) and is a different folder." && ok "state: warns when the key points away from a default folder that has content" || { bad "state: a fresh start next to old state"; echo "$dw" | grep -E "^(warning|error)" | cut -c1-200; }
rm -r "$IN/.state/tv"; ln -s $T/ks $IN/.state/tv; dw=$(nos $IC warnings 2>&1)
echo "$dw" | grep -qF "note: $RT/kinst/.state/tv is a link to the state folder ($T/ks); state: in the team file wins, so the link is unused and can be removed." && ok "state: a default link to the same folder is named as unused" || { bad "state: unused link"; echo "$dw" | grep -E "^(note|error)" | cut -c1-200; }
# A key spelt in another case than the link's folder: the same folder on a case-insensitive disk, another
# on a case-sensitive one, as the disk says (sec on #388).
mk "plugin: false" "state: $T/KS"; dw=$(nos $IC warnings 2>&1)
if [ -d "$T/KS" ]; then
  echo "$dw" | grep -qF "note: $RT/kinst/.state/tv is a link to the state folder ($T/KS);" && ok "state: a default link to the key's folder spelt in another case is named as unused on a case-insensitive disk" || { bad "state: link to the key's folder in another case, case-insensitive disk"; echo "$dw" | grep -E "^(note|warning|error)" | cut -c1-200; }
  skip "state: a default link to a folder whose name differs from the key's only in case is another folder on a case-sensitive disk" "case-insensitive disk: $T/KS is $T/ks"
else
  echo "$dw" | grep -qF "warning: the state folder is $T/KS (from state: in the team file), but the default $RT/kinst/.state/tv also exists (a link to $RT/ks) and is a different folder." \
    && ok "state: a default link to a folder whose name differs from the key's only in case is another folder on a case-sensitive disk" || { bad "state: link to another folder differing in case"; echo "$dw" | grep -E "^(note|warning|error)" | cut -c1-200; }
  skip "state: a default link to the key's folder spelt in another case is named as unused on a case-insensitive disk" "case-sensitive disk: $T/KS is another folder"
fi
mk "plugin: false" "state: $T/ks"
rm "$IN/.state/tv"; dw=$(nos $IC warnings 2>&1)
! echo "$dw" | grep -qE "default .* also exists|is a link to the state folder" && ok "state: no state warning when the default folder is absent" || bad "state: warning without a default folder"
# The .state exemption holds for a fabrikito checkout whose .state is a real folder, and not when it is a link into the checkout (sec on #270).
: > $IN/fabrikito; mk "plugin: false" "state: $IN/.state/e2e-ks"; ivc=$(nos ruby $IN/lib/team_config.rb $T/v.yaml validate 2>&1); irc=$?
mkdir -p $IN/src; rmdir "$IN/.state"; ln -s src $IN/.state; mk "plugin: false" "state: $IN/.state/e2e-ks"; ilc=$(nos ruby $IN/lib/team_config.rb $T/v.yaml validate 2>&1); ilrc=$?
[ $irc = 0 ] && [ $ilrc != 0 ] && echo "$ilc" | grep -qF "is, holds or sits inside this fabrikito checkout" && ok "state: .state of a fabrikito checkout is allowed, and not when .state is a link" || { bad "state: .state link in a fabrikito checkout (real=$irc link=$ilrc)"; echo "$ivc$ilc" | tail -2; }
rm "$IN/.state"
# The .state exemption asks the disk (sec on #388): <checkout>/.State is the checkout's .state on a
# case-insensitive disk, and another folder in the checkout on a case-sensitive one.
mkdir "$IN/.state"; mk "plugin: false" "state: $IN/.State/e2e-ks"; icc=$(nos ruby $IN/lib/team_config.rb $T/v.yaml validate 2>&1); icrc=$?
if [ -d "$IN/.State" ]; then
  [ $icrc = 0 ] && ok "state: <checkout>/.State is the checkout's .state on a case-insensitive disk, and allowed" || { bad "state: <checkout>/.State, case-insensitive disk (rc=$icrc)"; echo "$icc" | tail -2; }
  skip "state: <checkout>/.State is another folder than the checkout's .state on a case-sensitive disk, and refused" "case-insensitive disk: <checkout>/.State is .state itself"
else
  [ $icrc != 0 ] && echo "$icc" | grep -qF "state: $IN/.State/e2e-ks is, holds or sits inside this fabrikito checkout" \
    && ok "state: <checkout>/.State is another folder than the checkout's .state on a case-sensitive disk, and refused" || { bad "state: <checkout>/.State, case-sensitive disk (rc=$icrc)"; echo "$icc" | tail -2; }
  skip "state: <checkout>/.State is the checkout's .state on a case-insensitive disk, and allowed" "case-sensitive disk: <checkout>/.State is another folder"
fi
rmdir "$IN/.state"
# With no .state yet, the part that is missing compares as the disk will compare it once made (qa and tl on
# #388): the checkout spelt in another case, or .State, is the checkout's .state on a case-insensitive disk,
# and another folder on a case-sensitive one, where $T/KINST is made as a folder of its own.
if [ -d "$T/KINST" ]; then
  mk "plugin: false" "state: $T/KINST/.state/e2e-ks"; nc=$(nos ruby $IN/lib/team_config.rb $T/v.yaml validate 2>&1)
  [ $? = 0 ] && ok "state: with no .state yet, the checkout spelt in another case is the checkout on a case-insensitive disk, and allowed" || { bad "state: checkout in another case, no .state, case-insensitive disk"; echo "$nc" | tail -2; }
  mk "plugin: false" "state: $IN/.State/e2e-ks"; nc=$(nos ruby $IN/lib/team_config.rb $T/v.yaml validate 2>&1)
  [ $? = 0 ] && ok "state: with no .state yet, <checkout>/.State is the checkout's .state on a case-insensitive disk, and allowed" || { bad "state: <checkout>/.State, no .state, case-insensitive disk"; echo "$nc" | tail -2; }
  mk "plugin: false"; sed_inplace "s#path: $T/repo,#path: $T/KINST,#" $T/v.yaml; nc=$(TEAM_STATE_DIR=$IN/.state/me ruby $IN/lib/team_config.rb $T/v.yaml validate 2>&1)
  [ $? = 0 ] && ok "TEAM_STATE_DIR: with no .state yet, under a repo.path that is the checkout spelt in another case, on a case-insensitive disk, is allowed" || { bad "TEAM_STATE_DIR: repo.path in another case, no .state, case-insensitive disk"; echo "$nc" | tail -2; }
  for n in "state: with no .state yet, the checkout spelt in another case is another folder on a case-sensitive disk, and refused" \
           "state: with no .state yet, <checkout>/.State is another folder than .state on a case-sensitive disk, and refused" \
           "TEAM_STATE_DIR: with no .state yet, under a repo.path that differs from the checkout only in case, on a case-sensitive disk, is refused"; do
    skip "$n" "case-insensitive disk: $T/KINST is $IN"
  done
else
  mkdir "$T/KINST"
  mk "plugin: false" "state: $T/KINST/.state/e2e-ks"; nc=$(nos ruby $IN/lib/team_config.rb $T/v.yaml validate 2>&1)
  [ $? != 0 ] && echo "$nc" | grep -qF "state: $T/KINST/.state/e2e-ks is, holds or sits inside this fabrikito checkout" \
    && ok "state: with no .state yet, the checkout spelt in another case is another folder on a case-sensitive disk, and refused" || { bad "state: checkout in another case, no .state, case-sensitive disk"; echo "$nc" | tail -2; }
  mk "plugin: false" "state: $IN/.State/e2e-ks"; nc=$(nos ruby $IN/lib/team_config.rb $T/v.yaml validate 2>&1)
  [ $? != 0 ] && echo "$nc" | grep -qF "state: $IN/.State/e2e-ks is, holds or sits inside this fabrikito checkout" \
    && ok "state: with no .state yet, <checkout>/.State is another folder than .state on a case-sensitive disk, and refused" || { bad "state: <checkout>/.State, no .state, case-sensitive disk"; echo "$nc" | tail -2; }
  mk "plugin: false"; sed_inplace "s#path: $T/repo,#path: $T/KINST,#" $T/v.yaml; nc=$(TEAM_STATE_DIR=$IN/.state/me ruby $IN/lib/team_config.rb $T/v.yaml validate 2>&1)
  [ $? != 0 ] && echo "$nc" | grep -qF "TEAM_STATE_DIR: $IN/.state/me is, holds or sits inside this team's repository" \
    && ok "TEAM_STATE_DIR: with no .state yet, under a repo.path that differs from the checkout only in case, on a case-sensitive disk, is refused" || { bad "TEAM_STATE_DIR: repo.path in another case, no .state, case-sensitive disk"; echo "$nc" | tail -2; }
  for n in "state: with no .state yet, the checkout spelt in another case is the checkout on a case-insensitive disk, and allowed" \
           "state: with no .state yet, <checkout>/.State is the checkout's .state on a case-insensitive disk, and allowed" \
           "TEAM_STATE_DIR: with no .state yet, under a repo.path that is the checkout spelt in another case, on a case-insensitive disk, is allowed"; do
    skip "$n" "case-sensitive disk: $T/KINST is another folder"
  done
  rmdir "$T/KINST"
fi
[ ! -e "$IN/.state" ] || bad "state: the no-.state cases left a .state in the checkout"
# up and the seats: no link, no TEAM_STATE_DIR in the seat, one folder for up and for the seat's say.
mk "wrapper: $T/bin/wrap" "state: $T/ks3
prompts: { common: $SRC/roles/common.md }"; sed -e 's/^team: tv/team: tk/' -e 's/prefix: tv/prefix: tk/' $T/v.yaml > $T/k.yaml
up=$(nos env TEAM_VIEW=0 $S -c $T/k.yaml up --no-view em 2>&1); rc=$?; sleep 1
senv=$(tmux show-environment -t '=tk-em:' TEAM_STATE_DIR 2>&1)
[ $rc = 0 ] && [ -f $T/ks3/settings/em.json ] && [ -f $T/ks3/launch/em.sh ] && [ -d $T/ks3/notes ] && [ ! -e $SRC/.state/tk ] && ! echo "$senv" | grep -q "^TEAM_STATE_DIR=" \
  && grep -qF "$RT/ks3/notes/em.md" $T/ks3/prompts/em.md \
  && ok "state: up fills the key's folder (settings, launcher, prompt with the real note path, notes), makes no default folder, and sets no TEAM_STATE_DIR in the seat" || { bad "state: up (rc=$rc env=$senv)"; echo "$up" | tail -3; ls $T/ks3 2>&1; }
env -u TEAM_STATE_DIR TEAM_CONFIG=$T/k.yaml TEAM_ROLE=em TEAM_SCRIPT=$S TEAM_VIEW=0 $S say em "hello-from-key-state" >/dev/null 2>&1; sleep 1
grep -qF "hello-from-key-state" $T/ks3/messages.log 2>/dev/null && [ ! -e $SRC/.state/tk ] \
  && ok "state: a seat's say (TEAM_CONFIG and TEAM_SCRIPT, no TEAM_STATE_DIR) logs in the key's folder, outside the install" || { bad "state: a seat's say"; ls $T/ks3 $SRC/.state 2>&1 | head; }
# The seat was started with the key's folder. A down with the same team file and another state folder
# (this run's TEAM_STATE_DIR) is not that team's down: the seat reads and writes the folder it was started
# with. It stops nothing and names both folders; the down with the seat's own folder stops it.
out=$($S -c $T/k.yaml down --yes 2>&1); rc=$?
[ $rc -ne 0 ] && tmux has-session -t '=tk-em' 2>/dev/null && echo "$out" | grep -qF "its state folder is $RT/ks3, this team's is $RT/state" && echo "$out" | grep -qF "one team file run with two state folders (TEAM_STATE_DIR)" \
  && echo "$out" | grep -qF "is another team's (started with this same team file), not this team's ($T/k.yaml)" \
  && ok "state: down with the seat's team file and another state folder stops nothing, and names both folders and TEAM_STATE_DIR" || { bad "state: down with another state folder than the seat's (rc=$rc)"; echo "$out" | tail -2; }
nos $S -c $T/k.yaml down --yes >/dev/null 2>&1
# up with TEAM_STATE_DIR set: the seat gets that folder (it wins over the key), so its say reads what up wrote.
up=$(TEAM_STATE_DIR=$T/ks4 TEAM_VIEW=0 $S -c $T/k.yaml up --no-view em 2>&1); rc=$?; sleep 1
senv=$(tmux show-environment -t '=tk-em:' TEAM_STATE_DIR 2>&1)
[ $rc = 0 ] && [ "$senv" = "TEAM_STATE_DIR=$T/ks4" ] && [ -f $T/ks4/settings/em.json ] \
  && ok "state: up with TEAM_STATE_DIR set passes the resolved folder to the seat's session" || { bad "state: TEAM_STATE_DIR passed to the seat (rc=$rc env=$senv)"; echo "$up" | tail -3; }
TEAM_STATE_DIR=$T/ks4 $S -c $T/k.yaml down --yes >/dev/null 2>&1

echo "--- a path from the team file or the environment keeps every character (#442)"
# On macOS, Ruby's File.expand_path and File.absolute_path leave some invisible characters out of the
# path they return (U+200C-U+200F, U+202A-U+202E, U+FEFF), which APFS does not ignore: the path named
# another folder. U+200C (zero-width non-joiner) is common in Persian and Urdu words. Every value below
# holds one: the team file's folder, repo.path, storage.volume and storage.root, state:, a project seat's
# folder, roles.<id>.tmpdir (inside the volume and naming the team and the role, as validate asks) and CLAUDE_CONFIG_DIR. Linux keeps them on main too.
Z=$'\xe2\x80\x8c'; Q=$T/z442; RQ=$RT/z442
mkdir -p "$Q/d${Z}ir" "$Q/r${Z}epo" "$Q/s${Z}eat" "$Q/st${Z}ate" "$Q/v${Z}ol/t${Z}mp/tz/z1" "$Q/c${Z}fg" "$Q/v${Z}ol" \
  && git init -q "$Q/r${Z}epo" && git init -q "$Q/s${Z}eat" || bad "z442: folders with U+200C in their names"
cat > "$Q/d${Z}ir/team.yaml" <<Y
team: tz
repo: { path: "$Q/r${Z}epo", github: local/origin.git, base: origin/main }
project: { name: TestBoard, url: "https://github.com/users/x/projects/9" }
storage: { volume: "$Q/v${Z}ol", root: "r${Z}oot" }
state: "$Q/st${Z}ate"
sessions: { tmux_server: default, prefix: tz }
prompts: { common: $SRC/roles/common.md }
roles:
  z1: { title: Z1, workdir: { type: project, path: "$Q/s${Z}eat" }, tmpdir: "$Q/v${Z}ol/t${Z}mp/tz/z1", prompt_text: "p" }
Y
ztc() { env -u TEAM_STATE_DIR CLAUDE_CONFIG_DIR="$Q/c${Z}fg" ruby $SRC/lib/team_config.rb "$Q/d${Z}ir/team.yaml" "$@"; }
zout=$(ztc validate 2>&1); zrc=$?
zbad=
[ "$zrc" = 0 ] || zbad="$zbad validate"
[ "$(ztc get repo.path 2>/dev/null)" = "$Q/r${Z}epo" ] || zbad="$zbad repo.path"
[ "$(ztc get storage.volume 2>/dev/null)" = "$Q/v${Z}ol" ] || zbad="$zbad storage.volume"
[ "$(ztc get storage.worktree_root 2>/dev/null)" = "$Q/v${Z}ol/r${Z}oot" ] || zbad="$zbad storage.worktree_root"
[ "$(ztc get state.dir 2>/dev/null)" = "$Q/st${Z}ate" ] || zbad="$zbad state.dir"
[ "$(ztc get state.own_dir 2>/dev/null)" = "$Q/st${Z}ate" ] || zbad="$zbad state.own_dir"
[ "$(ztc get claude.config_dir 2>/dev/null)" = "$Q/c${Z}fg" ] || zbad="$zbad claude.config_dir"
[ "$(ztc workdir z1 2>/dev/null)" = "$Q/s${Z}eat" ] || zbad="$zbad workdir"
[ "$(ztc role z1 tmpdir 2>/dev/null)" = "$Q/v${Z}ol/t${Z}mp/tz/z1" ] || zbad="$zbad tmpdir"
[ -z "$zbad" ] && ok "a path with U+200C in the team file or CLAUDE_CONFIG_DIR: validate passes, and get, workdir and tmpdir print it with the character kept" \
  || { bad "paths with U+200C:$zbad"; printf '%s\n' "$zout" | tail -2; for k in repo.path storage.volume state.dir claude.config_dir; do ztc get $k | LC_ALL=C cat -v; done; }
# settings: the config folder's rules, the seat's note and temp folder, and the auto-memory folders of the
# repository and of the seat's folder, whose names have one - for U+200C, as Claude Code names them.
zset=$(ztc settings z1 2>&1)
zbad=
for r in "Edit(/$Q/c${Z}fg/settings.json)" "Edit(/$Q/v${Z}ol/t${Z}mp/tz/z1/**)" "Edit(/$Q/st${Z}ate/notes/z1.md)" \
  "Edit(/$Q/c${Z}fg/projects/$(enc $Q/r)-epo/memory/**)" "Edit(/$Q/c${Z}fg/projects/$(enc $Q/s)-eat/memory/**)" \
  "Edit(/$Q/c${Z}fg/projects/$(enc $RQ/r)-epo/memory/**)" "Edit(/$Q/c${Z}fg/projects/$(enc $RQ/s)-eat/memory/**)"; do
  # -E UTF-8 (#366): outside a UTF-8 locale ruby takes ARGV as binary, and a rule with U+200C would then never
  # equal the same rule parsed from the JSON, whatever settings printed.
  printf '%s' "$zset" | ruby -E UTF-8 -rjson -e 'p = JSON.parse(STDIN.read)["permissions"]; exit((p["deny"] + p["allow"]).include?(ARGV[0]) ? 0 : 1)' "$r" 2>/dev/null || zbad="$zbad $r"
done
for c in cfg vol state repo seat; do printf '%s' "$zset" | grep -qF "$Q/$c" && zbad="$zbad shortened($c)"; done
[ -z "$zbad" ] && ok "settings: the config folder, the note, the temp folder and the auto-memory folders of a team with U+200C in its paths keep the character" \
  || { bad "settings with U+200C paths:$zbad"; printf '%s' "$zset" | grep -E 'memory|cfg' | head -6 | LC_ALL=C cat -v; }
# Outside a UTF-8 locale (LC_ALL=C, env -i, cron) this file's own folder is tagged US-ASCII: a copy installed in
# a folder with é in its name must still load and spell the team's paths, as on main.
mkdir -p "$Q/i"$'\xc3\xa9'"nst" && cp -R $SRC/lib $SRC/roles $SRC/plugin "$Q/i"$'\xc3\xa9'"nst/" || bad "z442: a copy in a folder with é"
zic() { env -u TEAM_STATE_DIR LC_ALL=C CLAUDE_CONFIG_DIR="$Q/c${Z}fg" ruby "$Q/i"$'\xc3\xa9'"nst/lib/team_config.rb" "$Q/d${Z}ir/team.yaml" "$@"; }
zout=$(zic validate 2>&1); zrc=$?
[ "$zrc" = 0 ] && [ "$(zic get repo.path 2>&1)" = "$Q/r${Z}epo" ] && [ "$(zic get claude.config_dir 2>&1)" = "$Q/c${Z}fg" ] \
  && ok "under LC_ALL=C, a copy installed in a folder with é in its name loads, validates and prints the team's paths with U+200C kept" \
  || { bad "LC_ALL=C and an install folder with é (validate rc=$zrc)"; printf '%s\n' "$zout" | tail -2 | LC_ALL=C cat -v; zic get repo.path 2>&1 | tail -1 | LC_ALL=C cat -v; }
# The install folder's own name may hold one too (#465): fabrikito and its Ruby files load from it as from a
# plain folder. Two copies, one in a plain folder (fplain) and one in a folder with U+200C: check prints the
# same from both, but for the folder's name; validate passes under LC_ALL=C and with no locale at all (env -i),
# and settings denies edits to the copy's own lib folder, named with the character kept; run-exclusive runs a
# command.
# The install folder is printed as the system resolves it ($RQ, not the link $Q), since $T is reached by a link.
# check shows the folder escaped where it names it as a path (#561: f\xE2\x80\x8Cab), so both spellings map to <install>.
ZF="$Q/f${Z}ab" ZP="$Q/fplain" ZFR="$RQ/f${Z}ab" ZPR="$RQ/fplain"
for zd in "$ZF" "$ZP"; do mkdir -p "$zd" && cp -R $SRC/fabrikito $SRC/lib $SRC/roles $SRC/plugin "$zd/" || bad "z465: a copy in $zd"; done
zchk() { env -u TEAM_STATE_DIR CLAUDE_CONFIG_DIR="$Q/c${Z}fg" "$1/fabrikito" -c "$Q/d${Z}ir/team.yaml" check 2>&1; }
zpo=$(zchk "$ZP"); zprc=$?; zfo=$(zchk "$ZF"); zfrc=$?
# On Linux check names the launcher in an attach command too, quoted for a shell (#723): printf %q under
# LC_ALL=C spells U+200C its own way, so that word maps to <install>/fabrikito as this same shell quotes it.
for zd in "$ZFR" "$ZF"; do zq=$(export LC_ALL=C; printf '%q' "$zd/fabrikito"); zfo=${zfo//"$zq"/<install>/fabrikito}; done
[ "$zprc" = 0 ] && [ "$zfrc" = 0 ] && [ "$(printf '%s\n' "$zfo" | sed -e "s|${ZFR%%$Z*}\\\\xE2\\\\x80\\\\x8C${ZFR#*$Z}|<install>|g" -e "s|${ZF%%$Z*}\\\\xE2\\\\x80\\\\x8C${ZF#*$Z}|<install>|g" -e "s|$ZFR|<install>|g" -e "s|$ZF|<install>|g")" = "$(printf '%s\n' "$zpo" | sed -e "s|$ZPR|<install>|g" -e "s|$ZP|<install>|g")" ] \
  && ok "check from a copy installed in a folder with U+200C in its name prints what the same copy prints from a plain folder" \
  || { bad "check from an install folder with U+200C (rc=$zfrc, plain rc=$zprc)"; printf '%s\n' "$zfo" | tail -3 | LC_ALL=C cat -v; }
zfv() { "$@" ruby "$ZF/lib/team_config.rb" "$Q/d${Z}ir/team.yaml" validate >/dev/null 2>&1 && "$@" ruby "$ZF/lib/team_config.rb" "$Q/d${Z}ir/team.yaml" settings z1 2>/dev/null | grep -qF "\"Edit(/$ZFR/lib/**)\""; }
zbad=
zfv env -u TEAM_STATE_DIR LC_ALL=C CLAUDE_CONFIG_DIR="$Q/c${Z}fg" || zbad="$zbad LC_ALL=C"
zfv env -i PATH="$PATH" HOME="$HOME" CLAUDE_CONFIG_DIR="$Q/c${Z}fg" || zbad="$zbad env-i"
[ -z "$zbad" ] && ok "a copy installed in a folder with U+200C in its name loads and validates under LC_ALL=C and env -i, its own folder named in settings with the character kept" \
  || { bad "install folder with U+200C:$zbad"; env -i PATH="$PATH" HOME="$HOME" ruby "$ZF/lib/team_config.rb" "$Q/d${Z}ir/team.yaml" validate 2>&1 | tail -2 | LC_ALL=C cat -v; }
mkdir -p "$Q/rl465" && chmod 700 "$Q/rl465"
zro=$(FABRIKITO_RUN_LOCK="$Q/rl465/run-exclusive.lock" FACTORY_RUN_LOCK="$Q/rl465/run-exclusive.lock" "$ZF/fabrikito" run-exclusive -- sh -c 'echo z465-ran' 2>&1); zrrc=$?
[ "$zrrc" = 0 ] && printf '%s\n' "$zro" | grep -qx 'z465-ran' \
  && ok "run-exclusive from a copy installed in a folder with U+200C in its name runs the command" \
  || { bad "run-exclusive from an install folder with U+200C (rc=$zrrc)"; printf '%s\n' "$zro" | tail -2 | LC_ALL=C cat -v; }

echo "--- releases: the release checkouts' code (#195)"
# releases: names the folder of fabrikito release checkouts (docs/pinned-release.md). Every seat gets an Edit deny, as a
# glob under the folder in both its spellings, on each checkout's code, team files and prompts, so a checkout added later
# is covered by the rules already written; a team that does not run from a checkout there also gets one on each
# checkout's .state. L195's folder holds fab-a, a copy of this fabrikito that one team runs from, fab-b, a second
# checkout (its two marker files, and lib/x), and junk, which is no checkout. $T runs through a link, so $RL195 is the
# folder's other spelling.
L195=$T/l195 RL195=$RT/l195
mkdir -p $L195/proj $L195/st/state $L195/rel/fab-a/.state $L195/rel/fab-b/lib $L195/rel/junk
cp -R $SRC/fabrikito $SRC/lib $SRC/roles $SRC/plugin $L195/rel/fab-a/ || bad "r195: the copy in fab-a"
: > $L195/rel/fab-b/fabrikito; : > $L195/rel/fab-b/lib/team_config.rb; : > $L195/rel/fab-b/lib/x
# A state link left in fab-a, as the older way of docs/pinned-release.md makes one: the notes' other spelling.
ln -s $L195/st/state $L195/rel/fab-a/.state/tr
# Two links in the folder: lnk-out to a checkout outside it, whose own path no deny names, so check warns and does not
# count it; lnk-in to fab-b, which is that checkout, counted once and not warned about.
mkdir -p $L195/outco/lib && : > $L195/outco/fabrikito && : > $L195/outco/lib/team_config.rb
ln -s $L195/outco $L195/rel/lnk-out && ln -s $L195/rel/fab-b $L195/rel/lnk-in
git clone -q $T/local/origin.git $L195/repo 2>/dev/null || bad "r195: the clone at $L195/repo"
# mk195 <top-level lines>: the team file $L195/r.yaml.
mk195() {
  cat > $L195/r.yaml <<Y
team: tr
repo: { path: $L195/repo, github: local/origin.git }
project: { name: B, url: "https://github.com/users/x/projects/9" }
storage: { volume: $VOL, root: $ROOT }
sessions: { tmux_server: default, prefix: tr }
${1:-}
roles:
  em: { title: M, workdir: { type: project, path: $L195/proj }, prompt_text: "p" }
  w: { title: W, workdir: { type: worktree, name: r195-w }, prompt_text: "p", tmpdir: $VOL/$ROOT-t195/tr/w }
Y
}
# set195 <checkout> <role>: the seat's settings as that checkout's team_config.rb writes them. chk195 <checkout>: its check.
set195() { TEAM_STATE_DIR=$L195/st/state ruby "$1/lib/team_config.rb" $L195/r.yaml settings "$2" 2>&1; }
chk195() { TEAM_STATE_DIR=$L195/st/state "$1/fabrikito" -c $L195/r.yaml check 2>&1; }
# want195 <glob>...: the rules expected under the folder, both spellings, sorted. got195 <settings file>: its rules there.
want195() {
  local x g
  for x in "$L195/rel" "$RL195/rel"; do
    for g in '*/fabrikito' '*/factory.sh' '*/lib/**' '*/roles/**' '*/plugin/**' '*/teams/**' '*/projects/**' "$@"; do printf 'Edit(/%s/%s)\n' "$x" "$g"; done
  done | LC_ALL=C sort -u
}
got195() { rules "$1" deny | grep -F -e "Edit(/$L195/rel/*/" -e "Edit(/$RL195/rel/*/" | LC_ALL=C sort -u; }
# cov195 <settings file> <path>: the deny rules of that file that cover the path, by the matcher check uses
# (edit_deny_covers?), with team_config.rb loaded under a command that only lists the roles.
cov195() {
  TEAM_STATE_DIR=$L195/st/state ruby -rjson -e 'tc, j, f, path = ARGV.shift(4); ARGV.replace([f, "ids"]); $stdout = File.open(File::NULL, "w"); load tc; $stdout = STDOUT
    c = TeamConfig.new(f); puts JSON.parse(File.read(j))["permissions"]["deny"].select { |r| c.edit_deny_covers?(r, path) }' "$SRC/lib/team_config.rb" "$1" $L195/r.yaml "$2"
}
mk195 "releases: $L195/rel"
for r in em w; do set195 $L195/rel/fab-a $r > $L195/in-$r.json; set195 $SRC $r > $L195/out-$r.json; done
[ "$(got195 $L195/in-em.json)" = "$(want195)" ] && [ "$(got195 $L195/in-w.json)" = "$(want195)" ] \
  && ok "releases: every seat of a team running from a checkout in the folder gets Edit denies on each checkout's code, team files and prompts there, both spellings, and none on .state" \
  || { bad "releases: the denies of a team running from the folder"; got195 $L195/in-em.json; head -3 $L195/in-em.json; }
[ "$(got195 $L195/out-em.json)" = "$(want195 '*/.state/**')" ] && [ "$(got195 $L195/out-w.json)" = "$(want195 '*/.state/**')" ] \
  && ok "releases: every seat of a team running from outside the folder gets the same denies and one on each checkout's .state" \
  || { bad "releases: the denies of a team running from outside the folder"; got195 $L195/out-em.json; head -3 $L195/out-em.json; }
[ -n "$(cov195 $L195/in-em.json $L195/rel/fab-b/lib/x)" ] && [ -n "$(cov195 $L195/in-em.json $RL195/rel/fab-b/lib/x)" ] && [ -z "$(cov195 $L195/in-em.json $L195/rel/fab-b/docs/x.md)" ] \
  && ok "releases: the denies cover the second checkout's lib/x by either spelling, and leave its docs/ open" \
  || { bad "releases: what the denies cover in the second checkout"; cov195 $L195/in-em.json $L195/rel/fab-b/lib/x; }
# em's note by its real path and through fab-a's state link: no deny of the team running from fab-a covers either, so
# it keeps its note; the .state glob of a team outside the folder covers the link's spelling, not the real path.
n195=$RL195/st/state/notes/em.md
[ -z "$(cov195 $L195/in-em.json $n195)" ] && [ -z "$(cov195 $L195/in-em.json $L195/rel/fab-a/.state/tr/notes/em.md)" ] \
  && [ -n "$(cov195 $L195/out-em.json $L195/rel/fab-a/.state/tr/notes/em.md)" ] && [ -z "$(cov195 $L195/out-em.json $n195)" ] \
  && ok "releases: no deny covers the note of a team running from the folder, by its real path or through the state link there; outside, only the link's spelling is" \
  || { bad "releases: the denies on em's note"; cov195 $L195/in-em.json $L195/rel/fab-a/.state/tr/notes/em.md; cov195 $L195/out-em.json $n195; }
cin=$(chk195 $L195/rel/fab-a); cinrc=$?
[ $cinrc = 0 ] && echo "$cin" | grep -qxF "releases  : $L195/rel (2 checkouts)" \
  && echo "$cin" | grep -qF "warning: releases: $L195/rel/junk is not a fabrikito checkout" && [ "$(echo "$cin" | grep -c '^warning: releases: ')" = 2 ] \
  && echo "$cin" | grep -qF "warning: releases: $L195/rel/lnk-out is a link to $RL195/outco, outside the folder" && ! echo "$cin" | grep -qF "$L195/rel/lnk-in" \
  && echo "$cin" | sed -n '/^\[em\]/,/^\[w\]/p' | grep -qF ", Edit deny on $(want195 | wc -l | tr -d ' ') release-checkout paths" \
  && ! echo "$cin" | grep -qF 'covers its own progress note' \
  && ok "releases: check from the copy in the folder names the folder and its 2 checkouts (no link counted), warns about the folder there that is no checkout and the link that leads out, counts em's denies, and warns of no deny on a note" \
  || { bad "releases: check from the copy in the folder (rc=$cinrc)"; echo "$cin" | grep -E 'releases|release-checkout|progress note|^error' | head -5; }
cout=$(chk195 $SRC); coutrc=$?
[ $coutrc = 0 ] && echo "$cout" | grep -qxF "releases  : $L195/rel (2 checkouts)" \
  && echo "$cout" | sed -n '/^\[w\]/,$p' | grep -qF ", Edit deny on $(want195 '*/.state/**' | wc -l | tr -d ' ') release-checkout paths" \
  && ok "releases: check from outside the folder counts the .state denies too" \
  || { bad "releases: check from outside the folder (rc=$coutrc)"; echo "$cout" | grep -E 'releases|release-checkout|^error' | head -5; }
mkdir -p $L195/rel/fab-c/lib/new && : > $L195/rel/fab-c/fabrikito && : > $L195/rel/fab-c/lib/team_config.rb
[ -n "$(cov195 $L195/in-em.json $L195/rel/fab-c/lib/new/x.rb)" ] && [ -n "$(cov195 $L195/out-w.json $RL195/rel/fab-c/plugin/skills/x/SKILL.md)" ] \
  && ok "releases: a checkout added to the folder after the settings were written is covered by them" \
  || { bad "releases: a checkout added later"; cov195 $L195/in-em.json $L195/rel/fab-c/lib/new/x.rb; }
# Without the key nothing changes: each seat's settings are the keyed ones less the folder's rules, and check prints the
# same, less its releases line, the warning and the count.
strip195() { ruby -rjson -e 'a, b = ARGV; j = JSON.parse(STDIN.read); j["permissions"]["deny"].reject! { |r| r.start_with?("Edit(/#{a}/*/", "Edit(/#{b}/*/") }; puts JSON.pretty_generate(j)' "$L195/rel" "$RL195/rel"; }
canon195() { ruby -rjson -e 'puts JSON.pretty_generate(JSON.parse(STDIN.read))'; }
nochk195() { printf '%s\n' "$1" | grep -v -e '^releases  : ' -e '^warning: releases: ' | sed 's/, Edit deny on [0-9]* release-checkout paths//'; }
mk195 ""
nk=""
for x in "in:$L195/rel/fab-a" "out:$SRC"; do for r in em w; do
  [ "$(set195 "${x#*:}" $r | canon195)" = "$(strip195 < $L195/${x%%:*}-$r.json)" ] || nk="$nk ${x%%:*}-$r"
done; done
c0in=$(chk195 $L195/rel/fab-a); c0out=$(chk195 $SRC)
[ -z "$nk" ] && [ "$(nochk195 "$cin")" = "$c0in" ] && [ "$(nochk195 "$cout")" = "$c0out" ] && ! printf '%s\n' "$c0in" "$c0out" | grep -qE 'release-checkout|^releases' \
  && ok "releases: without the key each seat's settings are the keyed ones less the folder's denies, and check prints the same less its releases line, warning and count" \
  || { bad "releases: without the key:$nk"; diff <(nochk195 "$cin") <(printf '%s\n' "$c0in") | head -5; }
# The host file may set the key: a path on one host, as state: is.
printf 'releases: %s\n' "$L195/rel" > $L195/r.host.yaml
chost=$(chk195 $SRC); chrc=$?
set195 $SRC em > $L195/host-em.json
[ $chrc = 0 ] && echo "$chost" | grep -qxF "  releases: $L195/rel" && echo "$chost" | grep -qxF "releases  : $L195/rel (3 checkouts)" \
  && [ "$(got195 $L195/host-em.json)" = "$(want195 '*/.state/**')" ] \
  && ok "releases: the host file may set the key, with the same denies" || { bad "releases: the key in the host file (rc=$chrc)"; echo "$chost" | grep -E 'releases|^error' | head -3; }
rm "$L195/r.host.yaml"
# The refusals: the folder must be an absolute path to a folder that is there, and neither / nor the storage volume, nor
# be or hold, by either spelling, repo.path, a seat's working folder, the state folder or a seat's temp folder.
rej195() {
  local what=$1 msg=$2 out rc; mk195 "$3"
  out=$(chk195 $SRC); rc=$?
  if [ $rc -ne 0 ] && echo "$out" | grep -qF -- "$msg"; then ok "releases: check refuses $what"; else bad "releases: check refuses $what (rc=$rc)"; echo "$out" | tail -2; fi
}
ln -s $L195/repo $L195/replink
rej195 "a value that is not a path" "releases must be the path of the folder that holds the release checkouts" "releases: [a, b]"
rej195 "a relative path" "releases: rel195 is not an absolute path" "releases: rel195"
rej195 "a path with .. in it" "releases: $L195/rel/../rel is not an absolute path" "releases: $L195/rel/../rel"
# A ~user form is refused as state: refuses it, before any lookup of that user, which would end in a backtrace.
mk195 "releases: ~nosuchuser195/rel"
tuo=$(chk195 $SRC); tuorc=$?
[ $tuorc != 0 ] && echo "$tuo" | grep -qF "releases: ~nosuchuser195/rel is not an absolute path" && ! echo "$tuo" | grep -qE 'Error|from .*\.rb:[0-9]' \
  && ok "releases: check refuses a ~user form with one line, no backtrace" || { bad "releases: the ~user form (rc=$tuorc)"; echo "$tuo" | tail -3; }
rej195 "the filesystem root" "releases: / is the filesystem root" "releases: /"
rej195 "the storage volume" "releases: $VOL is or holds the storage volume (storage.volume)" "releases: $VOL"
if [ "$(dirname "$VOL")" != / ]; then
  rej195 "a folder that holds the storage volume" "releases: $(dirname "$VOL") is or holds the storage volume (storage.volume)" "releases: $(dirname "$VOL")"
else skip "releases: check refuses a folder that holds the storage volume" "the volume $VOL sits in /, which the root's own refusal covers"; fi
rej195 "a folder that is not there" "releases: $L195/nope is not there" "releases: $L195/nope"
rej195 "repo.path" "releases: $L195/repo is, holds or sits inside repo.path" "releases: $L195/repo"
rej195 "a folder that holds repo.path" "releases: $L195 is, holds or sits inside repo.path" "releases: $L195"
rej195 "a link to repo.path" "releases: $L195/replink is, holds or sits inside repo.path" "releases: $L195/replink"
rej195 "a seat's working folder" "releases: $L195/proj is, holds or sits inside seat em's working folder" "releases: $L195/proj"
rej195 "a folder inside a seat's working folder" "releases: $L195/proj/rel is, holds or sits inside seat em's working folder" "releases: $L195/proj/rel"
rej195 "a folder that holds a worktree seat's folder" "releases: $VOL/$ROOT is, holds or sits inside seat w's working folder" "releases: $VOL/$ROOT"
rej195 "a folder that holds the state folder" "releases: $L195/st is, holds or sits inside the state folder" "releases: $L195/st"
rej195 "a folder that holds a seat's temp folder" "releases: $VOL/$ROOT-t195 is, holds or sits inside seat w's temp folder" "releases: $VOL/$ROOT-t195"
mk195 "releases: $L195/rel"
so=$(TEAM_STATE_DIR=$L195/rel/fab-a/.state/tr $S -c $L195/r.yaml check 2>&1); sorc=$?
[ $sorc != 0 ] && echo "$so" | grep -qF "releases: $L195/rel is, holds or sits inside the state folder ($L195/rel/fab-a/.state/tr)" \
  && ok "releases: check refuses a folder that holds the state folder as it is spelled, through a link in a checkout there" \
  || { bad "releases: the state folder spelled through a link in the folder (rc=$sorc)"; echo "$so" | tail -2; }
mk195 "releases: $L195/repo"
uo=$(TEAM_STATE_DIR=$L195/st/state $S -c $L195/r.yaml up --no-view em 2>&1); urc=$?
[ $urc != 0 ] && echo "$uo" | grep -qF "releases: $L195/repo is, holds or sits inside repo.path" && ! tmux has-session -t '=tr-em:' 2>/dev/null \
  && ok "releases: up refuses the same, starting nothing" || { bad "releases: up's refusal (rc=$urc)"; echo "$uo" | tail -2; }
# The commands that stop, list or message a running team check only the value's form (--missing-project-ok), so a team
# already running can still be stopped.
mvo=$(TEAM_STATE_DIR=$L195/st/state ruby $SRC/lib/team_config.rb $L195/r.yaml validate --missing-project-ok 2>&1); mvrc=$?
mk195 "releases: rel195"
mfo=$(TEAM_STATE_DIR=$L195/st/state ruby $SRC/lib/team_config.rb $L195/r.yaml validate --missing-project-ok 2>&1); mfrc=$?
[ $mvrc = 0 ] && [ $mfrc != 0 ] && echo "$mfo" | grep -qF "releases: rel195 is not an absolute path" \
  && ok "releases: down, status and say pass over the folder refusals (here, repo.path as the folder) and still refuse a value that is no absolute path" \
  || { bad "releases: --missing-project-ok (rc=$mvrc, form rc=$mfrc)"; echo "$mvo$mfo" | tail -2; }
# Whether the launcher runs from a checkout in the folder asks the disk: on a case-sensitive disk a copy under Rel/ is
# not in releases: rel/, so its team keeps the .state deny.
mkdir -p $L195/cs/rel $L195/cs/Rel
if [ "$(ls $L195/cs | wc -l | tr -d ' ')" = 2 ]; then
  mkdir -p $L195/cs/Rel/fab && cp -R $SRC/fabrikito $SRC/lib $SRC/roles $SRC/plugin $L195/cs/Rel/fab/
  mk195 "releases: $L195/cs/rel"
  set195 $L195/cs/Rel/fab em | grep -qF "\"Edit(/$L195/cs/rel/*/.state/**)\"" \
    && ok "releases: on a case-sensitive disk a team running from a folder whose name differs from the releases folder's only in case keeps the .state deny" \
    || { bad "releases: the .state deny on a case-sensitive disk"; set195 $L195/cs/Rel/fab em | grep -F '/cs/rel/' | head -3; }
else skip "releases: on a case-sensitive disk a team running from a folder whose name differs from the releases folder's only in case keeps the .state deny" "this disk is case-insensitive: Rel and rel are one folder"; fi
e2e_end=settings # the last line: test/e2e.sh checks that the file ran to here
