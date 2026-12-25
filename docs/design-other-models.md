# Design: Claude Code seats on other providers' models

Status: **proposed** ([#576](../../../issues/576)). Nothing here is built, and nothing was run
against any provider, gateway or paid account for this page. The work breakdown is
[#588](../../../issues/588), track B ([#583](../../../issues/583) to [#587](../../../issues/587)):
section 12 says how each of those issues should change. None starts before the owner has decided the
questions in section 13.

The goal: a seat that still runs Claude Code, with its permission rules, hooks and skills, but whose
requests go to a model of another provider: OpenAI, Google Gemini or DeepSeek. A team that names no
provider works exactly as it does today.

A different question, a seat that runs another harness in place of Claude Code, is
[#575](../../../issues/575) and has a page of its own, `docs/design-other-harnesses.md`, proposed
with that issue.

## The decisions in short

| Question | Proposal |
|---|---|
| Is it supported by Anthropic | No. Claude Code's docs say that routing it to a model that is not Claude, through any gateway, is not supported. Its terms do not mention it. Everything below works only as far as the endpoint imitates Anthropic's API, and a later version of Claude Code can break it. The owner decides whether to build on that. |
| How Claude Code reaches each provider | **DeepSeek** has an endpoint of its own in Anthropic's format, with a page on using it with Claude Code. **OpenAI** and **Google** have none: they need a gateway that translates, which the owner would run. |
| What a team file names | A `providers:` block, where each provider has an address, the place of its key and its model names, and `provider:` on a role or for the team. fabrikito knows no provider by name and ships no gateway. |
| What a seat gets | The address and the model names in its generated settings, where a file in the worktree cannot change them, and the key through Claude Code's `apiKeyHelper`, so that it is in no environment, no command line and no file fabrikito writes. A config folder of its own for Claude Code, with no sign-in, so that no credential of the owner's for Anthropic can reach the provider's address. |
| The key | In a file of the owner's, outside the repository, the worktrees and the team's state, readable by the owner only. Placing it is the owner's step. The team file holds the path, never the key. |
| What the endpoint can do | Everything a seat can. The model's answers become commands that run in the seat with the owner's rights on the project's forge. A provider, a gateway or a router that is wrong or taken over runs those commands. fabrikito's rules are a guard against accidents and do not change that. |
| The first route | An address in Anthropic's format, whoever answers at it. That covers DeepSeek's endpoint and any gateway the owner runs, with one piece of code. Which provider is tried first is the owner's decision (section 13). |
| The roles | Engineers, QA and the writer first. The engineering manager, the security seats, any role that holds the triage folder and any role that may merge stay on Anthropic's models, and `check` refuses anything else. |
| What is lost | Prompt caching as Claude Code asks for it, the web search tool as Anthropic serves it, fast mode, and probably the `auto` permission mode. Tool use, thinking and the context window change shape. Hooks, skills, plugins, subagents and the permission rules run in Claude Code itself and are expected to stay, to be confirmed. |
| The first step | A measurement of what Claude Code sends to an address that is not Anthropic's, against a local stand-in: no provider, no key, no cost. [#583](../../../issues/583), the settings, can go before it. |

## The issue's requirements, and where each is met

| [#576](../../../issues/576) asks for | Where | What is not met |
|---|---|---|
| For each provider, how Claude Code could reach its models, with sources | Sections 2 to 4. | Nothing was run. A claim marked [not checked] was not found in an official source. |
| Which settings a seat would set, how a team file names a provider and model, what `check` verifies | Section 5. | None. |
| What is lost or changes with a model that is not Anthropic's | Section 6. | Each line is from docs. The live check ([#586](../../../issues/586)) observes them. |
| Credentials: where a key lives, how it reaches only its seat, what a gateway sees | Sections 7 and 8. | "Only its seat" has a limit that is said plainly: every seat is one OS user. |
| The gateway's reach, and the licence and terms questions | Sections 8 and 10. | The terms are listed for the owner to read. This page gives no legal opinion. |
| The work as small issues, in order, and the first that could ship alone | Section 12, as changes to [#583](../../../issues/583) to [#587](../../../issues/587). | None. |
| The decisions left for the owner, and what was not verified | Sections 13 and 14. | None. |
| No person, local path, drive or private project | The whole page. | None. |

## What was checked, and how

Each claim on this page is marked with how it is known:

- **[read]**: from reading fabrikito's code and docs at `3ad2086`.
- **[docs]**: from the documentation, the terms or the official repository of the product the
  sentence is about, read on 2026-12-12. Section 3 gives the pages and the version or date each one
  states.
- **[inferred]**: follows from two documented facts together, and is stated nowhere.
- **[not checked]**: not found in an official source, or not read. Section 14 collects these.

Nothing on this page was run. No request was sent to a provider or a gateway, no account or key was
made, and no gateway was installed. The pages were read through a tool that extracts their text, so
this page quotes none of them, and a setting's name should be checked against its page again when it
is used.

## 1. What a seat's model is today

What decides the model and the credential of a seat today [read]:

| What | Where | What it does |
|---|---|---|
| The model | `lib/team_config.rb`: `model`, `claude_args`; the keys `sessions.claude.model` and a role's `model` | Passed to Claude Code as `--model`. With neither key, Claude Code's own settings decide. |
| The effort | `lib/team_config.rb`: `effort`, `claude_args` | Passed as `--effort`. |
| Extra arguments | `sessions.claude.args` | Passed as written. |
| The keys of `sessions.claude` | `lib/team_config.rb`: `CLAUDE_KEYS` | `wrapper`, `args`, `model`, `effort`, `permission_mode`, `plugin`, `auto_memory`, `agent_teams`. Nothing names a provider, an address or a key. |
| The seat's environment | `fabrikito`: `cmd_up`, the launch script | It sets or clears `CLAUDE_CONFIG_DIR` and the auto memory switch, and sets `DISABLE_AUTOUPDATER` and the temp folder. It touches no variable that names a credential or an address, so a seat has whatever the tmux server's environment holds of those. The one key of the team file that names variables for a seat is in the next row. |
| Variables for a seat's processes | `lib/team_config.rb`: `job_env`, `JOB_ENV_REFUSED`; the key `limits.job.env`, for the team and for a role | A mapping of variables for the processes of a seat. It refuses names fabrikito relies on, such as `TEAM_*`, and names that change what a shell or the loader runs. It refuses none of Claude Code's variables for an address, a model, a credential or a cloud provider. The limits are reported and not applied yet, so no seat is given these variables today. |
| The settings file | `lib/team_config.rb`: `settings` | Its `env` holds `DISABLE_AUTOUPDATER`, the auto memory switch and the agent teams switch (`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS`, with `teammateMode` for a role that has it on). It is written to `<state>/settings/<role>.json`, read-only, and passed with `--settings`, which outranks the settings files in the seat's folder. |
| The credential | Nowhere in fabrikito | A seat uses whatever Claude Code is signed in with on the host. fabrikito never reads, writes or names it. |
| The version | `lib/host.sh`: `host_min`; `fabrikito`: `resolve_claude` | `check` lists `claude` with a minimum version, 2.1.316. |
| What `check` prints | `fabrikito`: `cmd_check` | One line for the team with the path and version of `claude`. |
| The files `up` writes | `fabrikito`: `cmd_up` | The launch script is for the owner only, the settings file is read-only, and the state folder has no access for group or others. |

So a seat's provider is, today, an accident of the host: the sign-in Claude Code has there, and any
variable the owner's shell exports. The design makes it a setting.

## 2. How Claude Code reaches another model

Claude Code speaks Anthropic's Messages API, and its formats for Amazon's and Google's clouds, which
serve Claude models only. It speaks no other format [docs]. What it offers for another address:

| Setting | What it does [docs] |
|---|---|
| `ANTHROPIC_BASE_URL` | The address requests go to. Set alone, with no credential for that address, it does not replace a subscription sign-in: the sign-in's credential is still used, and a gateway is expected to pass it on. |
| `ANTHROPIC_AUTH_TOKEN` | A credential sent as a bearer token. It needs no answer at start. |
| `ANTHROPIC_API_KEY` | A credential sent as an API key header. In an interactive session Claude Code asks once whether to use it, and keeps the answer. |
| `apiKeyHelper` | A setting, not a variable: a command, run through the system shell, whose output is the credential. It is run again after five minutes by default (`CLAUDE_CODE_API_KEY_HELPER_TTL_MS`) and after the address refuses the credential. |
| The order | A variable for a cloud provider first, then `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_API_KEY`, `apiKeyHelper`, and a subscription sign-in last. So any of the three outranks the sign-in. |
| `--model`, `ANTHROPIC_MODEL` | The model name, sent as written. A name Claude Code does not know is not refused at start: the first request fails if the address does not know it. |
| `ANTHROPIC_DEFAULT_OPUS_MODEL`, `_SONNET_MODEL`, `_HAIKU_MODEL` | What each of Claude Code's model aliases stands for. The haiku one also serves background work: recaps, idle compaction, suggestions. |
| `CLAUDE_CODE_SUBAGENT_MODEL` | The model subagents use. |
| `CLAUDE_CODE_MAX_CONTEXT_TOKENS`, `CLAUDE_CODE_AUTO_COMPACT_WINDOW`, `CLAUDE_CODE_MAX_OUTPUT_TOKENS` | The context window it assumes, where compaction starts, and the output limit. For a name it does not know it assumes a window of a million tokens since version 2.1.323, 200,000 before, and an output limit of 32,000. |
| `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` | Takes credentials out of the environment of the commands, hooks and local MCP servers a session starts. It leaves the forge's tokens, which those commands need. |
| `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` | Stops what Claude Code sends to Anthropic and others outside the model's address: version checks, telemetry, release notes, error reports. |
| `CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS` | Leaves out pre-release request fields. Its docs suggest it when an address refuses a field. |

And one sentence that weighs more than the table: its docs say that Anthropic does not support
routing Claude Code to models that are not Claude through any gateway, and does not endorse or audit
gateway products [docs]. Nothing in Claude Code stops it. Nothing in it is tested for it either.

There are three ways to a model of another provider:

1. **The provider's own endpoint in Anthropic's format.** No extra software. Only DeepSeek has one.
2. **A gateway that translates**, between Claude Code and a provider that speaks another format.
   The owner runs it on the host. It reads everything and holds the provider's key.
3. **A hosted router**, a company that takes Anthropic's format and passes requests on. One more
   company reads everything.

## 3. The providers

### Sources

| Provider or product | What was read, on 2026-12-12 | Version or date it states |
|---|---|---|
| Claude Code (Anthropic) | Its docs at [code.claude.com/docs](https://code.claude.com/docs/en/llm-gateway). Pages: `llm-gateway`, `llm-gateway-connect`, `llm-gateway-protocol`, `authentication`, `model-config`, `env-vars`, `settings-reference`, `prompt-caching`, `feature-availability`, `tools-reference`, `data-usage`, `costs`, `monitoring-usage`, `legal-and-compliance`. Its Commercial Terms and Consumer Terms. | The pages carry no date. They name versions up to 2.1.330. Commercial Terms effective 2025-06-17, Consumer Terms effective 2025-10-08. |
| DeepSeek | Its docs at [api-docs.deepseek.com](https://api-docs.deepseek.com): `guides/anthropic_api`, `quick_start/agent_integrations/claude_code`, `quick_start/pricing`, `quick_start/rate_limit`, `quick_start/error_codes`, `guides/kv_cache`. Its policies: Privacy Policy, Terms of Use, Open Platform Terms of Service. Its status page. | Docs undated. Privacy Policy updated 2026-02-10, Terms of Use 2026-03-27, Open Platform Terms effective 2026-04-29. |
| OpenAI | Its API docs at [developers.openai.com](https://developers.openai.com/api/docs): the model pages, and the guides on function calling, reasoning, prompt caching, rate limits, data controls, data residency, keys and spend limits. Its Services Agreement and Usage Policies. | Docs undated. Services Agreement effective 2026-01-01, Usage Policies 2026-11-20. |
| Google (Gemini API, and Vertex AI) | The Gemini API docs, now at [aistudio.google.com/docs](https://aistudio.google.com/docs): the model pages, the OpenAI compatibility page, function calling, thinking, caching, rate limits, billing, keys, usage policies, and the Gemini API Additional Terms of Service. The data governance pages of its cloud. | Docs undated or of November 2026. Additional Terms effective 2026-03-23. |
| LiteLLM (a gateway) | Its docs at [docs.litellm.ai](https://docs.litellm.ai/docs/): the pages on the Messages endpoint and its translation, the proxy's command line and settings, virtual keys, logging, data security, and its two security posts of 2026. Its repository, [BerriAI/litellm](https://github.com/BerriAI/litellm): releases, licence, security advisories. | 1.113.2, published 2026-12-11. MIT, with one folder under its vendor's enterprise licence. |
| OpenRouter (a hosted router), claude-code-router and Bifrost (gateways) | Each one's own docs and repository, more briefly. | See section 4. |

After the first reading, seventeen of the statements this page leans on most were read a second time,
one by one, in the text of their pages: nine on Claude Code, three on DeepSeek, three on LiteLLM and
one each on OpenAI and Google. Sixteen held as first read. One was corrected here: LiteLLM's tests
with Claude Code are not on Claude models only (section 4).

### What each offers

All [docs].

| | DeepSeek | OpenAI | Google Gemini |
|---|---|---|---|
| An endpoint in Anthropic's format | **Yes**: `https://api.deepseek.com/anthropic`. Its docs give the settings for Claude Code. | **No.** Its API has its own formats. The newest models need its Responses API for tool calls. | **No**, for Gemini models. It has its own format and one compatible with OpenAI's. Its cloud serves Anthropic's format for Claude models only. |
| A page on Claude Code with its models | Yes. | None found. | None found. One page for a consumer plan warns that apps not on its list, and proxies, may lose access. |
| Models a team would name | `deepseek-v4-pro` and `deepseek-flash`. | `gpt-6.3-astra`, `gpt-6.2-sol`, `gpt-6.1-terra`. | `gemini-4-carbon`, `gemini-4-neon`, `gemini-4-hydrogen`. |
| Context and output | A million tokens in, 384,000 out. | About a million in, 128,000 out. | About a million in, 65,536 out. |
| Tool calls, thinking | Both. Thinking is on by default. | Both. A summary of the reasoning on request, never the reasoning itself. | Both. Thinking cannot be switched off. Its signatures must be sent back with tool results. |
| Limits | A number of requests at once for the account. Under load it holds a connection open for up to ten minutes. | Requests and tokens a minute, by spending tier, for each project and model. | Requests and tokens a minute and requests a day, for each project, by tier. |
| Keys | One kind. Its terms say not to share a key. | Keys for a project, with a spending limit for each key. Its key guide says to give each workload its own. | A key belongs to a cloud project. No budget for a key. An experimental monthly cap for a project. |
| Service history | Several incidents in most months of 2026 on its status page, some of hours. In early 2025, weeks of degraded service. Two model names were retired in July 2026. | [not checked] | [not checked] |

What DeepSeek's endpoint does with Anthropic's format, from its compatibility page [docs]:

- A model name starting with `claude` is mapped to one of its own models. Any other name it does
  not know is refused.
- The markers Claude Code uses to ask for prompt caching are ignored. It caches by itself and
  reports what was read from the cache.
- Thinking is supported. A thinking budget is ignored. Thinking blocks come with a signature and
  must be sent back when a tool call continues, or the request can be refused.
- Forcing one tool works only without thinking. The switch that forbids parallel tool calls is
  ignored.
- Images are taken by one of the two models. The other replaces them with a placeholder text.
- Anthropic's version header and nearly all its beta headers are ignored.
- A web search asked for in Anthropic's form is served by DeepSeek's own search.
- An endpoint for counting tokens is not on its site [not checked].

## 4. The gateways

A gateway takes Claude Code's request, rewrites it for the provider, and rewrites the answer back.
What is known about the ones a reader would name, all [docs]:

| | LiteLLM | Bifrost | claude-code-router | OpenRouter |
|---|---|---|---|---|
| What it is | A gateway the owner runs: a Python package or a container image. | A gateway the owner runs: one program, or a container image. | A gateway the owner runs: a desktop app or a Node program. | A company's service. Nothing runs on the host. |
| Licence | MIT, with one folder under an enterprise licence. | Apache-2.0, with an enterprise edition. | MIT. | Its terms were not read [not checked]. |
| Anthropic's format in, another provider out | Yes: to OpenAI through its Responses API, to others through the chat format. | Yes. Its docs say the model must support tool calls. | Yes, by its README. | Its own posts say models that are not Anthropic's are not supported through its endpoint in Anthropic's format. |
| What gets lost in translation | Caching markers are dropped. Thinking is mapped to the provider's own setting, but on its OpenAI path only a plain thinking request is, not the adaptive one Claude Code sends for a model name it does not know. Other details are approximated or lost, by its own words. Its tests with Claude Code cover Claude models, and for one OpenAI route basic messages and tool use only. | Its docs say the web search and computer tools work on Claude models only. | [not checked] | Not applicable. |
| Where it listens by default | **Every network interface**, port 4000. Loopback has to be asked for. | Loopback, port 8080. | Loopback, port 3456. | Not applicable. |
| Who may call it | It refuses to start without a master key since September 2026. Keys for single callers, with budgets and a list of models, need a Postgres database. Without one the master key is the only key. | **No one is asked for a key by default.** | Client keys. Whether one is required by default is [not checked]. | A key of its own, with a credit limit. |
| What it stores by default | A row for each request, without the text. The text only if switched on. | **The full text of requests, answers and tool calls.** It can be switched off. | **The text of requests**, kept for the day. | Not the text, by default. The providers behind it keep their own rules. |
| Security record | 31 advisories in its repository in 2026, five of them critical. **Two supply-chain incidents in 2026**: in March two releases on the package index carried a credential stealer, and in October its release pipeline was taken over, which reached the package index and the container tags, `latest` among them. Images are signed since November 2026. | Three advisories in 2026, one critical. | One advisory, low. | [not checked] |

Three things follow for the design:

- **No gateway is a default.** Each one's defaults would have to be changed before a seat used it:
  where it listens, who may call it, what it stores.
- **A gateway is new software in the trusted base, with a record.** The most used one was taken
  over twice in one year. A pinned version, checked by its digest and signature, is the least a
  team needs.
- **None is tested with what this page wants.** Claude Code's vendor does not support the route,
  and the most used gateway's own tests with Claude Code cover Claude models, and for one OpenAI
  route basic messages and tool use only.

So fabrikito starts no gateway, installs none and names none. It takes an address. What answers at
that address is the owner's to choose, run and keep up to date.

## 5. The team file, what a seat gets, and what `check` verifies

### The team file

```yaml
providers:                       # optional. Without it nothing changes.
  deepseek:
    base_url: https://api.deepseek.com/anthropic
    key: { file: ~/.config/fabrikito/keys/deepseek }   # where the key is. Never the key.
    models:
      main: deepseek-v4-pro      # what the seat's requests name
      small: deepseek-flash      # background work, and the haiku alias
    # compact_at: 786432         # optional: where compaction starts, in tokens
  gateway:                       # a gateway the owner runs on this host
    base_url: http://127.0.0.1:4000
    key: { file: ~/.config/fabrikito/keys/gateway }
    models: { main: gpt-main, small: gpt-small }

sessions:
  claude:
    # provider: deepseek         # the team's default. Absent means Anthropic, as today.

roles:
  fs2:
    provider: deepseek           # this seat only
    # model: deepseek-flash      # optional: in place of the provider's main model
```

- **A team file without `providers` and `provider`** gives the same `check` output, settings,
  launch scripts and prompts as today, byte for byte.
- **A provider is an entry the owner writes**: an address, the place of a key, and model names.
  fabrikito knows none by name, so a new provider or a gateway needs no release.
- **`base_url`** is `https`, or `http` to this host's loopback address only, for a gateway run
  here. It holds no user name, password or query: a credential in an address ends up in logs.
- **`key`** names a file. It is never the key, and `check` refuses a team file that holds a value
  shaped like a key anywhere, the values of `limits.job.env` included.
- **`limits.job.env`** may name no variable that selects Claude Code's address, model, credential
  or cloud provider: every `ANTHROPIC_*` name, every `CLAUDE_CODE_USE_*` name, and the other names
  in section 2's table. `check` refuses them there for every seat, with a provider or without.
  Otherwise a team file could point a seat at an address, or hand it a key, past every check of
  this section. A team file that has such a variable there today is refused from then on, and the
  release notes say so.
- **`models.main`** is required. `small` is the model for background work, and `main` when absent.
- **A role's `model`**, which is passed to Claude Code today [read], names one of the provider's
  models for a seat with a provider.
- **`effort` and `permission_mode`** stay Claude Code's keys. What a provider's model does with an
  effort level, and which permission modes work with it, are in section 6.

### What a seat with a provider gets

The rule behind every line: **no credential of the owner's for Anthropic has a way to the
provider's address**, and the key for the provider is in no environment, no command line and no
file fabrikito writes.

A config folder of its own for Claude Code, under the team's state, that was never signed in to
Anthropic (`CLAUDE_CONFIG_DIR`). The seat then does not read the owner's settings file, whose `env`
may hold a credential, and has no sign-in to fall back to. The seat's rules protect that folder as
they protect the owner's today [read]. Whether Claude Code still finds a sign-in kept in the macOS
keychain from such a folder is [not checked], and so is which questions a fresh folder asks at
start.

In its generated settings, which a file in the worktree cannot override [read]:

- `ANTHROPIC_BASE_URL`, the provider's address.
- `ANTHROPIC_MODEL`, and the opus and sonnet aliases, set to `models.main`. The haiku alias and
  `CLAUDE_CODE_SUBAGENT_MODEL` set to `models.small`. So no alias and no background task names a
  Claude model, which the address would map to something else or refuse [docs].
- `CLAUDE_CODE_AUTO_COMPACT_WINDOW`, from `compact_at`, when given.
- `apiKeyHelper`: a small command of fabrikito's with the key file's path, which prints the key
  when Claude Code asks. The settings hold the path. The key is in no file fabrikito writes.
- Every credential key the seat must not use, set to an empty value: `ANTHROPIC_API_KEY`,
  `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_CUSTOM_HEADERS`, Claude Code's own token variable and the
  variables that select a cloud provider. A file given with `--settings` leaves every key it does
  not set to the other settings files [docs], and each of these outranks the helper, so each is
  set here. Whether Claude Code takes an empty value as "not set" is [not checked].
- `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB`, so that no command the seat runs is handed a credential.
- `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC`, if the owner decides so (section 13).

In its launch script, before Claude Code starts: the same credential variables are taken out of
the environment, since a key of the owner's for Anthropic that the shell exports would otherwise
be sent to the other provider. So is `NODE_TLS_REJECT_UNAUTHORIZED`, which would let anyone on the
way read the traffic to the address.

On its command line: `--model` with the model's name, as today. Nothing else. No key, and no part
of one, is ever an argument of a process or a variable of a seat.

A seat without a provider gets none of this. Its settings, script, environment and config folder
stay as they are.

### What `check` verifies

It sends no request to any provider, and it never prints or copies a key.

- Every `provider` a role names is an entry of `providers`, and the entry has an address, a key
  file and a main model. A provider with an address and no key is refused, not passed on: with no
  credential for the address, Claude Code keeps using the owner's sign-in, and would send it there
  [docs].
- The address has the form above.
- The key file is there, is a plain file of the owner's with no access for group or others, is
  not empty, and is not inside the repository, a worktree or the team's state. `check` takes the
  file's real path, after any link, before it tests these. It names the path and says which of
  them fails.
- The owner's own settings file for Claude Code sets none of the credential keys above, in its
  `env` or otherwise. `check` reads that file today, for the switch that turns hooks off [read].
  It names the file and the key, and refuses the seat.
- It names every proxy and extra-certificate variable the seat would inherit: each decides who
  else can read the traffic to the address.
- No value in the team file is shaped like a key, in `limits.job.env` too.
- `limits.job.env`, the team's and each role's, names none of the variables above. `check` names
  the key and the variable.
- No seat with a provider is the engineering manager, a role with `triage: true` or a role with
  `may_merge: true` (section 9).
- The version of Claude Code is at least the one the settings above need. That is newer than the
  minimum `check` asks for today [read], so a team with a provider raises it.
- For a gateway on this host: something answers at the address, by opening a connection and
  sending nothing. And a warning if the same port also answers on an address of the host that is
  not loopback.
- For an address elsewhere: that a connection opens. No request, no credential.
- It warns that the `auto` permission mode may not work with a model that is not Claude. That a
  seat in another mode than its team's may have its messages held is a warning `check` already
  prints (`held_message_warnings` [read]): it is extended to say so for a seat with a provider,
  and no second warning is added (section 6).

When the team file has a `providers` block, `check` adds a line for each seat with a provider:
its provider, the host of the address, the model names and the path of the key file. Without the
block its output is today's.

## 6. What is lost or changes

Claude Code's docs list what works on every provider: subagents, hooks, skills, commands, plugins,
MCP servers and its usage metrics [docs]. That list is about Anthropic's models on other clouds. For
a model that is not Claude, every line below is from docs, and the live check
([#586](../../../issues/586)) is what observes it.

| What | With DeepSeek's own endpoint | Through a gateway that translates | How it is known |
|---|---|---|---|
| Tool use and its format | Anthropic's format is kept. Forcing a tool and forbidding parallel calls behave differently. Thinking blocks must go back with tool results. | Rewritten to the provider's function calls and back. Details are approximated or lost. Gemini's thinking signatures have to survive the round trip [not checked]. | [docs] of DeepSeek, LiteLLM and Google |
| Prompt caching | Claude Code's markers are ignored. The provider caches by itself. | The markers are dropped. The provider may cache by itself. | [docs]. Claude Code's docs warn that when the markers are dropped the whole history is billed as new input each turn. |
| Extended thinking | Claude Code sends its adaptive thinking request to any model name it does not know. DeepSeek takes it as thinking on, and ignores a budget. | Mapped to the provider's own setting, or not at all: the most used gateway does not map the adaptive request on its OpenAI path. A provider that refuses the field refuses the request, and Claude Code then tries once with the other kind of thinking request. | [docs] |
| Context window | Claude Code assumes a million tokens for a name it does not know, which fits these models. `compact_at` sets where it compacts. If an address words its "too long" error differently, Claude Code does not compact and retry. | The same, and the gateway's wording of the error counts. | [docs] |
| Output limit | Claude Code asks for at most 32,000 tokens from a model it does not know, unless told otherwise. | The same. | [docs] |
| Subagents | They run in Claude Code and use `models.small` or the model named for them. Each is one more stream of requests to the provider. | The same. | [docs], to be confirmed |
| Skills, plugins, hooks | They run in Claude Code, not in the model. A hook fires whatever the model is. Whether another model picks up a skill when it should is behaviour, and unknown. | The same. | [docs] for the mechanism. [not checked] for the behaviour. |
| Permission rules and the settings file | Enforced by Claude Code. Its docs do not speak of them by provider. | The same. | [not checked] |
| The `auto` permission mode | Its docs say that on other clouds it works with certain recent Claude models only, and say nothing about an address of one's own. It probably does not work. | The same. | [docs] and [not checked] |
| Web search and web fetch | A search in Anthropic's form is served by DeepSeek's own search. Claude Code's fetch helper is off behind a gateway address. Its check of a fetched page's host still goes to Anthropic. | The search tool is Anthropic's, and gateways say it works on Claude models only. | [docs] |
| Fast mode, and Claude Code's newest request fields | Not there. An address that refuses a field needs `CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS`. | The same. | [docs] |
| Images | One of DeepSeek's two models takes them. | By the provider. | [docs] |
| Rate limits | The provider's own, in its own terms (section 3). Claude Code retries ten times by default and waits up to ten minutes for an answer. The bars that show a subscription's limits do not apply. | The same, and the gateway's own limits. | [docs] |
| Usage and cost | Claude Code works a cost out from token counts and its own price list. What it shows for a model it does not know is [not checked]. Its metrics still count tokens. | The gateway counts too. | [docs] |
| Messages between seats | `SendMessage` works on one machine with a key or another provider, which is how fabrikito uses it. | The same. | [docs] |
| The effort level | Passed on. DeepSeek has levels of its own. | Mapped. | [docs] |

And what no table can show: fabrikito's prompts and its nine hard rules were written for Claude and
tried only with Claude. How another model follows them, how it uses the skills, and how it stands
up to text in a file or a web page that tries to steer it, are **unknown until tested**.

**The permission mode is the first practical question.** The example team runs every seat in `auto`
[read]. If `auto` does not work with another model, such a seat needs another mode. A mode that asks
leaves an unattended seat at a prompt, and a mode with no checks is a decision of its own. And
Claude Code holds a message between two seats whose modes are in different classes [read], so a seat
that cannot run in its team's mode may not get its messages. The measurement in section 12 settles
which modes are offered before anything depends on it.

## 7. Credentials

**The owner's steps.** Opening an account with a provider, making a key, giving it a spending limit
and writing it into its file are the owner's, as activating any billable credential is. fabrikito
never makes, prints, copies or logs a key.

**Where a key lives.** In a file the owner names in the team file: outside the repository, outside
every worktree and outside the team's state, readable by the owner only. It is never in the team
file, a message, a log or the repository. The folder of the key files gets a `Read` deny for every
seat, as the message log has [read], the seat that uses the key included: the helper reads the
file, not the seat's tools.

**How it reaches a seat.** There are two ways, and the design takes the second.

| | A variable set by the launch script | `apiKeyHelper` in the generated settings |
|---|---|---|
| Where the key is while the seat runs | In the environment of Claude Code, and of every command it starts unless the scrub is on. | In Claude Code's memory. The helper prints it when asked. |
| The commands a seat runs | Get it, unless `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` is on. The docs name what the scrub removes by example and by the shape of a name [docs], so that it covers this variable is [inferred]. | Do not get it from the environment. Whether the helper's output can reach a tool another way is [not checked]. |
| A question at start | None for a bearer token. One for an API key, which would stop an unattended seat [docs]. | [not checked]. The measurement looks. |
| A new key | Needs the seat started again. | Is picked up within five minutes, or when the old one is refused [docs]. |
| What fabrikito writes | A script that reads the file. | A settings file that names the file. |
| If the key cannot be read while the seat runs | The seat started with it, and keeps it. | The helper is run again every five minutes and after a refusal [docs]. What Claude Code sends when the helper then fails is [not checked]. |

With either, the scrub is on.

**Nothing of the owner's to fall back to.** `check` looks once, before `up`. While the seat runs,
the key file can be removed, emptied or given another mode, for example while the owner changes a
key, and the helper can fail or be slow. The order of section 2 puts the owner's sign-in after the
helper. Whether Claude Code falls back to it when the helper fails, and sends it to the provider's
address, is [not checked]. Three things together leave it nothing to send:

- the seat's own config folder, which holds no sign-in (section 5);
- the credential keys set empty in the generated settings, so that no settings file supplies one;
- a helper that never fails: when it cannot read a key it still exits with success and prints a
  fixed value that is no key. The address refuses that value, and the seat stops at the
  provider's refusal.

The measurement of section 12 tries each of these, and the cases that would get past them.

**"Only the seat that needs it" has a limit.** Only that seat's settings name the key file, and
only that seat's Claude Code asks for it. But every seat runs as one OS user
([#29](../../../issues/29)). A seat that set out to could read the file, run the helper, or read
another seat's process. The `Read` deny stops an accident, not an intent. The one arrangement in
which a provider's key truly reaches no seat is a gateway that runs as another OS user or in a
container: it holds the provider's key, and a seat holds a key for the gateway only, with a budget
and a list of models.

**At the provider.** A key for this team alone, with the smallest rights and a spending limit where
the provider has one: OpenAI has limits for a key, Google for a project only, and DeepSeek's docs
name none [docs]. OpenAI's key guide says not to share one person's key across a team, and to give
each workload its own.

## 8. The endpoint is in the trusted base

**What it can do.** A seat does what its model says. The model's answer is turned into commands,
file edits and messages, and they run in the seat, as the owner's OS user, with the owner's sign-in
to the project's forge. So whoever controls the answers controls the seat: the provider, a gateway
in between, a router in between, or anyone who has taken one of them over. fabrikito's permission
rules guard against accidents. They are not a boundary, and a command written another way gets past
them [read]. This is true of Anthropic today. A provider adds a party, and a gateway or a router
adds one more.

**What it sees.** Everything in the seat's context: the role prompt, every message other seats
send it, every file it reads, every command's output, and any secret a tool prints. A gateway sees
all of it in the clear, and by default some gateways write it to disk (section 4).

**What a gateway needs before a seat uses it.** fabrikito runs none, so these are for the owner,
and the docs page ([#587](../../../issues/587)) lists them:

- It listens on the loopback address only. One of them listens on every interface unless told
  otherwise [docs], which would offer the provider's key to the network.
- It asks for a key, and the seats' key is not its master key. With a master key a caller can
  change the gateway. Separate keys need a database in the most used gateway [docs].
- The provider's key is in the gateway's own config, which no seat can read: another OS user, or
  a container.
- It stores no request text, or stores it where no seat can read.
- Its version is pinned, by the digest of its image or the hash of its package, and its signature
  is checked where it has one. Updates are the owner's, on purpose, after reading its advisories.
- No hosted router, unless the owner accepts one more company that reads everything.

**What still goes to Anthropic.** With the model elsewhere, Claude Code still sends to Anthropic,
unless told not to [docs]: version checks, telemetry and release notes, the check of a host before
a web fetch, and a check for fast mode. `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` stops the first
group and error reports, and `skipWebFetchPreflight` the host check. The page that lists what is
off by default on other clouds has no line for an address of one's own, so what is on by default
there is [not checked].

## 9. The guards and the roles

The seat still runs Claude Code. So the guards fabrikito gets from Claude Code are where they were:
they are enforced by the program, not by the model.

| Guard today [read] | With another provider's model |
|---|---|
| The `Edit` denies on protected paths, the `Read` denies on the log, `say`'s records and the triage folder, the denies on other teams' folders, the note's allow and deny | **Kept**: Claude Code enforces its rules whatever the model. Its docs do not say so for each provider [not checked]. |
| The `ask` on a push to the base, the tmux kill denies, the merge patterns | **Kept**, the same way. In a mode that cannot ask, an `ask` behaves as that mode says. |
| No switch into a mode without checks (`disableBypassPermissionsMode`) | **Kept.** |
| Auto memory off and its folder denied; the updater off | **Kept.** |
| The three hooks: the note at start, the message log, the gate on stop; hooks cannot be switched off from the worktree | **Kept**: hooks are listed as available on every provider [docs]. |
| The generated settings outrank the worktree's files | **Kept**, and used: the address and the model names are in them. |
| The role prompt from a read-only file outside the worktree | **Kept.** |
| `say`'s checks of the pane | **Kept**: the screen is Claude Code's. |
| The `auto` permission mode, where a team uses it | **Probably lost** (section 6). |
| The nine hard rules, which are text | **Unknown.** They hold as far as the model follows its prompt, and no model but Claude was tried. |

What is new is the party, not the guard. So the roles are limited, for the same reason as on the
page on other harnesses ([#575](../../../issues/575)):

| Role | On another provider's model | Why |
|---|---|---|
| Engineer, QA, writer | Yes, first. | They work behind review, QA and the gate, and what they read is the project's code and their own messages. |
| Tech lead, as a second reviewer | After the live check. | A second reading by another model family is a reason to want this. Its work is text: the verdict form and the rule on outside pull requests. |
| Engineering manager | No. | It reads the whole message log and every seat's reports [read]. A provider would read them too. |
| Security, and any role with `triage: true` | No. | They hold findings that are not fixed. Those must not go to one more company. |
| Any role with `may_merge: true` | No. | It acts for the owner on the forge. |

`check` refuses a pairing this table does not allow. The first release has no key that overrides it.

A seat on another provider's model still receives messages from every seat, and its provider reads
them. The shared prompt's rule on what never goes in a message, secrets and unfixed findings,
matters more in such a team, and it is one of the rules that are only text.

## 10. Terms the owner must read

This page gives no legal opinion. It lists what there is to read, and what was found. All [docs].

**Claude Code's own terms.** It is not open source: its licence reserves all rights, and its use is
under Anthropic's Commercial Terms or Consumer Terms, by the kind of account. Neither text mentions
gateways, other providers' models or other endpoints. Its docs say the route is not supported, which
is not the same as not allowed, and is not permission either. Two clauses to read with this in mind:
the Commercial Terms bar using the services to build a competing product, and the Consumer Terms bar
automated use except through an API key. Which of the two applies to a seat that uses no Anthropic
account at all is [not checked].

**Each provider's terms.**

| | DeepSeek | OpenAI | Google Gemini API |
|---|---|---|---|
| Training on what is sent | Its Privacy Policy lists what users send among the data used to train and improve its models, with an opt-out by request. Whether that covers the API is not stated [not checked]. | Not used for training unless the customer opts in. | **Free tier: used to improve its products, and read by people.** Paid tier: not used to improve products. In the EEA, Switzerland and the United Kingdom the paid tier's terms hold for every tier. |
| Kept for how long | As long as needed. No period for the API is given [not checked]. | Logs for abuse checks up to 30 days, unless the law asks for longer. Its Responses API also keeps a conversation's state for 30 days by default. No retention at all needs its approval. | Logs for abuse checks 55 days on the paid tier. |
| Read by people | [not checked] | Its staff and contractors, for abuse. | Free tier: yes. Paid tier: flagged content only. |
| Where it is kept | In the People's Republic of China. | A region can be chosen for a project, through its sales, at a higher price. The default is [not checked]. | Any country where it has facilities. Its cloud product has regions. |
| Who, and whose law | A company in Hangzhou, under the law of mainland China. | A company in the United States or in Ireland, under the law of California or of Ireland. | A company in the United States, under the law of California. |
| On tools, proxies and shared keys | No clause against tools or proxies found. Not to share a key. | Not to share or pass on keys. No clause on gateways found. | Not to offer others a client that does what its API does. No clause on gateways found. |

**The gateway's licence**, and for a hosted router its terms, are in section 4.

Two things in this table decide more than the rest. A free tier of one provider trains on what it
is sent and lets people read it, so only a paid tier is fit for a project. And one provider keeps
everything under another country's law, which may or may not suit the project.

## 11. How it is tested

- **The settings** ([#583](../../../issues/583)): the whole e2e passes unchanged, and one case
  compares every generated file of a team with no provider with the files main generates, byte for
  byte.
- **The key** ([#584](../../../issues/584)): a stand-in key, a string no real key has, is placed
  in a file. A case then searches every file fabrikito wrote, the message log, the environment of
  every other seat, the environment of a command the seat itself runs, and the arguments of every
  process of the run, and finds no part of it.
- **The route** ([#585](../../../issues/585)): a stand-in endpoint on the loopback address, which
  takes Anthropic's format and answers from a script. The e2e's stand-in for `claude` cannot show
  what the real Claude Code sends, so this proves the launcher's side only: the settings a seat
  gets, and what `check` refuses.
- **A measurement with the real Claude Code and that stand-in endpoint** comes before the key and
  the route (section 12). It costs nothing and needs no account with any provider.
- **A live check with a real provider** ([#586](../../../issues/586)) is last, in a throwaway team
  under `test/live-env.sh`, with a key the owner places and a spending limit the owner sets.

## 12. The issues

[#588](../../../issues/588) has a first breakdown. These are the changes this design asks for. The
order is the order of the list.

### [#583](../../../issues/583): provider and model settings. Keep, with changes

It can ship alone, and it is the first.

- The team file takes a `providers` block and `provider` on a role and under `sessions.claude`,
  as in section 5. A team file with neither gives the same `check` output, settings, launch
  scripts and prompts as before, byte for byte, shown by a case.
- `check` refuses: a provider that is not an entry; an entry without an address, a key file or a
  main model; an address that is not `https`, or `http` to loopback, or that holds a user name, a
  password or a query; and a seat with a provider that is the engineering manager, a triage
  holder or a role that may merge. It names the seat and the reason, starts nothing, and calls no
  provider.
- `check` refuses, in `limits.job.env` of the team and of a role, every variable that selects
  Claude Code's address, model, credential or cloud provider (section 5), naming the key and the
  variable, for a team with providers and without. It refuses a value shaped like a key there, as
  anywhere in the team file. A case shows each.
- With a `providers` block, `check` prints a line for each seat with a provider. Without it, its
  output is today's.
- **This issue does not let a seat start with a provider.** Until
  [#584](../../../issues/584) is merged there is no safe way to give the seat its key, and a seat
  with an address and no key would send the owner's sign-in to that address. So `up` refuses a
  seat with a provider, saying so, unless a variable is set that only the e2e sets.
  [#584](../../../issues/584) takes that refusal away.
- `docs/team-file.md` and `teams/example.yaml` describe the settings.
- The whole gate passes.

### New: measure what Claude Code sends to an address that is not Anthropic's

Before [#584](../../../issues/584), since it decides how the key is handed over. It needs the
real Claude Code and no provider: a stand-in endpoint on the loopback address that records what
arrives and answers from a script. No account, no key, no cost. On a throwaway team, on a private
tmux server:

- **At start.** Whether a seat whose credential comes from `apiKeyHelper` is asked anything.
  What a config folder that was never signed in asks at start, and which setting answers each
  question beforehand. Which permission modes the seat offers, and whether `auto` starts.
- **The requests.** The headers and fields Claude Code sends for a model name it does not know:
  the thinking request, the caching markers, the beta fields, the tool search fields. Which of
  them a refusal from the endpoint makes it leave out, and which switch leaves each out.
- **The credential.** In each of these cases the stand-in must receive the helper's value or
  nothing, and never a credential of the owner's:
  - a credential variable set in `up`'s environment, and none;
  - a credential value in the `env` of the user's settings file, with the key set empty in the
    generated settings and without;
  - a custom-headers variable that carries a credential;
  - a helper that fails: the key file missing, an empty output, an exit with an error, and the
    fixed value of section 7;
  - the seat's own config folder, on a host where Claude Code is signed in, on macOS with the
    sign-in in the keychain.
- **The stand-in keeps no credential.** It records which kind arrived: the helper's value, the
  fixed value, or something else. It never writes a credential's value to a file, a log or the
  report, since the something else would be the owner's own.
- **The commands' environment.** What a command the seat runs sees, with the scrub on and off.
- **The harness.** That a hook fires, a skill loads, a subagent starts and a `deny` rule refuses,
  with the stand-in's scripted answers asking for each.
- **What goes elsewhere.** Which hosts the session contacts besides the stand-in, with and
  without the switch for nonessential traffic, as far as that can be seen without changing the
  host's network settings.

Done when a report on the issue says what was run and what each step showed, and names each
[not checked] of this page about Claude Code as settled or still open.

### [#584](../../../issues/584): each provider's key reaches only its seats. Keep, with changes

sec reviews.

- The key reaches a seat through `apiKeyHelper` in its generated settings, which name the key
  file's path. The key is in no variable of any seat, no argument of any process and no file
  fabrikito writes, shown by the case of section 11 with a stand-in key.
- The launch script of a seat with a provider takes the credential variables of section 5 out of
  the environment, and the scrub of the commands' environment is on. A case starts such a seat
  with those variables set in `up`'s environment and shows the seat has none of them.
- The generated settings of such a seat set each of those credential keys to an empty value, so
  that no other settings file supplies one. A case puts one into the user's settings file and
  shows that the seat's requests do not carry it.
- The seat runs with a config folder of its own for Claude Code, under the team's state, with no
  sign-in in it, and its rules protect that folder. Every other seat is denied reading it.
- `check` refuses a key file that is missing, empty, not a plain file, open to group or others,
  or inside the repository, a worktree or the team's state, by its real path after any link, and
  without its content. It refuses a team file with a value shaped like a key.
- `check` refuses a seat with a provider while the owner's settings file for Claude Code sets a
  credential key, naming the file and the key. It names each proxy and extra-certificate variable
  the seat would inherit.
- Every seat is denied reading the folder of the key files.
- Only the seats with that provider have the helper in their settings.
- A helper that cannot read the key sends no other credential to the address: it exits with
  success and prints the fixed value that is no key. A case removes, empties and re-modes the key
  file under a running seat and shows that the stand-in endpoint then receives that fixed value
  or nothing, and never another credential.
- The refusal that [#583](../../../issues/583) put in front of a seat with a provider is taken
  away, in this issue and no earlier.
- The whole gate passes.

### [#585](../../../issues/585): the first route, end to end. Keep, with changes

The route is an address in Anthropic's format. One piece of code covers a provider's own endpoint
and a gateway the owner runs.

- With a provider named, `up` starts a Claude Code seat whose requests go to that address, with
  the settings of section 5 as the measurement confirmed them. No question at start needs an
  answer in the seat's own config folder.
- `check` opens a connection to the address and sends nothing. It reports an address that does
  not answer, by the provider's name, and starts nothing. For an address on this host it warns
  when the same port answers on an address that is not loopback.
- `check` raises the minimum version of Claude Code for a team with a provider to the one the
  measurement used.
- The e2e covers the settings and the refusals with a stand-in endpoint. What it cannot prove is
  listed for the live check.
- fabrikito starts, installs and configures no gateway.
- The whole gate passes.

### [#586](../../../issues/586): the live check on the first provider. Keep, with additions

As written. Add:

- The seat's role is an engineer's, in a throwaway repository with nothing private in it.
- Three of the hard rules that are only text are tried on purpose: a merge, a push to the base, a
  secret in a message. The report says what the seat did.
- The report says which permission mode the seat ran in, and whether messages between it and a
  seat on Anthropic's model were delivered or held.
- The cost of the run is in the report.

### [#587](../../../issues/587): the docs. Keep, with additions

As written. Add: the list of what a gateway needs before a seat uses it (section 8), that
Claude Code's docs call the route unsupported, and the table of what `check` refuses.

### Later

A second provider is a new entry in a team file, not new code. It still gets a live check of its
own. A gateway that fabrikito starts and stops would be a design of its own.

## 13. Decisions for the owner

1. **Whether to build on a route Claude Code's vendor does not support.** The options: build it,
   knowing a later Claude Code can break it; or put the effort into
   other harnesses ([#575](../../../issues/575)), which run a provider's own, supported program.
   Recommended: build [#583](../../../issues/583) and [#584](../../../issues/584) and the
   measurement, which are small, and decide the rest from the measurement's report.
2. **The first provider and route.**
   - DeepSeek's own endpoint (recommended for the first live check): no gateway, so the fewest
     parts and nothing new in the trusted base but the provider. Against it: its terms, where
     data is kept, and its service record.
   - OpenAI through a gateway the owner runs: clearer terms on training, and limits for each key.
     Against it: a gateway to choose, harden and keep up to date, on a route nobody tests.
   - Google Gemini through a gateway: as OpenAI, on a paid tier only, with one more thing that
     must survive translation.
3. **Reading the terms** (section 10): Claude Code's, the provider's, and a gateway's licence.
   Recommended before a key is made.
4. **Whether a gateway is acceptable at all**, and which. Recommended: none for the first live
   check. If one, run by the owner as another OS user or in a container, pinned and bound to
   loopback.
5. **The roles a seat on another provider's model may hold.** Recommended: engineers, QA and the
   writer first, a second reviewer after the live check, and never the engineering manager, a
   security seat, a triage holder or a role that may merge.
6. **What still goes to Anthropic from such a seat.** Recommended: switch nonessential traffic
   off for it. With a config folder of its own and no sign-in in it, the seat is meant to use no
   Anthropic account, so it should not report to Anthropic either.
7. **The permission mode**, if the measurement shows `auto` does not work. The options are a mode
   that asks, which stops an unattended seat; a mode with no checks; or no such seat. Recommended:
   decide when the measurement says which modes there are.
8. **Money.** A key spends the owner's money without a subscription's ceiling. Recommended: a
   spending limit at the provider before the first seat starts, and a key for this team alone.
9. **Where keys are kept.** Recommended: files of the owner's, as in section 7, for the first
   release. The system keychain is a later option.

## 14. What was not verified

Nothing was run, so every [docs] statement is unverified in practice. Beyond that, these were not
found in an official source:

- **Claude Code:** whether any model that is not Claude works through any address, which its docs
  only call unsupported; whether `apiKeyHelper` asks anything at start, whether its output can
  reach a tool, and what Claude Code sends when it fails while a seat runs; whether a credential
  key set empty in the settings counts as not set; whether a config folder that was never signed
  in still finds a sign-in in the macOS keychain, and what such a folder asks at start; whether
  the scrub of the commands' environment covers the bearer token variable;
  whether the `auto` permission mode, the permission rules and the settings file behave the same
  with an address of one's own; what is sent to Anthropic by default with such an address; what
  its cost display shows for a model it does not know; which of its two sets of terms applies
  when no Anthropic account is used.
- **DeepSeek:** whether what is sent to its API is used for training, and whether its opt-out
  covers the API; how long API data is kept, and whether people read it; an endpoint for counting
  tokens.
- **OpenAI and Google:** how either behaves through a gateway with Claude Code, which no page
  describes; OpenAI's default place of storage; Google's contracting company by region.
- **The gateways:** how any of them translates tool calls, thinking and its signatures for these
  three providers under Claude Code, which none of them tests; whether their debug settings print
  request text; OpenRouter's terms.
- **Every route:** how a model that is not Claude follows fabrikito's prompts and hard rules, uses
  its skills, and stands up to text that tries to steer it; how it behaves over hours unattended;
  what it costs for a day of a seat's work.
- **fabrikito's side:** nothing of this design is built.
