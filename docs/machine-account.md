# A machine account for the seats

By default a team's seats run `gh` and `git` as whoever is signed in to `gh` on the host, which is
usually the owner. Every PR, comment and push then comes from the owner's own login, and the seats
hold the owner's rights on every repository that login can reach. This page shows how to run the seats
under a separate GitHub machine account instead (`your-bot` below, next to your own `your-login`), what
you must do yourself, and what changes for merging.

## Why a separate account

- **The history tells you and the seats apart.** PRs, comments and pushes come from `your-bot`; what
  comes from `your-login` is yours.
- **The seats hold a collaborator's rights, not yours,** as long as your own GitHub credentials are out
  of their reach ([Keep your credentials out of the seats' reach](#keep-your-credentials-out-of-the-seats-reach)).
  On a repository owned by a personal account, GitHub has two levels: the owner and collaborators. A
  collaborator can push and can create, merge and close pull requests; changing the repository's
  settings is the owner's. Today seats act with the owner's rights ([Safety](safety.md), under "What the
  rules cannot do").
- **The team's reach is the account's.** The token reaches only the repositories `your-bot` is invited
  to. Removing the collaborator, or revoking the token, cuts the team off in one step.
- **The checks that read "the seats' login" stop counting your own text as a seat's.** See
  [What changes](#what-changes).

## GitHub's rules for a machine account

From GitHub's Terms of Service (Account requirements):

- A machine account is an account used only for automated tasks. You may keep one free machine account
  in addition to your free personal account.
- A human creates it: the person who sets it up accepts the terms for it, gives it a valid e-mail
  address, and is responsible for what it does.

It is an ordinary user account otherwise. Turn on two-factor authentication for it: GitHub requires it
of the accounts it selects as code contributors, and this account holds push access to your
repositories.

## The token

### A classic token, not a fine-grained one

GitHub's documentation lists what fine-grained personal access tokens cannot do yet. Two of the gaps
are exactly this setup:

- a fine-grained token cannot be used to contribute to a repository where the user is an outside or
  repository collaborator, which is what `your-bot` is on a repository `your-login` owns;
- a fine-grained token cannot reach a Project owned by a user account, such as a board `your-login`
  owns.

Each fine-grained token is also limited to the resources of one user or one organization. So the seats
need a classic personal access token.

### Its scopes

- `repo`: the repositories, their issues and PRs;
- `project`: read and write the Project board;
- `read:org` and `gist`: the GitHub CLI requires these of a token given to `gh auth login --with-token`;
- `workflow`: only if seats change files under `.github/workflows`.

A classic `repo` scope reaches every repository the account can reach. That is why `your-bot` is invited
only to the team's repositories, and why it should be an account of its own, not one you use for
anything else. Give the token an expiry, and note the date: when it expires, every seat's `gh` and
`git` call fails to authenticate until you replace it.

### A file, not an environment variable

Hand the token to `gh` from a file that only you can read, never through an environment variable:

```
gh auth login --with-token < <the token file>
gh auth setup-git
```

`gh` stores it as its credentials for github.com (`gh auth status` shows the account, and where its
token is kept), and `gh auth setup-git` makes `git` use `gh` for its HTTPS credentials. Keep the token
itself in your password manager, and remove the file once `gh` has it.

An environment variable is the wrong place: `GH_TOKEN` and `GITHUB_TOKEN` take precedence over the
credentials `gh` has stored, and every process a seat starts inherits the variable.

## Your steps

Only you can do these: GitHub requires a human to create the account, and each invitation is sent from
`your-login`.

1. **Create the account.** In a private browser window, sign up with an e-mail address you control, and
   a name that says it is a bot. Turn on two-factor authentication, and keep the recovery codes in your
   password manager.
2. **Invite it,** from `your-login`:
   - to the code repository: the repository's Settings, Collaborators, Add people;
   - to each other repository the team works in, such as a knowledge vault repository or a repository in
     `repo.docs_repos` ([The team file](team-file.md)), the same way. Leave out any repository the seats
     should not touch, such as one that holds deployment settings;
   - to the project board: the board's Settings, Manage access, invite a collaborator, with the Write role;
   - to each draft security advisory the team works on: open the advisory and add the account under
     Collaborators. An advisory's collaborators can push to its temporary private fork.
3. **Accept the invitations,** signed in as `your-bot` (its notifications page, or the e-mails it gets).
4. **Create the token,** signed in as `your-bot`: Settings, Developer settings, Personal access tokens,
   Tokens (classic), with the scopes above.
5. **Sign the host's `gh` in as `your-bot`,** with the two commands above, on the host where the seats
   run. Then `gh api user --jq .login` prints `your-bot`.
6. **Set the commit author,** if commits should carry the account's name: `user.name` and `user.email`
   in the repository's git config, with the account's no-reply address from its e-mail settings. The
   token decides who pushes; these decide whose name a commit carries.
7. **Check it from a seat.** In a seat's shell (or a shell started the way the seats are), run
   `gh auth status`: it must name `your-bot` as the active account for github.com, with its token
   stored by `gh`, not taken from `GH_TOKEN` or `GITHUB_TOKEN`. Then `git remote -v` in each seat's
   worktree must show `https://` remotes.

## Keep your credentials out of the seats' reach

The seats run as your OS user, so a GitHub credential of yours that this OS user can read acts as you
from a seat too. Three common ones undo the separation without any sign:

- **A `gh` signed in as `your-login` in the seats' configuration.** `gh` can hold several accounts for a
  host, with one active, and keeps them in its configuration folder (`GH_CONFIG_DIR`, by default
  `~/.config/gh`). Every process of your OS user that does not set `GH_CONFIG_DIR` reads the same one.
  Running `gh auth login` as `your-login` there adds your account to the configuration every seat reads
  and can make it the active one; `gh auth switch` to `your-login` does make it active. Either way the
  seats then act as you. To use `gh` as yourself, use the PR page in a browser, another OS user or
  host, or a `gh` with a configuration folder of its own:
  `GH_CONFIG_DIR=<a folder of its own> gh auth login`, and the same `GH_CONFIG_DIR` on each later call.
- **An SSH remote.** `gh auth setup-git` makes `git` use `gh` as its credential helper, which serves
  HTTPS. A remote written `git@github.com:...` does not use it: `git` pushes with the SSH key it finds,
  your own if it is yours. Keep the seats' remotes on HTTPS, or give `your-bot` an SSH key of its own
  and leave the seats none of yours.
- **Your own `GH_TOKEN` or `GITHUB_TOKEN`** in the shell or profile that starts the seats. Either one
  takes precedence over the `your-bot` login `gh` has stored, so a token of yours there makes every
  seat act as you.

Less common ones work the same way: an `ssh-agent` holding your key that a seat reaches through
`SSH_AUTH_SOCK`, or your github.com login in `~/.netrc` or in git's own credential store, which `git`
may use before `gh` (not tested).

Step 7 checks for the three above from a seat: `gh auth status` names the active account and where its
token comes from, and `git remote -v` shows an SSH remote. It does not look for the less common ones.
The limit: a machine account keeps the seats from acting as
you by accident, and keeps the history apart. It is no boundary against a seat that sets out to use a
credential of yours that its OS user can read.

## What changes

- **The seats' login.** Several checks read the login of the account the seats use, from
  `gh api user --jq .login`: the merge procedure ([`fabrikito:merge-train`](../plugin/skills/merge-train/SKILL.md))
  counts a verdict, a security marker or a merge gate comment only when that login wrote it, and stops
  on a PR that another login wrote or pushed to, until you approve it; `fabrikito:start-task` reads the
  merge gate comment the same way, and the shared prompt has every seat check a PR's author against it
  before running anything from the PR. That login becomes `your-bot`. Your own comments are no longer
  read as a seat's: the merge procedure lists them and never counts them.
- **Who merges.** A collaborator can merge a pull request. What is meant to stop `your-bot` is a ruleset
  on the base branch with the **Restrict updates** rule, with only the repository admin role (yours) on
  its bypass list. GitHub's documentation words that rule as who "can push to" the branch; it does not
  say that merging a pull request counts. Check it once, before relying on it: with the ruleset on, sign
  in to GitHub as `your-bot` in a private browser window and open one of its open pull requests. The
  merge button must refuse to merge. If it offers to merge, click nothing: the rule does not stop
  `your-bot` on your repository, so this setup does not hold there.
  With the rule holding, the engineering manager does not merge. You type
  `/fabrikito:merge-train <n> --dry-run` in its session (only the owner starts that skill); it runs every
  check and reports `would merge #<n> at <head>`. You then merge that PR at that head, from the PR page,
  or with `gh pr merge <n> --merge --match-head-commit <head>` from a `gh` that is yours alone
  ([Keep your credentials out of the seats' reach](#keep-your-credentials-out-of-the-seats-reach)). A
  dry run posts no merge gate comment.
- **The other options:**
  - *A bypass that reaches the machine account.* GitHub's bypass list takes roles, teams and apps, not a
    single user, and its mode "For pull requests only" lets an actor merge through a PR while still
    refusing its direct pushes. GitHub's documentation lists the roles the list may name, but does not
    say which of them a collaborator on a repository owned by a personal account holds, so whether a
    role entry reaches `your-bot` there is not stated. Confirm it before relying on it: in your
    repository's own ruleset form, and with the browser check above, which here must show the opposite
    result: signed in as `your-bot`, the merge button of its pull request offers to merge (click
    nothing). If it does, the engineering manager merges as today;
    the bypass is open to every seat's token, and a role on the list covers every collaborator who holds
    it.
  - *An organization.* Moving the repositories to a GitHub organization makes fine-grained tokens and
    finer repository roles possible. It moves the repositories, so it is a change of its own.

## When to switch

At the start of a work period, with no PR open. A PR opened under `your-login` and reviewed or merged
under `your-bot` mixes two logins: the merge procedure reads one login, so it would refuse that PR as
another account's, and count none of its earlier verdicts.
