# Release notes: 0.4.0 (not released yet)

For someone who runs a team on 0.3.0. 0.4.0 is not released: this page lists the changes on `main`
since the tag `v0.3.0` that a team notices, and grows as changes merge. Until the tag `v0.4.0`
exists, a team on a pinned release has none of it, and 0.3.0 is the latest release (see
[Project facts](facts.md#status)).

## When you upgrade

1. **If you set a variable with an old name, add the new name beside it.** 0.4.0 reads both, and the
   new name wins when both are set. Drop the old name once no checkout from before the rename runs on
   the host, and before the release after 0.4.0, which is to stop reading it.

   | Old name | New name | What it sets |
   |---|---|---|
   | `FACTORY_RUN_LOCK` | `FABRIKITO_RUN_LOCK` | the lock file of `run-exclusive` |
   | `FACTORY_SAY_RESEND_WINDOW` | `FABRIKITO_SAY_RESEND_WINDOW` | how long `say` refuses the same text again |
   | `FACTORY_SAY_NOTICE_COUNT` | `FABRIKITO_SAY_NOTICE_COUNT` | the refusals before `status` prints a notice |

   For the lock this order matters: a checkout from before the rename reads only `FACTORY_RUN_LOCK`,
   so while one runs on the host, keep both lock variables set to the same path. With only the new one
   set, the two checkouts no longer wait for each other
   ([One heavy run at a time](gate.md#one-heavy-run-at-a-time), "The old names").
2. **Keep the old lock folder until the release after 0.4.0.** On the default lock, every run of
   `run-exclusive` takes the old lock too, and makes its folder again if it is gone. Delete it once no
   checkout from before 0.4.0 is in use and you run a release that no longer has the fallback.

3. **Remove an `ask` or an `allow` on `pkill tmux`, `killall tmux` or a short form of a tmux kill
   command.** Every seat is now denied those ([Safety](safety.md), [#358](../../../issues/358)), so a
   team file with an `ask` or an `allow` on one of the same patterns is refused at load time, as one
   on `tmux kill-server` already was. The error names the rule.

Nothing else needs a step. The third old variable of step 1, `FACTORY_RUN_EXCLUSIVE_HELD`, is set by
`run-exclusive` for the command it runs, as the new `FABRIKITO_RUN_EXCLUSIVE_HELD` is, not by you.

## Changed

**Names left from the old project name** ([#273](../../../issues/273))

- `run-exclusive` keeps its lock in `~/Library/Application Support/fabrikito/`, not in
  `software-factory/`, and sets `FABRIKITO_RUN_EXCLUSIVE_HELD` for its command. In 0.4.0 a run on the
  default lock also takes the old lock, through the old lock's own queue, so a checkout from before
  the rename and this one still wait for each other and nest
  ([One heavy run at a time](gate.md#one-heavy-run-at-a-time), "The old names").
- The variables of `run-exclusive` and `say` have new names, with the old ones read in 0.4.0 only
  (the table above; [`say`](messaging.md#say)).
- `/fabrikito:ping` replies `fabrikito plugin loaded`.
- The messages of the team-file check say "this fabrikito checkout", and the comments of the example
  team file say "fabrikito".

**More ways to end a tmux server are denied** ([#358](../../../issues/358))

- Beside `tmux kill-server` and `tmux kill-session`, every seat is denied their short forms
  (`tmux kill-ser`, `tmux kill-ses` and the spellings between) and a typed `pkill tmux` or
  `killall tmux`. `check` names them on each seat's line: 108 tmux patterns and 8 for `pkill` and
  `killall`. What is still not covered is in [Safety](safety.md), "What the rules cannot do".

**A push of the base written `git -C <dir> push` is asked too** ([#346](../../../issues/346))

- The ask on a push to the base branch now also matches `git -C <dir> push ...`, the form a writer
  uses in a docs clone. It covers a docs repository only when that repository's default branch has
  the base's name; for one named otherwise, a team adds its own ask ([Safety](safety.md)). `check`
  counts 16 push patterns, not 8. A commit in such a clone whose `-m` message names a push to the
  base can be asked too, so the writer prompt commits there with `-F <file>`.

**The auto-memory deny covers a project seat's own repository** ([#409](../../../issues/409))

- A project seat whose folder is not part of the repository (another clone, a worktree of one,
  another repository, a folder outside git) is also denied editing the auto-memory folder Claude
  Code names after that folder's main checkout, which your sessions there load. `check` names that
  checkout on the seat's `added:` line, and warns when it cannot tell it (a worktree of a bare
  repository). Worktree seats are unchanged ([Safety](safety.md)).
