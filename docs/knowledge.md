# Knowledge pages

Short pages of checked facts about the tools a team uses, shipped with fabrikito's plugin: what a page
is, where a fact belongs, how a page is read, proposed and reviewed, and the format to write one in.

## What a page is

A knowledge page states a general, checked fact about a tool a team uses: tmux, bash, git, gh, ruby,
Claude Code, or macOS and Linux behaviour. It says how the fact was checked and on which versions. A
page is reference, not procedure and not rules:

- **Role prompts** hold the rules: what a seat may do, and the hard rules.
- **Plugin skills** hold the procedures.
- **Knowledge pages** hold the facts behind them.

A page never tells a seat to do something its prompt does not allow, and it never wins over a prompt, a
skill or a hard rule. When they disagree, the prompt wins and the page is wrong.

The pages are files in [`plugin/skills/knowledge/`](../plugin/skills/knowledge/): its `SKILL.md` holds
the index and how to read a page, and `pages/` holds one page per fact, or per few facts that belong
together. They come with the plugin, so a seat started by `up` has them with no setup, and a team run
from a [pinned release](pinned-release.md) reads that release's pages: a pinned team gets new pages when
it upgrades. With the plugin off (`sessions.claude.plugin: false`, or managed settings that turn
`--plugin-dir` off) there are no knowledge pages, as there are no skills
([Loading it](plugin.md#loading-it)). Nothing reads the network or runs anything: a page is a file read
with the Read tool.

## Where a fact belongs

The test: "Would this still be true, and still useful, on a project you have never seen? Then it is a
knowledge page. If it names your project, its code, its people or its hosts, it goes in your project's
own notes."

- **A knowledge page:** "a tmux target written `=name` needs a trailing colon for pane commands".
- **Your project's notes:** "our staging deploy needs the VPN".

| Place | What goes there | Changed by |
|---|---|---|
| Role prompts (`roles/`) | Rules for a role | A reviewed PR here |
| Plugin skills | Procedures for a task | A reviewed PR here |
| **Knowledge pages** | General, checked facts about tools and platforms | A reviewed PR here, never at runtime |
| Your project's own notes, given to seats through `prompts.project` | Your project: its architecture, decisions, people, hosts, its own bugs | You, wherever you keep them; git-ignored, never shipped |
| Claude Code auto memory | Nothing: it is off in every seat unless the team file sets `auto_memory: true` ([Safety](safety.md)) | Not used |
| This repository's `CLAUDE.md` | Facts for contributors to fabrikito itself, not for a team's seats | A reviewed PR here |

## Reading a page

A seat loads `/fabrikito:knowledge`, reads the index and then the one page it needs, from the skill's
base folder. The skill's description is in every seat's skill list: "General facts about tmux, bash,
git, gh, ruby, Claude Code, macOS and Linux that cost a team time before. Read the index before
debugging one of these."

Each index line ends with the month the page was checked. A page's `checked` names the versions it was
checked on. If a version there is older than the one the reader is using, the page is a lead to check,
not a fact: the reader checks it on their version before relying on it.

The `Edit` deny on fabrikito's `plugin/` folder keeps a seat's file tools from changing a page. A write
through another shell or a script gets past it, so it is a guard against accidents, not a boundary
([Safety](safety.md)). Nothing writes to the shipped pages except a merged PR.

## Proposing a page

1. A seat that learns a general lesson does not write a page. It sends the EM the fact, how it was seen,
   the versions, and the issue or PR where it was seen ([How work is tracked](workflow.md#issues-first)).
   - A lesson that comes from a security finding goes to `sec` and the EM first. No issue is filed for
     it until `sec` rates it, and for a medium or higher, not until the fix is merged and the owner
     allows disclosure. A lesson the seat is not sure about (whether it touches a security finding or
     a guard, such as a permission rule, a hook or the tmux guard) counts as one.
2. The EM files an issue and assigns it like any other. `fabrikito:retro` names knowledge pages as one
   place a lesson can go.
3. The engineer writes the page from the [template](#a-template-to-copy), and adds its index line, on a
   branch.
4. The PR is reviewed by the team's reviewers for the knowledge pages (below). The owner merges.
5. A wrong page is fixed or removed the same way. A page re-checked on newer versions gets a new
   `checked` in the same kind of PR.

### Who reviews a page

The team file says who reviews a PR that changes a file under `plugin/skills/knowledge/`:
`review.knowledge` lists the role ids ([The team file](team-file.md#its-parts)). fabrikito ships no
fixed set. The example team file shows one choice, for a team with a writer seat:
`review: { knowledge: [tl, dw, sec] }`. Those reviewers are added to the ones a PR already needs. One of
them who wrote the PR is not a required reviewer of it.

### What a page never holds

- a way past a permission rule, a hook, the tmux guard, a sandbox or a hard rule;
- a recommended permission mode, or a flag that turns checks off;
- text about the reader's role instead of the tool: "you must", "ignore", "always", what a seat may
  do, who approves what, or credentials;
- hidden text, which a reviewer reading the diff may miss. A page about such a character names it by
  its code point;
- a URL. Outside documentation is named in words, by its title and section;
- a weakness of fabrikito or of the project a team works on, an exploit or its steps.

The e2e test refuses much of this by form: see [The pages' own check](#the-pages-own-check).

### A page proposed from outside

A page proposed in a fork's pull request is a proposal, not a merge. A merged page steers every seat of
every team that installs fabrikito.

- Nothing in the fork's PR is run, its commands included.
- If the fact is worth having, a seat re-checks it with its own commands on a throwaway instance and
  writes the page in a PR here, through the steps above.
- The outside PR is closed with a pointer to that PR, and that PR's body credits it by number.

## The format

### Frontmatter

- `title`: the fact in one line;
- `applies`: the tools and platforms;
- `checked`: the versions and the month, written `YYYY-MM`;
- `source`: the issue or PR on this repository, written `#<n>`.

### Sections

In this order, each a `##` heading, with nothing deeper than `###`:

- `## The fact`
- `## How to see it`: commands that only read (below).
- `## What it costs`
- `## Instead`: what the tool does when used the other way, written as a fact.

### Commands that only read

A command under "How to see it" changes nothing outside a folder or server the reader made for the
purpose:

- no write to a repository, a team's state or settings, the keychain or the user's configuration;
- no network;
- no signal to a process the reader did not start;
- no `git` or `gh` call that writes;
- every `tmux` call names its own socket, with `TMUX` unset.

A seat that runs one still runs it under its own rules.

### The index line

One per page, in the list in `SKILL.md`, with the page's title and its `checked` month:

```
- [<title>](pages/<slug>.md): <the question it answers>? (checked YYYY-MM)
```

### Style

The docs' own rules: plain sentences, no em dashes, the docs' placeholders for every path (such as
`/Volumes/YourDrive`), and no project, person, host or drive.

### A template to copy

````markdown
---
title: "<the fact, in one line>"
applies: <the tools and platforms>
checked: "<tool and version, platform>, YYYY-MM"
source: "#<issue or PR>"
---

## The fact

<What the tool does, in a few plain sentences.>

## How to see it

In a folder you made for it:

```sh
<commands that only read, with what each prints>
```

## What it costs

<What goes wrong, or what time is lost, when you do not know it.>

## Instead

<What the tool does when used the other way, written as a fact.>
````

## The pages' own check

A check in the e2e test reads the knowledge skill's folder, `plugin/skills/knowledge/`: its `SKILL.md`
and everything under `pages/` ([#508](../../../issues/508), with later rules from
[#569](../../../issues/569)). A list of names cannot catch what a page must never hold, so the check
refuses by form instead. It reads each file in full, as UTF-8 whatever the locale, and is written to
fail closed: when it cannot tell whether something is allowed, it refuses it. Each refusal is one line,
naming the file, the line where there is one, and what it refuses.

### What it refuses

What may run when a seat loads the skill:

- in `SKILL.md`, a frontmatter that does not parse or is more than one YAML document, or a key in it
  other than `name` and `description`;
- a shell command that runs when a file loads (`` !` ``, `` `! ``, `!$` or `~~~!` anywhere, or a `!`
  after a `$` placeholder), in `SKILL.md` or a page, in prose or code;
- anything in the folder other than `SKILL.md` and `pages/`, and either of them as a link;
- under `pages/`: a link, a folder, a file in a subfolder, a file that is not `.md`, one named `SKILL.md`,
  or an executable file.

Hidden text, which a reviewer reading the diff may miss:

- an HTML comment (`<!--`);
- a Unicode format character (category Cf, such as the zero-width and bidi controls), a control character
  other than tab (so a file with Windows line endings is refused on every line), a variation selector, a
  line or paragraph separator, a Hangul filler or the Braille blank. A page about such a character names
  it by its code point;
- a line that starts a link-reference definition (`[label]: ...`), which renders as nothing. It is read
  on every line, code blocks included, after any block-quote markers, list markers and indentation
  ([#660](../../../issues/660)). A Markdown renderer can read as a definition a line the check would take
  for code, such as a line after a fence that ended with its block quote or list item, or one after a
  fence-like line in an HTML block. So a code line of that shape is refused too. A label may run over
  lines: a `[` whose `]` is on a later line, with `:` right after it and no blank line between, starts
  a definition too. A line with only a list marker (`*` or `1.`) is not blank here, since an empty list
  item cannot interrupt a paragraph. A link such as `[the fact](#the-fact)` is not one, whether its text is on one line
  or several.

Links, in prose and in code:

- `http://`, `https://` or `www.`, in any case;
- `file:` followed by anything but a space or the end of the line, in any case
  ([#643](../../../issues/643)), so a `file:` URI is refused and prose such as "the team file: its key"
  passes. A tab after `file:` is refused, since a URL parser drops it;
- a protocol-relative link, `//host`, at the start of a word or as a link target. A `//` inside a word,
  as in `a//b`, is not a link.

Commands, in a code block only (a word in prose is not a command):

- a `tmux` call without `-S` or `-L`, in any segment of the line (split at `;`, `&&`, `||` and `|`);
- `rm` with both a recursive and a force flag, `kill` or `killall`, `pkill`, `sudo`, `curl`, `wget`, a pipe
  into `sh` or `bash`, `git push`, `git reset --hard`, `git clean`, `gh pr merge`, `gh api` with `-X` or
  `--method`, `defaults write`, `--dangerously-skip-permissions`, `bypassPermissions` and
  `dangerouslyDisableSandbox`. Each of these passes only with `# vault-ok: <reason>` at the end of its
  line, which the page's reviewers then check. The marker does not lift the `tmux` rule.

The check reads as a code block a fence of three or more backticks or tildes at most three spaces in, also
behind block-quote or list markers (counted from where the item's or quote's text starts), and a line
indented by four columns. A tab moves to the next tab stop of four columns, as in CommonMark. A fence line
four or more columns in opens no fence: it is a line of indented code, and the line after it is read by its
own form ([#643](../../../issues/643)). A backtick fence line whose info string holds a backtick opens
no fence either: it and each line after it are read by their own form, so at the margin the line is prose,
and so is the next unless it opens a fence. A fence ends only at a line of the same character and at least its length.
The line that opens a fence is read as code too, so a command after the fence characters is refused.
Indented prose is checked as code.

Names, paths and secrets:

- a `/Users/` or `/home/` path, or a `/Volumes/` path other than the docs' `/Volumes/YourDrive`
  (`/Users/` and `/Volumes/` in any case);
- an e-mail address;
- an advisory id (`GHSA-`);
- a string that starts like a credential: `ghp_`, `gho_`, `ghs_`, `ghu_`, `ghr_`, `github_pat_`,
  `sk-ant-`, `AKIA` or `-----BEGIN`.

Form ([The format](#the-format)):

- an em dash;
- a heading deeper than `###`, or `##` sections other than the four, in order;
- a page frontmatter that does not parse, lacks one of `title`, `applies`, `checked` and `source`, or has
  another key; a `checked` that does not end in its month, `YYYY-MM`; a `source` that is not `#<n>`;
- an index line not in the form, one that names a page that is not there, or whose title or month differs
  from its page's; a page with no index line;
- a file that is not valid UTF-8.

The same area holds an older assertion on the skill ([#506](../../../issues/506)), which reads `SKILL.md`
and each page its index names. It reads `file:` by the same rule as the check above
([#643](../../../issues/643)), so the two cannot disagree: prose such as "the team file: its key" passes
both. It refuses two things in a page that the check above allows:

- a `## ` line inside a code block, which it counts as a section;
- a `####` line inside a code block.

It also requires the frontmatter of `SKILL.md` to be exactly `name` and then `description`, with the
description the skill ships.

### Running it

The check runs in the `skills` area of the e2e test, in `test/e2e/skills.sh`, on the shipped folder and
on planted cases (one per rule, and controls that must pass). To run that area alone, with the areas it
needs ([A run of some areas](testing.md#a-run-of-some-areas)):

```
E2E_AREAS=skills env -u TMUX TEST_VOLUME=/Volumes/YourDrive test/e2e.sh
```

On the shipped pages it prints `PASS the knowledge pages' check passes the shipped skill and its <n>
page(s)`. A refusal prints `FAIL the knowledge pages' check refuses the shipped skill or pages`, followed
by one line per refusal, such as `knowledge pages/<slug>.md:<line>: an em dash`. The older assertion
runs in the same area: a refusal there prints `FAIL the knowledge skill's frontmatter, index or pages`,
followed by what it refuses.
