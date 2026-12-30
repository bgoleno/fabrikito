# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# The security-audit plugin skill (#266): a process-aligned copy of an upstream skill.
echo "--- the security-audit skill"
SA=$SRC/plugin/skills/security-audit
sa_missing=
for sa_f in SKILL.md FABRIKITO-PROCESS.md UPSTREAM.md LICENSE report-schema.json validate-findings.cjs validate-coverage-ledger.cjs \
  validate-findings.test.cjs validate-coverage-ledger.test.cjs HUNTING.md RECONNAISSANCE.md VALIDATION-AND-REPORTING.md ATTACK-CLASSES.md; do
  [ -f "$SA/$sa_f" ] || sa_missing="$sa_missing $sa_f"
done
[ -z "$sa_missing" ] && ok "the security-audit skill folder holds its files" || bad "the security-audit skill folder is missing:$sa_missing"
[ -f "$SRC/THIRD_PARTY_NOTICES.md" ] && grep -qF "Cloudflare, Inc." "$SRC/THIRD_PARTY_NOTICES.md" \
  && ok "the third-party notices name the upstream copyright holder" || bad "THIRD_PARTY_NOTICES.md is missing or lacks the upstream copyright holder"
grep -qxF "Copyright (c) 2025-2026 Cloudflare, Inc." "$SA/LICENSE" && grep -qxF "MIT License" "$SA/LICENSE" \
  && ok "the skill's LICENSE keeps the upstream MIT text and copyright line" || bad "the skill's LICENSE lacks the upstream copyright line"
grep -qF "c1c8a8c1471069fb0e188eeaff69b8e8db6564a8" "$SA/UPSTREAM.md" \
  && ok "the origin note names the pinned upstream commit" || bad "UPSTREAM.md does not name the pinned upstream commit"
sa_fm=$(sed -n '2,/^---$/p' "$SA/SKILL.md")
echo "$sa_fm" | grep -qxF "name: security-audit" && echo "$sa_fm" | grep -q '^description: "For sec only' \
  && ok "the skill's frontmatter names it and starts the description 'For sec only'" || { bad "the skill's frontmatter name or description"; echo "$sa_fm" | head -5; }
grep -qF "(FABRIKITO-PROCESS.md)" "$SA/SKILL.md" && grep -qF "(UPSTREAM.md)" "$SA/SKILL.md" \
  && ok "SKILL.md points to the process overlay and the origin note" || bad "SKILL.md does not point to FABRIKITO-PROCESS.md and UPSTREAM.md"
[ "$(grep -c '^<!-- fabrikito change: see UPSTREAM.md -->$' "$SA/SKILL.md")" -ge 3 ] && grep -qF "# fabrikito change: see UPSTREAM.md" "$SA/SKILL.md" \
  && ok "each SKILL.md change carries the fabrikito change marker" || bad "SKILL.md change markers are missing"
# Edit, not overlay: no file may still carry the upstream output default or the inside-the-target option.
if grep -rnF -e '~/security-audit-skill' -e 'Use a directory inside the target only when' "$SA" >/dev/null; then
  bad "a security-audit file still holds the upstream output default or the inside-the-target option"; grep -rnF -e '~/security-audit-skill' -e 'Use a directory inside the target only when' "$SA" | cut -c1-120
else ok "no security-audit file holds the upstream output default or the inside-the-target option"; fi
grep -qF 'triage/audit/' "$SA/SKILL.md" && grep -qF 'triage/audit/' "$SA/FABRIKITO-PROCESS.md" \
  && ok "the output directory is under the triage state folder in SKILL.md and the overlay" || bad "the output directory text"
# No other role's rendered prompt lists it (checked on the example team, whatever #265 has landed).
sa_others=
for sa_r in $(ruby -ryaml -e 'puts YAML.load_file(ARGV[0])["roles"].keys' "$SRC/teams/example.yaml" 2>/dev/null | grep -vx sec); do
  ruby "$SRC/lib/team_config.rb" "$SRC/teams/example.yaml" render "$sa_r" 2>&1 | grep -qF 'fabrikito:security-audit' && sa_others="$sa_others $sa_r"
done
[ -z "$sa_others" ] && ok "no role but sec lists fabrikito:security-audit in the example team" || bad "the example team lists fabrikito:security-audit for:$sa_others"
# The upstream validators' own tests: run when Node exists; a missing Node is a visible SKIP, never a pass.
if command -v node >/dev/null 2>&1; then
  sa_out=$(cd "$SA" && node --test validate-findings.test.cjs validate-coverage-ledger.test.cjs 2>&1); sa_rc=$?
  [ $sa_rc -eq 0 ] && ok "the upstream validators' tests pass under node --test" || { bad "the upstream validators' tests (rc=$sa_rc)"; echo "$sa_out" | tail -15; }
else
  echo "SKIP the upstream validators' tests: node is not installed (not run, not counted as a pass)"
fi
# The team's process rules (#296, and #298 items 1 and 3): how a lead traced in source is recorded and
# rated when nothing may be executed, the limits of that rule, filing a process defect, and the reply form.
sa_p=$(tr '\n' ' ' < "$SA/FABRIKITO-PROCESS.md" | tr -s ' ')
sa_has() { printf '%s' "$sa_p" | grep -qF -- "$1"; }
sa_has 'No `confirmed` record is made on this team' \
  && sa_has 'A verifier result whose decision is `confirmed` is recorded as `needs_validation`, with this rule among its blockers.' \
  && sa_has 'is a lead for `security-triage`, whatever blocks it: this rule (nothing may be executed here), or a deployment or runtime fact the source cannot settle.' \
  && sa_has 'In `findings.json` the record stays `needs_validation` with no severity, as the schema requires.' \
  && ok "audit process: rule 4.4 keeps every surviving lead as needs_validation, whatever blocks it, and security-triage rates it" || bad "audit process: rule 4.4 on needs_validation leads is missing"
# Every surviving needs_validation record is triaged, not only one that rule 4 alone blocks (sec on #837).
sa_has 'For each record that survives validation, every `needs_validation` record (rule 4.4) and any `confirmed` record carried from a prior run, run `security-triage` from step' \
  && ! sa_has 'whose only blocker is' \
  && ok "audit process: rule 2.3 sends every surviving needs_validation record to security-triage" || bad "audit process: rule 2.3 does not send every surviving needs_validation record to security-triage"
sa_has '## Limits of this process' && sa_has "Rule 4 is held by the briefs, not by a sandbox, and not by the agents' tools." \
  && sa_has "into every agent's brief: reconnaissance, hunters, critics and verifiers" \
  && ok "audit process: the limits section says the no-execution rule is held by the briefs, and every agent is briefed with it" || bad "audit process: the limits section, or the brief of every agent, is missing"
sa_has "Filing a defect of this skill's process is outside this rule, as long as it holds no finding content" \
  && sa_has 'nothing that says where a finding or candidate is, what it is, how many there are or how severe, such as a file, path, line, component or area, attack class, count, severity or excerpt of the target.' \
  && sa_has "This skill's own files may be named." \
  && ok "audit process: rule 2.2 lets a process defect be filed when nothing in it says where, what, how many or how severe a finding is" || bad "audit process: rule 2.2 on filing a process defect, or its test of finding content, is missing"
sa_has 'reply with the JSON object only, starting with `{`, with no code fence and no other text' && sa_has 'That is the only repair.' \
  && sa_has 'Whitespace and line breaks around the block are not something outside it.' \
  && ok "audit process: briefs ask for bare JSON, and one fenced block is the only reply repaired" || bad "audit process: the reply rules 2.5 and 2.7 are missing"
# The form rule 4.4 keeps fits the upstream schema: a needs_validation record with no severity passes the
# validator, and the same record with a severity fails it. A made-up record, never a real finding.
if command -v node >/dev/null 2>&1; then
  mkdir -p "$T/audit-nv"
  sa_rec='"verdict":"needs_validation","fingerprint":"example:lead-1","title":"Example lead","description":"A made-up lead for a test.","claimed_root_cause":"A made-up cause.","trace":[{"kind":"entrypoint","file":"src/example.c","line":1,"scope":"main","description":"Made-up input arrives."},{"kind":"sink","file":"src/example.c","line":2,"scope":"main","description":"Made-up use of it."}],"evidence":[{"file":"src/example.c","line":2,"description":"Made-up evidence."}],"blockers":["Nothing may be executed on this team (rule 4)."],"validation_plan":{"local":"Made-up plan."}'
  printf '[{%s}]\n' "$sa_rec" > "$T/audit-nv/plain.json"
  printf '[{%s,"severity":{"score":"low","reason":"Made-up."}}]\n' "$sa_rec" > "$T/audit-nv/rated.json"
  sa_o1=$(node "$SA/validate-findings.cjs" "$T/audit-nv/plain.json" 2>&1); sa_r1=$?
  sa_o2=$(node "$SA/validate-findings.cjs" "$T/audit-nv/rated.json" 2>&1); sa_r2=$?
  [ $sa_r1 -eq 0 ] && [ $sa_r2 -ne 0 ] && printf '%s' "$sa_o2" | grep -qF 'needs_validation finding must not contain "severity"' \
    && ok "audit process: a needs_validation record passes the upstream validator without a severity and fails it with one" \
    || { bad "audit process: the upstream validator's answer on a needs_validation record (rc $sa_r1 without a severity, $sa_r2 with one)"; printf '%s\n%s\n' "$sa_o1" "$sa_o2" | tail -6; }
else
  skip "audit process: a needs_validation record passes the upstream validator without a severity and fails it with one" "node is not installed"
fi
e2e_end=audit # the last line: test/e2e.sh checks that the file ran to here
