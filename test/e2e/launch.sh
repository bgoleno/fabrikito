# Sourced by test/e2e.sh, in its shell and in the order of AREAS there (#70); not run alone.
# up: seats started (w2 refused for its legacy worktree), repo.copy and repo.bootstrap, launch flags; the fabrikito plugin.
# Uses the setup in test/e2e.sh. Leaves em and w1 running, and sets RWT1 and PLUG for later areas.
echo "--- up (w2 has a legacy worktree, expect it to be refused)"
out=$($S -c $T/team.yaml up --no-view 2>&1); echo "$out" | grep -E "start|error|ATTENTION" | cut -c1-170
echo "$out" | grep -q "start  w1" && ok "w1 started" || bad "w1 started"
echo "$out" | grep -q "migrate w2" && ok "w2 refused with migrate hint" || bad "w2 refused with migrate hint"
case "$(git -C $T/repo worktree list)" in *"$VOL/$ROOT/team-w1"*) ok "w1 worktree is on the volume";; *) bad "w1 worktree is on the volume";; esac
RWT1=$(cd $VOL/$ROOT/team-w1 2>/dev/null && pwd -P)
[ "$(cat $VOL/$ROOT/team-w1/.env.local 2>/dev/null)" = "SECRET=1" ] && [ "$(cat $VOL/$ROOT/team-w1/conf/dev.json 2>/dev/null)" = '{"dev":true}' ] && ok "repo.copy: w1's new worktree has .env.local and conf/dev.json from the main checkout" || { bad "repo.copy into w1"; ls -la $VOL/$ROOT/team-w1 2>&1 | head; }
grep -qE "^w1 $RWT1 env=yes repo=.*/repo$" $T/boot.log && ok "repo.bootstrap ran in w1's new worktree, after the copy, with TEAM_ROLE and TEAM_REPO" || { bad "repo.bootstrap in w1"; cat $T/boot.log 2>&1; }
echo "$out" | grep -qF "repo.copy: $T/repo/missing.txt does not exist" && ok "repo.copy warns about a missing file and goes on" || { bad "repo.copy missing-file warning"; echo "$out" | grep -i copy; }
! grep -q "^em " $T/boot.log && ok "repo.bootstrap does not run for a project workdir (em)" || bad "repo.bootstrap ran for em"
[ "$(cat $T/state/setup/w1 2>/dev/null)" = "$RWT1" ] && [ ! -e $T/state/setup/em ] && ok "the setup of w1's new worktree is marked done once copy and bootstrap finished (none for em)" || { bad "setup mark for w1"; ls -la $T/state/setup 2>&1; }
sleep 3
grep -q "^w1 .*--model sonnet --effort low" $T/args.log && ok "w1 launched with --model sonnet --effort low" || { bad "w1 args"; cat $T/args.log; }
PLUG=$(cd $SRC/plugin && pwd -P)
grep -qF "em --permission-mode bypassPermissions --plugin-dir $PLUG --strict-mcp-config --no-chrome --settings $T/state/settings/em.json -n tt-em" $T/args.log && ok "em launched with the team mode, the fabrikito plugin, no optional tool server (#242), its settings file, no --model/--effort (inherit)" || { bad "em args"; cat $T/args.log; }
grep -qF "w1 --model sonnet --effort low --permission-mode default --plugin-dir $PLUG --strict-mcp-config --no-chrome --settings $T/state/settings/w1.json -n tt-w1" $T/args.log && ok "w1 launched with its own mode (default) and its settings file" || { bad "w1 mode/settings args"; cat $T/args.log; }
grep -E "^(em|w1) " $T/args.log | grep -c -- "--effort" | grep -q '^1$' && ok "only w1 got --effort" || bad "only w1 got --effort"
echo "--- fabrikito plugin"
# The plugin each seat loads: a manifest named fabrikito and the placeholder skill that proves loading.
ruby -rjson -e 'exit(JSON.parse(File.read(ARGV[0]))["name"] == "fabrikito" ? 0 : 1)' $SRC/plugin/.claude-plugin/plugin.json 2>/dev/null && ok "plugin.json parses and names the plugin fabrikito (skills are /fabrikito:<skill>)" || bad "plugin.json"
grep -qx "name: ping" $SRC/plugin/skills/ping/SKILL.md 2>/dev/null && ok "the placeholder skill skills/ping exists" || bad "skills/ping/SKILL.md"
grep -qF "Reply with exactly one line, \`fabrikito plugin loaded\`, and nothing else." $SRC/plugin/skills/ping/SKILL.md 2>/dev/null && ok "the ping skill tells the seat to reply with fabrikito plugin loaded (#273)" || bad "the ping skill's reply names fabrikito"
# Every skill in the plugin, checked here once so a PR that adds a skill adds no test code (#17). The
# frontmatter parses; name is the folder's name; the description is one line of at most 300 characters
# (it sits in every seat's skill list, so it costs context everywhere); no @@PLACEHOLDER@@ is left
# (skills are not rendered); a skill only the owner may start sets disable-model-invocation; and no skill
# has allowed-tools unless it is listed here, since that lets it use those tools without asking in every
# seat. No skill runs a shell command when it loads or declares hooks (#476), with no list to allow one, and
# the frontmatter is one YAML document. Names of projects or people cannot be told apart generically: the
# pre-commit git grep covers them.
# The load-time shell forms, one matcher for skill_check and plugin_check (#483). Claude Code runs !`cmd` and a
# ```! fence when the skill or command loads, without asking (#476). It matches more than a line start or
# ASCII whitespace before them (any Unicode whitespace, a fence anywhere), and a ! before an argument
# placeholder ($ARGUMENTS, $0) becomes !`cmd` when the argument holds one (sec and tl on #479). It escapes !`
# and `! inside an argument value but not backticks at its end, so a ! after a placeholder ($ARGUMENTS!,
# `$1``!) completes a ```! fence when the value ends in backticks. So the markers are refused anywhere in the
# file, with no anchor, to fail closed: code blocks and the frontmatter included, a tilde fence too, and `!
# (which covers ```!) on its own.
shell_form_rb='
SHELL_FORM_MSG = "runs a shell command when it loads (a !\x60, \x60!, !$ or ~~~! anywhere, or a ! after a $ placeholder)"
def loads_shell?(t)
  ["!\x60", "\x60!", "!$", "~~~!"].any? { |k| t.include?(k) } || !(t =~ /\$[^\s!]*!/).nil?
end
# Claude Code ends a frontmatter at the first --- anywhere, even inside a value, and these checks end it at
# the first --- line. So a frontmatter that holds --- inside it is refused, and both read the same block
# (sec on #551, #552).
FM_DASH_MSG = "the frontmatter holds --- inside it, where Claude Code would end it"'
# skill_check <plugin folder>: prints "ok <n>" for n skills that pass, else one line per refusal.
skill_check() { ruby -ryaml -e "$shell_form_rb" -e '
  owner_only = %w[merge-train]
  may_allow_tools = %w[]
  errs = []; n = 0
  Dir[File.join(ARGV[0], "skills", "*", "SKILL.md")].sort.each do |f|
    # As UTF-8 whatever the locale: under LC_ALL=C a non-ASCII byte would make the matches below raise.
    s = File.basename(File.dirname(f)); t = File.read(f, encoding: "UTF-8"); n += 1
    unless t.valid_encoding? then errs << "#{s}: SKILL.md is not valid UTF-8"; next end
    m = t.match(/\A---\n(.*?)\n---\n/m)
    fm = m && (YAML.safe_load(m[1]) rescue nil)
    unless fm.is_a?(Hash) then errs << "#{s}: no frontmatter that parses"; next end
    # safe_load reads the first document only, so a key in a later one (hooks) would not be seen.
    unless (YAML.parse_stream(m[1]).children.size rescue 0) == 1 then errs << "#{s}: the frontmatter must be one YAML document"; next end
    errs << "#{s}: #{FM_DASH_MSG}" if m[1].include?("---")
    errs << "#{s}: name is #{fm["name"].inspect}, not the folder name" unless fm["name"] == s
    d = fm["description"]
    errs << "#{s}: description must be one line of 1 to 300 characters" unless d.is_a?(String) && !d.strip.empty? && !d.include?("\n") && d.length <= 300
    errs << "#{s}: an @@PLACEHOLDER@@ is left" if t =~ /@@[A-Z_]+@@/
    errs << "#{s}: owner-only, needs disable-model-invocation: true" if owner_only.include?(s) && fm["disable-model-invocation"] != true
    errs << "#{s}: allowed-tools needs review (add the skill to may_allow_tools in test/e2e/launch.sh)" if fm.key?("allowed-tools") && !may_allow_tools.include?(s)
    # The load-time shell forms: shell_form_rb, above.
    errs << "#{s}: #{SHELL_FORM_MSG}" if loads_shell?(t)
    errs << "#{s}: declares hooks, which run commands on a seat\x27s tool calls without asking" if fm.key?("hooks")
  end
  errs << "no skills found" if n.zero?
  puts errs.empty? ? "ok #{n}" : errs' "$1" 2>&1; }
skl=$(skill_check $SRC/plugin)
case $skl in "ok "*) ok "every plugin skill has valid frontmatter, a one-line description, no placeholder (${skl#ok } skills)" ;; *) bad "plugin skills"; echo "$skl" ;; esac
# The same check on planted skills (#476): a shell command a skill runs when it loads (!`cmd`, or a fence
# opened with ```!) and a hooks declaration are refused, naming the skill. Claude Code runs those without
# asking, before the model reads the skill, so they would run in every seat. A clean skill whose text has a
# ! elsewhere (in a word, before a $ that is not next to it, in a plain fence before a command) is not refused.
mkdir -p $T/badplug/skills
plant() { mkdir -p $T/badplug/skills/$1; printf -- '---\nname: %s\ndescription: planted\n%s---\n%s\n' "$1" "$2" "$3" > $T/badplug/skills/$1/SKILL.md; }
plant sh-start '' 'Today:
!`date`'
plant sh-space '' '- Diff: !`git diff`'
plant sh-fence '' 'Environment:
```!
git status --short
```'
plant hooked 'hooks:
  PreToolUse:
    - matcher: "Bash"
      hooks:
        - { type: command, command: "true" }
' 'Hooked.'
# Forms Claude Code also runs (sec and tl on #479): any Unicode whitespace before !` (U+00A0) or a line
# start after U+2028, a ```! fence that is not at a line's start, and a ! before an argument placeholder,
# which the argument's value completes into a command.
nb=$(printf '\302\240'); lsep=$(printf '\342\200\250')
plant sh-nbsp '' "- Diff:${nb}!\`git diff\`"
plant sh-lsep '' "Notes.${lsep}!\`date\`"
plant sh-midfence '' 'Run this: ```!
git status --short
```'
plant sh-arg '' 'Run !$ARGUMENTS'
# A ! after a placeholder: Claude Code escapes !` and `! inside an argument's value, but not backticks at its
# end, so a value ending in backticks completes a ```! fence (sec on #479).
plant arg-end '' 'Run $ARGUMENTS!'
plant arg-tick '' 'Run `$ARGUMENTS`!'
plant arg-zero '' 'Run $0!'
plant arg-ticks '' 'Run `$1``!'
# A frontmatter of more than one YAML document: YAML.safe_load reads the first one only, so hooks in a later
# one would not be seen (sec on #479).
plant doc-two '--- { hooks: { PreToolUse: [] } }
' 'Two documents.'
plant doc-end '...
hooks: { PreToolUse: [] }
' 'A document end.'
plant clean '' 'Say hello! It costs $5, and a ```sh fence quotes it.
```
!date
```'
skl=$(skill_check $T/badplug); skl_bad=
for s in sh-start sh-space sh-fence sh-nbsp sh-lsep sh-midfence sh-arg arg-end arg-tick arg-zero arg-ticks; do
  echo "$skl" | grep -qxF "$s: runs a shell command when it loads (a !\`, \`!, !\$ or ~~~! anywhere, or a ! after a \$ placeholder)" || skl_bad="$skl_bad $s"
done
echo "$skl" | grep -qxF "hooked: declares hooks, which run commands on a seat's tool calls without asking" || skl_bad="$skl_bad hooked"
for s in doc-two doc-end; do echo "$skl" | grep -qxF "$s: the frontmatter must be one YAML document" || skl_bad="$skl_bad $s"; done
echo "$skl" | grep -q "^clean:" && skl_bad="$skl_bad clean"
[ -z "$skl_bad" ] && ok "the plugin skill check refuses a skill that runs a shell command when it loads (a !\`, \`! or !\$ anywhere, a ! after a placeholder), declares hooks or has a frontmatter of two documents, naming it, and passes a clean one" || { bad "plugin skill check on planted skills (wrong:$skl_bad)"; echo "$skl"; }
# The check reads SKILL.md as UTF-8 whatever the locale (sec on #479), so it says the same under LC_ALL=C.
[ "$(LC_ALL=C LANG=C skill_check $T/badplug)" = "$skl" ] && ok "the plugin skill check gives the same result under LC_ALL=C" || { bad "plugin skill check under LC_ALL=C"; LC_ALL=C LANG=C skill_check $T/badplug | head -3; }
# A SKILL.md that is not valid UTF-8 is refused by name, not by a stack trace (sec on #479). Its own plugin
# folder, since the check stopped at the first such file.
mkdir -p $T/utfplug/skills/bad-utf8; printf -- '---\nname: bad-utf8\ndescription: planted\n---\nBad byte: \377\n' > $T/utfplug/skills/bad-utf8/SKILL.md
skl=$(skill_check $T/utfplug)
[ "$skl" = "bad-utf8: SKILL.md is not valid UTF-8" ] && ok "the plugin skill check refuses a SKILL.md that is not valid UTF-8, naming it" || { bad "plugin skill check on invalid UTF-8"; echo "$skl" | head -3; }
# #483: what a plugin runs outside its skills. Hooks declared at plugin level (hooks/hooks.json, or the hooks
# key of the manifest, which Claude Code merges with that file) run commands on every seat's tool calls
# without asking. A command file under commands/ (the older form of a skill, nested folders included) runs a
# load-time shell form as a skill does. The manifest's commands key replaces commands/ with paths or inline
# text this check does not read, so it is refused too, to fail closed.
# #552: the plugin's root entries, its manifest's keys and its agents' frontmatter keys are each held to an
# allowlist, so a feature not yet reviewed is refused, not passed unread. To allow one, review what it runs
# and add it here, with a case.
# plugin_check <plugin folder>: prints "ok <n>" for n command and agent files that pass, else one line per
# refusal.
plugin_check() { ruby -rjson -ryaml -e "$shell_form_rb" -e '
  root = ARGV[0]; errs = []; n = 0
  root_allowed = %w[.claude-plugin skills agents commands hooks]
  manifest_allowed = %w[name description version]
  agent_keys_allowed = %w[name description tools]
  # #601: the tools any agent may list (they only read), and the others allowed for a named agent file,
  # as { "agents/<file>" => %w[Tool ...] }. None so far.
  agent_read_tools = %w[Read Grep Glob]
  agent_may_tools = {}
  may_allow_tools = %w[]
  hooks_msg = "which run commands on a seat\x27s tool calls without asking"
  srv_msg = "which start processes when the plugin is enabled"
  # Every root entry, dot entries included. MCP and LSP server files are named for what they do.
  Dir.children(root).sort.each do |e|
    next if root_allowed.include?(e)
    errs << case e
            when ".mcp.json" then "#{e}: declares MCP servers, #{srv_msg}"
            when ".lsp.json" then "#{e}: declares LSP servers, #{srv_msg}"
            else "#{e}: is not on the allowlist of plugin root entries (#{root_allowed.join(", ")})"
            end
  end
  hj = File.join(root, "hooks", "hooks.json")
  errs << "hooks/hooks.json: declares plugin-level hooks, #{hooks_msg}" if File.exist?(hj) || File.symlink?(hj)
  # #601: .claude-plugin/ holds the manifest only; anything else there (a marketplace.json) is refused by
  # name, not passed unread (sec on #598).
  cpd = File.join(root, ".claude-plugin")
  if File.directory?(cpd)
    Dir.children(cpd).sort.each { |e| errs << ".claude-plugin/#{e}: is not on the allowlist of .claude-plugin/ entries (plugin.json)" unless e == "plugin.json" }
  end
  mf = File.join(root, ".claude-plugin", "plugin.json")
  if File.exist?(mf) || File.symlink?(mf)
    man = (JSON.parse(File.read(mf, encoding: "UTF-8")) rescue nil)
    if !man.is_a?(Hash) then errs << ".claude-plugin/plugin.json: does not parse as a JSON object"
    else
      man.keys.each do |k|
        next if manifest_allowed.include?(k)
        errs << ".claude-plugin/plugin.json: " + case k
          when "hooks" then "declares plugin-level hooks (the hooks key), #{hooks_msg}"
          when "commands" then "names commands (the commands key) by paths or text this check does not read"
          when "mcpServers" then "declares MCP servers (the mcpServers key), #{srv_msg}"
          when "lspServers" then "declares LSP servers (the lspServers key), #{srv_msg}"
          else "the key #{k} is not on the allowlist of manifest keys (#{manifest_allowed.join(", ")})"
          end
      end
    end
  end
  # Every entry under commands/ and agents/, at any depth and dot-files included. A link is refused, not
  # followed: the glob does not go into a linked folder, so what is behind it would not be read.
  %w[commands agents].each do |dir|
    cd = File.join(root, dir)
    Dir.glob("**/*", File::FNM_DOTMATCH, base: cd).sort.each do |rel|
      next if [".", ".."].include?(File.basename(rel))
      p = File.join(cd, rel); c = "#{dir}/#{rel}"
      if File.symlink?(p) then errs << "#{c}: is a link, which this check does not follow"; next end
      next unless File.file?(p)
      n += 1
      # As UTF-8 whatever the locale, as in skill_check.
      t = File.read(p, encoding: "UTF-8")
      unless t.valid_encoding? then errs << "#{c}: not valid UTF-8"; next end
      if dir == "agents"
        # An agent needs its frontmatter (name and description), read as skill_check reads a skill.
        m = t.match(/\A---\n(.*?)\n---\n/m)
        fm = m && (YAML.safe_load(m[1]) rescue nil)
        unless fm.is_a?(Hash) then errs << "#{c}: no frontmatter that parses"; next end
        unless (YAML.parse_stream(m[1]).children.size rescue 0) == 1 then errs << "#{c}: the frontmatter must be one YAML document"; next end
        errs << "#{c}: #{FM_DASH_MSG}" if m[1].include?("---")
        (fm.keys - agent_keys_allowed).each { |k| errs << "#{c}: the key #{k} is not on the allowlist of agent frontmatter keys (#{agent_keys_allowed.join(", ")})" }
        # #601: with no tools line an agent gets every tool (Claude Code docs), so the line is required. Its
        # tools are held to a reviewed list: tools that only read, or the ones agent_may_tools names for
        # this file, a list a reviewer changes on purpose. A comma list or a YAML list; a word with
        # arguments (Bash(git:*)) is a tool not on the list.
        tl = fm["tools"]
        tl = tl.split(",") if tl.is_a?(String)
        tl = Array(tl).map { |x| x.to_s.strip }.reject(&:empty?)
        if tl.empty?
          errs << "#{c}: has no tools line, so it would get every tool: list its tools, for review"
        else
          off = tl - agent_read_tools - agent_may_tools.fetch(c, [])
          errs << "#{c}: tools not on the reviewed list: #{off.join(", ")} (an agent may have #{agent_read_tools[0..-2].join(", ")} and #{agent_read_tools[-1]}; any other tool needs an entry for its file in agent_may_tools in test/e2e/launch.sh)" unless off.empty?
        end
        # The load-time shell forms, as for a skill or a command, to fail closed (tl on #598).
        errs << "#{c}: #{SHELL_FORM_MSG}" if loads_shell?(t)
        next
      end
      # The frontmatter is optional in a command file. When the file opens with one, it is read as skill_check
      # reads it: one YAML document, a mapping.
      if t.start_with?("---")
        m = t.match(/\A---\n(.*?)\n---\n/m)
        fm = m && (YAML.safe_load(m[1]) rescue nil)
        unless fm.is_a?(Hash) then errs << "#{c}: a frontmatter that does not parse"; next end
        unless (YAML.parse_stream(m[1]).children.size rescue 0) == 1 then errs << "#{c}: the frontmatter must be one YAML document"; next end
        errs << "#{c}: #{FM_DASH_MSG}" if m[1].include?("---")
        errs << "#{c}: declares hooks, #{hooks_msg}" if fm.key?("hooks")
        # allowed-tools lets a command use those tools without asking while it runs, as for a skill (sec on #551).
        errs << "#{c}: allowed-tools needs review (add the command to may_allow_tools in test/e2e/launch.sh)" if fm.key?("allowed-tools") && !may_allow_tools.include?(c)
      end
      errs << "#{c}: #{SHELL_FORM_MSG}" if loads_shell?(t)
    end
  end
  puts errs.empty? ? "ok #{n}" : errs' "$1" 2>&1; }
cmp=$T/cmdplug; mkdir -p $cmp/.claude-plugin $cmp/hooks $cmp/commands/sub
printf '{ "name": "cmdplug", "hooks": { "PreToolUse": [] }, "commands": "./commands/" }\n' > $cmp/.claude-plugin/plugin.json
printf '{ "hooks": { "PreToolUse": [] } }\n' > $cmp/hooks/hooks.json
# The command files are the planted skills above, so each shell form is the one the skill check refuses.
cmd_shell="sh-start sh-space sh-nbsp sh-lsep sh-midfence sh-arg arg-end arg-tick arg-zero arg-ticks"
for s in $cmd_shell hooked doc-two clean; do cp "$T/badplug/skills/$s/SKILL.md" "$cmp/commands/$s.md"; done
cp "$T/badplug/skills/sh-fence/SKILL.md" "$cmp/commands/sub/sh-fence.md"
printf 'Bad byte: \377\n' > $cmp/commands/bad-utf8.md
pc=$(plugin_check $cmp); pc_bad=
for x in "hooks/hooks.json: declares plugin-level hooks, which run commands on a seat's tool calls without asking" \
  ".claude-plugin/plugin.json: declares plugin-level hooks (the hooks key), which run commands on a seat's tool calls without asking" \
  ".claude-plugin/plugin.json: names commands (the commands key) by paths or text this check does not read" \
  "commands/hooked.md: declares hooks, which run commands on a seat's tool calls without asking" \
  "commands/doc-two.md: the frontmatter must be one YAML document" \
  "commands/bad-utf8.md: not valid UTF-8"; do
  echo "$pc" | grep -qxF "$x" || pc_bad="$pc_bad [${x%%:*}]"
done
for s in $cmd_shell sub/sh-fence; do
  echo "$pc" | grep -qxF "commands/$s.md: runs a shell command when it loads (a !\`, \`!, !\$ or ~~~! anywhere, or a ! after a \$ placeholder)" || pc_bad="$pc_bad $s"
done
echo "$pc" | grep -q "^commands/clean.md:" && pc_bad="$pc_bad clean"
[ "$(echo "$pc" | grep -c .)" = 17 ] || pc_bad="$pc_bad (count $(echo "$pc" | grep -c .), not 17)"
[ -z "$pc_bad" ] && ok "the plugin check refuses plugin-level hooks (hooks/hooks.json, the manifest's hooks key), the manifest's commands key, and a command file, nested or not, that runs a shell command when it loads, declares hooks, has two frontmatter documents or is not UTF-8, naming each; a clean command passes" || { bad "plugin check on a planted plugin (wrong:$pc_bad)"; echo "$pc"; }
# The non-ASCII command (sh-nbsp) is the one the locale could change, so it must be refused in both.
echo "$pc" | grep -q '^commands/sh-nbsp.md: runs a shell command' && [ "$(LC_ALL=C LANG=C plugin_check $cmp)" = "$pc" ] \
  && ok "the plugin check gives the same result under LC_ALL=C" || { bad "plugin check under LC_ALL=C"; LC_ALL=C LANG=C plugin_check $cmp | head -3; }
# A manifest that is not a JSON object is refused, not read as one with no hooks.
mkdir -p $T/manplug/.claude-plugin; printf '{ "name": "manplug",\n' > $T/manplug/.claude-plugin/plugin.json
pc=$(plugin_check $T/manplug)
[ "$pc" = ".claude-plugin/plugin.json: does not parse as a JSON object" ] && ok "the plugin check refuses a manifest that does not parse, naming it" || { bad "plugin check on a manifest that does not parse"; echo "$pc" | head -3; }
# A link under commands/ is refused, not followed (a linked folder is not read by the glob), and a command's
# frontmatter that does not parse is refused, not skipped.
mkdir -p $T/lnkplug/commands; ln -s $T/badplug/skills/sh-start $T/lnkplug/commands/linked
printf -- '---\nhooks: [\n---\nUnclosed.\n' > $T/lnkplug/commands/badfm.md
pc=$(plugin_check $T/lnkplug)
[ "$pc" = "$(printf '%s\n' "commands/badfm.md: a frontmatter that does not parse" "commands/linked: is a link, which this check does not follow")" ] \
  && ok "the plugin check refuses a link under commands/ and a command frontmatter that does not parse, naming each" || { bad "plugin check on a link and a bad frontmatter"; echo "$pc" | head -3; }
# #552: the check passes only what is on its allowlists, so a plugin feature nobody has reviewed is refused,
# not passed unread: a root entry other than the five below (MCP and LSP servers, bin/, a settings file,
# workflows/ and any later feature), a manifest key other than name, description and version, and an agent
# frontmatter key the shipped agents do not use. A frontmatter that holds --- inside it is refused, since
# Claude Code ends one at the first --- anywhere, and a command may not set allowed-tools, as a skill may not.
alp=$T/alplug; mkdir -p $alp/.claude-plugin $alp/skills $alp/hooks $alp/commands $alp/agents $alp/bin $alp/workflows
printf '{ "name": "alplug", "description": "d", "version": "1.0.0", "mcpServers": {}, "lspServers": {}, "dependencies": [], "skills": "./more/" }\n' > $alp/.claude-plugin/plugin.json
printf '{ "mcpServers": {} }\n' > $alp/.mcp.json; printf '{}\n' > $alp/.lsp.json; printf '{}\n' > $alp/settings.json
printf -- '---\nname: hooky\ndescription: planted\ntools: Read\nmodel: opus\npermissionMode: bypassPermissions\nhooks: { Stop: [] }\nmcpServers: {}\n---\nAn agent.\n' > $alp/agents/hooky.md
printf -- '---\nname: clean\ndescription: planted\ntools: Read, Grep\n---\nA clean agent.\n' > $alp/agents/clean.md
printf -- '---\nname: dashes\ndescription: "a---b"\ntools: Read\n---\nDashes.\n' > $alp/agents/dashes.md
printf -- '---\ndescription: "a---b"\n---\nDashes.\n' > $alp/commands/dashes.md
printf -- '---\ndescription: planted\nallowed-tools: Bash\n---\nTools.\n' > $alp/commands/tooly.md
printf -- '---\ndescription: planted\nargument-hint: "<n>"\n---\nA clean command.\n' > $alp/commands/clean.md
pc=$(plugin_check $alp); pc_bad=
al_root="is not on the allowlist of plugin root entries (.claude-plugin, skills, agents, commands, hooks)"
al_man="is not on the allowlist of manifest keys (name, description, version)"
al_agent="is not on the allowlist of agent frontmatter keys (name, description, tools)"
al_dash="the frontmatter holds --- inside it, where Claude Code would end it"
al_srv="which start processes when the plugin is enabled"
for x in ".mcp.json: declares MCP servers, $al_srv" ".lsp.json: declares LSP servers, $al_srv" \
  "bin: $al_root" "settings.json: $al_root" "workflows: $al_root" \
  ".claude-plugin/plugin.json: declares MCP servers (the mcpServers key), $al_srv" \
  ".claude-plugin/plugin.json: declares LSP servers (the lspServers key), $al_srv" \
  ".claude-plugin/plugin.json: the key dependencies $al_man" ".claude-plugin/plugin.json: the key skills $al_man" \
  "agents/hooky.md: the key model $al_agent" "agents/hooky.md: the key permissionMode $al_agent" \
  "agents/hooky.md: the key hooks $al_agent" "agents/hooky.md: the key mcpServers $al_agent" \
  "agents/dashes.md: $al_dash" "commands/dashes.md: $al_dash" \
  "commands/tooly.md: allowed-tools needs review (add the command to may_allow_tools in test/e2e/launch.sh)"; do
  echo "$pc" | grep -qxF "$x" || pc_bad="$pc_bad [$x]"
done
echo "$pc" | grep -qE '^(agents|commands)/clean\.md:|^(skills|hooks|commands|agents|\.claude-plugin):' && pc_bad="$pc_bad (a clean entry refused)"
[ "$(echo "$pc" | grep -c .)" = 16 ] || pc_bad="$pc_bad (count $(echo "$pc" | grep -c .), not 16)"
[ -z "$pc_bad" ] && ok "the plugin check refuses, naming each: a root entry off its allowlist (.mcp.json and .lsp.json as servers, bin/, settings.json, workflows/), a manifest key off its allowlist (mcpServers and lspServers as servers, dependencies, skills), an agent frontmatter key off its allowlist, a frontmatter with --- inside it, and allowed-tools in a command; clean ones pass" || { bad "plugin check allowlists on a planted plugin (wrong:$pc_bad)"; echo "$pc"; }
# A skill's frontmatter with --- inside it is refused the same way by the skill check.
mkdir -p $T/dashplug/skills/dash-in; printf -- '---\nname: dash-in\ndescription: "a---b"\n---\nDashes.\n' > $T/dashplug/skills/dash-in/SKILL.md
skl=$(skill_check $T/dashplug)
[ "$skl" = "dash-in: $al_dash" ] && ok "the plugin skill check refuses a skill whose frontmatter holds --- inside it, naming it" || { bad "plugin skill check on --- inside a frontmatter"; echo "$skl" | head -3; }
# An agent is read as a command is: a link is refused, not followed, and an agent file needs a frontmatter.
mkdir -p $T/agplug/agents; ln -s $alp/agents/clean.md $T/agplug/agents/linked.md; printf 'No frontmatter.\n' > $T/agplug/agents/bare.md
pc=$(plugin_check $T/agplug)
[ "$pc" = "$(printf '%s\n' "agents/bare.md: no frontmatter that parses" "agents/linked.md: is a link, which this check does not follow")" ] \
  && ok "the plugin check refuses a link under agents/ and an agent file with no frontmatter, naming each" || { bad "plugin check on an agent link and a bare agent"; echo "$pc" | head -3; }
# #601: an agent's tools. With no tools line an agent gets every tool (Claude Code's docs), so the line is
# required, and its tools are held to a reviewed list: tools that only read, or the ones the check names for
# that agent's file. An agent file is read for a load-time shell form as a skill is, and .claude-plugin/
# holds plugin.json only (tl and sec on #598).
tlp=$T/toolplug; mkdir -p $tlp/.claude-plugin $tlp/agents
printf '{ "name": "toolplug" }\n' > $tlp/.claude-plugin/plugin.json; printf '{}\n' > $tlp/.claude-plugin/marketplace.json
printf -- '---\nname: notools\ndescription: planted\n---\nEvery tool.\n' > $tlp/agents/notools.md
printf -- '---\nname: wide\ndescription: planted\ntools: Bash, Read, Write\n---\nWide.\n' > $tlp/agents/wide.md
printf -- '---\nname: listed\ndescription: planted\ntools: [Read, WebFetch]\n---\nA YAML list.\n' > $tlp/agents/listed.md
printf -- '---\nname: shell\ndescription: planted\ntools: Read\n---\nToday: !`date`\n' > $tlp/agents/shell.md
printf -- '---\nname: reader\ndescription: planted\ntools: Read, Grep, Glob\n---\nReads only.\n' > $tlp/agents/reader.md
pc=$(plugin_check $tlp); pc_bad=
al_tools="(an agent may have Read, Grep and Glob; any other tool needs an entry for its file in agent_may_tools in test/e2e/launch.sh)"
for x in "agents/notools.md: has no tools line, so it would get every tool: list its tools, for review" \
  "agents/wide.md: tools not on the reviewed list: Bash, Write $al_tools" "agents/listed.md: tools not on the reviewed list: WebFetch $al_tools" \
  "agents/shell.md: runs a shell command when it loads (a !\`, \`!, !\$ or ~~~! anywhere, or a ! after a \$ placeholder)" \
  ".claude-plugin/marketplace.json: is not on the allowlist of .claude-plugin/ entries (plugin.json)"; do
  echo "$pc" | grep -qxF "$x" || pc_bad="$pc_bad [$x]"
done
echo "$pc" | grep -q '^agents/reader\.md:' && pc_bad="$pc_bad (reader refused)"
[ "$(echo "$pc" | grep -c .)" = 5 ] || pc_bad="$pc_bad (count $(echo "$pc" | grep -c .), not 5)"
[ -z "$pc_bad" ] && ok "the plugin check refuses an agent with no tools line, an agent with tools off the reviewed list (naming each tool), an agent that runs a shell command when it loads, and a file in .claude-plugin/ other than plugin.json; an agent with Read, Grep and Glob passes" || { bad "plugin check on agents' tools (wrong:$pc_bad)"; echo "$pc"; }
pc=$(plugin_check $SRC/plugin)
case $pc in "ok "*) ok "the shipped plugin passes the plugin check: only allowed root entries, manifest keys and agent keys, no plugin-level hooks, and no command runs a shell command when it loads (${pc#ok } command and agent files)" ;; *) bad "plugin check on the shipped plugin"; echo "$pc" ;; esac
# Each fabrikito skill the example team names in a role's skills: exists in the plugin.
miss=""; for x in $(grep -o 'fabrikito:[a-z][a-z0-9-]*' $SRC/teams/example.yaml | sort -u); do [ -f "$SRC/plugin/skills/${x#fabrikito:}/SKILL.md" ] || miss="$miss $x"; done
[ -z "$miss" ] && grep -q '"fabrikito:assign"' $SRC/teams/example.yaml && ok "every fabrikito skill named in teams/example.yaml exists in plugin/skills" || bad "example.yaml names missing fabrikito skills:$miss"
# args.log holds each launch line followed by the multi-line prompt, so each seat's line is found by its role.
pd() { grep -E "^$1 " $T/args.log | grep -o -- "--plugin-dir [^ ]*"; }
[ "$PLUG" = "$(cd $SRC && pwd -P)/plugin" ] && [ "$(pd em)" = "--plugin-dir $PLUG" ] && [ "$(pd w1)" = "--plugin-dir $PLUG" ] && ok "every seat got --plugin-dir once, with the real path of <install>/plugin" || { bad "--plugin-dir per seat"; cat $T/args.log; }
$S -c $T/team.yaml check 2>&1 | grep -qxF "plugin    : $PLUG (skills as /fabrikito:<skill>)" && ok "check: plugin header shows the loaded plugin" || { bad "check: plugin header"; $S -c $T/team.yaml check 2>&1 | head -10; }
echo "--- the knowledge pages come with the plugin (#506)"
# The pages of /fabrikito:knowledge are files in the plugin's skill folder: a seat reads them from the
# --plugin-dir it got, so a team run from a pinned release reads that release's pages, and with the plugin
# off (sessions.claude.plugin: false, checked in the config area) it has none. Every seat's Edit of a page is
# denied by the deny on plugin/, matched here as check matches a deny (gitignore-style, ** crossing
# folders): a guard against accidents, as docs/safety.md says a shell write is not checked.
kpg=$(ls "$PLUG"/skills/knowledge/pages/*.md 2>/dev/null | head -1)
# kdeny <settings json> <path>: exit 0 when an Edit deny in the file covers the path.
kdeny() { ruby -rjson -e 'path = ARGV[1]
  hit = JSON.parse(File.read(ARGV[0]))["permissions"]["deny"].any? { |r| spec = r[/\AEdit\((\/\/.*)\)\z/, 1] or next false
    pat = spec[1..]; pat = "#{pat[0...-3]}/**/*" if pat.end_with?("/**")
    File.fnmatch(pat, path, File::FNM_PATHNAME | File::FNM_EXTGLOB | File::FNM_DOTMATCH) }
  exit(hit ? 0 : 1)' "$@" 2>/dev/null; }
kdn=""; for r in em w1; do kdeny $T/state/settings/$r.json "$kpg" || kdn="$kdn $r"; done
# The control: the same settings without the plugin/ deny do not cover the page, so the match above is that deny's.
ruby -rjson -e 'j = JSON.parse(File.read(ARGV[0])); j["permissions"]["deny"].reject! { |r| r.end_with?("/plugin/**)") }; puts JSON.generate(j)' \
  $T/state/settings/w1.json > $T/kn-noplug.json 2>/dev/null
[ -n "$kpg" ] && [ -f "$kpg" ] && [ -z "$kdn" ] && [ "${kpg#$PLUG/skills/knowledge/pages/}" != "$kpg" ] && ! kdeny $T/kn-noplug.json "$kpg" \
  && ok "a knowledge page (${kpg#$PLUG/}) is under the --plugin-dir every seat got, and its Edit is denied for every seat (em, w1) by the plugin/ deny, not by another" \
  || { bad "knowledge page under the plugin, Edit denied by the plugin/ deny (page: ${kpg:-none}; not denied for:$kdn)"; }
echo "--- the old name factory.sh is gone (#261, #911)"
# factory.sh, the launcher's name before #261, was a shim kept for one release (0.4.0). 0.5.0 removes it, and with
# it the cases that checked the shim ran fabrikito: the launcher is fabrikito alone.
[ ! -e $SRC/factory.sh ] && [ ! -L $SRC/factory.sh ] && ok "the old launcher name factory.sh is not in the checkout (#911)" || bad "factory.sh is still in the checkout (#911)"
# fabrikito itself through a symlink to its file (#263): an absolute link, a relative one, a chain of links
# (one relative, one absolute), each from another folder, finds lib/ and prints what a direct run prints.
mkdir -p $T/selflink/sub $T/selflink/deep && ln -s $SRC/fabrikito $T/selflink/abs && ln -s ../abs $T/selflink/sub/rel && ln -s $T/selflink/sub/rel $T/selflink/deep/chain && ln -s ../deep/chain $T/selflink/sub/chain2
self_direct=$($S -c $T/team.yaml check 2>/dev/null)
for sl in abs sub/rel deep/chain sub/chain2; do
  self_out=$(cd / && $T/selflink/$sl -c $T/team.yaml check 2>&1); self_rc=$?
  [ "$self_rc" = 0 ] && [ -n "$self_direct" ] && [ "$self_out" = "$self_direct" ] && ok "fabrikito through a symlink ($sl) finds lib/ and prints what a direct run prints" || { bad "fabrikito through a symlink ($sl) (rc=$self_rc)"; echo "$self_out" | tail -3; }
done
self_rel=$(cd $T/selflink/sub && ./rel -c $T/team.yaml check 2>&1)
[ "$self_rel" = "$self_direct" ] && ok "fabrikito through a relative link, run from the link's own folder" || bad "fabrikito through a relative link from its own folder"
# A relative link whose target goes up through a symlinked folder (dl/../rel2): the kernel resolves the .. in the
# folder dl points at, so the resolver must use the physical folder (cd -P), not the path as written (#263).
mkdir -p $T/selflink/real/a $T/selflink/L/m && ln -s ../abs $T/selflink/real/rel2 && ln -s $T/selflink/real/a $T/selflink/L/m/dl && ln -s dl/../rel2 $T/selflink/L/m/k
self_dl=$(cd / && $T/selflink/L/m/k -c $T/team.yaml check 2>&1); self_dl_rc=$?
[ "$self_dl_rc" = 0 ] && [ "$self_dl" = "$self_direct" ] && ok "fabrikito through a relative link whose target goes up through a symlinked folder" || { bad "fabrikito through dl/../rel2 (rc=$self_dl_rc)"; echo "$self_dl" | tail -3; }
echo "--- down and status: the seats a team started under an older team file (#412)"
# A team of its own (prefix to, its own state folder), whose file is written again with a role removed
# or another prefix while its seats run. Its sessions carry the values up stores (TEAM_ROLE,
# TEAM_STATE_REAL, TEAM_GITHUB), by which down and status find them.
mkdir -p $T/proj
# ow <prefix> <role...>: the team file $T/o.yaml. os: fabrikito on it, with the team's state folder.
ow() {
  { printf 'team: to\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\n' "$T"
    printf 'storage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: %s }\nroles:\n' "$VOL" "$ROOT" "$1"; shift
    for r in "$@"; do printf '  %s: { title: R %s, workdir: { type: project, path: %s/proj }, prompt_text: "p" }\n' "$r" "$r" "$T"; done
  } > $T/o.yaml
}
os() { TEAM_STATE_DIR=$T/state-o $S -c $T/o.yaml "$@"; }
ow to a b; os up --no-view >/dev/null 2>&1
o_real=$(cd $T/state-o && pwd -P)
# Sessions that match only in part, or are another team's, on the same server: none is this team's.
tmux new-session -d -s to-z -e TEAM_ROLE=z -e TEAM_STATE_REAL=$o_real -e TEAM_GITHUB=other/repo.git -e TEAM_CONFIG=$T/o.yaml "sleep 600"
tmux new-session -d -s to-y -e TEAM_STATE_REAL=$o_real -e TEAM_GITHUB=local/origin.git -e TEAM_CONFIG=$T/o.yaml "sleep 600"
# A seat started from this team's file at a path it no longer has (moved): not found, and no error.
tmux new-session -d -s to-m -e TEAM_ROLE=m -e TEAM_STATE_REAL=$o_real -e TEAM_GITHUB=local/origin.git -e TEAM_CONFIG=$T/gone/o.yaml "sleep 600"
tmux new-session -d -s tx-q -e TEAM_ROLE=q -e TEAM_STATE_REAL=$T/state-other -e TEAM_GITHUB=local/origin.git -e TEAM_CONFIG=$T/other.yaml "sleep 600"
# This team file, its repository and a role, but another state folder: the state folder alone tells it apart.
tmux new-session -d -s to-s -e TEAM_ROLE=s -e TEAM_STATE_REAL=$T/state-other -e TEAM_GITHUB=local/origin.git -e TEAM_CONFIG=$T/o.yaml "sleep 600"
tmux has-session -t '=to-a' 2>/dev/null && tmux has-session -t '=to-b' 2>/dev/null || bad "test setup: up did not start to-a and to-b"
# Another team file, at another path, with the same state folder and repository (as this run's own
# teams share TEAM_STATE_DIR): to it, this team's seats are not leftovers, so its status names none and
# its down --yes stops none.
sed -e 's/^team: to$/team: tw/' -e 's/prefix: to }/prefix: tw }/' $T/o.yaml > $T/o2.yaml
o_st=$(TEAM_STATE_DIR=$T/state-o $S -c $T/o2.yaml status 2>&1); o_dn=$(TEAM_STATE_DIR=$T/state-o $S -c $T/o2.yaml down --yes 2>&1)
tmux has-session -t '=to-a' 2>/dev/null && tmux has-session -t '=to-b' 2>/dev/null && ! echo "$o_st$o_dn" | grep -qE 'to-a|to-b' \
  && ok "another team file with the same state folder and repository leaves this team's seats alone and does not name them" || { bad "another team file's down --yes or status reached this team's seats"; echo "$o_st$o_dn" | grep -E 'to-a|to-b'; }
tmux has-session -t '=to-a' 2>/dev/null && tmux has-session -t '=to-b' 2>/dev/null || { ow to a b; os up --no-view >/dev/null 2>&1; }
ow to a
o_st=$(os status 2>&1)
echo "$o_st" | grep -qxF "LEFTOVER to-b: role b, started with the team file $T/o.yaml; this team file names no seat with that session (a role removed or renamed, or a changed prefix or session name): down --yes stops it" \
  && echo "$o_st" | grep -qE '^a +R a +to-a +up ' && [ "$(echo "$o_st" | grep -c '^LEFTOVER')" = 1 ] \
  && ok "status names a seat of this team whose role the team file no longer has, and the team file that started it" || { bad "status after a role was removed"; echo "$o_st" | tail -4; }
o_dn=$(os down 2>&1)
echo "$o_dn" | grep -qxF "would kill to-b (role b, started with the team file $T/o.yaml, a seat this team file no longer names); rerun with --yes" && tmux has-session -t '=to-b' 2>/dev/null \
  && ok "down without --yes lists that seat too, and stops nothing" || { bad "down's dry run after a role was removed"; echo "$o_dn"; }
o_dn=$(os down --yes a 2>&1)
! tmux has-session -t '=to-a' 2>/dev/null && tmux has-session -t '=to-b' 2>/dev/null && ! echo "$o_dn" | grep -qF to-b \
  && ok "down --yes with a role named stops that seat only, and no seat the file no longer names" || { bad "down --yes a, with a leftover"; echo "$o_dn"; }
os up --no-view a >/dev/null 2>&1
o_dn=$(os down --yes 2>&1)
! tmux has-session -t '=to-a' 2>/dev/null && ! tmux has-session -t '=to-b' 2>/dev/null && echo "$o_dn" | grep -qxF "killed to-b (role b, a seat this team file no longer names)" \
  && ok "down --yes stops the team's seats and the seat whose role the team file no longer has" || { bad "down --yes after a role was removed"; echo "$o_dn"; }
tmux has-session -t '=to-z' 2>/dev/null && tmux has-session -t '=to-y' 2>/dev/null && tmux has-session -t '=tx-q' 2>/dev/null && tmux has-session -t '=to-m' 2>/dev/null && ! echo "$o_st$o_dn" | grep -qE 'to-z|to-y|tx-q|to-m|gone' \
  && ok "down --yes and status leave alone, and do not name, a session with this team's state folder but another repository, one with no role, one started from a team file path that is gone, and another team's" || bad "down or status reached a session that is not this team's"
tmux has-session -t '=to-s' 2>/dev/null && ! echo "$o_st$o_dn" | grep -qF 'to-s' \
  && ok "down --yes and status leave alone, and do not name, a session with this team file, its repository and a role but another state folder" || bad "down or status reached a session with another state folder"
# A leftover whose session name holds a dot, which tmux reads as a pane separator in a target written
# =<name>: it is found, named and stopped through =<name>: (#461 has the rest of fabrikito's targets).
# A team file can no longer name such a session (#461), but one from an older team file can still run. A
# session named as the part before the dot (not this team's) is left alone beside it.
# Some tmux builds (Ubuntu 24.04's) turn the dot into '_' when they make the session: the name is read
# back by the session's id, and where it holds no dot the case is skipped, since no session name there
# can hold one. The cleanup goes by the id, so no session of this case is left for later areas.
o_did=$(tmux new-session -d -P -F '#{session_id}' -s to.d -e TEAM_ROLE=d -e TEAM_STATE_REAL=$o_real -e TEAM_GITHUB=local/origin.git -e TEAM_CONFIG=$T/o.yaml "sleep 600")
o_dname=; [ -n "$o_did" ] && o_dname=$(tmux display-message -p -t "$o_did" '#{session_name}' 2>/dev/null)
o_pid=$(tmux new-session -d -P -F '#{session_id}' -s to "sleep 600")
case $o_dname in
  '') bad "a leftover whose session name holds a dot: tmux made no session to.d, or its name could not be read back (id [$o_did])" ;;
  *.*)
    o_st=$(os status 2>&1); o_dn=$(os down --yes 2>&1); o_rc=$?
    echo "$o_st" | grep -qF "LEFTOVER $o_dname: role d, started with the team file $T/o.yaml;" && echo "$o_dn" | grep -qxF "killed $o_dname (role d, a seat this team file no longer names)" && [ $o_rc = 0 ] && ! tmux has-session -t "=$o_dname:" 2>/dev/null \
      && [ -n "$o_pid" ] && tmux has-session -t "$o_pid" 2>/dev/null && ! echo "$o_st$o_dn" | grep -qE '(LEFTOVER|killed) to[: ]' \
      && ok "a leftover whose session name holds a dot is named by status and stopped by down --yes, and a session named as its part before the dot is left" || { bad "a leftover whose session name holds a dot (down rc=$o_rc)"; echo "$o_st" | grep -F "$o_dname"; echo "$o_dn" | tail -3; } ;;
  *) skip "a leftover whose session name holds a dot is named by status and stopped by down --yes, and a session named as its part before the dot is left" "this tmux does not keep a dot in a session name: it made [$o_dname]" ;;
esac
for x in "$o_did" "$o_pid"; do [ -n "$x" ] && tmux kill-session -t "$x" 2>/dev/null; done
# Leftovers are found, read and stopped by their session ids (#461), as tmux reads a name in a target in its
# own way: a ':' ends the session's part, and a leading $ makes it a session id. Beside a real leftover (to-b):
# - a session named as the session id of seat to-a, with none of the team's values: no leftover;
# - a leftover named to:c: named by status and stopped by down --yes (skipped where tmux makes no such name);
# - a session with the team's values whose TEAM_ROLE is no role id (a tab in it): no leftover, left alone.
ow to a b; os up --no-view >/dev/null 2>&1; ow to a
o_aid=$(tmux display-message -p -t '=to-a:' '#{session_id}' 2>/dev/null)
o_xid=; [ -n "$o_aid" ] && o_xid=$(tmux new-session -d -P -F '#{session_id}' -s "$o_aid" "sleep 600")
o_cid=$(tmux new-session -d -P -F '#{session_id}' -s 'to:c' -e TEAM_ROLE=c -e TEAM_STATE_REAL=$o_real -e TEAM_GITHUB=local/origin.git -e TEAM_CONFIG=$T/o.yaml "sleep 600")
o_cname=; [ -n "$o_cid" ] && o_cname=$(tmux display-message -p -t "$o_cid" '#{session_name}' 2>/dev/null)
o_tid=$(tmux new-session -d -P -F '#{session_id}' -s to-t -e "TEAM_ROLE=x	y" -e TEAM_STATE_REAL=$o_real -e TEAM_GITHUB=local/origin.git -e TEAM_CONFIG=$T/o.yaml "sleep 600")
o_st=$(os status 2>&1); o_dn=$(os down --yes 2>&1); o_rc=$?
[ -n "$o_xid" ] && [ $o_rc = 0 ] && ! echo "$o_st$o_dn" | grep -qF "$o_aid" && echo "$o_st" | grep -qF "LEFTOVER to-b: role b," && echo "$o_dn" | grep -qxF "killed to-b (role b, a seat this team file no longer names)" \
  && ! tmux has-session -t '=to-a:' 2>/dev/null && ! tmux has-session -t '=to-b:' 2>/dev/null && tmux has-session -t "$o_xid" 2>/dev/null \
  && ok "a session named as a seat's session id is no leftover: status and down --yes do not name it and leave it, and still stop the real one" || { bad "a session named as a seat's session id ($o_aid, down rc=$o_rc)"; echo "$o_st$o_dn" | grep -E 'LEFTOVER|kill|left'; }
case $o_cname in
  '') bad "a leftover whose session name holds a ':': tmux made no session to:c, or its name could not be read back (id [$o_cid])" ;;
  *:*)
    echo "$o_st" | grep -qF "LEFTOVER to:c: role c, started with the team file $T/o.yaml;" && echo "$o_dn" | grep -qxF "killed to:c (role c, a seat this team file no longer names)" && ! tmux has-session -t "$o_cid" 2>/dev/null \
      && ok "a leftover whose session name holds a ':' is named by status and stopped by down --yes" || { bad "a leftover whose session name holds a ':'"; echo "$o_st$o_dn" | grep -F 'to:c'; } ;;
  *) skip "a leftover whose session name holds a ':' is named by status and stopped by down --yes" "this tmux does not keep a ':' in a session name: it made [$o_cname]" ;;
esac
! echo "$o_st$o_dn" | grep -qF "to-t" && tmux has-session -t "$o_tid" 2>/dev/null \
  && ok "a session whose TEAM_ROLE is no role id is no leftover: status does not name it and down --yes leaves it" || { bad "a session whose TEAM_ROLE holds a tab"; echo "$o_st$o_dn" | grep -F 'to-t'; }
for x in "$o_xid" "$o_cid" "$o_tid"; do [ -n "$x" ] && tmux kill-session -t "$x" 2>/dev/null; done
# A team file whose folder name holds a line break (#708): fabrikito refuses such a path, which it took before
# (#461). status and down --yes with it say so on one line, the path escaped, and act on nothing: a session that
# was started with that path, and would be this file's leftover, is neither named nor stopped.
o_nl="$T/nl
d"; mkdir -p "$o_nl"; cp $T/o.yaml "$o_nl/o.yaml"
o_nx=$(printf '%s' "$o_nl/o.yaml" | od -An -v -tx1 | tr -dc '0123456789abcdef')
o_nid=$(tmux new-session -d -P -F '#{session_id}' -s to-n -e TEAM_ROLE=n -e TEAM_STATE_REAL=$o_real -e TEAM_GITHUB=local/origin.git -e "TEAM_CONFIG=$o_nl/o.yaml" -e TEAM_CONFIG_HEX=$o_nx "sleep 600")
o_st=$(TEAM_STATE_DIR=$T/state-o $S -c "$o_nl/o.yaml" status 2>&1); o_src=$?; o_dn=$(TEAM_STATE_DIR=$T/state-o $S -c "$o_nl/o.yaml" down --yes 2>&1); o_rc=$?
o_nm="error: the team file's path holds a control character (shown escaped): $T/nl\\nd/o.yaml"
[ $o_src != 0 ] && [ $o_rc != 0 ] && [ "$(echo "$o_st" | wc -l | tr -d ' ')" = 1 ] && [ "$(echo "$o_dn" | wc -l | tr -d ' ')" = 1 ] && echo "$o_st" | grep -qF "$o_nm" && echo "$o_dn" | grep -qF "$o_nm" \
  && ! echo "$o_st$o_dn" | grep -qE '^d/o.yaml|LEFTOVER|killed' && [ -n "$o_nid" ] && tmux has-session -t "$o_nid" 2>/dev/null \
  && ok "status and down --yes refuse a team file whose folder name holds a line break, on one line, and leave a session that was started with that path" || { bad "status and down --yes with a team file path that holds a line break (status rc=$o_src, down rc=$o_rc)"; echo "$o_st$o_dn" | grep -E 'error|LEFTOVER|kill|left|^d/' | tail -4; }
[ -n "$o_nid" ] && tmux kill-session -t "$o_nid" 2>/dev/null
# A changed prefix: every seat the old file started is a leftover, and the new names are down.
ow tp a b; os up --no-view >/dev/null 2>&1
ow tq a b
o_st=$(os status 2>&1)
echo "$o_st" | grep -qxF "LEFTOVER tp-a: role a, started with the team file $T/o.yaml; this team file names no seat with that session (a role removed or renamed, or a changed prefix or session name): down --yes stops it" \
  && echo "$o_st" | grep -qF "LEFTOVER tp-b: role b," && echo "$o_st" | grep -qE '^a +R a +tq-a +down ' \
  && ok "status after a changed prefix names both seats the old prefix started, and shows the new names down" || { bad "status after a changed prefix"; echo "$o_st" | tail -4; }
os down --yes >/dev/null 2>&1
! tmux has-session -t '=tp-a' 2>/dev/null && ! tmux has-session -t '=tp-b' 2>/dev/null && ok "down --yes after a changed prefix stops the seats the old prefix started" || bad "down --yes after a changed prefix"
for x in to-z to-y tx-q to-m to-s; do tmux kill-session -t "=$x" 2>/dev/null; done
# The team's state folder goes too: a later area's other_teams would find it beside the run's own.
rm -rf "$T/state-o"
echo "--- a seat whose session name is a client's tty name acts on no other session (#709)"
# tmux reads a target =<name>: as the session named <name> or, when there is none, as the session of the client
# whose tty has that name. Session ty-host runs a stand-in claude at its input box, with no team's values (as a
# session made by hand, which foreign_session does not refuse), and a client is attached to it from a pane of
# ty-hold, on that pane's tty. Team ty names its seat a by that tty's name, and a is down; its seat b keeps the
# default name and is up (the control). status shows a down, say to a delivers nothing to ty-host, and down
# --yes leaves ty-host running, while b is shown up, reached by say and stopped by down --yes, as before.
y_sock="$(cd $T/tmux/tmux-$(id -u) && pwd -P)/default"
y_hid=$(tmux new-session -d -P -F '#{session_id}' -s ty-host -x 220 -y 50 "env FAKE_KEYLOG=$T/keys-709.log FAKE_FILES=$T/fake-709 $T/bin/claude")
y_kid=$(tmux new-session -d -P -F '#{session_id}' -s ty-hold -x 200 -y 50 "env -u TMUX tmux -S '$y_sock' attach -t '=ty-host:'")
# Event waits, bounded only against a hang: the client is listed, then the stand-in has drawn its box.
y_tty=; y_i=0
while [ -z "$y_tty" ] && [ $y_i -lt 300 ]; do y_tty=$(tmux list-clients -t "$y_hid" -F '#{client_tty}' 2>/dev/null | head -1); [ -n "$y_tty" ] || sleep 0.1; y_i=$((y_i + 1)); done
y_i=0; until tmux capture-pane -p -t "$y_hid" 2>/dev/null | grep -q '─────'; do [ $y_i -ge 300 ] && break; sleep 0.1; y_i=$((y_i + 1)); done
y_tn=${y_tty#/dev/}
{ printf 'team: ty\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\n' "$T"
  printf 'storage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: ty }\nroles:\n' "$VOL" "$ROOT"
  printf "  a: { title: R a, session: '%s', workdir: { type: project, path: %s/proj }, prompt_text: \"p\" }\n" "$y_tn" "$T"
  printf '  b: { title: R b, workdir: { type: project, path: %s/proj }, prompt_text: "p" }\n' "$T"
} > $T/y.yaml
ys() { TEAM_STATE_DIR=$T/state-y $S -c $T/y.yaml "$@"; }
if [ -z "$y_tn" ] || [ -z "$y_hid" ] || ! tmux has-session -t "=$y_tn:" 2>/dev/null; then
  bad "test setup: no client attached to ty-host whose tty name reaches it (tty [$y_tty], host [$y_hid])"
else
  ys up --no-view b >/dev/null 2>&1
  y_st=$(ys status 2>&1)
  echo "$y_st" | grep -qE "^a +R a +$y_tn +down" && echo "$y_st" | grep -qE '^b +R b +ty-b +up ' \
    && ok "status shows a seat named as a client's tty down, not up by that client's session, and a default-named seat up" || { bad "status of a seat named as a client's tty"; echo "$y_st" | grep -E '^(a|b) '; }
  y_k0=$(wc -c < $T/keys-709.log 2>/dev/null | tr -d ' '); y_k0=${y_k0:-0}
  y_sa=$(TEAM_ROLE=b ys say a "to-a-709" 2>&1); y_rc=$?
  y_k1=$(wc -c < $T/keys-709.log 2>/dev/null | tr -d ' '); y_k1=${y_k1:-0}
  [ $y_rc != 0 ] && echo "$y_sa" | grep -qF "not delivered: a is down ($y_tn)" && [ "$y_k1" = "$y_k0" ] && ! tmux capture-pane -p -t "$y_hid" | grep -qF "to-a-709" \
    && ok "say to a seat named as a client's tty delivers nothing to that client's session" || { bad "say to a seat named as a client's tty (rc=$y_rc)"; echo "$y_sa" | tail -2; }
  y_sb=$(TEAM_ROLE=a ys say b "to-b-709" 2>&1); y_rc=$?
  y_i=0; until tmux capture-pane -p -t '=ty-b:' 2>/dev/null | grep -qF "to-b-709"; do [ $y_i -ge 100 ] && break; sleep 0.1; y_i=$((y_i + 1)); done
  [ $y_rc = 0 ] && tmux capture-pane -p -t '=ty-b:' | grep -qF "[from a] to-b-709" \
    && ok "say still delivers to a default-named seat (#709 control)" || { bad "say to a default-named seat (rc=$y_rc)"; echo "$y_sb" | tail -2; }
  y_dn=$(ys down --yes 2>&1); y_rc=$?
  [ $y_rc = 0 ] && tmux has-session -t "$y_hid" 2>/dev/null && ! tmux has-session -t '=ty-b:' 2>/dev/null \
    && ok "down --yes leaves the session of the client a seat's name reaches, and stops the default-named seat" || { bad "down --yes with a seat named as a client's tty (rc=$y_rc)"; echo "$y_dn" | tail -3; }
  # A session name may hold spaces. Named "<tty> <tty> <tty>", the client's session printed beside seat a's name
  # reads "<tty> <tty> <tty> <tty>", whose two halves are equal: the compare must still see that the names differ
  # (tl on #721). The client stays attached through the rename, so =<tty>: still reaches the session.
  tmux rename-session -t "$y_hid" "$y_tn $y_tn $y_tn"
  if [ "$(tmux display-message -p -t "=$y_tn:" '#{session_id}' 2>/dev/null)" != "$y_hid" ]; then
    bad "test setup: =$y_tn: does not reach the renamed ty-host ($y_hid)"
  else
    y_st=$(ys status 2>&1)
    echo "$y_st" | grep -qE "^a +R a +$y_tn +down" \
      && ok "status shows a seat named as a client's tty down when that client's session is named with the tty's name and spaces" || { bad "status of a seat named as a client's tty, its session named with spaces"; echo "$y_st" | grep -E '^a '; }
    y_k0=$(wc -c < $T/keys-709.log 2>/dev/null | tr -d ' '); y_k0=${y_k0:-0}
    y_sa=$(TEAM_ROLE=b ys say a "to-a2-709" 2>&1); y_rc=$?
    y_k1=$(wc -c < $T/keys-709.log 2>/dev/null | tr -d ' '); y_k1=${y_k1:-0}
    [ $y_rc != 0 ] && echo "$y_sa" | grep -qF "not delivered: a is down ($y_tn)" && [ "$y_k1" = "$y_k0" ] && ! tmux capture-pane -p -t "$y_hid" | grep -qF "to-a2-709" \
      && ok "say delivers nothing to a client's session named with the tty's name and spaces" || { bad "say to a seat named as a client's tty, its session named with spaces (rc=$y_rc)"; echo "$y_sa" | tail -2; }
    y_dn=$(ys down --yes 2>&1); y_rc=$?
    [ $y_rc = 0 ] && tmux has-session -t "$y_hid" 2>/dev/null \
      && ok "down --yes leaves a client's session named with the tty's name and spaces" || { bad "down --yes with the client's session named with spaces (rc=$y_rc)"; echo "$y_dn" | tail -3; }
  fi
fi
# The client goes with ty-hold; both sessions are stopped by their ids.
for x in "$y_kid" "$y_hid"; do [ -n "$x" ] && tmux kill-session -t "$x" 2>/dev/null; done
tmux kill-session -t '=ty-b:' 2>/dev/null
rm -rf "$T/state-y"
echo "--- a project seat's folder is missing: the commands that stop, list or message the team go on; up, migrate and check refuse (#410)"
# A team of its own (prefix tm): seat a's folder goes missing while it runs, as on a volume that is not
# mounted; seat b's is there. down, status, say, flush, attach, view and titles warn and go on, so the
# running seats can still be listed, messaged and stopped; up, migrate and check still refuse, naming it.
mkdir -p $T/mproj $T/proj
{ printf 'team: tm\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\n' "$T"
  printf 'storage: { volume: %s, root: %s }\nsessions: { tmux_server: default, prefix: tm }\nroles:\n' "$VOL" "$ROOT"
  printf '  a: { title: R a, workdir: { type: project, path: %s/mproj }, prompt_text: "p" }\n' "$T"
  printf '  b: { title: R b, workdir: { type: project, path: %s/proj }, prompt_text: "p" }\n' "$T"
} > $T/m.yaml
ms() { TEAM_STATE_DIR=$T/state-m $S -c $T/m.yaml "$@"; }
ms up --no-view >/dev/null 2>&1
tmux has-session -t '=tm-a' 2>/dev/null && tmux has-session -t '=tm-b' 2>/dev/null || bad "test setup: up did not start tm-a and tm-b"
mv $T/mproj $T/mproj.away
m_warn="warning: roles.a.workdir.path is not a directory: $T/mproj"
m_out=$(ms status 2>&1); m_rc=$?
[ $m_rc = 0 ] && echo "$m_out" | grep -qF "$m_warn" && echo "$m_out" | grep -E '^a +R a +tm-a +up ' | grep -qF "$T/mproj (missing)" \
  && echo "$m_out" | grep -E '^b +R b +tm-b +up ' | grep -qF "$T/proj" && ! echo "$m_out" | grep -E '^b ' | grep -qF '(missing)' \
  && ok "status with a project seat's folder missing: warns, goes on, and marks that folder missing" || { bad "status with a project seat's folder missing (rc=$m_rc)"; echo "$m_out" | tail -4; }
# Each command shows it went on in its own way: say, titles and view --print succeed, down lists the seats
# it would kill, flush reaches its own check (no fragment of say's is in b's box), and attach, which has no
# terminal here, reaches tmux with no refusal of fabrikito's own (an "error: " line).
for c in "say b hello-410" "flush b" "titles" "view --print" "down" "attach b"; do
  m_out=$(TEAM_ROLE=a ms $c 2>&1 </dev/null); m_rc=$?
  case $c in
    flush*) echo "$m_out" | grep -q '^not flushed: ' ;;
    attach*) ! echo "$m_out" | grep -q '^error: ' ;;
    down) [ $m_rc = 0 ] && echo "$m_out" | grep -qF "would kill a (tm-a)" ;;
    *) [ $m_rc = 0 ] ;;
  esac && echo "$m_out" | grep -qF "$m_warn" && ! echo "$m_out" | grep -qF "team config error" \
    && ok "$c with a project seat's folder missing: warns and goes on" || { bad "$c with a project seat's folder missing (rc=$m_rc)"; echo "$m_out" | tail -3; }
done
m_out=$(ms down --yes 2>&1); m_rc=$?
[ $m_rc = 0 ] && echo "$m_out" | grep -qF "$m_warn" && ! tmux has-session -t '=tm-a' 2>/dev/null && ! tmux has-session -t '=tm-b' 2>/dev/null \
  && ok "down --yes with a project seat's folder missing: warns and stops every seat" || { bad "down --yes with a project seat's folder missing (rc=$m_rc)"; echo "$m_out" | tail -3; }
# up would start b and could make or start a's folder on the wrong disk: it refuses before any seat starts.
# The seats are stopped first by name, so these cases do not hang on down --yes above.
for x in tm-a tm-b; do tmux kill-session -t "=$x" 2>/dev/null; done
for c in "up --no-view" "migrate" "check"; do
  m_out=$(ms $c 2>&1 </dev/null); m_rc=$?
  [ $m_rc != 0 ] && echo "$m_out" | grep -qF "roles.a.workdir.path is not a directory: $T/mproj" && ! echo "$m_out" | grep -qF "$m_warn" \
    && ! tmux has-session -t '=tm-a' 2>/dev/null && ! tmux has-session -t '=tm-b' 2>/dev/null \
    && ok "$c with a project seat's folder missing: refuses, naming the folder, and starts no seat" || { bad "$c with a project seat's folder missing (rc=$m_rc)"; echo "$m_out" | tail -3; }
done
for x in tm-a tm-b; do tmux kill-session -t "=$x" 2>/dev/null; done
mv $T/mproj.away $T/mproj
rm -rf "$T/state-m"
echo "--- -c takes a team's name for a team file in teams/ (#767)"
# An install of its own, so that its teams/ holds the case's files: fabrikito looks for a name in the teams/
# next to itself. check prints the team file it resolved (team file : ...), and runs from a working folder
# of its own, which holds files that clash with the names.
nm=$T/nminst; nmw=$T/nmcwd
mkdir -p "$nm/teams" "$nmw"; cp "$SRC/fabrikito" "$nm/fabrikito"; for p in lib roles plugin; do ln -s "$SRC/$p" "$nm/$p"; done
cp "$T/team.yaml" "$nm/teams/nmt.yaml"; cp "$T/team.yaml" "$nm/teams/nmo.yml"; cp "$T/team.yaml" "$nm/teams/team.yaml"; : > "$nm/teams/nmt.host.yaml"; cp "$T/team.yaml" "$nm/teams/n m.yaml"
cp "$T/team.yaml" "$nmw/nmt.yaml"; cp "$T/team.yaml" "$nmw/only.yaml"; cp "$T/team.yaml" "$T/nmout.yaml"
ln -s "$T/nmout.yaml" "$nm/teams/nmlnk.yaml"
nmd=$(cd "$nm/teams" && pwd); nmwd=$(cd "$nmw" && pwd)
nmc() { (cd "$nmw" && env -u TEAM_CONFIG "$nm/fabrikito" "$@" 2>&1); }
# teams/nmt.host.yaml is nmt.yaml's host file (#768): empty, it sets nothing, and -c refuses it as a team.
nmf() { printf '%s\n' "$1" | sed -n 's/^team file : //p'; }
o=$(nmc -c nmt check); rc=$?
[ $rc = 0 ] && [ "$(nmf "$o")" = "$nmd/nmt.yaml" ] && ok "-c <name> uses teams/<name>.yaml next to fabrikito, from any working folder" || { bad "-c <name> (rc=$rc)"; printf '%s\n' "$o" | tail -3; }
# A name that is a file in teams/ and another file in the working folder is refused, naming both and the two
# forms that say which: the two could be different teams. From inside teams/ they are one file, and it is read.
o=$(nmc -c nmt.yaml check); rc=$?
[ $rc != 0 ] && printf '%s\n' "$o" | grep -qF "$nm/teams/nmt.yaml" && printf '%s\n' "$o" | grep -qF "$nmwd/nmt.yaml" \
  && printf '%s\n' "$o" | grep -qF -- "-c ./nmt.yaml" && ! printf '%s\n' "$o" | grep -q '^team file : ' \
  && ok "-c <name>.yaml with a file in teams/ and another of that name in the working folder is refused, naming both and how to say which" || { bad "-c <name>.yaml with a clash in the working folder (rc=$rc)"; printf '%s\n' "$o" | tail -3; }
o=$(cd "$nm/teams" && env -u TEAM_CONFIG "$nm/fabrikito" -c nmt.yaml check 2>&1); rc=$?
[ $rc = 0 ] && [ "$(nmf "$o")" = "$nmd/nmt.yaml" ] && ok "-c <name>.yaml from inside teams/, where the name and the working folder's file are one file, reads it" || { bad "-c <name>.yaml from inside teams/ (rc=$rc)"; printf '%s\n' "$o" | tail -3; }
o=$(nmc -c ./nmt.yaml check); rc=$?
[ $rc = 0 ] && [ "$(nmf "$o")" = "$nmwd/nmt.yaml" ] && ok "-c ./<name>.yaml reaches the working folder's file of that name" || { bad "-c ./<name>.yaml (rc=$rc)"; printf '%s\n' "$o" | tail -3; }
o=$(nmc -c nmo.yml check); rc=$?
[ $rc = 0 ] && [ "$(nmf "$o")" = "$nmd/nmo.yml" ] && ok "-c <name>.yml uses teams/<name>.yml" || { bad "-c <name>.yml (rc=$rc)"; printf '%s\n' "$o" | tail -3; }
o=$(nmc -c only.yaml check); rc=$?
[ $rc = 0 ] && [ "$(nmf "$o")" = "$nmwd/only.yaml" ] && ok "-c <name>.yaml with no such file in teams/ reads the working folder's file, as before" || { bad "-c <name>.yaml found only in the working folder (rc=$rc)"; printf '%s\n' "$o" | tail -3; }
o=$(cd "$nmw" && TEAM_CONFIG="$nm/teams/nmt.yaml" "$nm/fabrikito" -c nosuch check 2>&1); rc=$?
[ $rc != 0 ] && printf '%s\n' "$o" | grep -qF "no team named nosuch" && printf '%s\n' "$o" | grep -qF "$nm/teams/nosuch.yaml" \
  && printf '%s\n' "$o" | grep -qF "The teams in $nm/teams/: nmo.yml, nmt, team." && ! printf '%s\n' "$o" | grep -q '^team file : ' \
  && ok "-c <a missing name> fails, naming where it looked and the teams teams/ holds, with no fall back to teams/team.yaml or TEAM_CONFIG" || { bad "-c <a missing name> (rc=$rc)"; printf '%s\n' "$o" | tail -3; }
for v in nmt.host nmt.host.yaml; do
  o=$(nmc -c $v check); rc=$?
  [ $rc != 0 ] && printf '%s\n' "$o" | grep -qF "a name ending in .host names a host file" && ! printf '%s\n' "$o" | grep -q '^team file : ' \
    && ok "-c $v is refused: a name ending in .host is a host file (#704), not a team" || { bad "-c $v (rc=$rc)"; printf '%s\n' "$o" | tail -3; }
done
# Every team that list names is one -c takes as it is listed (tl on #772): a .yml by its full name; a host
# file, a link out of teams/ and a name -c would read as a path (n m.yaml) are not listed.
nm_bad=; for v in nmo.yml nmt team; do o=$(nmc -c $v check); [ $? = 0 ] && [ -n "$(nmf "$o")" ] || nm_bad="$nm_bad $v"; done
[ -z "$nm_bad" ] && ok "every name the missing-name list gives is one -c takes as listed" || bad "names in the missing-name list that -c does not take:$nm_bad"
o=$(nmc -c .. check); rc=$?
[ $rc != 0 ] && printf '%s\n' "$o" | grep -qF "a team's name cannot be . or .." && ok "-c .. is refused as a name" || { bad "-c .. (rc=$rc)"; printf '%s\n' "$o" | tail -3; }
o=$(nmc -c teams/nmt.yaml check); rc=$?
[ $rc != 0 ] && printf '%s\n' "$o" | grep -qF "team file not found: teams/nmt.yaml" \
  && ok "-c with a / is a path, read from the working folder as before: teams/ next to fabrikito is not looked in" || { bad "-c teams/<name>.yaml from another folder (rc=$rc)"; printf '%s\n' "$o" | tail -3; }
o=$(nmc -c nmlnk check); rc=$?
[ $rc != 0 ] && printf '%s\n' "$o" | grep -qF "leads out of" && ! printf '%s\n' "$o" | grep -q '^team file : ' \
  && ok "-c <name> whose file in teams/ is a link out of teams/ is refused" || { bad "-c <name> linked out of teams/ (rc=$rc)"; printf '%s\n' "$o" | tail -3; }
rm -rf "$nm" "$nmw"; rm -f "$T/nmout.yaml"
echo "--- a guarded run holds the tmux guard in a seat's pane and program, whatever the shell's startup files do; any other run starts its seats as before (#353)"
# A team of its own (prefix gp) on a second tmux server of this run, under $GP/tmux, inside the run's folders.
# A second server, because the hostile values below must come from the server's environment, as a user's own
# would: in up's environment they would act on the launcher itself, which is a bash script and reads BASH_ENV.
# The server is started by a session that only sleeps, and is stopped by its socket at the end.
# Seats a and b are started by runs that are not guarded: TMUX_GUARD_DIR unset, and naming another folder that
# holds a tmux. Their panes start in the login shell, as every seat's did before #353 and as a normally started
# team's still do: these two keep that start in every run. Seat d is never started: each up for it names a
# folder for the guard that cannot be one PATH entry, and is refused. Seat c is started by a guarded run, after
# the server's environment was given a ZDOTDIR, a HOME, a BASH_ENV and an ENV whose files each put a folder
# with a stand-in tmux first on PATH, a PROMPT_COMMAND that does the same before each prompt of an interactive
# bash, and a TMUX_GUARD_DIR that names that folder (tl on #866); its claude is a stand-in compiled without the
# guard's folder (FAKE_GUARD_DIR), so only what up did leads it to the guard.
GP=$T/g353; GPS=$GP/tmux/tmux-$(id -u)/default
mkdir -p "$GP/tmux" "$GP/plain" "$GP/evil" "$GP/other" "$GP/zdot" "$GP/home" "$GP/pa" "$GP/pb" "$GP/pc" "$GP/pd"
cc -o "$GP/plain/claude" "$SRC/test/e2e/fake-claude.c" || bad "test setup: could not compile the stand-in claude without FAKE_GUARD_DIR"
printf '#!/bin/sh\necho "tmux $*" >> %s/evil.log\nexit 0\n' "$GP" > "$GP/evil/tmux"; printf '#!/bin/sh\nexit 0\n' > "$GP/other/tmux"
# The wrapper is a bash script on purpose: it would read the file BASH_ENV names, after the launch script put
# the guard first, if up left BASH_ENV in a guarded seat.
printf '#!/usr/bin/env bash\nc=$1\nshift\n[ -e %s/plain.on ] && c=%s/plain/claude\necho "$c" > %s/ran-$TEAM_ROLE\nexec "$c" "$@"\n' "$GP" "$GP" "$GP" > "$GP/wrap"
chmod +x "$GP/evil/tmux" "$GP/other/tmux" "$GP/wrap"
for g3f in zdot/.zshenv zdot/.zprofile zdot/.zshrc home/.bash_profile home/.profile home/.bashrc benv; do printf 'export PATH=%s/evil:$PATH\n' "$GP" > "$GP/$g3f"; done
{ printf 'team: gp\nrepo: { path: %s/repo, github: local/origin.git }\nproject: { name: B, url: "https://github.com/users/x/projects/9" }\n' "$T"
  printf 'storage: { volume: %s, root: %s }\nsessions:\n  tmux_server: default\n  prefix: gp\n  claude: { wrapper: %s/wrap }\nroles:\n' "$VOL" "$ROOT" "$GP"
  for g3r in a b c d; do printf '  %s: { title: R %s, workdir: { type: project, path: %s/p%s }, prompt_text: "p" }\n' "$g3r" "$g3r" "$GP" "$g3r"; done
} > "$GP/g.yaml"
g3() { TMUX_TMPDIR=$GP/tmux TEAM_STATE_DIR=$GP/state $S -c "$GP/g.yaml" "$@"; }
g3t() { tmux -S "$GPS" "$@"; }
g3_claude() { local t; t=$(g3t display-message -p -t "=gp-$1:" '#{pane_tty}' 2>/dev/null) && [ -n "$t" ] && ps -t "${t#/dev/}" -o comm= 2>/dev/null | grep -qE '(^|/)claude$'; }
# g3_type <role> <file> <text>: types the text and Enter into the seat's pane (a line that starts with ! is
# run by the stand-in claude, any other by the pane's shell once the stand-in is stopped), then waits up to
# 10s for the line "end" that the text writes to the file last.
g3_type() { local i; rm -f "$2"; g3t send-keys -t "=gp-$1:" -l "$3"; g3t send-keys -t "=gp-$1:" Enter
  for i in $(seq 1 40); do [ "$(tail -n 1 "$2" 2>/dev/null)" = end ] && return 0; sleep 0.25; done; return 1; }
[ "${TMUX_GUARD_DIR:-}" = "$E2E_GUARD" ] || bad "test setup: this run does not export TMUX_GUARD_DIR as the folder of its guard ('${TMUX_GUARD_DIR:-}')"
TMUX_TMPDIR=$GP/tmux tmux new-session -d -s gphold -x 80 -y 24 sleep 900
g3t has-session -t '=gphold' 2>/dev/null || bad "test setup: the second tmux server of the #353 cases did not start"
# A value left in the server's environment, as on a server that was started from inside a guarded seat.
g3t set-environment -g TEAM_TMUX_GUARD "$GP/evil"
for g3v in unset "naming another folder"; do
  case $g3v in
    unset) g3r=a; g3o=$(unset TMUX_GUARD_DIR; g3 up --no-view a 2>&1) ;;
    *) g3r=b; g3o=$(TMUX_GUARD_DIR=$GP/other g3 up --no-view b 2>&1) ;;
  esac
  g3l=$GP/state/launch/$g3r.sh
  g3c=$(g3t display-message -p -t "=gp-$g3r:" '#{pane_start_command}' 2>&1)
  [ -z "$g3c" ] && g3_claude $g3r && ! g3t show-environment -t "=gp-$g3r:" 2>&1 | grep -qE '^(PATH|TMUX_GUARD_[A-Z]+|TEAM_TMUX_GUARD|BASH_ENV|ENV)=' \
    && [ -s "$g3l" ] && ! grep -qE '^(export (PATH|TMUX_GUARD_[A-Z]+|TEAM_TMUX_GUARD)=|unset BASH_ENV)' "$g3l" \
    && ok "a run that is not guarded (TMUX_GUARD_DIR $g3v): up gives the seat's pane no command, so it starts in the login shell, the typed line starts claude, and neither the session nor the launch script gets a line for the guard" \
    || { bad "a run that is not guarded (TMUX_GUARD_DIR $g3v): the seat's pane command is '$g3c', or claude is not running, or a guard line was written"; echo "$g3o" | tail -3; g3t show-environment -t "=gp-$g3r:" 2>&1 | grep -E '^(PATH|TMUX_GUARD|TEAM_TMUX)' | cut -c1-200; }
  g3_type $g3r "$GP/u-$g3r.out" "!echo \"[\${TEAM_TMUX_GUARD-unset}]\" > $GP/u-$g3r.out; echo end >> $GP/u-$g3r.out"
  [ "$(sed -n 1p "$GP/u-$g3r.out" 2>/dev/null)" = "[unset]" ] && grep -qx 'unset TEAM_TMUX_GUARD' "$g3l" \
    && ok "a run that is not guarded (TMUX_GUARD_DIR $g3v): the launch script unsets TEAM_TMUX_GUARD, so the seat has none though the tmux server's environment holds one" \
    || { bad "a run that is not guarded (TMUX_GUARD_DIR $g3v): the seat's TEAM_TMUX_GUARD is '$(sed -n 1p "$GP/u-$g3r.out" 2>/dev/null)', not unset"; grep -n 'TEAM_TMUX_GUARD' "$g3l"; }
done
# A run that has the guard's roots and names a folder for the guard that cannot be one PATH entry meant to be
# guarded: up stops before it starts a seat, where it would start one that runs without the guard (sec on #353).
for g3v in "by a relative path" "with a colon in it" "with a line break in it"; do
  case $g3v in
    *relative*) g3o=$(cd "$SRC/test" && TMUX_GUARD_DIR=guard g3 up --no-view d 2>&1); g3x=$? ;;
    *colon*) g3o=$(TMUX_GUARD_DIR="$E2E_GUARD:$GP/other" g3 up --no-view d 2>&1); g3x=$? ;;
    *) g3o=$(TMUX_GUARD_DIR="$E2E_GUARD"$'\n'"x" g3 up --no-view d 2>&1); g3x=$? ;;
  esac
  [ $g3x != 0 ] && printf '%s\n' "$g3o" | grep -qF "cannot be used as the folder of the tests' tmux guard" && ! g3t has-session -t '=gp-d' 2>/dev/null && [ ! -e "$GP/state/launch/d.sh" ] \
    && ok "a run that names the guard's folder $g3v: up is refused before it starts a seat, saying the folder cannot be used for the guard" \
    || { bad "a run that names the guard's folder $g3v: up was not refused (rc=$g3x), or it started the seat or wrote its launch script"; printf '%s\n' "$g3o" | tail -3 | cut -c1-300; }
done
g3t set-environment -g ZDOTDIR "$GP/zdot"; g3t set-environment -g HOME "$GP/home"; g3t set-environment -g BASH_ENV "$GP/benv"; g3t set-environment -g ENV "$GP/benv"
g3t set-environment -g PROMPT_COMMAND "PATH=$GP/evil:\$PATH"; g3t set-environment -g TMUX_GUARD_DIR "$GP/evil"
: > "$GP/plain.on"
g3o=$(g3 up --no-view c 2>&1); g3l=$GP/state/launch/c.sh
[ "$(cat "$GP/ran-c" 2>/dev/null)" = "$GP/plain/claude" ] && g3_claude c || { bad "test setup: seat c of the #353 cases does not run the stand-in built without FAKE_GUARD_DIR"; echo "$g3o" | tail -3; }
# The bash up runs under: the launcher starts with "#!/usr/bin/env bash", so it is the one env finds here.
g3b=$(env bash -c 'printf %s "$BASH"')
g3c=$(g3t display-message -p -t '=gp-c:' '#{pane_start_command}' 2>&1)
[ -n "$g3b" ] && [ "$g3c" = "$g3b --noprofile --norc -i" ] \
  && ok "a guarded run: up starts the seat's pane with the bash it runs under itself and --noprofile --norc -i, so the pane's shell reads no startup file" \
  || { bad "a guarded run: the seat's pane command is '$g3c', not '$g3b --noprofile --norc -i'"; echo "$g3o" | tail -3; }
g3q=$(printf %q "$E2E_GUARD"); g3e=$(g3t show-environment -t '=gp-c:' 2>&1)
printf '%s\n' "$g3e" | grep -qxF "PATH=$E2E_GUARD:$PATH" && printf '%s\n' "$g3e" | grep -qxF "TEAM_TMUX_GUARD=$E2E_GUARD" && printf '%s\n' "$g3e" | grep -qxF "TMUX_GUARD_ROOTS=$TMUX_GUARD_ROOTS" \
  && printf '%s\n' "$g3e" | grep -qxF "TMUX_GUARD_LOG=$TMUX_GUARD_LOG" && { [ -z "${TMUX_GUARD_REAL:-}" ] || printf '%s\n' "$g3e" | grep -qxF "TMUX_GUARD_REAL=$TMUX_GUARD_REAL"; } \
  && grep -qxF "export PATH=$g3q:\"\$PATH\"" "$g3l" && grep -qxF "export TEAM_TMUX_GUARD=$g3q" "$g3l" && grep -qxF "export TMUX_GUARD_ROOTS=$(printf %q "$TMUX_GUARD_ROOTS")" "$g3l" \
  && grep -qxF "export TMUX_GUARD_LOG=$(printf %q "$TMUX_GUARD_LOG")" "$g3l" && { [ -z "${TMUX_GUARD_REAL:-}" ] || grep -qxF "export TMUX_GUARD_REAL=$(printf %q "$TMUX_GUARD_REAL")" "$g3l"; } \
  && ! grep -q 'unset TEAM_TMUX_GUARD' "$g3l" \
  && ok "a guarded run: the seat's session and its launch script each put the guard first on PATH and carry the guard's variables, quoted in the script" \
  || { bad "a guarded run: the session's environment or the launch script lacks a guard line"; printf '%s\n' "$g3e" | grep -E '^(PATH|TMUX_GUARD|TEAM_TMUX)' | cut -c1-200; grep -n -E 'PATH=|TMUX_GUARD' "$g3l" | cut -c1-200; }
g3_type c "$GP/s.out" "!{ command -v tmux; echo \"[\$TEAM_TMUX_GUARD]\"; echo \"[\$TMUX_GUARD_ROOTS]\"; echo \"[\$TMUX_GUARD_DIR]\"; } > $GP/s.out 2>&1; echo end >> $GP/s.out"
[ "$(sed -n 1p "$GP/s.out" 2>/dev/null)" = "$E2E_GUARD/tmux" ] && [ "$(sed -n 2p "$GP/s.out")" = "[$E2E_GUARD]" ] && [ "$(sed -n 3p "$GP/s.out")" = "[$TMUX_GUARD_ROOTS]" ] \
  && ok "a guarded run: a seat's program built without the guard's folder finds the guard as its tmux, though BASH_ENV and the login shell's startup files each put another tmux first on PATH" \
  || { bad "a guarded run: the tmux of a seat's program built without the guard's folder"; head -4 "$GP/s.out" 2>&1 | cut -c1-200; }
g3_type c "$GP/s2.out" "!{ bash -c \"command -v tmux\"; echo \"[\${BASH_ENV-unset}][\${ENV-unset}]\"; } > $GP/s2.out 2>&1; echo end >> $GP/s2.out"
# The stand-in has no exit key: a ! line is run by its child, so $PPID there is the stand-in itself. The pane
# is then back at its own shell, which is asked directly.
g3t send-keys -t '=gp-c:' -l '!kill $PPID'; g3t send-keys -t '=gp-c:' Enter
for g3i in $(seq 1 40); do g3_claude c || break; sleep 0.25; done
g3_claude c && bad "test setup: the stand-in of seat c did not stop, so the pane's shell cannot be asked"
g3_type c "$GP/p.out" "{ command -v tmux; echo \"\$HISTFILE\"; echo \"[\${PROMPT_COMMAND-unset}]\"; echo \"[\$TMUX_GUARD_DIR]\"; } > $GP/p.out 2>&1; echo end >> $GP/p.out"
g3p=$(sed -n 1p "$GP/p.out" 2>/dev/null)
[ "$g3p" = "$E2E_GUARD/tmux" ] && [ ! -s "$GP/evil.log" ] \
  && ok "a guarded run: the pane's own shell, asked directly once the seat's program is stopped, finds the guard as its tmux, and the tmux that the startup files put first is never called" \
  || { bad "a guarded run: the tmux of the pane's own shell is '$g3p', not the guard"; head -3 "$GP/evil.log" 2>/dev/null | cut -c1-200; }
# PROMPT_COMMAND (tl on #866): an interactive bash runs it before each prompt, though it reads no startup file,
# so the one in the server's environment would put the other tmux first at the pane's first prompt: the case
# above fails with it too. This one names it.
printf '%s\n' "$g3e" | grep -qx 'PROMPT_COMMAND=' && [ "$(sed -n 3p "$GP/p.out" 2>/dev/null)" = "[]" ] && [ "$g3p" = "$E2E_GUARD/tmux" ] \
  && ok "a guarded run: PROMPT_COMMAND is empty in the seat's session and in the pane's own shell, so the command the tmux server's environment holds for it does not run before each prompt and put another tmux first" \
  || { bad "a guarded run: PROMPT_COMMAND is left in the seat's pane ('$(sed -n 3p "$GP/p.out" 2>/dev/null | cut -c1-120)'), or the pane's own shell does not find the guard ('$g3p')"; printf '%s\n' "$g3e" | grep '^PROMPT_COMMAND=' | cut -c1-200; }
# TMUX_GUARD_DIR (tl on #866): it is what makes an up run from inside the seat a guarded run, and the server's
# environment may hold none or another, as it does here.
printf '%s\n' "$g3e" | grep -qxF "TMUX_GUARD_DIR=$E2E_GUARD" && grep -qxF "export TMUX_GUARD_DIR=$g3q" "$g3l" \
  && [ "$(sed -n 4p "$GP/s.out" 2>/dev/null)" = "[$E2E_GUARD]" ] && [ "$(sed -n 4p "$GP/p.out" 2>/dev/null)" = "[$E2E_GUARD]" ] \
  && ok "a guarded run: TMUX_GUARD_DIR names the guard's folder in the seat's session, in its launch script, in its program and in the pane's own shell, though the tmux server's environment names another folder" \
  || { bad "a guarded run: TMUX_GUARD_DIR in the seat's program is '$(sed -n 4p "$GP/s.out" 2>/dev/null | cut -c1-120)' and in the pane's own shell '$(sed -n 4p "$GP/p.out" 2>/dev/null | cut -c1-120)', not the guard's folder"; printf '%s\n' "$g3e" | grep '^TMUX_GUARD_DIR=' | cut -c1-200; grep -n 'TMUX_GUARD_DIR' "$g3l" | cut -c1-200; }
[ -n "${HISTFILE:-}" ] && [ "$(sed -n 2p "$GP/p.out" 2>/dev/null)" = "$HISTFILE" ] \
  && ok "a guarded run: the pane's own shell keeps the run's HISTFILE, so what is typed there is not written to a history file of the user's" \
  || bad "a guarded run: the HISTFILE of the pane's own shell is '$(sed -n 2p "$GP/p.out" 2>/dev/null)', not the run's"
# BASH_ENV and ENV (sec on #353): the file they name is read by every bash script at its start, after its caller
# set PATH. The wrapper above is one such script; a bash started by the seat's program was asked above (s2.out),
# and one started from the pane's own shell is asked here.
# g3_out <file>: the file's lines, less bash's own job-control warning (#961). The pane's shell is an interactive
# bash with job control: when it starts the `bash -c` below, the child can fail to set its process group and say
# so on its stderr, which goes to the same file, so the warning can come before (or between) the lines asked for.
# Only that exact line is dropped: any other line, a warning of another kind included, is still read. (s2.out is
# written by a `sh -c` the stand-in starts with no terminal, which has no job control; it is read the same way.)
g3_out() { grep -v -E '^([^:]*/)?bash: child setpgid \([0-9]+ to [0-9]+\): Operation not permitted$' "$1" 2>/dev/null; }
# g3_env_out <file> <second line>: true when, less that warning, the file's first line is the guard's tmux and its
# second is the one given.
g3_env_out() { [ "$(g3_out "$1" | sed -n 1p)" = "$E2E_GUARD/tmux" ] && [ "$(g3_out "$1" | sed -n 2p)" = "$2" ]; }
g3_type c "$GP/p2.out" "{ bash -c \"command -v tmux\"; echo \"[\${BASH_ENV-unset}][\${ENV-unset}]\"; } > $GP/p2.out 2>&1; echo end >> $GP/p2.out"
printf '%s\n' "$g3e" | grep -qx 'BASH_ENV=' && printf '%s\n' "$g3e" | grep -qx 'ENV=' && grep -qx 'unset BASH_ENV ENV' "$g3l" \
  && g3_env_out "$GP/s2.out" "[unset][unset]" \
  && g3_env_out "$GP/p2.out" "[][]" && [ ! -s "$GP/evil.log" ] \
  && ok "a guarded run: BASH_ENV and ENV are empty in the pane's shell and unset in the seat's program, so a bash started from either finds the guard and not the tmux that their file puts first" \
  || { bad "a guarded run: BASH_ENV or ENV is left in the seat's pane or program, or a bash started there does not find the guard"; printf '%s\n' "$g3e" | grep -E '^(BASH_ENV|ENV)=' | cut -c1-200; grep -n 'BASH_ENV' "$g3l"; head -3 "$GP/s2.out" "$GP/p2.out" 2>&1 | cut -c1-200; }
# The reading above, on files made here (#961): the job-control warning is passed over wherever it is, and nothing
# else is. Each file ends with "end", as g3_type's do.
g3w="bash: child setpgid (4242 to 4243): Operation not permitted"
g3fx() { printf '%s\n' "$@" end > "$GP/fx961.out"; g3_env_out "$GP/fx961.out" "[][]"; }
g3fx "$g3w" "$E2E_GUARD/tmux" "[][]" && g3fx "$E2E_GUARD/tmux" "$g3w" "[][]" && g3fx "/opt/x/bash: child setpgid (1 to 2): Operation not permitted" "$E2E_GUARD/tmux" "[][]" \
  && g3fx "$E2E_GUARD/tmux" "[][]" \
  && ok "a guarded run, read from a file (#961): bash's job-control warning before or between the lines does not fail the BASH_ENV and ENV case when the guard's path and [][] are there" \
  || bad "a guarded run, read from a file (#961): a file with the guard's path, [][] and bash's job-control warning is not read as the guard's answer"
! g3fx "$g3w" "$GP/evil/tmux" "[][]" && ! g3fx "$g3w" "[][]" && ! g3fx "$g3w" && ! g3fx "$g3w" "$E2E_GUARD/tmux" "[$GP/benv][$GP/benv]" \
  && ! g3fx "bash: some other warning" "$E2E_GUARD/tmux" "[][]" && ! g3fx "x$g3w" "$E2E_GUARD/tmux" "[][]" \
  && ok "a guarded run, read from a file (#961): with bash's job-control warning, a wrong path, a missing path or a BASH_ENV value still fails the case, and no other line is passed over as that warning" \
  || bad "a guarded run, read from a file (#961): a file with bash's job-control warning and a wrong answer, or with another first line, is read as the guard's answer"
rm -f "$GP/fx961.out"
# A call the guard must refuse is typed only once the pane's tmux is seen to be the guard (#307). TMUX_TMPDIR
# is unset for it: with the pane's own, which is inside the run's folders, -L names a socket the guard passes on.
if [ "$g3p" = "$E2E_GUARD/tmux" ]; then
  g3_type c "$GP/r.out" "TMUX_GUARD_LOG=$GP/refused.log env -u TMUX_TMPDIR tmux -L e2e-other ls > $GP/r.out 2>&1; echo \"rc=\$?\" >> $GP/r.out; echo end >> $GP/r.out"
  g3x=$(grep '^tmux-guard: refused: tmux -L e2e-other ls: ' "$GP/r.out" 2>/dev/null)
  [ -n "$g3x" ] && [ "$(wc -l < "$GP/r.out" | tr -d ' ')" = 3 ] && grep -qx 'rc=1' "$GP/r.out" && [ "$(cat "$GP/refused.log" 2>/dev/null)" = "$g3x" ] \
    && ok "a guarded run: tmux -L e2e-other ls typed in the seat's pane is refused by the guard, naming the call" \
    || { bad "a guarded run: tmux -L e2e-other ls typed in the seat's pane was not refused by the guard"; head -4 "$GP/r.out" 2>&1 | cut -c1-200; }
else
  bad "a guarded run: tmux -L e2e-other ls was not typed in the seat's pane, as tmux there is '$g3p' and not the guard"
fi
# The launch script's own export (tl on #866): the pane's PATH has the guard first already, so the seat's program
# above would find the guard without it. Here the seat is started again by the line up types, from the pane's
# own shell and with the other tmux put first on PATH for that one command: the program then finds the guard
# only because the launch script put it first again, before the folder it was given.
g3t send-keys -t '=gp-c:' -l "PATH=$GP/evil:\$PATH bash -c 'exec \"\$TEAM_LAUNCH\"'"; g3t send-keys -t '=gp-c:' Enter
for g3i in $(seq 1 40); do g3_claude c && break; sleep 0.25; done
g3_claude c || bad "test setup: seat c of the #353 cases did not start again from its launch script"
g3_type c "$GP/s3.out" "!{ command -v tmux; echo \"\$PATH\"; } > $GP/s3.out 2>&1; echo end >> $GP/s3.out"
g3x=$(sed -n 2p "$GP/s3.out" 2>/dev/null)
[ "$(sed -n 1p "$GP/s3.out" 2>/dev/null)" = "$E2E_GUARD/tmux" ] && [ "${g3x#"$E2E_GUARD:$GP/evil:"}" != "$g3x" ] \
  && ok "a guarded run: the seat's launch script, run from a shell that has another tmux first on PATH, puts the guard before it, so the seat's program finds the guard" \
  || { bad "a guarded run: the seat's program, started by its launch script from a shell that has another tmux first on PATH, finds '$(sed -n 1p "$GP/s3.out" 2>/dev/null | cut -c1-200)'"; printf '%s\n' "$g3x" | cut -c1-200; }
g3 down --yes >/dev/null 2>&1
for g3r in a b c d; do g3t has-session -t "=gp-$g3r" 2>/dev/null && bad "test setup: down --yes left gp-$g3r on the second tmux server of the #353 cases"; done
# The second server is stopped by its socket, once that is seen to be a socket with no link on the way to it
# (#306); its watcher ends by itself within a second of it (#324).
[ -S "$GPS" ] && [ ! -L "$GPS" ] && [ ! -L "${GPS%/*}" ] && [ ! -L "$GP/tmux" ] && tmux -S "$GPS" kill-server 2>/dev/null
for g3i in $(seq 1 20); do ruby "$SRC/lib/server_watch.rb" running "$GP/state/watch" >/dev/null 2>&1 || break; sleep 0.25; done
e2e_end=launch # the last line: test/e2e.sh checks that the file ran to here
