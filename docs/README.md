# Documentation

Reference documentation for fabrikito. The [README](../README.md) introduces the project.

| Page | Read it to |
|---|---|
| [How it works](how-it-works.md) | See how the parts fit together: what `up` does, what a seat is made of, the hooks, how seats talk, the gate, progress notes, what the state folder holds and moving a team to another host, and the plugin skills. |
| [Commands](commands.md) | Install and run a team: requirements, every `fabrikito` command and option, which team file is used, throwaway teams, and the iTerm view. |
| [The team file](team-file.md) | Set up a team: what each part of the team file does, what is checked when it loads, and how a new worktree is prepared (`repo.copy`, `repo.bootstrap`). Every key is documented in [`teams/example.yaml`](../teams/example.yaml). |
| [Right-sizing a team](right-sizing.md) | Decide how many seats to run, set effort and model per seat, and see what a team costs. |
| [The fabrikito plugin](plugin.md) | See how fabrikito's skills reach every seat, which skills run only when typed, and how the plugin is loaded and protected. |
| [Knowledge pages](knowledge.md) | See what a knowledge page is and where a fact belongs (a page, a prompt, a skill or your project's notes), how a seat reads one, how a page is proposed and reviewed, the format and template to write one, and what the pages' own check refuses. |
| [How work is tracked](workflow.md) | See the issues-first rule, how a seat's progress note is kept and shown back at every start, and how a security point found in a review holds a merge until `sec` clears it. |
| [The gate](gate.md) | See how a seat with `gate_on_stop` is held to the repository's gate when it stops with uncommitted work, and what the gate does not catch. |
| [A rented Linux host](rented-linux-host.md) | Run a team on a Linux machine you rent for a period of work and destroy after: what persists on a volume of its own, credentials kept in memory only, attaching over ssh, starting and ending a period, and hardening the host. |
| [Pinned releases](pinned-release.md) | Run a team from a checkout of its own, fixed at a release, so changes here do not reach its running seats: the one-time move of its state, a rolling upgrade, and removing an old release. |
| [Messaging](messaging.md) | See how seats message each other: which messages Claude Code holds, what `say` checks before it types into a seat, the kickoff, and the format of the message log. |
| [Safety](safety.md) | See what the generated permission rules cover (protected files, the base-branch push ask, the message log, other teams' state, auto memory) and what they cannot do. |
| [A machine account for the seats](machine-account.md) | Run a team's seats under a separate GitHub machine account: GitHub's rules for one, the token it needs and where it goes, your steps, what changes for merging, and when to switch. |
| [Updating Claude Code](updating-claude-code.md) | Update Claude Code on a running team: why seats run the team's own copy of claude, how to update, and how to remove old copies. |
| [Project facts](facts.md) | Describe the project elsewhere (a site, a talk) without overclaiming: checked statements on what it is, what it does, what it needs, the safety model, known limits and status, each with its source. |
| [Release notes: 0.3.0](release-0.3.0.md) | Upgrade from 0.2.0: what to do first, what is new, what changed, and the limits this release leaves. |
| [Release notes: 0.4.0](release-0.4.0.md) | The latest release. Upgrade from 0.3.0: the steps to take when you upgrade, what is new and what changed, by area, and the limits this release leaves. |
| [Release notes: 0.5.0](release-0.5.0.md) | Not released yet: what has changed on `main` since 0.4.0, growing as changes merge. |
| [Design: running fabrikito on a Linux host](design-linux.md) | Read the design for Linux hosts, approved and being built: what differs from macOS, what each part does there, and the issues that build it. |
| [Design: Claude Code seats on other providers' models](design-other-models.md) | Read the proposed design for a Claude Code seat that uses a model of OpenAI, Google Gemini or DeepSeek: the routes to each, what a team file names, where a key lives, what is lost, what a gateway sees, the terms to read, and the issues that would build it. |
| [Design: one team on several hosts](design-distributed-teams.md) | Read the proposed design for a team whose seats run on several hosts: the protocol between hosts, identity in the team file, the directory, status, the central message log and usage. Its [decision log](design-distributed-teams-decisions.md) gives each decision's options and reasons. |
| [Design: seats on other agent harnesses](design-other-harnesses.md) | Read the proposed design for teams whose seats do not all run Claude Code: the harnesses considered, how a seat names its harness, what each command does for it, which rules and guards are kept or lost, mixed teams, and the issues that would build it. |
| [Testing](testing.md) | Run a live test on a private tmux server, and run, extend or read the end-to-end test. |
| [Troubleshooting](troubleshooting.md) | Find what you see (an error, a refused message, a silent seat) and what to do about it. |
