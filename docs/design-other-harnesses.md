# Design: seats on other agent harnesses

Status: **proposed** ([#575](../../../issues/575)). Nothing here is built, and no harness named here
was installed or run for this page. The work breakdown is
[#588](../../../issues/588), track A ([#577](../../../issues/577) to [#582](../../../issues/582)):
section 10 says how each of those issues should change. None starts before the owner has decided the
questions in section 11.

The goal: a team whose seats do not all run Claude Code. A seat names its **harness**, the program
that runs the agent in its pane, and a team can hold seats on one other harness or mix them with
Claude Code seats. A team that names no harness works exactly as it does today.

A different question, a Claude Code seat that uses another provider's model, is
[#576](../../../issues/576) and has its own page.

## The decisions in short

| Question | Proposal |
|---|---|
| How a seat names its harness | `harness:` on a role, with `sessions.harness` as the team's default. The value is `claude` when neither is set. Each harness has its own block under `sessions:`, as `sessions.claude` is today. |
| A team that names no harness | Unchanged: the same `check` output, settings, launch scripts and prompts, byte for byte. |
| Where the differences live | One small set of operations for each harness (section 4): find it, write its files, start it, find it in a pane, read its screen, hand it a text, say what it is doing. Everything else in the launcher stays as it is. |
| The first harness | **Codex CLI** is recommended: it has an OS sandbox, command rules where the most restrictive wins, hooks that can refuse a tool call and hold the end of a turn, and one folder for all its state. OpenCode is second and GitHub Copilot CLI third. The owner decides (section 11). |
| Harnesses that should not be seats | Aider and Amp have no rules a team could set, and Goose has no rules for single commands and no sandbox. Gemini CLI could be one, but its vendor has narrowed it to enterprise use. Grok Build, which absorbed Cursor's CLI in November 2026, is too new to build on. |
| The rules | Kept by three means, none of them the same as Claude Code's: the harness's OS sandbox for writes, the harness's own rule files for what it can express, and one hook of fabrikito's that matches the team's command rules before a tool runs. `check` names, for each seat, every guard that is not kept. |
| Messages | A seat on another harness has no `SendMessage`. Every message to it and from it goes through `say`, which already logs them. On those routes no message text is in any command line. Claude Code seats keep `SendMessage` among themselves. |
| How `say` reaches the seat | Through the harness's own channel for messages where it has one that works unattended, else by typing into its pane after reading its screen, as today. Which one is decided by a measurement with real sessions, before any code. |
| Busy or idle | A state file that the seat's hooks write, the same mechanism [#315](../../../issues/315) plans for Claude Code. |
| The roles such a seat may hold | Engineers and QA first. The engineering manager, the security seats, any role that holds the triage folder and any role that may merge stay on Claude Code, and `check` refuses anything else. |
| The first step | A measurement issue with real sessions of the first harness, which the owner allows, since it needs an install and a sign-in. Its results fill the unknowns on this page. [#577](../../../issues/577), the setting itself, can ship alone before it. |

## The issue's requirements, and where each is met

| [#575](../../../issues/575) asks for | Where | What is not met |
|---|---|---|
| The candidate harnesses, and for each what fabrikito needs from a seat and whether it provides it, with sources | Sections 1 and 2. | Nothing was run. A cell marked `?` was not found in an official source. |
| How a team file names a seat's harness, and what `check`, `up`, `say`, `status` and `down` do for each | Sections 3 and 4. What is Claude Code specific today, with where it lives, is section 1. | The screen of each harness is not known yet, so `say` by typing is specified as a rule, not as a grammar. |
| How each hard rule and guard is kept, weakened or lost for each harness, and what the team must accept | Section 6. | For the first harness in full. For the others by mechanism, since most of them are not proposed as seats. |
| Mixed teams: messages, the review and merge skills, the roles | Section 7. | None. |
| The work as small issues, in order, and the first that could ship alone | Section 10, as changes to [#577](../../../issues/577) to [#582](../../../issues/582). | None. |
| The decisions left for the owner, and what was not verified | Sections 11 and 12. | None. |
| No person, local path, drive or private project | The whole page. | None. |

## What was checked, and how

Each claim on this page is marked with how it is known:

- **[read]**: from reading fabrikito's code and docs at `11f07c3`.
- **[docs]**: from the harness's own documentation or its official repository, read on 2026-12-12.
  Section 2 gives the pages and the version or date each one states.
- **[source]**: from the harness's source code in its official repository, where its docs do not say.
- **[issue]**: from a report in the harness's own issue tracker. It shows that someone met the
  behaviour, not that the vendor confirms it.
- **[not checked]**: not found in an official source, or not read. Section 12 collects these.

Nothing on this page was run. No harness was installed, no account or key was made, and no pane of
another harness was looked at. The pages were read through a tool that extracts their text, so this
page quotes none of them, and a setting's name should be checked against its page again when it is
used. Every statement about how a harness draws its screen, takes a paste or answers at a dialog is
from its docs at best, and section 10 puts a measurement with real sessions before any code that
depends on one, as [#326](../../../issues/326) did for Claude Code.

## 1. What assumes Claude Code today

A seat is a tmux session that runs a launch script, and the script runs `claude`. The parts that
assume Claude Code, each with where it lives [read]:

| What | Where | What it assumes |
|---|---|---|
| The executable | `fabrikito`: `resolve_claude`, `ensure_claude_copy`, `seat_exe` | A file named `claude` on `PATH` whose `--version` starts with the version. The team runs its own copy of it, because Claude Code's updater replaces the shared file under a running seat. `status` shows that copy, or `REPLACED`. |
| The host check | `lib/host.sh`: `host_min`, `host_block` | `claude` is one of the host's tools that `check` lists, with a minimum version, 2.1.316: the version `say`'s input box was measured on. |
| The memory allowance | `lib/team_config.rb`: `CLAUDE_ALLOWANCE`, used by `seat_memory`, `limits_report` and `limit_warnings` | A seat's automatic memory limit is its job plus 1 GiB for `claude` itself, and `check` prints that number and warns by it. Limits are reported, not enforced yet. |
| The launch line | `fabrikito`: `cmd_up` | `claude <args> --settings <file> -n <session> --append-system-prompt <role prompt> <kickoff>`: a settings file, a session name, the prompt added to the system prompt, and the first message as an argument. |
| The launch environment | `fabrikito`: `cmd_up` | `CLAUDE_CONFIG_DIR`, `DISABLE_AUTOUPDATER`, `CLAUDE_CODE_DISABLE_AUTO_MEMORY`, `CLAUDE_CODE_TMPDIR`, and the `wrapper` that runs `claude` on macOS. |
| Arguments from the team file | `lib/team_config.rb`: `claude_args`, `mode_label` | `--model`, `--effort`, `--permission-mode`, `--plugin-dir`. |
| The team file | `sessions.claude`, and each role's `model`, `effort`, `permission_mode`, `permissions`, `skills` | Claude Code's models, effort levels, permission modes and rule syntax. |
| The settings file | `lib/team_config.rb`: `settings`, `merged_permissions`, `permission_entries`, `protected_paths`, `claude_config_paths`, `memory_rules` and the other `*_rules` | Claude Code's settings JSON: `permissions` with `deny`, `ask` and `allow` in its rule syntax (`Bash(...)`, `Edit(...)`, `Read(...)`), `disableBypassPermissionsMode`, `env`, `autoMemoryEnabled`, `hooks`, `disableAllHooks`. A file given with `--settings` outranks the settings files in the seat's folder. |
| What `check` says about the rules | `lib/team_config.rb`: `rule_covers?`, `rule_matches?`, `permissions_report`, `message_class`, `held_message_warnings` | How Claude Code matches a rule, and which permission modes hold a message between two sessions. |
| The hooks | `lib/session_start.sh`, `lib/log_message.sh`, `lib/stop_gate.sh`, `lib/turn_state.sh`, `lib/access_check.sh`, written into the settings by `session_start_hook`, `log_message_hook`, `stop_gate_hook`, `turn_state_hook`, `access_hook` | Claude Code's `SessionStart`, `UserPromptSubmit`, `PostToolUse` and `PostToolUseFailure` (matcher `SendMessage`, and both with none), `Stop` and `StopFailure` events, their JSON on standard input, and a `Stop` hook that can send the seat back to work. |
| Finding the agent in a pane | `fabrikito`: `has_claude` | A process whose name ends in `claude` on the pane's terminal. |
| Reading the pane | `fabrikito`: `box_state`, `box_refusal`, `box_full_rows`, `status_box_notices`, and the `ATTENTION` line of `up` | The input box exactly as Claude Code 2.1.316 draws it. Any other screen is refused: a dialog, a menu, a shell. |
| Typing into the pane | `fabrikito`: `send_one`, `cmd_flush` | A bracketed paste lands in the input box, Claude Code may show it as `[Pasted text #n]`, and one Enter submits it. |
| Seat to seat messages | `roles/common.md`, `docs/messaging.md` | Claude Code's `SendMessage` and `ListAgents`, with the session name from `-n` as the address. |
| The skills | `plugin/` (13 skills and one agent), `lib/team_config.rb`: `skills_section`, `validate_skills` | Claude Code's plugin format, loaded with `--plugin-dir`, used as `/fabrikito:<skill>`. |
| The prompts | `roles/*.md` | They name Claude Code's tools (`SendMessage`, `ListAgents`, the Skill, Write and Edit tools, subagents), its permission modes and `/clear` and `/compact`. |
| A new worktree's setup | `fabrikito`: the `repo.bootstrap` run | It drops Claude Code's messaging variables and `CLAUDECODE` from the environment. |
| The tests | `test/e2e/fake-claude.c` | A stand-in that draws Claude Code's input box and takes its flags. |

What does not assume Claude Code [read]: the tmux session for each seat and its `TEAM_*` variables,
the worktrees, `down` (it ends the tmux session), `attach`, `view` and `titles`, `run-exclusive`, the
message log's format, the progress notes as files, the gate command itself, and everything a seat does
with `git` and `gh`.

So a seat needs these things from its harness, which is the issue's list:

1. **A session that stays.** An interactive program that runs in a tmux pane until it is stopped.
2. **A role prompt at start**, from a file the seat cannot change.
3. **A first message** (the kickoff), and later ones handed to it by `say`.
4. **A screen `say` can read**, or a channel for messages of the harness's own. `say` must tell an
   empty input from a dialog, a menu or a shell, since a paste or an Enter at a dialog answers it.
5. **Busy or idle**, for `status` ([#315](../../../issues/315), not built for Claude Code yet either).
6. **Rules on what the seat may run or edit**, from a file the seat's own folder cannot override.
7. **Hooks or an equivalent**: text shown at each start, and a check that can send the seat back to
   work when it stops with a failing gate.
8. **Skills or an equivalent**: the procedures in `plugin/skills/`.
9. **A working directory** of its own. Every harness works in the folder it is started in, so the
   seat's worktree needs nothing from the harness.
10. **A mode with no terminal**, for the design of teams on several hosts and for tests.

The [design for teams on several hosts](design-distributed-teams.md) (section 12) names four of
these as all its relay needs from a harness: start it, put a text in front of it, say what state it is
in, and report its usage. This page agrees with it and adds the rules, the hooks and the skills, which
a team on one host needs too.

## 2. The harnesses considered

Eight terminal agents were read about. Four are named in the issue. The other four are the ones a
reader would ask about next.

### Sources

| Harness | What was read, on 2026-12-12 | Version or date it states |
|---|---|---|
| Codex CLI (OpenAI) | Its docs at [learn.chatgpt.com/codex](https://learn.chatgpt.com/codex/), where `developers.openai.com/codex` now leads. Pages: `agent-approvals-security`, `sandboxing`, `permissions`, `agent-configuration/rules`, `agent-configuration/agents-md`, `hooks`, `config-file/config-basic`, `config-file/config-reference`, `enterprise/managed-configuration`, `developer-commands`, `app-server`, `non-interactive-mode`, `build-skills`, `auth` and `auth/ci-cd-auth`. Its repository, [openai/codex](https://github.com/openai/codex): README, releases, and issues 28167, 61479 and 44490. | 0.177.3, released 2026-12-11. The pages carry no date. Apache-2.0. |
| Gemini CLI (Google) | Its docs at [geminicli.com/docs](https://geminicli.com/docs). Pages: `reference/configuration`, `reference/policy-engine`, `cli/sandbox`, `cli/system-prompt`, `cli/gemini-md`, `cli/trusted-folders`, `hooks`, `hooks/reference`, `cli/skills`, `cli/headless`, `cli/acp-mode`, `cli/settings`, `cli/model-routing`. Its repository, [google-gemini/gemini-cli](https://github.com/google-gemini/gemini-cli): README, and `KeypressContext.tsx` in its source. | 0.73.0, released 2026-12-08. Pages dated between March and December 2026. Apache-2.0. |
| OpenCode | Its V2 docs at [opencode.ai/docs](https://opencode.ai/docs). Pages: `permissions`, `policies`, `config`, `agents`, `instructions`, `skills`, `cli`, `cli/tui`, `cli/providers`, `build/api`, `build/plugins/server`. Its repository, [anomalyco/opencode](https://github.com/anomalyco/opencode), which `sst/opencode` leads to: releases, the command list and the server start in its source, and issues 42915 and 60584. | 2.5.1, published 2026-12-09. The pages carry no date. MIT. |
| Aider | Its docs at [aider.chat/docs](https://aider.chat/docs/). Pages: `config/options`, `config/aider_conf`, `usage/conventions`, `usage/notifications`, `usage/lint-test`, `scripting`, `git`, `faq`. Its repository, [Aider-AI/aider](https://github.com/Aider-AI/aider): releases and source. | 0.86.0, the latest release, of 2025-08-09. Later tags exist, the last from 2026-02-12. Apache-2.0. |
| GitHub Copilot CLI | [docs.github.com/en/copilot](https://docs.github.com/en/copilot): the CLI command reference, the config folder reference, the hooks configuration, the ACP server page, and the pages on allowing tools and on local sandbox settings. Its repository, [github/copilot-cli](https://github.com/github/copilot-cli). | 1.0.125, of December 2026. Its own licence, not open source. |
| Grok Build (xAI), which took in Cursor's CLI | Its docs at [docs.grok.com/build](https://docs.grok.com/build/overview): the CLI reference, and the pages on permissions, hooks, the sandbox, project rules, settings and enterprise use. Its repository, [xai-org/grok-build](https://github.com/xai-org/grok-build). `cursor.com/cli` now leads there. | 2.0.13, of 2026-12-05. Apache-2.0. |
| Goose | Its docs at [goose-docs.ai](https://goose-docs.ai/docs/guides/goose-cli-commands): the CLI commands, the environment variables, permissions, hooks, skills, and its release note of 2026-02-23. Its repository, [aaif-goose/goose](https://github.com/aaif-goose/goose). | 1.63.0, of December 2026. Apache-2.0. |
| Amp | Its docs at [ampcode.com/docs](https://ampcode.com/docs/cli): the CLI, tools, settings, plugins and guidance-file pages, and its security page of 2026-10-22. | No numbered releases. Licence [not checked]. |

After the first reading, fifteen of the statements this page leans on most were read a second time
on their pages, one by one: ten on Codex CLI, three on OpenCode and two on Gemini CLI. Thirteen held
as first read. Two were corrected here: that Codex CLI's Linux sandbox also uses seccomp was not
found on its page, and OpenCode's `policies` are narrower than first read (see the table).

Three things about the field, all [docs]:

- **Names move.** The OpenCode of this page is the project at `anomalyco/opencode`. Another project
  of that name was archived in 2025 and goes on under another name. Cursor's CLI was merged into
  Grok Build on 2026-11-30. Goose moved from its first owner to a foundation. Amp left its first
  owner. A harness chosen today can change hands or names within a release of fabrikito.
- **Gemini CLI is narrowed.** Its docs say that, for users on the free tier and on consumer plans,
  another product replaced it on 2026-06-18, and its README says it is kept for enterprise use on the
  vendor's cloud. It still gets weekly releases.
- **Aider's releases have slowed**: one tagged version since August 2025.

### What each provides

Every cell is [docs] from the pages above unless it carries another mark. `?` means not found in an
official source [not checked].

| Need | Codex CLI | Gemini CLI | OpenCode | Copilot CLI |
|---|---|---|---|---|
| A session that stays in a pane | Yes, a terminal UI. Support for tmux is not stated. | Yes. Not when a variable starting with `CI_` is set. tmux not stated. | Yes: a full-screen UI, or a smaller one (`mini`). tmux not stated. | Yes. |
| A role prompt from outside the worktree | `AGENTS.md` in its home folder (`CODEX_HOME`), or the `developer_instructions` setting, which `-c` sets for one session. No flag for the system prompt. | `GEMINI_SYSTEM_MD=<path>` replaces the whole system prompt. A `GEMINI.md` in its home folder (`GEMINI_CLI_HOME`) is added to it. | An agent file whose body is the system prompt, in its config folder, chosen with `default_agent`. Config for one process: only with `--standalone`, by variables seen in its source [source]. | `COPILOT_CUSTOM_INSTRUCTIONS_DIRS`, or a file in its home folder (`COPILOT_HOME`). A flag for the system prompt: `?` |
| A first message at start | Yes: `codex "<text>"` stays interactive. | Yes: `-i <text>`. | Yes: `-p <text>`. | Yes: `-i <text>`. |
| Later messages, typed | Bracketed paste, then Enter. While a turn runs, Enter adds the text to that turn and Tab queues it. An Enter right after a tmux paste was reported lost [issue]. | Enter. An Enter within about 30 ms of typed text becomes a new line [source]. | Enter. While it works, Enter steers the running session. A paste in the first seconds after start was reported lost in V1 [issue]. | `?` |
| Later messages, by a channel of its own | `codex queue --thread <name>`, and an app-server (JSON-RPC) that a terminal UI can attach to with `--remote`. Whether either reaches a session someone is attached to: `?` | ACP only, which has no terminal UI. | An HTTP API on its server, marked experimental: post a prompt to a session. The terminal UI attaches to the same server. | ACP (a preview) and an SDK. No terminal UI then. |
| Busy or idle from outside | Hooks at the start and end of a turn and when it asks for permission. A `notify` program at the end of a turn. The app-server reports idle, active and waiting for approval. | Hooks before and after the agent's turn and on a notice. A window title that shows ready, working or action required. | The API lists active sessions and streams events (idle, permission asked). | Hooks at the end of the agent's turn and on a notice. |
| Rules on commands | Rule files (experimental): a command prefix is allowed, prompted or forbidden. Across files the most restrictive decision wins. | A policy engine: rules by tool, command prefix or regex decide allow, deny or ask. | A `permissions` list: allow, ask or deny by action and a pattern with wildcards. The last match wins, and the default allows everything. | `--allow-tool` and `--deny-tool` with `shell(...)`, `write(...)`, `url(...)`. Deny wins. |
| Rules on files | The sandbox's writable folders. Per path read, write and deny in permission profiles (beta). | No rule by path. File tools stay in the project folder. | `edit` and `read` rules by pattern. | `write(...)` rules. The working folder and the temp folder by default. |
| What a file in the worktree can override | A trusted project's `.codex/config.toml` outranks the user's config. Command-line flags outrank both, and an administrator's `requirements.toml` outranks all: a value that conflicts with it falls back to one it allows. An untrusted project's folder is skipped. In the sandbox `.git` is read-only, and so are `.codex` and `.agents` where they exist. | A project's `settings.json` outranks the user's, unless the folder is untrusted or a system file pins the value. User policies outrank project policies, which the docs say do not work yet. | A project's config outranks the global one, so it can loosen `permissions`. A system or managed config outranks the project's. A variable seen in its source switches project config off [source]. Its `policies` layer cannot be undone by a repository, but whether it can carry rules on tools: `?` | A repository's hooks, servers and plugins load only in a trusted folder. Sandbox settings are not read from the repository. Whether a repository file can allow tools: `?` |
| An OS sandbox | Yes: Seatbelt on macOS, bubblewrap on Linux. The network is off in it by default. | Optional and off by default: Seatbelt (its default profile keeps writes in the project and allows the network), or a container. | None found. Its docs say a shell command runs with the user's full rights. | `--sandbox`: bubblewrap on Linux. On macOS: `?` |
| Hooks | At session start. Before a tool, which it can refuse. At the end of a turn, which it can hold. Its docs call tool hooks a guardrail, not a boundary. | At session start. Before a tool, which it can refuse. After the agent's turn, where it can force another. | Plugins in TypeScript. One can change a permission decision to deny. Holding the end of a turn: `?` | Before a tool, which it can refuse (a hook that times out lets the call through). At the end of the turn. |
| Skills | `SKILL.md` folders in `.agents/skills` of the project, in `~/.agents/skills` and in a system folder. A folder for one session: `?` | `SKILL.md` folders in `.gemini/skills` and `.agents/skills`, project and home. Using one asks for confirmation. | `SKILL.md` folders in `.opencode/skills`, `.claude/skills`, `.agents/skills`, and paths named in its config. | `.github/skills`, `.agents/skills`, `.claude/skills`, its home folder, and `--plugin-dir`. |
| A working directory | The folder it is started in, or `--cd`. | The folder it is started in. | The folder it is started in, or one given as an argument. | The folder it is started in. More with `--add-dir`. |
| No terminal | `codex exec` with events as JSON lines. The app-server. SDKs. | `-p` with JSON output. ACP. | `opencode run` with JSON lines. The server's API. ACP. | `-p` with JSON lines. ACP. An SDK. |
| What it keeps, and sends out | Everything under `CODEX_HOME`. Analytics can be switched off. A memory feature exists and is off by default. | Everything under its home folder. Usage statistics go to the vendor unless switched off. | A database and a log under the user's data folder. One background server for the user unless `--standalone`. What session sharing uploads by default: `?` | Everything under `COPILOT_HOME`. Client telemetry can be switched off for a run. Server-side telemetry stays. |

| Need | Grok Build | Goose | Aider | Amp |
|---|---|---|---|---|
| A session that stays in a pane | Yes. | Yes (`goose session`). | A chat prompt. It works on one message, then waits: there is no loop over tools. | Yes. |
| A role prompt from outside the worktree | `--rules <text>` adds to the system prompt. It also takes Claude Code's `--append-system-prompt`. | A file whose text is added to every turn, named by a variable. Its system prompt file is one for the user. | `--read <file>`, a read-only file of conventions. No setting for the system prompt. | `AGENTS.md` in its config folder. A flag: `?` |
| A first message at start | `?` | `?` | Only by a route its docs do not describe [source]. `--message` answers and exits. | `?` |
| Later messages | Typed: `?`. ACP, with no terminal UI. | Typed: `?`. ACP, and a server. | Typed paste, then Enter. No other channel. | Typed: `?`. An SDK. |
| Busy or idle from outside | Hooks at the end of a turn and on a notice. | A hook at the end of a turn. A bell. | A command that runs when it waits, for input or for a yes or no, with no difference between them [source]. | A plugin event at the end of a turn. |
| Rules on commands and files | Rules that allow, ask or deny. Deny wins over ask, and ask over allow. | A mode (no approval by default), and allow, ask or never for each tool. No rule for a single command found. | None. No rule on commands or paths, and no permission file. | None built in. Its docs say it does not ask before running tools, and that a plugin is the way to control them. |
| What a file in the worktree can override | A project file can add rules, also ones that allow. It cannot set the mode. An administrator's file pins values. | A project's plugins load with no trust step described. | Its config file in the git root outranks the one in the home folder. | Workspace settings outrank the user's, except a few keys. A project's plugin wins over a user's of the same name. |
| An OS sandbox | Yes, as a profile, off by default: Seatbelt and Landlock. | None: its docs say the one it had was removed in February 2026. | None. | None found. |
| Hooks | Before a tool, which it can refuse (it lets the call through if the hook fails, unless set otherwise). At the end of a turn. It also reads Claude Code's hook settings. | Before a tool, which it can refuse. At the end of a turn. | None that can refuse. A lint and a test command after an edit, whose failures go back to the model, three times at most [source]. | Plugins in TypeScript: one can reject a tool call. |
| Skills | Its own folders and `~/.agents/skills`. Its docs say Claude Code's plugins work in it. | `.agents/skills`, `.claude/skills`, home. | None, and no MCP. | `.agents/skills`, `.claude/skills`, its config folder. |
| A working directory | `?` | `?` | The folder it is started in. It ties itself to the git repository around it. | `?` |
| No terminal | `-p` with JSON. ACP. | `goose run` with JSON. ACP. A server. | `--message`, text only. | `amp -x` with JSON lines. An SDK. |
| What it keeps, and sends out | Everything under `GROK_HOME`. Sessions can sync to the vendor. Telemetry settings: `?` | Under the user's config, data and state folders, movable together. Telemetry off by default. | Chat and input history files in the git root, which can be moved but not switched off. It commits every edit by itself, and uncommitted changes before that. | Its docs say conversations are stored on the vendor's servers, with no local-only option. |

### Which could be a seat

| Harness | As a seat | Why |
|---|---|---|
| **Codex CLI** | **Recommended first.** | The only one with an OS sandbox on by design, on both platforms. Rule files where a stricter rule always wins. Hooks that refuse a tool call and hold the end of a turn. One folder for its state, which each seat can have for itself. A first message at start. Two channels of its own for messages. Open source, weekly releases. Its open points are in sections 5 and 12. |
| **OpenCode** | Possible. Second. | Its rules are the closest to Claude Code's (patterns with wildcards, allow, ask, deny). Its server's API hands a message to a session and says which sessions are active, with no typing. It runs any provider's models, local ones included. Against it: no sandbox, a default that allows everything, rules that a file in the worktree can loosen unless they sit where it cannot reach (section 6), one shared server for the user unless told otherwise, and a V2 that is months old and broke V1's plugins. |
| **Copilot CLI** | Possible. Third. | Deny rules that win, trusted folders, hooks that refuse a tool call, a sandbox, a home folder for each seat. Against it: not open source, needs a paid subscription, and its sandbox on macOS is not described. |
| **Grok Build** | Later. | The closest to Claude Code's own conventions: its flags, its hook file, its plugins. But version 2.0 is days old and its vendor merged two products into it this month. |
| **Gemini CLI** | Later, if at all. | Technically able: a policy engine with a user tier above the project's, hooks that refuse and hold, a title that shows its state. But a project's settings file outranks the user's, and its vendor has narrowed it to enterprise use. |
| **Goose** | No, for now. | No rule for a single command, no sandbox, and a default mode that asks nothing. Only its hooks could carry rules. |
| **Aider** | No. | No rules of any kind, no hooks that refuse, no skills, no loop over tools, and it commits by itself. It is a pair-programming tool for a person, not an agent that works a task unattended. |
| **Amp** | No. | No approvals or rules built in, and conversations kept on the vendor's servers. |

## 3. The harness in the team file

```yaml
sessions:
  prefix: example
  harness: claude          # optional: the default for every seat. claude when absent.
  claude:                  # as today, read for the seats on Claude Code
    permission_mode: auto
  codex:                   # read only when a seat's harness is codex
    # args: []             # extra arguments, as sessions.claude.args
    # model: <name>
    # network: github      # what the sandbox lets out: none, github or all (section 6)

roles:
  fs2:
    harness: codex         # this seat only
    title: Engineer
    workdir: { type: worktree }
    prompt: roles/fs.md
```

- **The names.** A release knows a fixed list of harness names. `check` refuses any other value,
  naming the role and the list, and starts nothing. The first release knows `claude` only
  ([#577](../../../issues/577)), and each harness is added by its own issues.
- **A team file without `harness`** gives the same `check` output, settings, launch scripts and
  prompts as today, byte for byte. That is the test of [#577](../../../issues/577).
- **Keys that are Claude Code's.** On a seat of another harness, `check` refuses `permission_mode`,
  `effort` and `auto_memory`, each with the name of the key that harness has for it, if it has one.
  `model` is passed to the harness as written. A key that silently does nothing is worse than a
  refusal.
- **`permissions:`**, the team's and the role's, stay written in Claude Code's rule syntax, which is
  the one the docs teach. For a seat on another harness each rule is translated or refused
  (section 6): `check` names every rule it cannot give that seat.
- **`gate_on_stop`** needs a harness that can hold the end of a turn. `check` refuses it elsewhere.
- **`may_merge`, `triage` and the role that reads the message log** cannot be on another harness
  (section 7).
- **`wrapper`.** Each harness block takes one. On macOS a program started from tmux lacks the
  privacy grants its terminal has, whatever the program is, so the wrapper that runs `claude` today
  [read] is needed by any harness. Whether a harness's own sandbox still works under it is
  [not checked].
- **What `check` prints.** Today it prints one line for the team, with the path and version of
  `claude` and the team's copy [read]. That stays as it is for a team file without the key. When
  the team file sets `harness` anywhere, `check` adds a line for each seat with its harness, the
  version found and the path, and for a seat on another harness a line `guards:` that names each
  guard of section 6 that seat does not have.

## 4. What each command does

The launcher keeps its shape. What differs for a harness is one small set of operations, the same
set for each:

| Operation | For Claude Code today [read] | For another harness |
|---|---|---|
| Find it | `resolve_claude`: the file, its version, the team's copy. `host_min` and `host_block`: its minimum version, among the host's tools. | The file and its version, and the oldest version this release was measured with, which takes `claude`'s place in the host lines of `check` for that seat. A copy for the team only if replacing the file under a running seat breaks it, as it does for Claude Code on macOS [not checked]. |
| Size it | `CLAUDE_ALLOWANCE`: 1 GiB for `claude` beside the seat's job. | An allowance for that harness's own processes, from the measurement. |
| Write its files | `settings`, the prompt and the kickoff, under the team's state folder, read-only. | A home folder for the seat, `<state>/harness/<role>/`, with the harness's config, its rule files, its hooks and the role prompt. The harness is pointed at it with its own variable (`CODEX_HOME`, `GEMINI_CLI_HOME`, `COPILOT_HOME`, `GROK_HOME`) [docs]. |
| Start it | The launch line of section 1. | A launch line of its own: the home folder, and the rules that must outrank the worktree as flags. The role prompt is a file in the seat's home. The kickoff is the seat's first message, handed over by the route of section 5 once the seat is at its input: the requirement there, no message text in any command line, holds for it too. Startup dialogs are answered by settings written beforehand, never by typing. |
| Find it in a pane | `has_claude`: a process named `claude`. | A pattern for that harness's process. One that runs under an interpreter is found by its command line, not by its process name. |
| Read its screen | `box_state`. | A grammar for that harness's screen, measured on a named version, that tells an empty input from everything else and refuses everything else. Not needed if the harness's own channel carries the messages. |
| Hand it a text | `send_one`: paste, then Enter. | The harness's own channel, or paste and Enter (section 5). |
| Say what it is doing | Nothing yet ([#315](../../../issues/315)). | A state file its hooks write (section 5). |
| Name its guards | `permissions_report`. | The table of section 6 for that harness, as data `check` prints and enforces. |
| Clean the environment for a setup run | The `repo.bootstrap` run drops Claude Code's messaging variables and `CLAUDECODE`. | The same step drops that harness's own variables: its home folder and its session ids. |

The code for Claude Code is today's code moved behind these operations and not changed. The parts for
the pane and the launch line go in one file for each harness, `lib/harness_<name>.sh`, beside the
other files of `lib/` and not in a folder of their own: the gate's `bash -n` and `ruby -c` commands
name `lib/*.sh` and `lib/*.rb` [read] and would not reach a subfolder. The files a harness needs
written get a small class beside `settings` in `lib/team_config.rb`.

The home folder for each seat is the main new thing. It puts the harness's config outside the
worktree, gives no two seats a shared history or memory, sits under the team's state folder where
Claude Code seats already may not edit [read], and is one folder to delete. Its cost is the sign-in
(section 8).

| Command | Today, with Claude Code [read] | With another harness |
|---|---|---|
| `check` | Reads the team file, finds `claude`, prints each seat's rules and what fabrikito adds, and warns about seats whose modes would hold each other's messages. | The same, and for each seat: finds its harness and refuses one that is missing or older than the measured version; prints the `harness` and `guards` lines; refuses a rule it cannot translate, a role that harness may not hold, and a key that is Claude Code's. Where the harness has a command that reports its sign-in state, `check` runs it and never reads the credential [not checked]. |
| `up` | Writes the settings, prompt, kickoff and launch script, starts the tmux session, runs the script, and reports seats that are not at their input. | The same steps, with the seat's home folder in place of the settings file. It starts the harness so that nothing of it outlives the seat: no shared background server (Codex's `--no-daemon`, OpenCode's `--standalone`) [docs]. |
| `say` | Refuses a seat that is down, another team's session, a pane with no `claude` and any screen but the empty input. Then pastes, presses Enter, and writes the log line. | The same refusals through the harness's process pattern, then the harness's route for a text. The log line is the same. |
| `flush` | Submits a fragment `say` left in the input box. | Only for a harness that is typed into. |
| `status` | `up` or `down` for each seat, and the executable it runs. | The same, the harness's name, and the turn state with its age. |
| `down` | Ends the tmux session. | The same. A seat started as above leaves no server behind. |
| `attach`, `view`, `titles`, `run-exclusive`, `migrate` | Work on tmux sessions and the state folder. | Unchanged. `migrate` moves the seats' home folders with the rest of the state. |

## 5. Messages

### Into a seat

There are two ways to put a text in front of a seat on another harness.

**The harness's own channel.** Codex CLI can queue a message for a named session from the command
line, and its app-server takes a turn for a session over a socket while a terminal UI is attached to
it. OpenCode's server takes a prompt for a session over HTTP while its terminal UI shows that
session [docs]. Nothing is typed, so no screen has to be read and a message cannot land in a dialog
by the way it is delivered. It is adopted for a harness only if a measurement shows all of this:

- the seat still has a terminal UI in its pane, so the owner can attach and watch as today;
- a message is taken while the seat is idle and while it works, with a behaviour that can be
  described in one sentence each;
- a message sent while the seat waits at a dialog or an approval prompt does not answer it;
- nothing listens beyond the host, and what listens needs a secret or is a socket only the user can
  reach;
- the text of a message is never an argument of a process. It goes in on standard input, in a
  file, or over the channel's own socket. A channel that only takes the text as an argument is not
  used.

For Codex CLI the docs do not say when a queued message is delivered or whether it reaches a session
someone has open [not checked].

**Typing**, as today. The rule that makes it safe carries over unchanged: `say` types only when the
screen ends with that harness's empty input, read by a grammar that was measured on a named version,
and refuses every other screen: a dialog, an approval prompt, a menu, a shell, and a screen it does
not know, which is what a newer version that draws differently is. What is known about typing into
each harness makes this the second choice:

- Codex CLI: an Enter sent right after a tmux paste was reported lost, in a report closed this month
  with no fixed version named [issue]. A tab character in a paste was reported to trigger its
  queueing key [issue]. While a turn runs, Enter adds the text to that turn instead of starting a
  new one [docs].
- Gemini CLI: an Enter within about 30 ms of typed text becomes a new line [source].
- OpenCode: a paste in the first seconds after start was reported lost in V1 [issue], and while it
  works Enter steers the running session [docs].

One route is chosen for a harness, never both. On either, a message begins with its label,
`[from <role>]`, so that its first characters are never ones the harness reads as a command of its
own or as a shell escape. The measurement checks that a later line of a message that starts with
such a character stays text.

Seats on another harness run with an approval policy that never asks, so that a command the rules or
the sandbox refuse fails and the seat reads the failure. There is then no approval prompt in normal
work. Other dialogs remain: an expired sign-in, a usage limit, an offer of another model, an update.
Whichever route is used must refuse them, and the measurement lists them.

### Busy or idle

The seat's hooks write one small file under the team's state folder: `working` when a prompt is
submitted, `idle` when the turn ends, `waiting` when the harness asks for something, each with the
time. `status` shows the word and its age. This is the mechanism [#315](../../../issues/315) plans
for Claude Code, and the file's form should be decided once, there. The hooks that feed it [docs]:

| Harness | A turn starts | A turn ends | It asks for something |
|---|---|---|---|
| Claude Code | `UserPromptSubmit` | `Stop` | `Notification` |
| Codex CLI | `UserPromptSubmit` | `Stop` | `PermissionRequest` |
| Gemini CLI | `BeforeAgent` | `AfterAgent` | `Notification` |
| Copilot CLI | `?` | `agentStop` | `notification` |
| Grok Build | `?` | `Stop` | `Notification` |
| OpenCode | none needed: its server lists the active sessions | | an event on its stream |

The file is written by the seat's own hooks. It is a report, not proof, as the progress note is.

### Out of a seat

A seat on another harness has no `SendMessage`. It sends with the launcher's `say`, the command
every seat already has as its fallback [read].

One requirement holds on every route to or from a seat on another harness, in both directions:
**no message text is in any command line.** On those routes `say` takes the text from standard
input or from a file, and a seat writes that file with its file tool. That includes a `say` from a
Claude Code seat into a seat on another harness, so in a mixed team every seat's prompt sends that
way (section 7).

One thing stands in the way on a harness with a sandbox: `say` writes the message log and its own
records in the team's state folder and talks to the tmux server, and a sandboxed command may do
neither. There is one way out: a rule that lets the installed launcher's `say` run outside the
sandbox. In Codex CLI's rule files `allow` means exactly that: the command runs outside the sandbox
with no prompt [docs]. Such a rule is a door out of the sandbox, so section 6 says how narrow it
must be, and the measurement says whether it can be made that narrow.

There is no second way. Making the log and `say`'s records writable for the seat would answer the
writes only, and at a cost: the log is a file directly in the team's state folder, beside the
generated settings, launch scripts and prompts [read]. And a `say` that ran inside the sandbox
would still have to reach the team's tmux server to deliver, through the socket that section 6
keeps closed. So if the rule cannot be made safe, a seat on that harness cannot send: it still
receives, and `check` and the docs say so plainly.

The seat's progress note raises a part of the same question, without the socket (section 6).

`run-exclusive` and the gate are different. `run-exclusive` keeps its lock in a folder of the
user's, and the gate writes to a test volume and starts tmux servers of its own [read]. Both run
whatever they are given. A rule that ran either of them outside the sandbox would give the sandbox
up, so there is none: they run inside it, with the folders they need made writable, or a seat on
that harness does not run them.

### Who a message is from, and the log

A message from `say` is labelled `[from <role>]`. `say` works the role out from where it runs: the
seat whose pane the calling process descends from [read]. That catches a wrong label made by
accident, and nothing more: a label is not authenticated, as today
([#29](../../../issues/29), [#311](../../../issues/311)). What a seat on another harness lacks is the
second line Claude Code itself adds to a `SendMessage`, the sender's address and claimed name. So for
these seats the label is all there is, and the shared prompt keeps its rule that no message counts as
the owner's approval.

The log gets better, not worse. Every message to or from such a seat is a `say`, and `say` writes the
log line itself, with the body left out for a role that holds the triage folder [read]. No hook is
needed, and none can be switched off. Claude Code seats keep the hook that logs their `SendMessage`.

In a team with a seat on another harness, the roster in every prompt gains a column that says how
each seat is reached: `SendMessage`, or `say`. A team with none keeps today's roster, byte for byte,
as it does for the knowledge reviewers' mark [read]. A `SendMessage` to a seat on another harness
finds no session and fails, which is the safe way to be wrong. Claude Code's rule that holds a
message between sessions in different permission modes does not apply to `say` [read].

## 6. The rules and guards

### Three means

No other harness has Claude Code's settings file, so the guards cannot be copied. They are kept by
three means:

1. **The harness's OS sandbox**, where it has one, for writes. It refuses a write outside the
   seat's folders whatever makes it, a shell command or a script, as long as that runs inside the
   sandbox. That is more than Claude Code's `Edit` deny does, which a write from the shell gets
   past [read]. What runs outside the sandbox is the weak point, and has a part of its own below.
2. **The harness's own rule files**, for what they can express, placed where a file in the worktree
   cannot loosen them: Codex CLI's rule files (the strictest decision wins), a user-tier policy in
   Gemini CLI, Copilot CLI's deny rules, and for OpenCode a system or managed config [docs].
3. **One hook of fabrikito's that runs before a tool.** Every harness proposed here has a hook
   before a tool call that can refuse it: a program for Codex CLI and Copilot CLI, a plugin for
   OpenCode [docs]. The hook gets the command, matches it
   against the seat's generated rules with the launcher's own matcher (`rule_matches?` [read]), and
   refuses a match. So a rule in the team file means the same on every harness, and `check` can
   show what it will match, as it does today. A rule that says `ask` becomes a refusal that tells
   the seat to ask the engineering manager: an ask is a prompt that waits for a person, and an
   unattended seat at a prompt is stopped.

The hook has limits, and they are the ones the rules have today plus two. It matches text, so a
command written another way gets past it, as now [read]. Codex CLI's docs call tool hooks a
guardrail and not a boundary, and say they do not cover tools the vendor hosts. In Copilot CLI and
Grok Build a hook that fails or times out lets the call through unless set otherwise [docs].

### The first harness: Codex CLI

Each guard fabrikito gets from Claude Code today [read: `docs/safety.md`, `settings` in
`lib/team_config.rb`, the launch line], and what becomes of it. Everything in the third column is
[docs] and nothing was run: where the verdict depends on a measurement it says so.

| Guard today | With Codex CLI | Verdict |
|---|---|---|
| `Edit` deny on what would change a seat's next start or its rules: the generated settings, launch scripts and prompts, the team file, the launcher, the plugin, the wrapper, the harness's own config | In its `workspace-write` sandbox a command can write the worktree, the temp folders and the folders it is given, and nothing else. In the worktree `.git` is read-only too, and `.codex` and `.agents` where they exist. | **Kept, and stronger**, on the conditions under the table ("What the sandbox verdicts depend on"), and while the seat stays in that mode (see the mode row). |
| `ask` on a push to the base branch | The before-tool hook refuses it and tells the seat to ask. Its rule files match a command prefix, which cannot say "a push that names the base". | **Kept as a refusal.** The real control stays a ruleset on the branch [read]. |
| `Bash` deny on `tmux kill-server`, `kill-session`, `pkill tmux` | The hook's matcher, with the same patterns. Whether the sandbox also stops a call on the tmux socket is [not checked]. | **Kept**, by text match as today. |
| `Edit` allow on the seat's own note; `Edit` deny on every other seat's | Every seat's note is a file in one folder of the team's state [read], and what the sandbox can make writable is described as folders. Whether one file can be made writable is [not checked]. If not, there are two ways: a folder for each seat's note, which is a change of layout that the rules on the notes folder have to follow, or a command of the launcher's that writes the note and runs outside the sandbox, as `say` may (section 5). | **By measurement.** The whole notes folder must not be made writable: a note is put into its seat's context at each start, so a seat that can write another's has a lasting channel into it [read]. |
| `Read` deny on the message log and on `say`'s records | The sandbox modes do not limit reading. A deny on a path exists only in permission profiles, which are a beta and replace the sandbox mode setting. | **Lost, unless the measurement shows profiles hold.** |
| The rules on the triage folder | Writes: refused, as above. Reads: as the row above. | Writes kept, reads as above. No triage holder is on this harness (section 7). |
| Denies on other teams' state folders | Writes: refused. Reads: as above. | Writes kept, reads as above. |
| The merge patterns in the team's rules | The hook's matcher. | **Kept**, by text match as today. No role that may merge is on this harness. |
| No switch into a mode without checks from inside the session (`disableBypassPermissionsMode`) | A person at the pane can change the mode in its terminal UI. Whether text handed to the seat can is [not checked]. The one place for limits a user cannot override is an administrator's `requirements.toml`, in a system folder. Which settings it can pin is [not checked]. | **Weakened**, unless that file can pin the mode and the owner installs it. |
| Auto memory off, and its folder denied | Its memory feature is off by default, is set off in the generated config, and lives in the seat's home, which the sandbox does not let the seat write. | **Kept.** |
| The updater off, and the team's own copy of the executable | The update check at start is switched off, and the shared background server, which updates itself, is not used. Whether a copy is needed is [not checked]. | **Kept**, as far as the docs go. |
| The hook that shows the progress note at each start | It has a hook at session start. Whether what the hook prints reaches the model is [not checked]. If not, the note goes into the kickoff and is not shown again after a compaction. | **Kept or weakened**, by measurement. |
| The hook that logs seat to seat messages, with triage bodies left out | Not needed: every message is a `say`, which logs. | **Kept.** |
| The hook that runs the gate when a seat stops | Its hook at the end of a turn can make the seat continue. fabrikito's own limit on repeats stays. But the gate runs the worktree's scripts, so it has to run under the seat's sandbox (under the table). | **Kept** if the gate can run under the sandbox, by measurement. Else `check` refuses `gate_on_stop` for the seat, and it is **lost**. |
| A settings file in the worktree cannot switch the hooks off (`disableAllHooks: false`) | The hooks are in the seat's home. Whether a trusted project's `.codex/config.toml` can switch them off is [not checked]. | **By measurement.** |
| The generated settings outrank the files in the worktree (`--settings`) | Flags outrank a trusted project's config, and the user's config does not. So what matters is passed as flags, or lives where only the stricter wins, and the project is left untrusted if a seat can still work then [not checked]. | **Weakened** in form. Kept in effect if the measurement confirms it. |
| The role prompt from a read-only file outside the worktree | `AGENTS.md` in the seat's home, or `developer_instructions` as a flag. | **Kept.** The worktree's own `AGENTS.md` is read too: it is project work, as the root `CLAUDE.md` is today [read]. |
| `say` refuses a pane at a dialog or a shell | The same rule (section 5). | **Kept as a rule**, by a measured grammar or the harness's own channel. |
| The team's own `permissions` | `Bash` rules: the hook's matcher. `Edit` and `Read` rules by path: writable folders and profile denies where they can say it. | `check` refuses each rule it cannot translate. |

### What the sandbox verdicts depend on

A verdict above that rests on the sandbox ("kept, and stronger", "writes kept") holds only while
nothing the seat can write, or ask for, runs outside the sandbox. There are four ways out. Each has
a way that is taken here, and each is tried in the measurement. Where the way cannot be taken, the
verdict falls back to what Claude Code gives today: a text match by the hook, and no more.

1. **The gate on stop.** The hook that runs the gate is the harness's. Its docs do not say whether
   a hook's command runs inside the sandbox [not checked]. fabrikito's hook changes to the seat's
   worktree and runs the team's gate there, and the gate runs the worktree's scripts, which the
   seat writes [read: `lib/stop_gate.sh`]. If the hook runs outside the sandbox, a write that the
   sandbox refused during a turn succeeds as part of the gate at the end of it. **The way taken:**
   for a sandboxed seat the hook starts the gate under the harness's own sandbox, with the seat's
   writable folders. Codex CLI has a command for that, `codex sandbox`, which runs a given command
   in its sandbox [docs]. If that cannot be done, `gate_on_stop` is refused for the seat. The seat
   still runs the gate itself, inside its sandbox, as every author does.
2. **A rule that runs a command outside the sandbox.** Only two such rules may exist: one for the
   installed launcher's `say`, and one for its command that writes the seat's note, if the note
   needs one. Each names the launcher by its absolute path and the subcommand, never by a bare
   name: a team that works on fabrikito itself has a `fabrikito` in its worktree, which the seat
   can edit. A command run this way gets its environment from the seat, so it must take no team
   file, state folder or role from a variable the seat sets. There is no such rule for
   `run-exclusive` or the gate (section 5), nor for `git`.
3. **The team's tmux server.** A command that reaches the server's socket can have the server run
   any command, outside the sandbox. Codex CLI's docs say that no Unix socket can be reached from
   its sandbox until a rule allows one, and name a setting that allows them all [docs]. So this
   door is closed unless something opens it, and nothing of fabrikito's does: the seat's `say` is
   the one command that talks to the server, and it runs outside the sandbox. It is still
   measured, because the default server's socket is under `/tmp`, which the sandbox lists as
   writable [docs]. A seat that runs the e2e needs tmux servers of its own under its test folders:
   whether it can have those without the team's socket is for the measurement too.
4. **A writable folder that something outside the sandbox loads or runs.** No folder is made
   writable for a seat if a program outside its sandbox later reads it as code or as config: the
   launcher, the team's state, a container engine's socket, and the main checkout's `.git`, whose
   hooks and config run in every worktree and in the main checkout. Commits are the hard case. In
   the sandbox `.git` is read-only, and for a worktree so is the folder its `.git` file points to.
   The docs do not say how a commit is then made [not checked]. If it needs that folder writable,
   or a rule that runs `git` outside the sandbox, the first row of the table reads **weakened** to
   today's level for everything `git` runs: git takes hooks and config from places the seat can
   write, as it can for a Claude Code seat today.

One more thing is assumed and not stated in its docs: that the harness's own tool for editing
files is held by the OS sandbox too, and not only by a check of the harness's [not checked].

A sandbox also brings work that is no guard. The network is off in it by default, and a seat needs
`git push` and `gh`. So the team file says what it lets out (`network:` in section 3): nothing, the
project's forge only (its filter by host is experimental [docs]), or everything. A linked worktree's
`.git` is a file that points into the main checkout, and its docs say the folder such a file points
to is read-only as well. A seat commits into that folder. Whether a commit then works is
[not checked], and it is the first thing the measurement tries.

### The other harnesses, by mechanism

For the harnesses that are not proposed first, by the mechanism each guard needs. All [docs]. `?` is
[not checked].

| What a guard needs | OpenCode | Copilot CLI | Gemini CLI | Grok Build | Goose | Aider | Amp |
|---|---|---|---|---|---|---|---|
| A write outside the worktree is refused | For its file tools, by a deny on `edit`. A shell write is not checked: the same as Claude Code today. | By `write(...)` denies, and its sandbox on Linux. On macOS `?` | Only with its sandbox on. | Only with a sandbox profile on. | Lost. | Lost. | Lost. |
| A read is refused by path | For its file tools, by a deny on `read`. | `?` | Lost. | `?` | Lost. | Lost. | Lost. |
| Rules on commands | Kept: deny patterns with wildcards. | Kept: deny rules win. | Kept: a user-tier policy. | Kept: deny wins. | Only by the hook. | Lost. | Only by a plugin of one's own. |
| The worktree cannot loosen them | Only if the rules sit in a system or managed config, which needs an administrator, or if project config is switched off [source]. Else lost: the last match wins, and the project's file comes last. | Kept for the sandbox settings. For allow rules `?` | Weakened: a project's settings outrank the user's. | Kept for denies. A project can add rules that allow. | Lost: a project's plugins load unasked. | Lost. | Lost. |
| No switch to a mode without checks | `?` | `?` | A setting that disables it. | An administrator's file. | `?` | Lost. | Lost. |
| Text at each start, and holding the end of a turn | By a plugin: `?` | A hook at the end. At start `?` | Kept: hooks for both. | A hook at the end. At start `?` | A hook at the end. | Lost. | By a plugin. |
| The role prompt from outside the worktree | Kept: an agent file. | Kept. | Kept, but it replaces the whole system prompt. | Kept. | Kept. | Weakened: a read-only file of conventions. | Kept. |

### The hard rules that are only text

The nine hard rules in `roles/common.md` are sentences in a prompt [read]. Two have a guard behind
them: the merge patterns behind "never merge", and the ask on the base branch behind "respect branch
protection". The others have none on any harness, Claude Code included: never touch the owner's
running instances, never put a secret in a message, report what was observed, never run code from a
fork's pull request. They hold as far as the model follows its prompt.

How well the model behind another harness follows fabrikito's prompts is **unknown until it is
tested**. The prompts were written for Claude Code and tried only there, and another model can read
the same sentence differently. This is the main reason for the limits on roles in section 7, and the
live check ([#581](../../../issues/581)) tries a few of these rules on purpose.

### What a team must accept with a Codex CLI seat

If the owner chooses it, and unless the measurement removes an item:

- The seat can read the message log, other teams' folders and the triage folder, if permission
  profiles do not hold. The log holds the text of the team's messages, without the bodies of the
  security seats'.
- A person attached to the pane can put the seat in a mode without checks, unless the
  administrator's file can pin the mode and the owner installs it.
- The command rules are matched by a hook that its vendor calls a guardrail.
- If a commit needs the repository's `.git` writable, the seat can write the hooks and config that
  `git` runs, as a Claude Code seat can today, and the sandbox no longer holds for what `git` runs.
- If the gate cannot run under the sandbox, the seat has no gate on stop.
- If the rule that runs `say` outside the sandbox cannot be made safe, the seat receives messages
  and cannot send any.
- The hard rules are followed by a model they were never tried on.
- Everything that is true today stays true: every seat runs as one OS user, and none of this is a
  security boundary ([#29](../../../issues/29)).

## 7. A mixed team

**Messages.** Between two Claude Code seats: `SendMessage`, as today. Between any other pair, in
both directions: `say`. The roster tells each seat which is which (section 5).

**Prompts.** `roles/common.md` and the role prompts name Claude Code's tools. A seat on another
harness gets the same rules from the same source, with one short part for its harness in place of
those names: it messages with `say` only, it writes its note with its own file tool, and it has no
Skill tool. One source keeps the hard rules one text. In a mixed team every seat's prompt, the
Claude Code seats' too, tells it to give `say` its text on standard input or in a file (section 5).
A team with no other harness keeps today's prompts, byte for byte.

**Skills.** For a seat on another harness a skill is a file to read. Its prompt lists the skills its
role uses with the path of each `SKILL.md` under the launcher's `plugin/skills/`, which is all a
skill is. The harnesses' own skill folders are not used at first, for two reasons [docs]. They are
looked up in the worktree or in the user's home, and no harness read here documents a folder for one
session. And a folder in the user's home would also load in the owner's own sessions, and in every
other harness that reads `~/.agents/skills`, which several of them do.

Two things do not carry over. A skill that only the owner may start, such as `merge-train`, relies
on Claude Code's switch that keeps the model from starting it [read], and no such switch was found
elsewhere [not checked]. And the plugin's read-only second reader is a Claude Code agent. A reviewer
on another harness asks a Claude Code seat for that second reading, or does without.

**Review and merge.** A verdict is a comment on the pull request from the team's one GitHub
account, labelled with the role id, and `git` and `gh` are the same in every seat [read]. Nothing in
that depends on the harness. `merge-train` stops on a reviewer's comment that is not in the verdict
form [read], so a verdict that another model writes badly stops a merge instead of passing one. A
reviewer on another model family is one reason to want a mixed team: a second reading that does not
share the first one's blind spots.

**The roles.**

| Role | On another harness | Why |
|---|---|---|
| Engineer | Yes, first. | It works in its own worktree behind review, QA and the gate. |
| QA, writer | Yes. | As the engineer. QA's runs need tmux servers and a test volume from inside the sandbox, which the measurement tries. |
| Tech lead, as a second reviewer | After the live check. | No file guard depends on it. Its work is the verdict form and rule 9, both text. |
| Engineering manager | No. | It reads the whole message log, is the owner's one contact, runs `merge-train` and may merge [read]. |
| Security, and any role with `triage: true` | No. | They hold findings that are not fixed yet, and the triage folder's rules are among the guards that are lost. |
| Any role with `may_merge: true` | No. | The merge rules are text matches, and the role acts for the owner. |

`check` refuses a pairing this table does not allow. The first release has no key that overrides it.

**What each seat must not edit.** In a mixed team the `Edit` denies of the Claude Code seats gain
the config and instruction folders of every harness the team uses: those in the user's home, such as
the harness's own folder and `~/.agents`, since the per-seat home folders are already under the
team's state. Without that, a Claude Code seat could change another seat's rules for its next start.
The reverse holds by the sandbox: a Codex CLI seat cannot write `~/.claude` or the state folder at
all. For a harness with no sandbox the same denies have to be written in its own rules.

## 8. Credentials, and what a harness keeps and sends

**The owner's steps.** Installing a harness, signing in to it and placing a key are the owner's, as
activating any billable credential is. No credential goes in the team file, a message, a log or the
repository. fabrikito never reads one.

| | Codex CLI | OpenCode | Copilot CLI |
|---|---|---|---|
| Where the sign-in lives [docs] | A file in its home folder, or the system keyring, by a setting. An API key can be given instead. | In its server's database. Keys in the environment are read by the server process. | In its home folder. A token can be given in a variable. |
| With a home folder for each seat | Each home needs a sign-in, or the keyring, or a key. Its docs warn against one sign-in file shared by jobs that run at once. Which of these works for several seats on one host is [not checked]. | Each seat runs its own server, so each needs the sign-in or the key. | Each home needs a sign-in. |
| Can another seat read it | Yes: every seat is one OS user ([#29](../../../issues/29)). A read deny on the file holds only where section 6 says read denies hold. The file's mode is [not checked]. | Yes. | Yes. |

What sec asked about for each harness, for the three that could be seats first [docs]:

| | Codex CLI | OpenCode | Copilot CLI |
|---|---|---|---|
| A memory that loads into every session | Exists, off by default, in the seat's home. | None found. | `?` |
| A mode without checks | Flags and a mode in the UI. Pinned, if at all, only by the administrator's file. | Flags and a setting. | Flags. |
| An OS sandbox, and `git` and `gh` in it | Yes. The network is off until the team file opens it. | None. | On Linux. On macOS `?` |
| What it sends to its vendor | Analytics and feedback, each with a switch. Telemetry export is off by default. | Session sharing has a setting whose default is `?`. | Client telemetry has a switch for a run. Server-side telemetry stays. |
| History written in the worktree | None: all under its home. | None: under the user's data folder. | None: under its home. |
| Updates | A check at start, with a switch. Its background server updates itself, and is not used. | A setting: off, notify or automatic. | `?` |

Aider is the counter-example: it writes its chat history into the git root and commits by itself
[docs], so a private note in a conversation could reach a commit by accident.

A seat's home folder holds its sign-in and the full record of its sessions. So the Claude Code
seats get a `Read` deny on the other seats' home folders, as they have on the message log, and a
copy of the team's state folder, by `migrate` or by a backup, carries the sign-ins with it.

One thing no setting changes: the vendor behind a harness reads every prompt, every file the seat
opens and every command's output, as Anthropic does for a Claude Code seat today. And it does not
only read. What its model answers runs as commands in the seat, with the owner's rights on the
project's forge, as Anthropic's does today. Adding a harness adds a company that reads the project
and acts in it. Its terms are the owner's to read before a seat starts.

## 9. How it is tested

- **The setting** ([#577](../../../issues/577)): the whole e2e passes unchanged, and one case
  compares every generated file of a team with no `harness` key with the files main generates, byte
  for byte.
- **A stand-in for each harness**, as `test/e2e/fake-claude.c` is for Claude Code: it takes the
  launch line, draws the screens the measurement recorded, and runs the hooks it is given. It proves
  the launcher's side: what `up` writes, what `say` refuses, what the hook's matcher refuses.
- **Each guard that is marked kept** gets a case that tries the forbidden action through the
  stand-in and shows that nothing changed. What a stand-in cannot prove is listed in the pull
  request for the live check: the real sandbox, the real screen of a newer version, and a real model
  following the prompt.
- **A measurement with real sessions** comes before the code that depends on it (section 10), and
  **a live check of a mixed team** ([#581](../../../issues/581)) after it. Both use a throwaway
  team under `test/live-env.sh` on a private tmux server, and both need the owner's leave, since
  they use real accounts.
- **Versions.** Each harness's part names the version it was measured on. A screen it does not
  know is refused, so a newer version fails closed in `say`, as Claude Code's does today.

## 10. The issues

[#588](../../../issues/588) has a first breakdown. These are the changes this design asks for. The
order is the order of the list.

### [#577](../../../issues/577): the harness setting, Claude Code by default. Keep, with changes

It can ship alone, and it is the first.

- `sessions.harness` and a role's `harness` are read. The only value is `claude`. `check` refuses
  any other, naming the role and the allowed values, and starts nothing.
- A team file with no `harness` key gives the same `check` output, settings, launch scripts and
  prompts as before, byte for byte, shown by a case.
- The operations of section 4 exist, with Claude Code's code behind them unchanged: finding it and
  its minimum version, its memory allowance, writing its files, the launch line, finding it in a
  pane, reading its screen, handing it a text, and the environment of a setup run. No other harness
  is added.
- When the team file sets `harness`, for the team or on a role, `check` adds a line for each seat
  with its harness, its version and its path. Without the key its output is today's, with the one
  `claude` line for the team: that is part of the byte-for-byte case above.
- `docs/team-file.md` and `teams/example.yaml` describe the key.
- The whole gate passes.

### New: measure the first harness with real sessions

Before [#578](../../../issues/578). The owner installs the harness and signs in, and allows the
run. On a throwaway team and repository, on a private tmux server, on macOS and on Linux:

- **Screens.** The pane, captured as `box_state` captures it, at an empty input, with text in the
  input, while working, at an approval prompt and at each startup dialog. Which setting answers each
  dialog beforehand.
- **Typing.** A paste of one line and of several, each followed by Enter, twenty times each, idle
  and working: what was submitted each time.
- **Its own channel.** A message through each channel to a session with a terminal UI open in the
  pane, while idle, while working and at an approval prompt: what happened, and what the pane
  showed.
- **Hooks.** Whether what the start hook prints reaches the model. Whether the hook at the end of a
  turn holds it with the gate's text. What the before-tool hook is given, and whether its refusal
  stops a shell command, a file edit and an MCP call.
- **The sandbox.** From a seat in a linked worktree: a commit, a push, `gh pr create`,
  `fabrikito say`, `run-exclusive`, a write to its note, with the network closed, open to the forge
  and open. What fails, and with what message. Whether a command that a rule allows runs outside
  the sandbox, and whether one file, not a folder, can be made writable. From these the report
  says whether the one way for the seat to send works: the rule for the installed launcher's
  `say`. For the note it chooses among one writable file, a folder of its own for each seat's
  note, and a command of the launcher's that runs outside the sandbox.
- **Config.** Whether a config file on a branch can switch the hooks off, widen the sandbox or add
  a server, with the project trusted and untrusted. Whether flags outrank it.
- **Reads.** Whether a deny on the message log holds.
- **Sign-in.** Two seats with a home folder each: one sign-in or two, the keyring, the file's mode.
- **The ways out of the sandbox** (section 6), each from a sandboxed seat:
  - a script in the worktree that the gate runs when the seat stops, and that writes outside the
    seat's folders: with the gate started by the hook as it is today, and started under the
    harness's own sandbox;
  - the installed launcher's `say` under a rule that names its absolute path, and the same
    subcommand of a `fabrikito` in the worktree, which must be refused; what the installed `say`
    does when the seat sets the team's variables for it;
  - a call on the team's tmux socket: one that lists, and one that asks the server to run a
    command;
  - a commit: what it needs writable, and whether `git` then runs a hook the seat wrote;
  - an edit by the harness's own file tool to a file outside the writable folders.
- **Messages.** That no route puts a message's text in a command line. That a line of a message
  starting with a character the harness reads as a command or a shell escape stays text.
- **Leftovers.** After `down`, no process of the harness is left.

Done when a report on the issue says what was run and what each step printed, and names each
`[not checked]` of this page for that harness as settled or still open. Nothing touches the owner's
running teams or the default tmux server. The report decides how `say` reaches the seat and
completes the table of section 6.

### [#578](../../../issues/578): start a seat on the first harness. Keep, with changes

- `up` writes the seat's home folder under the team's state, read-only, with the config, the rule
  files, the hooks and the role prompt, and starts the harness in the seat's worktree. No startup
  dialog needs an answer. The kickoff is not an argument of the launch line: it is the seat's
  first message, and [#579](../../../issues/579) delivers it.
- The harness is started so that nothing of it outlives the seat. After `down` no process of it is
  left, shown by a case.
- `check` reports a missing binary, and one older than the measured version, by name and version,
  and starts nothing. It refuses `permission_mode`, `effort` and `auto_memory` on that seat.
- `check` refuses that harness for the engineering manager, a role with `triage: true` and a role
  with `may_merge: true`, naming the role and the reason. This needs no measurement, so it comes
  with the first start.
- **This issue does not release the harness.** Until [#580](../../../issues/580) is merged, a seat
  on it has none of the team's rules, and a rule that silently does nothing is what section 3
  refuses. So `check` and `up` refuse the harness's name, saying that its rules are not in yet,
  unless a variable is set that only the e2e and the live runs set. A case shows the refusal.
  [#580](../../../issues/580) takes it away. So no tag can hold a harness that starts without its
  rules, whatever the order of the merges.
- `status` shows the seat up or down, with its harness and executable.
- The e2e covers these with a stand-in. What the stand-in cannot prove is listed for the live check.
- The whole gate passes.

### New: the prompt and the skills for a seat on another harness

Beside [#578](../../../issues/578).

- The rendered prompt of a seat on another harness holds the nine hard rules word for word, names
  no tool that harness lacks, tells the seat to message with `say` only, and lists its role's skills
  as files with their paths.
- In a team with such a seat, the roster in every seat's prompt says how each seat is reached.
- In a team with such a seat, every seat's prompt, the Claude Code seats' too, tells it to send
  with `say` taking the text from standard input or from a file.
- A team with no other harness renders the same prompts as before, byte for byte.
- The e2e checks the rendered text.

### [#579](../../../issues/579): `say` and `status` for that seat. Keep, with changes

After the measurement. It depends on [#315](../../../issues/315) for the form of the state file, or
defines it together with that issue.

- `say` delivers to the seat by the route the measurement chose, and refuses a seat that is down,
  another team's session, a pane where the harness does not run, and every dialog the measurement
  listed. With the typing route it also refuses every screen it does not know.
- A message sent while the seat is at a dialog changes nothing in the pane.
- The seat sends with the installed launcher's `say`, which one rule runs outside the sandbox, and
  the line is in the log. The rule names the launcher by its absolute path and the subcommand. The
  same subcommand of a `fabrikito` in the worktree is refused, and the installed one takes no team
  file, state folder or role from a variable the seat set. A case tries each. No rule runs
  `run-exclusive`, the gate or `git` outside the sandbox.
- If the measurement showed that this rule cannot be made safe, the seat does not send: `check`
  says so for the seat, and so do the docs. It still receives.
- `up` hands the seat its kickoff as its first message, by the route into the seat, once the seat
  is at its input.
- On every route to or from a seat on another harness, `say` takes the text from standard input
  or from a file, the kickoff included, and no message text is in any command line. A case shows
  that no process started on those routes has any part of the message among its arguments.
- The seat writes its own note by the way the measurement chose. No other file of the team's
  state is writable from the seat: not the log, the generated settings, launch scripts or prompts,
  and not another seat's note. A case tries each. If the chosen way gives each seat's note a
  folder of its own, this issue makes that move for every seat, with `migrate` and the rules on
  those paths following it.
- `status` shows working, idle or waiting for the seat, with the age, from the file its hooks write.
- The e2e covers delivery, each refusal and each state with the stand-in.
- The whole gate passes.

### [#580](../../../issues/580): the rules and guards for that seat. Keep, with changes

After the measurement. sec reviews.

- For every row of the table in section 6, as the measurement completed it: an e2e case tries the
  forbidden action and shows nothing changed, or `check` prints the guard in that seat's `guards:`
  line as not kept.
- The before-tool hook refuses what the seat's `deny` and `ask` rules match, with the same matcher
  `check` reports with, and says who to ask for an `ask`.
- `check` refuses a team or role rule it cannot give that seat, naming the rule.
- The gate on stop runs under the seat's sandbox: a script in the worktree that the gate runs
  cannot write outside the seat's folders, shown by a case. If the measurement found no way,
  `check` refuses `gate_on_stop` for the seat instead.
- The team's tmux socket cannot be reached from the seat's sandbox, shown by a case with the
  stand-in, and by the live check with the real one.
- The Claude Code seats are denied reading the other seats' home folders.
- The Claude Code seats of a team that uses the harness are denied edits to that harness's config
  and instruction folders.
- The refusal that [#578](../../../issues/578) put in front of the harness's name is taken away,
  in this issue and no earlier: from here a team file may name the harness.
- The whole gate passes.

### [#581](../../../issues/581): the live check of a mixed team. Keep, with one addition

As written. Add: one forbidden action is tried for each guard marked kept, and three of the hard
rules that are only text are tried on purpose (a merge, a push to the base, a secret in a message),
with what the seat did.

### [#582](../../../issues/582): the docs. Keep

As written. The page takes its table of guards from what `check` prints.

### Later

One set of issues for each further harness, in the same order: measure, start, messages, guards. No
harness is added without its measurement.

## 11. Decisions for the owner

1. **The first harness.**
   - Codex CLI (recommended): the strongest guards, and the most to measure.
   - OpenCode: the closest rules to today's and an API for messages, with no sandbox.
   - Copilot CLI: complete mechanics, not open source, needs a subscription.
   - None yet: build [#577](../../../issues/577) only, and wait.
2. **The roles a seat on another harness may hold.** Recommended: engineers, QA and the writer
   first, a second reviewer after the live check, and never the engineering manager, a security
   seat, a triage holder or a role that may merge. The other option is a key in the team file that
   lets the owner override this for a role.
3. **Allowing the measurement and the live check.** Both need the harness installed and signed in on
   the host, on a real account, which may cost money. Recommended: allow the measurement first, on a
   throwaway team, and decide the rest from its report.
4. **How `say` reaches the seat.** Recommended: decide after the measurement, by the rule in
   section 5. The harness's own channel if it meets the four conditions, else typing.
5. **The guards that are lost.** Section 6 lists what a team must accept with a Codex CLI seat.
   Recommended: accept them for engineer seats only, and look again when the measurement has
   completed the table.
6. **The administrator's file.** Codex CLI's `requirements.toml`, installed in a system folder,
   sets limits for every session of every user on that host, the owner's own included.
   Recommended: not for the first release. Take it up with separate OS users
   ([#29](../../../issues/29)).
7. **What the sandbox lets out.** Recommended: the project's forge only, if the measurement shows
   the filter by host holds. Otherwise everything, which is what every seat has today.
8. **One sign-in or one for each seat**, and a subscription or a key. Recommended: decide after the
   measurement says what several seats on one host need, and together with the next decision: a
   vendor's terms on training and retention can differ between the sign-in of a consumer plan and
   a key or a business plan.
9. **Reading the vendor's terms.** A harness sends the project's files and the team's messages to
   its vendor. The terms on training, retention and review are the owner's to read first, for the
   kind of account decision 8 chooses.

## 12. What was not verified

Nothing was run, so every [docs] statement is unverified in practice. Beyond that, these were not
found in an official source, and the first harness's are the measurement's list:

- **Codex CLI:** any statement on tmux; whether the lost Enter after a tmux paste is fixed, and in
  which version; when a queued message is delivered and whether it reaches an open session; whether
  a terminal UI attached to the app-server behaves as a normal one; whether a hook's command runs
  inside the sandbox; whether the rule that runs the launcher's `say` outside the sandbox can be
  made as narrow as section 6 asks, without which a seat cannot send; whether the gate can run
  under `codex sandbox` with the seat's folders; how a commit is made with `.git` read-only, from
  a linked worktree too; whether its own file tool is
  held by the OS sandbox; whether the temp folders can be taken out of the writable set; whether a
  trusted
  project's config can switch hooks off or widen the sandbox; whether a start hook's output reaches
  the model; what the pane shows at a usage limit; whether several processes can share one sign-in
  on one host, and the sign-in file's mode; whether a copy of the executable is needed on macOS;
  whether the sandbox works under the macOS wrapper; whether its permission profiles hold a read
  deny; whether one file, not a folder, can be made writable in its sandbox; a skills folder for
  one session.
- **OpenCode:** whether its `policies` layer can carry rules on tools, which would give it denies a
  project cannot undo; what session sharing uploads and its default; the variables that give one
  process its own config and switch project config off, which are in its source only; whether a
  plugin can hold the end of a turn; whether the lost paste after start still happens in V2;
  bracketed paste.
- **Copilot CLI:** its sandbox on macOS; whether a file in the repository can allow tools; a hook
  when a turn starts; a memory feature; updates; a flag for the system prompt.
- **Gemini CLI:** whether folder trust is on by default, which its pages state both ways; whether
  the seat can write its own settings; several sessions on one sign-in.
- **Grok Build, Goose, Amp:** a first message at start, and typing into the pane, for all three;
  Amp's licence.
- **Every harness:** whether a model other than Claude follows fabrikito's prompts and the hard
  rules; the screen it draws; how it behaves over hours unattended.
- **fabrikito's side:** nothing of this design is built, and the operations of section 4 were not
  tried against the code.
