# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# check's warnings: held seat-to-seat messages (#36), merging (#58).
echo "--- check warnings: held seat-to-seat messages (#36) and merging (#58)"
# held <what> <expect: yes|no|note> : runs check on v.yaml and looks for the held-message lines.
# The warning's line on crossSessionInbound (#330): with the warning, check says it assumes the setting is not set
# and does not read it; without the warning, the line is not there either.
held_cxi="  This assumes no crossSessionInbound is set: check does not read that setting, and where it is set, it decides for every pair of seats."
held() {
  local out; out=$($S -c $T/v.yaml check 2>&1) || { bad "$1: check failed"; echo "$out" | tail -2; return; }
  case $2 in
    yes) echo "$out" | grep -qF "warning: seat-to-seat messages will be held. Prompting for permissions: $3. Bypassing them: $4." && echo "$out" | grep -qF "from a bypass seat to a prompting seat, and from a prompting seat to a bypass seat" && echo "$out" | grep -qxF "$held_cxi" && ok "$1: warns, naming each class and both directions" || { bad "$1: held warning"; echo "$out" | grep -A2 -E "^(warning|note)"; } ;;
    no) echo "$out" | grep -qE "^(warning: seat-to-seat|note: check cannot see)|crossSessionInbound is set" && { bad "$1: unexpected held warning"; echo "$out" | grep -A2 -E "^(warning|note)"; } || ok "$1: no held-message warning" ;;
    note) echo "$out" | grep -qF "note: check cannot see the permission mode of $3 (inherited from settings)" && ! echo "$out" | grep -qF "warning: seat-to-seat" && ! echo "$out" | grep -qF "crossSessionInbound is set" && ok "$1: notes the seats whose mode check cannot see, without a warning" || { bad "$1: inherit note"; echo "$out" | grep -A2 -E "^(warning|note)"; } ;;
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
# Merging: every role needs a deny or an ask on each merge pattern, unless it may merge.
# The two cases that expect no warning at all name a state folder alone in its root: the auto team limit
# (#422) counts the teams beside the state folder, and $T, the root of the run's $T/state, has the states
# earlier cases made, enough to bring the share under the job limit plus the allowance and warn about it.
mkdir -p $T/wn1/state $T/wn2/state
# On a host under about 4.7 GB of RAM, below the 8 GB supported (#667), a team alone in its root gets one
# warning, and rightly: its auto memory limit is under a job of the default size and its claude. Both
# cases expect exactly that one there (small_host_warn, in lib.sh), and none on a larger host.
wn_small=$(small_host_warn)
mo=$(TEAM_STATE_DIR=$T/wn1/state ruby $SRC/lib/team_config.rb $SRC/teams/example.yaml warnings 2>&1)
[ "$mo" = "$wn_small" ] && ok "the example team as shipped has no warnings, but the memory one of a host under about 4.7 GB" || { bad "example team warnings"; echo "$mo"; }
# w9 holds the triage folder: with no holder, check warns about that (#616), and this case expects no warning at all.
mk "permission_mode: auto" "$(rule deny "$guard")"; w9 "triage: true"
# check's host block warns on Linux when the locale's character set is not UTF-8 (lib/host.sh): a warning
# about the host, not the team file, which a Linux run with no locale or LC_ALL=C prints (#611). It is left
# out here, and only it, so the case gives the same result under any locale.
wn2=$(TEAM_STATE_DIR=$T/wn2/state $S -c $T/v.yaml check 2>&1 | grep -F "warning: " | grep -vF "warning: the locale's character set is ")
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
printf 'team: tp\nrepo: { path: %s/main, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\nstorage: { volume: %s, root: %s }\nsessions: { prefix: tp }\nroles:\n  s1: { title: S, workdir: { type: project, path: %s/seat }, prompt_text: "p" }\n  s2: { title: T, workdir: { type: project, path: %s/main }, prompt_text: "p" }\n' "$p5" "$VOL" "$ROOT" "$p5" "$p5" > "$p5/tp.yaml"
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
e2e_end=warnings # the last line: test/e2e.sh checks that the file ran to here
