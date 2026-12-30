# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# check's warnings: held seat-to-seat messages (#36), merging (#58).
echo "--- check warnings: held seat-to-seat messages (#36) and merging (#58)"
# held <what> <expect: yes|no|note> : runs check on v.yaml and looks for the held-message lines.
# check reads crossSessionInbound (#826) from user settings too, and the run clears CLAUDE_CONFIG_DIR, so these
# cases name an empty throwaway config folder ($T/cxi/none): the user's own settings cannot decide them.
# After every line about held messages, check says which files it read for crossSessionInbound (held_cxi);
# without such a line, that line is not there either.
cxm=/etc/claude-code; [ "$FAB_OS" = macos ] && cxm="/Library/Application Support/ClaudeCode" # portable-ok: Claude Code's documented managed settings folders, written out so the cases check the layer's value
cxread() { echo "  check reads crossSessionInbound from the files as they are now: managed settings in $cxm (managed-settings.json, managed-settings.d), $T/cxi/$1/settings.json, and each seat's .claude/settings.json and .claude/settings.local.json; the --settings file fabrikito writes sets none. It does not read server-managed settings or a macOS configuration profile: where one delivers policy, that decides in place of the managed files."; }
held_cxi=$(cxread none)
# A managed settings folder on the host could decide these cases too (tl on #846): they are skipped there.
held() {
  [ -e "$cxm" ] && { skip "$1" "this host has a managed settings folder, $cxm, which could decide it"; return; }
  local out; out=$(CLAUDE_CONFIG_DIR=$T/cxi/none $S -c $T/v.yaml check 2>&1) || { bad "$1: check failed"; echo "$out" | tail -2; return; }
  case $2 in
    yes) echo "$out" | grep -qF "warning: seat-to-seat messages will be held. Prompting for permissions: $3. Bypassing them: $4." && echo "$out" | grep -qF "from a bypass seat to a prompting seat, and from a prompting seat to a bypass seat" && echo "$out" | grep -qxF "$held_cxi" && ok "$1: warns, naming each class and both directions" || { bad "$1: held warning"; echo "$out" | grep -A2 -E "^(warning|note)"; } ;;
    no) echo "$out" | grep -qE "^(warning: seat-to-seat|note: check cannot see)|check reads crossSessionInbound" && { bad "$1: unexpected held warning"; echo "$out" | grep -A2 -E "^(warning|note)"; } || ok "$1: no held-message warning" ;;
    note) echo "$out" | grep -qF "note: check cannot see the permission mode of $3 (inherited from settings)" && ! echo "$out" | grep -qF "warning: seat-to-seat" && ! echo "$out" | grep -qF "check reads crossSessionInbound" && ok "$1: notes the seats whose mode check cannot see, without a warning" || { bad "$1: inherit note"; echo "$out" | grep -A2 -E "^(warning|note)"; } ;;
  esac
}
w9() { echo "  w9: { title: N, workdir: { type: project, path: $T/proj }, prompt_text: \"p\"${1:+, $1} }" >> $T/v.yaml; }
# The merge spellings tl chose in #85, in MERGE_PATTERNS order: as a YAML list (guard), and as
# check names them (all; rest is all but the first).
guard='"Bash(gh pr merge *)", "Bash(gh pr -* merge *)", "Bash(gh pr -* merge)", "Bash(gh api *pulls/*/merge*)", "Bash(gh api *repos/*/merges*)", "Bash(gh api graphql*mergePullRequest*)", "Bash(gh api graphql*enablePullRequestAutoMerge*)", "Bash(gh api graphql*mergeBranch*)"'
rest='Bash(gh pr -* merge *), Bash(gh pr -* merge), Bash(gh api *pulls/*/merge*), Bash(gh api *repos/*/merges*), Bash(gh api graphql*mergePullRequest*), Bash(gh api graphql*enablePullRequestAutoMerge*), Bash(gh api graphql*mergeBranch*)'
all="Bash(gh pr merge *), $rest"
mk "permission_mode: bypassPermissions" "$(rule ask "$guard")"; w9 "permission_mode: auto"
held "a bypass team with one auto seat" yes "w9 (auto)" "em (bypassPermissions)"
mk "permission_mode: bypassPermissions" "$(rule ask "$guard")"; w9 "permission_mode: plan"
held "plan mode in a role (bypass switched off by its settings)" yes "w9 (plan)" "em (bypassPermissions)"
mk "permission_mode: auto" "$(rule ask "$guard")" ", permission_mode: bypassPermissions"; w9 "permission_mode: dontAsk"
held "a role in bypass on an auto team" yes "w9 (dontAsk)" "em (bypassPermissions)"
mk "permission_mode: auto" "$(rule ask "$guard")"; w9 "permission_mode: acceptEdits"
held "auto and acceptEdits (one class)" no
mk "permission_mode: bypassPermissions" "$(rule ask "$guard")"; w9
held "every seat in bypass" no
mk "" "$(rule ask "$guard")"; w9
held "every seat inheriting its mode" no
mk "" "$(rule ask "$guard")"; w9 "permission_mode: auto"
held "one seat inheriting beside one with a mode" note "em"
# What check says for a crossSessionInbound in force (#826), on a bypass seat (em) and an auto seat (w9): with no
# value, the warning above. cxu <name> <json> writes the throwaway user settings $T/cxi/<name>/settings.json, and
# cxc <name> runs check with that config folder. The names differ in more than case: a volume may ignore case.
# Managed settings cannot be written here, so on a host that has a managed settings folder these cases are
# skipped: it could decide them.
cxu() { mkdir -p "$T/cxi/$1" && printf '%s\n' "$2" > "$T/cxi/$1/settings.json"; }
cxc() { CLAUDE_CONFIG_DIR=$T/cxi/$1 $S -c $T/v.yaml check 2>&1; }
cxshow() { echo "$1" | grep -A1 -E "^(warning: (seat-to-seat|messages to|check could not)|note: check cannot)"; }
if [ -e "$cxm" ]; then
  skip "check's lines for each crossSessionInbound value in force (#826)" "this host has a managed settings folder, $cxm, which could decide them"
else
  mk "permission_mode: bypassPermissions" "$(rule ask "$guard")"; w9 "permission_mode: auto"
  cxu cxacc '{"crossSessionInbound": "accept"}'; out=$(cxc cxacc)
  echo "$out" | grep -qF "warning: messages to em, w9 are never held: crossSessionInbound is accept in $T/cxi/cxacc/settings.json. Every local Claude session's messages reach them, other teams' and background sessions included" \
    && echo "$out" | grep -qxF "$(cxread cxacc)" && ! echo "$out" | grep -qF "warning: seat-to-seat" \
    && ok "crossSessionInbound accept in user settings: no held-message warning, and a line saying every local session's messages reach the seats (#826)" \
    || { bad "crossSessionInbound accept in user settings: no held-message warning, and a line saying every local session's messages reach the seats (#826)"; cxshow "$out"; }
  cxu cxhld '{"crossSessionInbound": "hold"}'; out=$(cxc cxhld)
  echo "$out" | grep -qF "warning: messages to em, w9 are held whatever the modes: crossSessionInbound is hold in $T/cxi/cxhld/settings.json." \
    && echo "$out" | grep -qxF "$(cxread cxhld)" && ! echo "$out" | grep -qF -e "warning: seat-to-seat" -e "never held" \
    && ok "crossSessionInbound hold in user settings: messages to every seat are held whatever the modes (#826)" \
    || { bad "crossSessionInbound hold in user settings: messages to every seat are held whatever the modes (#826)"; cxshow "$out"; }
  cxu cxrfs '{"crossSessionInbound": "refuse"}'; out=$(cxc cxrfs)
  echo "$out" | grep -qF "warning: messages to em, w9 are refused: crossSessionInbound is refuse in $T/cxi/cxrfs/settings.json." \
    && echo "$out" | grep -qxF "$(cxread cxrfs)" && ! echo "$out" | grep -qF -e "warning: seat-to-seat" -e "never held" \
    && ok "crossSessionInbound refuse in user settings: messages to every seat are refused (#826)" \
    || { bad "crossSessionInbound refuse in user settings: messages to every seat are refused (#826)"; cxshow "$out"; }
  # A value Claude Code does not know (here in another case) holds messages while it is there: held, not the default.
  cxu cxodd '{"crossSessionInbound": "Accept"}'; out=$(cxc cxodd)
  echo "$out" | grep -qF "warning: messages to em, w9 are held whatever the modes: $T/cxi/cxodd/settings.json has an unrecognized crossSessionInbound value, and Claude Code holds messages while it is there." \
    && ! echo "$out" | grep -qF -e "warning: seat-to-seat" -e "never held" \
    && ok "an unrecognized crossSessionInbound value (Accept) is reported as holding messages, naming its file (#826)" \
    || { bad "an unrecognized crossSessionInbound value (Accept) is reported as holding messages, naming its file (#826)"; cxshow "$out"; }
  # A file check cannot parse: it could not tell, never the default, and nothing of the file is shown (a parse error
  # can quote it, and a settings file can hold a credential in env).
  cxu cxbad '{"env": {"E2E_826_TOKEN": "e2e826-dummy-secret"}, "crossSessionInbound": "accept",'; out=$(cxc cxbad)
  echo "$out" | grep -qF "warning: check could not tell whether messages to em, w9 are held: $T/cxi/cxbad/settings.json could not be read as JSON." \
    && ! echo "$out" | grep -qF -e e2e826-dummy-secret -e E2E_826_TOKEN -e "warning: seat-to-seat" -e "never held" \
    && ok "user settings that do not parse: check says it could not tell, gives no default, and shows nothing of the file (#826)" \
    || { bad "user settings that do not parse: check says it could not tell, gives no default, and shows nothing of the file (#826)"; cxshow "$out"; }
  # A file check may not read (root reads it anyway, so the case needs another user).
  if [ "$(id -u)" = 0 ]; then
    skip "user settings check may not read: it says it could not tell (#826)" "run as root, who reads a file of mode 000"
  else
    cxu cxper '{"crossSessionInbound": "accept"}'; chmod 000 "$T/cxi/cxper/settings.json"; out=$(cxc cxper); chmod 600 "$T/cxi/cxper/settings.json"
    echo "$out" | grep -qF "warning: check could not tell whether messages to em, w9 are held: $T/cxi/cxper/settings.json could not be read." \
      && ! echo "$out" | grep -qF -e "warning: seat-to-seat" -e "never held" \
      && ok "user settings check may not read: it says it could not tell (#826)" \
      || { bad "user settings check may not read: it says it could not tell (#826)"; cxshow "$out"; }
  fi
  # A FIFO at user settings is not opened (a read would wait for a writer): check says it could not tell. Should a
  # read wait there anyway, the FIFO is opened for reading and writing and closed again, which ends it, for up to
  # 30 seconds after the first 30; a check still running then is stopped, so the case fails and the run goes on.
  mkdir -p "$T/cxi/cxfifo"; rm -f "$T/cxi/cxfifo/settings.json"; mkfifo "$T/cxi/cxfifo/settings.json"
  cxc cxfifo > "$T/cxfifo.out" 2>&1 & cxp=$!; cxl=
  for i in $(seq 1 300); do kill -0 $cxp 2>/dev/null || break; sleep 0.1; done
  for i in $(seq 1 300); do kill -0 $cxp 2>/dev/null || break; cxl=1; : <> "$T/cxi/cxfifo/settings.json"; sleep 0.1; done
  if kill -0 $cxp 2>/dev/null; then cxl=stuck; pkill -P $cxp 2>/dev/null; kill $cxp 2>/dev/null; fi
  wait $cxp; out=$(cat "$T/cxfifo.out")
  [ -z "$cxl" ] && echo "$out" | grep -qF "warning: check could not tell whether messages to em, w9 are held: $T/cxi/cxfifo/settings.json is not a plain file, so fabrikito did not read it." \
    && ok "a FIFO at user settings: check finishes without reading it, and says it could not tell (#826)" \
    || { bad "a FIFO at user settings: check finishes without reading it, and says it could not tell (#826) (held in a read: ${cxl:-no})"; cxshow "$out"; }
  rm -f "$T/cxi/cxfifo/settings.json" "$T/cxfifo.out"
  # Project and local values are each seat's own: w8 works in a folder of its own. A stricter one applies over the
  # user's value; with no value from user settings, a project or local accept does not apply, and the modes decide.
  w8() { echo "  w8: { title: E, workdir: { type: project, path: $T/cxi/p8 }, prompt_text: \"p\"${1:+, $1} }" >> $T/v.yaml; }
  mkdir -p "$T/cxi/p8/.claude"; mk "permission_mode: bypassPermissions" "$(rule ask "$guard")"; w8 "permission_mode: auto"
  printf '%s\n' '{"crossSessionInbound": "hold"}' > "$T/cxi/p8/.claude/settings.local.json"; out=$(cxc cxacc)
  echo "$out" | grep -qF "warning: messages to em are never held: crossSessionInbound is accept in $T/cxi/cxacc/settings.json." \
    && echo "$out" | grep -qF "warning: messages to w8 are held whatever the modes: crossSessionInbound is hold in $T/cxi/p8/.claude/settings.local.json." \
    && ! echo "$out" | grep -qF "warning: seat-to-seat" \
    && ok "a stricter local value in a seat's folder (hold over the user's accept) applies to that seat only (#826)" \
    || { bad "a stricter local value in a seat's folder (hold over the user's accept) applies to that seat only (#826)"; cxshow "$out"; }
  rm -f "$T/cxi/p8/.claude/settings.local.json"; printf '%s\n' '{"crossSessionInbound": "accept"}' > "$T/cxi/p8/.claude/settings.json"; out=$(cxc none)
  echo "$out" | grep -qF "warning: seat-to-seat messages will be held. Prompting for permissions: w8 (auto). Bypassing them: em (bypassPermissions)." \
    && echo "$out" | grep -qxF "$held_cxi" && ! echo "$out" | grep -qF "never held" \
    && ok "a project accept with no value in user settings does not apply: the modes decide, as without it (#826)" \
    || { bad "a project accept with no value in user settings does not apply: the modes decide, as without it (#826)"; cxshow "$out"; }
  # Only some seats decided: w8 refuses, em is left to the modes. The held-message lines speak for em alone, so none
  # of them says messages to w8 wait at a dialog beside its line saying they are refused (tl on #846).
  rm -f "$T/cxi/p8/.claude/settings.json"; printf '%s\n' '{"crossSessionInbound": "refuse"}' > "$T/cxi/p8/.claude/settings.local.json"; out=$(cxc none)
  echo "$out" | grep -qF "warning: seat-to-seat messages to em will be held when they come from a seat of the other class, as no crossSessionInbound is in force for it." \
    && echo "$out" | grep -qxF "  Each such message waits at an approval dialog in the receiver's pane and is dropped when it expires (dialogExpiry, 5 minutes by default). A message to it from a seat of the same class is delivered." \
    && echo "$out" | grep -qF "warning: messages to w8 are refused: crossSessionInbound is refuse in $T/cxi/p8/.claude/settings.local.json." \
    && ! echo "$out" | grep -qF -e "from a prompting seat to a bypass seat" -e "warning: seat-to-seat messages will be held." \
    && ok "with one seat refusing and one left to the modes, the held-message lines name only the seat the modes decide (#826)" \
    || { bad "with one seat refusing and one left to the modes, the held-message lines name only the seat the modes decide (#826)"; cxshow "$out"; }
  rm -f "$T/cxi/p8/.claude/settings.local.json"; rmdir "$T/cxi/p8/.claude" "$T/cxi/p8"
fi
# Merging: every role needs a deny or an ask on each merge pattern, unless it may merge.
# The two cases that expect no warning at all name a state folder alone in its root: the auto team limit
# (#422) counts the teams beside the state folder, and $T, the root of the run's $T/state, has the states
# earlier cases made, enough to bring the share under the job limit plus the allowance and warn about it.
mkdir -p $T/wn1/state $T/wn2/state
# On a host under about 4.7 GB of RAM, below the 8 GB supported (#667), a team alone in its root gets one
# warning, and rightly: its auto memory limit is under a job of the default size and its claude. Both
# cases expect exactly that one there (small_host_warn, in lib.sh), and none on a larger host.
wn_small=$(small_host_warn)
# Both name an empty config folder: the user's own settings could set crossSessionInbound, which check reports (#826).
mo=$(CLAUDE_CONFIG_DIR=$T/cxi/none TEAM_STATE_DIR=$T/wn1/state ruby $SRC/lib/team_config.rb $SRC/teams/example.yaml warnings 2>&1)
[ "$mo" = "$wn_small" ] && ok "the example team as shipped has no warnings, but the memory one of a host under about 4.7 GB" || { bad "example team warnings"; echo "$mo"; }
# w9 holds the triage folder: with no holder, check warns about that (#616), and this case expects no warning at all.
mk "permission_mode: auto" "$(rule deny "$guard")"; w9 "triage: true"
# check's host block warns on Linux when the locale's character set is not UTF-8 (lib/host.sh): a warning
# about the host, not the team file, which a Linux run with no locale or LC_ALL=C prints (#611). It is left
# out here, and only it, so the case gives the same result under any locale.
wn2=$(CLAUDE_CONFIG_DIR=$T/cxi/none TEAM_STATE_DIR=$T/wn2/state $S -c $T/v.yaml check 2>&1 | grep -F "warning: " | grep -vF "warning: the locale's character set is ")
[ "$wn2" = "$wn_small" ] && ok "a team-wide deny on the merge patterns: no merge warning" || { bad "team-wide merge deny: unexpected warning"; echo "$wn2"; }
mk "permission_mode: auto" "" ", permissions: { ask: [$guard] }"; w9
mw=$($S -c $T/v.yaml check 2>&1)
echo "$mw" | grep -qF "warning: w9 could merge a PR without being asked: no deny or ask rule matches $all." && ! echo "$mw" | grep -q "warning: em could merge" && ok "a role added without a merge deny or ask is named, with every missing pattern" || { bad "merge warning for w9"; echo "$mw" | grep warning; }
mk "permission_mode: auto" "" ", permissions: { ask: [$guard] }"; w9 "may_merge: true"
$S -c $T/v.yaml check 2>&1 | grep -qF "could merge" && bad "may_merge: true still warned" || ok "a role marked may_merge: true is not warned about"
mk "permission_mode: auto" "" ', permissions: { deny: ["Bash(gh pr merge *)"] }'
mw=$($S -c $T/v.yaml check 2>&1)
echo "$mw" | grep -qF "no deny or ask rule matches $rest. " && ok "a partial merge deny: only the patterns still open are named" || { bad "partial merge deny"; echo "$mw" | grep warning; }
mk "permission_mode: auto" "" ', permissions: { deny: ["Bash(gh *)"] }'
$S -c $T/v.yaml check 2>&1 | grep -qF "could merge" && bad "a broader deny (Bash(gh *)) still warned" || ok "a broader rule that covers the patterns (Bash(gh *)) counts"
mk "permission_mode: auto" "" ', permissions: { deny: ["Bash(gh pr merge 12*)", "Bash(gh api repos/x/y/pulls/1/merge*)", "Bash(gh api graphql -f q=mergePullRequest*)"] }'
$S -c $T/v.yaml check 2>&1 | grep -qF "warning: em could merge a PR without being asked: no deny or ask rule matches $all." && ok "narrower rules that leave other merges open do not count" || bad "narrower merge rules counted as covering"
# The legacy :* form keeps the space before *: Bash(ls:*) is Bash(ls *) (permissions docs), so a rule
# that stops mid-word covers nothing here, and the whole-word ones still cover.
mk "permission_mode: auto" "" ', permissions: { deny: ["Bash(gh pr mer:*)", "Bash(gh ap:*)", "Bash(gh api graphq:*)"] }'
$S -c $T/v.yaml check 2>&1 | grep -qF "warning: em could merge a PR without being asked: no deny or ask rule matches $all." && ok "legacy :* rules that stop mid-word (gh pr mer:*, gh ap:*, gh api graphq:*) do not count" || bad "legacy mid-word :* rules counted as covering"
mk "permission_mode: auto" "" ', permissions: { deny: ["Bash(gh pr merge:*)", "Bash(gh pr -* merge:*)", "Bash(gh pr -* merge)", "Bash(gh api:*)"] }'
$S -c $T/v.yaml check 2>&1 | grep -qF "could merge" && bad "whole-word legacy rules (gh pr merge:*, gh pr -* merge:*, gh api:*) not counted" || ok "whole-word legacy :* rules (gh pr merge:*, gh pr -* merge:*, gh api:*) count"
reject "a non-boolean may_merge" "roles.em.may_merge must be true or false" "" "" ", may_merge: yes please"
# Which commands the example team's merge rules catch (#85), through matching_rules, which reads a
# rule as the permissions docs describe it. tl denies; em has the team-wide ask.
mr() { ruby $SRC/lib/team_config.rb $SRC/teams/example.yaml matching_rules "$@"; }
spell() { local want=$1; shift; [ "$(mr tl "$1")" = "deny $want" ] && ok "merge spelling caught: $1 (deny $want)" || { bad "merge spelling not caught as $want: $1"; mr tl "$1"; }; }
spell 'Bash(gh pr merge *)' 'gh pr merge 5 --squash'
spell 'Bash(gh pr merge *)' 'gh pr merge'
spell 'Bash(gh pr -* merge *)' 'gh pr -R o/r merge 5'
spell 'Bash(gh pr -* merge *)' 'gh pr --repo o/r merge 5'
spell 'Bash(gh pr -* merge *)' 'gh pr --repo=o/r merge 5 --squash'
spell 'Bash(gh pr -* merge)' 'gh pr -R o/r merge'
spell 'Bash(gh api *pulls/*/merge*)' 'gh api -X PUT repos/o/r/pulls/5/merge'
spell 'Bash(gh api *repos/*/merges*)' 'gh api -X POST repos/o/r/merges -f base=main -f head=x'
spell 'Bash(gh api graphql*mergePullRequest*)' 'gh api graphql -f query="mutation { mergePullRequest(input: {pullRequestId: \"x\"}) { clientMutationId } }"'
spell 'Bash(gh api graphql*enablePullRequestAutoMerge*)' 'gh api graphql -f query="mutation { enablePullRequestAutoMerge(input: {pullRequestId: \"x\"}) { clientMutationId } }"'
spell 'Bash(gh api graphql*mergeBranch*)' 'gh api graphql -f query="mutation { mergeBranch(input: {repositoryId: \"x\", base: \"main\", head: \"y\"}) { clientMutationId } }"'
[ "$(mr em 'gh pr -R o/r merge 5')" = "ask Bash(gh pr -* merge *)" ] && ok "merge spelling: em gets the team-wide ask" || { bad "em merge ask"; mr em 'gh pr -R o/r merge 5'; }
for c in 'gh pr comment 83 --body "ready to merge"' 'gh pr view 5 --json mergeable,mergeStateStatus' 'gh pr -R o/r view 5 --json mergeable' 'gh pr comment 83 --body "gh pr merge 5 after review"'; do
  [ -z "$(mr tl "$c")" ] && ok "innocent command not caught: $c" || { bad "innocent command caught: $c"; mr tl "$c"; }
done
# A quoted "yes" is a string, not a boolean. (An unquoted yes is YAML 1.1's true, and is accepted.)
reject "a quoted \"yes\" for may_merge" "roles.em.may_merge must be true or false" "" "" ', may_merge: "yes"'
echo "--- check and up warn about project settings that set the API endpoint, a key or a command (#591)"
# A project or local settings file (.claude/settings.json, .claude/settings.local.json) in a seat's folder or in the
# main checkout applies in the seat once its folder is trusted. This team has its own main checkout and seat folder, so
# no other case sees what is planted there, and its state folder sits alone in its parent (the team limit of #422
# counts the teams beside it). Every value planted is the marker v591val, which no line may print. s2 works in the main
# checkout, so check names that folder once, for both.
p5=$T/p591; mkdir -p "$p5/main/.claude" "$p5/seat/.claude" "$p5/st/state"
printf 'team: tp\nrepo: { path: %s/main, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: tp }\nroles:\n  s1: { title: S, workdir: { type: project, path: %s/seat }, prompt_text: "p" }\n  s2: { title: T, workdir: { type: project, path: %s/main }, prompt_text: "p" }\n' "$p5" "$VOL" "$ROOT" "$p5" "$p5" > "$p5/tp.yaml"
p5c() { TEAM_STATE_DIR=$p5/st/state TEAM_VIEW=0 $S -c "$p5/tp.yaml" "$@" 2>&1; }
p5clear() { rm -f "$p5/main/.claude/settings.json" "$p5/main/.claude/settings.local.json" "$p5/seat/.claude/settings.json" "$p5/seat/.claude/settings.local.json"; }
# p5has <output> <file> <who> <key>: one warning line names the file, who works there and the key.
p5has() { printf '%s\n' "$1" | grep -F "warning: $2 ($3) sets " | grep -qE "(sets |, )$4(,|:)"; }
# p5key <key as the warning names it> <the settings JSON>: planted in the seat folder and in the main checkout, as
# settings.json in one and settings.local.json in the other, alternating which.
p5n=0
p5key() {
  local sf=settings.json mf=settings.local.json out
  p5n=$((p5n+1)); [ $((p5n % 2)) = 0 ] && { sf=settings.local.json; mf=settings.json; }
  p5clear; printf '%s\n' "$2" > "$p5/seat/.claude/$sf"; printf '%s\n' "$2" > "$p5/main/.claude/$mf"
  out=$(p5c check)
  if p5has "$out" "$p5/seat/.claude/$sf" s1 "$1" && p5has "$out" "$p5/main/.claude/$mf" "the main checkout, s2" "$1" && ! printf '%s\n' "$out" | grep -q v591val; then
    ok "check names $1 in a seat's $sf and the main checkout's $mf, without its value"
  else
    bad "check names $1 in a seat's $sf and the main checkout's $mf, without its value"; printf '%s\n' "$out" | grep -E "v591val|\.claude/settings"
  fi
}
for k in ANTHROPIC_BASE_URL ANTHROPIC_BEDROCK_BASE_URL ANTHROPIC_VERTEX_BASE_URL ANTHROPIC_FOUNDRY_BASE_URL ANTHROPIC_AUTH_TOKEN ANTHROPIC_API_KEY ANTHROPIC_AWS_API_KEY AWS_BEARER_TOKEN_BEDROCK CLAUDE_CODE_USE_BEDROCK CLAUDE_CODE_USE_VERTEX CLAUDE_CODE_USE_FOUNDRY CLAUDE_CODE_USE_MANTLE; do
  p5key "env.$k" "{\"model\": \"v591val\", \"env\": {\"FOO591\": \"v591val\", \"$k\": \"v591val\"}}"
done
for k in apiKeyHelper awsAuthRefresh awsCredentialExport otelHeadersHelper; do p5key "$k" "{\"$k\": \"v591val\"}"; done
p5key statusLine '{"statusLine": {"type": "command", "command": "v591val"}}'
p5key hooks '{"hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "v591val"}]}]}}'
# sec on #627: a proxy and its certificate authority reach what an endpoint does, a header can carry a credential, and
# the telemetry endpoints send the session's data elsewhere. NODE_TLS_REJECT_UNAUTHORIZED=0 beside a proxy lets it read
# the requests as an extra CA does (tl on #627). Five more keys run commands (a file suggestion command, the folder's
# MCP servers, plugins). The proxy names in lower case too, which many proxy agents read.
for k in HTTPS_PROXY HTTP_PROXY https_proxy http_proxy NODE_EXTRA_CA_CERTS NODE_TLS_REJECT_UNAUTHORIZED ANTHROPIC_CUSTOM_HEADERS OTEL_EXPORTER_OTLP_ENDPOINT OTEL_EXPORTER_OTLP_TRACES_ENDPOINT; do
  p5key "env.$k" "{\"env\": {\"FOO591\": \"v591val\", \"$k\": \"v591val\"}}"
done
p5key fileSuggestion '{"fileSuggestion": {"type": "command", "command": "v591val"}}'
p5key enableAllProjectMcpServers '{"enableAllProjectMcpServers": true, "model": "v591val"}'
p5key enabledMcpjsonServers '{"enabledMcpjsonServers": ["v591val"]}'
p5key enabledPlugins '{"enabledPlugins": {"v591val@m": true}}'
p5key extraKnownMarketplaces '{"extraKnownMarketplaces": {"v591val": {"source": {"source": "github", "repo": "v591val/x"}}}}'
# Settings that set none of them: other variables, a name in another case (a variable name is case-sensitive), a longer
# name, and the keys nested where they are not settings.
p5clear
p5ok='{"model": "v591val", "env": {"FOO591": "v591val", "ANTHROPIC_MODEL": "v591val", "anthropic_base_url": "v591val", "ANTHROPIC_BASE_URLS": "v591val"}, "permissions": {"allow": ["Read"], "hooks": "v591val", "apiKeyHelper": "v591val"}}'
for f in "$p5/seat/.claude/settings.json" "$p5/seat/.claude/settings.local.json" "$p5/main/.claude/settings.json" "$p5/main/.claude/settings.local.json"; do printf '%s\n' "$p5ok" > "$f"; done
p5o=$(p5c check)
! printf '%s\n' "$p5o" | grep -qE "v591val|/(seat|main)/\.claude/" && printf '%s\n' "$p5o" | grep -q '^valid\.$' && ok "check: project settings that set none of the keys print no warning" || { bad "check: project settings that set none of the keys print no warning"; printf '%s\n' "$p5o" | grep -E "v591val|\.claude/settings"; }
# One that is not JSON, one that is not a plain file (a FIFO, which a read would wait on), and a link to settings
# that set a key, which Claude Code follows as it follows any path.
p5clear; printf '{ "apiKeyHelper": v591val\n' > "$p5/seat/.claude/settings.json"; mkfifo "$p5/main/.claude/settings.local.json"
printf '{"apiKeyHelper": "v591val"}\n' > "$p5/linked.json"; ln -s "$p5/linked.json" "$p5/seat/.claude/settings.local.json"
p5o=$(p5c check)
printf '%s\n' "$p5o" | grep -qF "warning: $p5/seat/.claude/settings.json (s1) could not be read as JSON" && ! printf '%s\n' "$p5o" | grep -q v591val && ok "check names a project settings file that is not JSON, without its text" || { bad "check names a project settings file that is not JSON, without its text"; printf '%s\n' "$p5o" | grep -E "v591val|\.claude/settings"; }
printf '%s\n' "$p5o" | grep -qF "warning: $p5/main/.claude/settings.local.json (the main checkout, s2) is not a plain file" && ok "check names a project settings path that is not a plain file, without reading it" || { bad "check names a project settings path that is not a plain file, without reading it"; printf '%s\n' "$p5o" | grep -F ".claude/settings"; }
p5has "$p5o" "$p5/seat/.claude/settings.local.json" s1 apiKeyHelper && ok "check follows a link at a project settings file, as Claude Code does" || { bad "check follows a link at a project settings file, as Claude Code does"; printf '%s\n' "$p5o" | grep -F ".claude/settings"; }
# A key that is not valid UTF-8 is no name check knows, and is passed over (sec on #627): JSON's \udc80 escape in the
# seat folder, a raw byte 0xFF in the main checkout, each beside ANTHROPIC_BASE_URL (tl on #627). The other keys of each
# file are still named, check reaches valid., and up goes on.
p5clear; printf '{"env": {"\\u%s": "v591val", "ANTHROPIC_BASE_URL": "v591val"}}\n' dc80 > "$p5/seat/.claude/settings.json"
printf '{"env": {"\377": "v591val", "ANTHROPIC_BASE_URL": "v591val"}, "apiKeyHelper": "v591val"}\n' > "$p5/main/.claude/settings.json"
p5o=$(p5c check); p5rc=$?
[ $p5rc = 0 ] && p5has "$p5o" "$p5/seat/.claude/settings.json" s1 env.ANTHROPIC_BASE_URL && p5has "$p5o" "$p5/main/.claude/settings.json" "the main checkout, s2" env.ANTHROPIC_BASE_URL \
  && p5has "$p5o" "$p5/main/.claude/settings.json" "the main checkout, s2" apiKeyHelper && printf '%s\n' "$p5o" | grep -q '^valid\.$' && ! printf '%s\n' "$p5o" | grep -q v591val \
  && ok "check passes over an env key that is not valid UTF-8 and names the others" || { bad "check passes over an env key that is not valid UTF-8 and names the others (rc=$p5rc)"; printf '%s\n' "$p5o" | tail -4; }
p5o=$(p5c up --no-view s1); p5rc=$?
[ $p5rc = 0 ] && p5has "$p5o" "$p5/seat/.claude/settings.json" s1 env.ANTHROPIC_BASE_URL && p5has "$p5o" "$p5/main/.claude/settings.json" "the main checkout" apiKeyHelper && tmux has-session -t '=tp-s1:' 2>/dev/null \
  && ok "up passes over an env key that is not valid UTF-8, names the others and starts the seat" || { bad "up passes over an env key that is not valid UTF-8, names the others and starts the seat (rc=$p5rc)"; printf '%s\n' "$p5o" | tail -4; }
p5c down --yes >/dev/null
# up: the main checkout once, before any seat starts, and each seat it starts, after its folder is made; never one it
# skips. s2 works in the main checkout, which is named once, as the main checkout's.
p5clear; printf '%s\n' "$p5ok" > "$p5/seat/.claude/settings.json"
printf '{"hooks": {"Stop": [{"hooks": [{"type": "command", "command": "v591val"}]}]}}\n' > "$p5/main/.claude/settings.json"
p5o=$(p5c up --no-view)
p5has "$p5o" "$p5/main/.claude/settings.json" "the main checkout" hooks && [ "$(printf '%s\n' "$p5o" | grep -cF "$p5/main/.claude/settings.json")" = 1 ] && ! printf '%s\n' "$p5o" | grep -qE "v591val|$p5/seat/\.claude" && ok "up names the main checkout's settings once, and not a seat folder whose settings set none of the keys" || { bad "up names the main checkout's settings once, and not a seat folder whose settings set none of the keys"; printf '%s\n' "$p5o" | grep -E "v591val|\.claude/settings"; }
p5c down --yes >/dev/null
p5clear; printf '{"env": {"ANTHROPIC_BASE_URL": "v591val"}}\n' > "$p5/seat/.claude/settings.local.json"
p5o=$(p5c up --no-view s1)
p5has "$p5o" "$p5/seat/.claude/settings.local.json" s1 env.ANTHROPIC_BASE_URL && ! printf '%s\n' "$p5o" | grep -qE "v591val|$p5/main/\.claude" && ok "up names a seat's settings that set the API endpoint, without its value" || { bad "up names a seat's settings that set the API endpoint, without its value"; printf '%s\n' "$p5o" | grep -E "v591val|\.claude/settings"; }
p5o=$(p5c up --no-view s1)
! printf '%s\n' "$p5o" | grep -qF "$p5/seat/.claude" && ok "up does not name the settings of a seat it skips" || { bad "up does not name the settings of a seat it skips"; printf '%s\n' "$p5o" | grep -F ".claude/settings"; }
p5c down --yes >/dev/null
# check warns about another team file under teams/ with this file's team:, or with roles whose temp folders are this
# team's (#827): each seat's Edit allow on its temp folder would reach the other team's files (#241). An install of
# its own (fabrikito copied; lib, roles and plugin linked) whose teams/ holds the files; check runs on a.yaml there,
# with a state folder of its own. tnf <team> [<line>] prints a team file whose one role, em, has the temp folder
# $VOL/$ROOT-t827/<team>/em (nothing makes it: check only reads), with <line> added at the top level.
tn=$T/tn827; tni=$tn/i/teams; mkdir -p "$tni/sub" "$tn/st"; cp $SRC/fabrikito "$tn/i/fabrikito"; for p in lib roles plugin; do ln -s $SRC/$p "$tn/i/$p"; done
tnf() {
  local top; top=$(rule deny "$guard"); [ -z "${2:-}" ] || top="$top
$2"
  mk "permission_mode: auto" "$top" ", tmpdir: $VOL/$ROOT-t827/$1/em"; sed "s/^team: tv\$/team: $1/" $T/v.yaml
}
tnc() { TEAM_STATE_DIR=$tn/st TEAM_VIEW=0 "$tn/i/fabrikito" -c "$tni/a.yaml" check 2>&1; }
tnshow() { echo "$1" | grep -E "^(warning: |ATTENTION )" | grep -F -e tn827 -e "could not"; }
tnf tn8 > "$tni/a.yaml"; tnf tn8 "state: $tn/sb" > "$tni/sub/b.yaml"
out=$(tnc); rc=$?
[ $rc -eq 0 ] && echo "$out" | grep -qF "warning: $tni/sub/b.yaml has the same team: (tn8) as $tni/a.yaml. Team names must differ among your team files" \
  && echo "$out" | grep -F "warning: $tni/sub/b.yaml has the same team:" | grep -qF "Roles of both use one temp folder: em ($VOL/$ROOT-t827/tn8/em). Each seat's Edit allow on its temp folder" \
  && ! echo "$out" | grep -qF "ATTENTION $tni/sub/b.yaml" \
  && ok "check warns about a team file in a subfolder of teams/ with the same team:, naming both files and the temp folder they share, and passes (#827)" \
  || { bad "check warns about a team file in a subfolder of teams/ with the same team:, naming both files and the temp folder they share, and passes (#827) (rc=$rc)"; tnshow "$out"; }
# A host file that moves the other team's temp folder: they share the name, and no temp folder.
printf 'roles:\n  em: { tmpdir: %s }\n' "$VOL/$ROOT-t827b/tn8/em" > "$tni/sub/b.host.yaml"; out=$(tnc)
echo "$out" | grep -qF "warning: $tni/sub/b.yaml has the same team: (tn8) as $tni/a.yaml." && ! echo "$out" | grep -qF "Roles of both use one temp folder" \
  && ok "a host file that moves the other team's temp folders: the warning names the shared team: and no temp folder (#827)" \
  || { bad "a host file that moves the other team's temp folders: the warning names the shared team: and no temp folder (#827)"; tnshow "$out"; }
# The same state folder (the same team: and no state:): check's ATTENTION line already names the file, and this
# warning does not repeat the name. With the host file above still moving b's temp folder away, nothing else is shared.
tnf tn8 > "$tni/sub/b.yaml"; out=$(tnc)
echo "$out" | grep -qF "ATTENTION $tni/sub/b.yaml resolves to the same state folder as this team file" && ! echo "$out" | grep -qF "warning: $tni/sub/b.yaml" \
  && ok "a team file with the same state folder and its own temp folders gets only check's ATTENTION line, not a second warning (#827)" \
  || { bad "a team file with the same state folder and its own temp folders gets only check's ATTENTION line, not a second warning (#827)"; tnshow "$out"; }
# The commonest duplicate, a copy of the file (no host file): the ATTENTION line for the state folder, and this warning
# for the temp folder alone, without the name again (tl and sec2 on #847).
rm -f "$tni/sub/b.host.yaml"; out=$(tnc)
echo "$out" | grep -qF "ATTENTION $tni/sub/b.yaml resolves to the same state folder as this team file" \
  && echo "$out" | grep -qF "warning: $tni/sub/b.yaml (team tn8) shares temp folders with $tni/a.yaml. Roles of both use one temp folder: em ($VOL/$ROOT-t827/tn8/em)." \
  && ! echo "$out" | grep -qF "warning: $tni/sub/b.yaml has the same team:" \
  && ok "a copy of the team file: check's ATTENTION line for the state folder, and a warning for the shared temp folder without the name again (#827)" \
  || { bad "a copy of the team file: check's ATTENTION line for the state folder, and a warning for the shared temp folder without the name again (#827)"; tnshow "$out"; }
tnf tn9 > "$tni/sub/b.yaml"; out=$(tnc); rc=$?
[ $rc -eq 0 ] && ! echo "$out" | grep -qF "$tni/sub/b.yaml" \
  && ok "no warning for a team file with another team: and its own temp folders (#827)" \
  || { bad "no warning for a team file with another team: and its own temp folders (#827) (rc=$rc)"; tnshow "$out"; }
# Another team: whose role reaches this team's temp folder through a link (the /<team>/<role> rule holds for each
# file's own path): warned, naming the roles, and a role key with a control character and a bidi override is printed
# escaped, as every other field (sec2 on #847). The link's target is this team's folder on the volume, made for the
# case and removed after it.
mkdir -p "$VOL/$ROOT-t827/tn8" "$tn/l9" && ln -s "$VOL/$ROOT-t827/tn8" "$tn/l9/tn9"
tnf tn9 | sed 's/^  em: /  "w\\e[31m\\u202e9": /' > "$tni/sub/b.yaml"; printf 'roles:\n  "w\\e[31m\\u202e9": { tmpdir: %s }\n' "$tn/l9/tn9/em" > "$tni/sub/b.host.yaml"
out=$(tnc)
echo "$out" | grep -qF "warning: $tni/sub/b.yaml (team tn9) shares temp folders with $tni/a.yaml. Roles of both use one temp folder: em and w\\x1B[31m\\xE2\\x80\\xAE9 there ($VOL/$ROOT-t827/tn8/em)." \
  && ! echo "$out" | LC_ALL=C grep -q "$(printf '\033')" \
  && ok "a team file of another name whose role uses this team's temp folder through a link is warned about, its role key escaped (#827)" \
  || { bad "a team file of another name whose role uses this team's temp folder through a link is warned about, its role key escaped (#827)"; tnshow "$out" | LC_ALL=C cat -v; }
rm -f "$tni/sub/b.host.yaml" "$tn/l9/tn9"; rmdir "$VOL/$ROOT-t827/tn8" "$VOL/$ROOT-t827"; tnf tn9 > "$tni/sub/b.yaml"
# A file that does not parse is one check could not compare, never one without the name (sec2 on #827).
printf 'team: tn8\nroles: [\n' > "$tni/c.yaml"; out=$(tnc); rc=$?
[ $rc -eq 0 ] && echo "$out" | grep -qF "warning: check could not compare $tni/c.yaml with $tni/a.yaml (it does not parse as YAML), so whether the two share a team: or temp folders is not known." \
  && ok "a team file under teams/ that does not parse: check says it could not compare it, and passes (#827)" \
  || { bad "a team file under teams/ that does not parse: check says it could not compare it, and passes (#827) (rc=$rc)"; tnshow "$out"; }
rm -f "$tni/c.yaml"
# A subfolder check may not list: the comparison is said not to have been made (root lists it anyway).
if [ "$(id -u)" = 0 ]; then
  skip "a subfolder of teams/ check may not list: it says the comparison of team names was not made (#827)" "run as root, who lists a folder of mode 000"
else
  chmod 000 "$tni/sub"; out=$(tnc); chmod 755 "$tni/sub"
  echo "$out" | grep -qF "warning: whether another team file in $tni/ has this team file's team: or its temp folders could not be checked" \
    && ok "a subfolder of teams/ check may not list: it says the comparison of team names was not made (#827)" \
    || { bad "a subfolder of teams/ check may not list: it says the comparison of team names was not made (#827)"; tnshow "$out"; }
fi
# A project seat's folder against the stop gate and the team's repository (#408). check reads .git files and the
# repository's config as files, as #memory_root does, and runs nothing in the folder. Gated: g1 in a plain folder, g2
# in one that cannot be entered, c1 in a clone of the team's repository, c2 in a worktree of that clone (a .git file and
# commondir, so the clone's config is the one read), f1 in a clone whose core.fsmonitor writes a marker when git runs
# there, l1 through a link into the clone, b1 in a bare clone of the team's repository (git answers there, so the
# gate runs), u1 in a folder whose .git git cannot read (the gate gates it, #118, so no warning; check could not tell
# its origin). Not gated: n1 in a clone of another repository, n2 in a repository with no origin, n3 in one whose
# config has an include section (its origin matches, but check does not follow an include), n4 in one whose origin's
# URL has a NUL byte before the team's (git ends the value there).
p8=$T/p408; mkdir -p "$p8/plain" "$p8/locked" "$p8/st/state"
# The run's origin has no default branch a clone checks out (its HEAD names none it has), so the worktree is made at
# origin/main.
git clone -q "$T/local/origin.git" "$p8/clone" 2>/dev/null && mkdir -p "$p8/clone/sub" && git -C "$p8/clone" worktree add -q --detach "$p8/wt" origin/main 2>/dev/null
git clone -q "$T/local/origin.git" "$p8/fsm" 2>/dev/null
printf '#!/bin/sh\n: > %s/fsm.marker\n' "$p8" > "$p8/fsm.sh" && chmod +x "$p8/fsm.sh" && git -C "$p8/fsm" config core.fsmonitor "$p8/fsm.sh"
git init -q "$p8/other" && git -C "$p8/other" remote add origin https://example.invalid/other/thing.git
git init -q "$p8/noorigin"
git init -q "$p8/inc" && git -C "$p8/inc" remote add origin "$T/local/origin.git" && git -C "$p8/inc" config include.path extra.cfg
ln -s "$p8/clone/sub" "$p8/lnk"
git clone -q --bare "$T/local/origin.git" "$p8/bare" 2>/dev/null
mkdir -p "$p8/unread" && printf 'not a gitdir line\n' > "$p8/unread/.git"
git init -q "$p8/nul" && printf '[core]\n\trepositoryformatversion = 0\n[remote "origin"]\n\turl = https://example.invalid/x\0local/origin.git\n' > "$p8/nul/.git/config"
printf 'team: t8\nrepo: { path: %s/repo, github: local/origin.git, gate: "true" }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: t8 }\nroles:\n' "$T" "$VOL" "$ROOT" > "$p8/t8.yaml"
for p8r in g1:plain:true g2:locked:true c1:clone:true c2:wt:true f1:fsm:true l1:lnk:true b1:bare:true u1:unread:true n1:other:false n2:noorigin:false n3:inc:false n4:nul:false; do
  printf '  %s: { title: X, gate_on_stop: %s, workdir: { type: project, path: %s/%s }, prompt_text: "p" }\n' "${p8r%%:*}" "${p8r##*:}" "$p8" "$(echo "$p8r" | cut -d: -f2)" >> "$p8/t8.yaml"
done
# The control: git does run that fsmonitor in f1's folder, so a git run there by check would write the marker.
rm -f "$p8/fsm.marker"; git -C "$p8/fsm" status >/dev/null 2>&1; [ -e "$p8/fsm.marker" ] && p8ctl=yes || p8ctl=no; rm -f "$p8/fsm.marker"
chmod 000 "$p8/locked"; ( cd "$p8/locked" ) 2>/dev/null && p8root=yes || p8root=no
p8o=$(TEAM_STATE_DIR=$p8/st/state TEAM_VIEW=0 $S -c "$p8/t8.yaml" check 2>&1); p8rc=$?
chmod 755 "$p8/locked"
# p8mine <role>: this issue's lines about the role (another warning can name a project seat: the memory one).
p8mine() { printf '%s\n' "$p8o" | grep -E "^(warning|note): $1: " | grep -E "the stop gate will not run|origin|is a clone of"; }
p8gw="the stop gate will not run on its stops: lib/stop_gate.sh lets a stop through ungated outside a repository."
[ $p8rc = 0 ] && printf '%s\n' "$p8o" | grep -q '^valid\.$' && ok "check stays valid with a gated project seat outside a repository and a project folder of another repository: neither is a refusal (#408)" \
  || { bad "check stays valid with a gated project seat outside a repository and a project folder of another repository: neither is a refusal (#408) (rc=$p8rc)"; printf '%s\n' "$p8o" | tail -3; }
printf '%s\n' "$p8o" | grep -qxF "warning: g1: gate_on_stop is set, but its folder ($p8/plain) is not in a git work tree, so $p8gw" && [ "$(p8mine g1 | wc -l | tr -d ' ')" = 1 ] \
  && ok "check warns that the stop gate will not run for a gated project seat in a plain folder, and gives it no origin note (#408)" \
  || { bad "check warns that the stop gate will not run for a gated project seat in a plain folder, and gives it no origin note (#408)"; p8mine g1; }
if [ $p8root = yes ]; then
  skip "check warns that the stop gate will not run for a gated project seat whose folder cannot be entered (#408)" "a folder of mode 000 can be entered here (a run as root)"
else
  printf '%s\n' "$p8o" | grep -qxF "warning: g2: gate_on_stop is set, but its folder ($p8/locked) cannot be entered, so the stop gate will not run on its stops." && [ "$(p8mine g2 | wc -l | tr -d ' ')" = 1 ] \
    && ok "check warns that the stop gate will not run for a gated project seat whose folder cannot be entered (#408)" \
    || { bad "check warns that the stop gate will not run for a gated project seat whose folder cannot be entered (#408)"; p8mine g2; }
fi
printf '%s\n' "$p8o" | grep -qxF "note: n1: its folder ($p8/other) is in a git repository whose origin (https://example.invalid/other/thing.git) does not contain local/origin.git (repo.github), the match up makes on the main checkout's origin. Most likely the team file names the wrong folder." \
  && [ "$(p8mine n1 | wc -l | tr -d ' ')" = 1 ] && ok "check notes a project seat in a clone of another repository, naming the folder and its origin (#408)" \
  || { bad "check notes a project seat in a clone of another repository, naming the folder and its origin (#408)"; p8mine n1; }
printf '%s\n' "$p8o" | grep -qxF "note: n2: its folder ($p8/noorigin) is in a git repository with no origin, so it is not a clone of local/origin.git (repo.github). Most likely the team file names the wrong folder." \
  && [ "$(p8mine n2 | wc -l | tr -d ' ')" = 1 ] && ok "check notes a project seat in a repository with no origin (#408)" \
  || { bad "check notes a project seat in a repository with no origin (#408)"; p8mine n2; }
printf '%s\n' "$p8o" | grep -F "note: n3: check could not tell whether its folder ($p8/inc) is a clone of local/origin.git (repo.github): " | grep -qF "/inc/.git/config) has an include or includeIf section" \
  && [ "$(p8mine n3 | wc -l | tr -d ' ')" = 1 ] && ok "check says it could not tell for a project seat whose repository's config has an include section, though its origin matches (#408)" \
  || { bad "check says it could not tell for a project seat whose repository's config has an include section, though its origin matches (#408)"; p8mine n3; }
p8x=""; for p8r in c1 c2 f1 l1 b1; do [ -z "$(p8mine $p8r)" ] || p8x="$p8x $p8r"; done
[ -z "$p8x" ] && ok "check prints neither line for gated project seats in a clone of the team's repository, a worktree of it, a link into it and a bare clone of it (#408)" \
  || { bad "check prints neither line for gated project seats in a clone of the team's repository, a worktree of it, a link into it and a bare clone of it (#408):$p8x"; for p8r in $p8x; do p8mine $p8r; done; }
# u1: no gate warning, as the gate gates a .git git cannot read (#118); its origin cannot be told, and the note says why.
! p8mine u1 | grep -qF "the stop gate will not run" && printf '%s\n' "$p8o" | grep -F "note: u1: check could not tell whether its folder ($p8/unread) is a clone of local/origin.git (repo.github): its .git file (" | grep -qF "/unread/.git) names no git folder." \
  && ok "a gated project seat whose .git git cannot read gets no gate warning, and a note that check could not tell its origin (#408)" \
  || { bad "a gated project seat whose .git git cannot read gets no gate warning, and a note that check could not tell its origin (#408)"; p8mine u1; }
printf '%s\n' "$p8o" | grep -F "note: n4: check could not tell whether its folder ($p8/nul) is a clone of local/origin.git (repo.github): " | grep -qF "/nul/.git/config) holds a NUL byte" \
  && ok "check says it could not tell for a project seat whose origin's URL holds a NUL byte before the team's, which git does not read (#408)" \
  || { bad "check says it could not tell for a project seat whose origin's URL holds a NUL byte before the team's, which git does not read (#408)"; p8mine n4; }
[ $p8ctl = yes ] && [ ! -e "$p8/fsm.marker" ] && ok "check runs no git in a project folder: a clone's core.fsmonitor, which git status runs there, never ran (#408)" \
  || bad "check runs no git in a project folder: a clone's core.fsmonitor, which git status runs there, never ran (#408) (control ran it: $p8ctl; marker: $([ -e "$p8/fsm.marker" ] && echo written || echo none))"
# A fabrikito: skill the plugin does not ship (#294): check, and up for the seat it starts, warn and go on. k1 lists one
# the plugin has no folder for, two it ships, a skill of another plugin and a bare one, which are not judged. The plugin
# folder named is the one up passes with --plugin-dir, as `sessions.plugin` prints it. A team of its own, in its own
# root. Its other warnings (merging, no triage holder) are the same with or without the skills.
sk=$T/sk294; mkdir -p "$sk/proj" "$sk/st/state"
# skyaml <skills list items> [<sessions.claude keys>]
skyaml() { local c=""; [ -z "${2:-}" ] || c=", claude: { $2 }"
  printf 'team: tk\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: tk%s }\nroles:\n  k1: { title: K, workdir: { type: project, path: %s/proj }, prompt_text: "p", skills: [%s] }\n' \
    "$T" "$VOL" "$ROOT" "$c" "$sk" "$1" > "$sk/tk.yaml"; }
skc() { TEAM_STATE_DIR=$sk/st/state TEAM_VIEW=0 $S -c "$sk/tk.yaml" "$@" 2>&1; }
skyaml '"fabrikito:no-such-skill", "fabrikito:handoff", { "fabrikito:review-pr": "to review" }, "superpowers:no-such-skill", "no-such-bare-skill"'
skdir=$(TEAM_STATE_DIR=$sk/st/state ruby $SRC/lib/team_config.rb "$sk/tk.yaml" get sessions.plugin 2>&1)
skw="warning: k1 lists fabrikito:no-such-skill, but the fabrikito plugin it runs ($skdir) has no skill no-such-skill"
sko=$(skc check); skrc=$?
[ $skrc = 0 ] && [ -n "$skdir" ] && printf '%s\n' "$sko" | grep -qxF "$skw" && [ "$(printf '%s\n' "$sko" | grep -c ' lists ')" = 1 ] && printf '%s\n' "$sko" | tail -1 | grep -qx 'valid\.' \
  && ok "check warns about a fabrikito: skill the plugin does not ship, naming the role, the entry and the plugin folder, and ends valid." || { bad "check warns about a fabrikito: skill the plugin does not ship (rc=$skrc)"; printf '%s\n' "$sko" | grep -F -e ' lists ' -e 'valid.'; }
! printf '%s\n' "$sko" | grep -qE 'handoff|review-pr|superpowers:|no-such-bare-skill' \
  && ok "check says nothing of a fabrikito: skill the plugin ships, of another plugin's skill or of a bare skill name" || { bad "check names a shipped, another plugin's or a bare skill"; printf '%s\n' "$sko" | grep -E 'handoff|review-pr|superpowers:|no-such-bare-skill'; }
sko=$(skc up --no-view); skrc=$?
[ $skrc = 0 ] && printf '%s\n' "$sko" | grep -qxF "$skw" && [ "$(printf '%s\n' "$sko" | grep -c ' lists ')" = 1 ] && tmux has-session -t '=tk-k1:' 2>/dev/null \
  && ok "up warns about a fabrikito: skill the plugin does not ship, for the seat it starts, and starts it" || { bad "up warns about a fabrikito: skill the plugin does not ship, for the seat it starts (rc=$skrc)"; printf '%s\n' "$sko" | tail -4; }
sko=$(skc up --no-view)
! printf '%s\n' "$sko" | grep -qF ' lists ' && ok "up does not warn about the skills of a seat it skips" || { bad "up warns about the skills of a seat it skips"; printf '%s\n' "$sko" | grep -F ' lists '; }
skc down --yes >/dev/null
# Only shipped skills: check prints the same as for the team with no skills at all (the control, which has some
# warnings), but for the `prompts` summary, whose longest prompt grows with the skills listed.
skyaml ''; sk0=$(skc check | grep -v '^prompts '); skyaml '"fabrikito:handoff", "fabrikito:security-audit"'; sko=$(skc check | grep -v '^prompts ')
[ "$sko" = "$sk0" ] && printf '%s\n' "$sk0" | grep -q '^warning: ' && printf '%s\n' "$sko" | tail -1 | grep -qx 'valid\.' \
  && ok "a team that lists only fabrikito: skills the plugin ships gets no new line from check" || { bad "shipped fabrikito: skills only: check prints something new"; diff <(printf '%s\n' "$sk0") <(printf '%s\n' "$sko"); }
# With the plugin off, no fabrikito: skill loads: one warning for the role, naming every fabrikito: entry, and none other.
skyaml '"fabrikito:handoff", "fabrikito:no-such-skill", "superpowers:no-such-skill"' 'plugin: false'
sko=$(skc check); skrc=$?
[ $skrc = 0 ] && printf '%s\n' "$sko" | grep -qxF "warning: k1 lists fabrikito:handoff, fabrikito:no-such-skill, but sessions.claude.plugin is off, so no fabrikito: skill loads in its seat" \
  && [ "$(printf '%s\n' "$sko" | grep -c ' lists ')" = 1 ] && printf '%s\n' "$sko" | tail -1 | grep -qx 'valid\.' \
  && ok "with sessions.claude.plugin off, check warns once for the role, naming every fabrikito: entry, and ends valid." || { bad "plugin off: check's warning (rc=$skrc)"; printf '%s\n' "$sko" | grep -F -e ' lists ' -e 'valid.'; }
e2e_end=warnings # the last line: test/e2e.sh checks that the file ran to here
