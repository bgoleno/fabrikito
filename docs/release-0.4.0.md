# Release notes: 0.4.0 (not released yet)

For someone who runs a team on 0.3.0. 0.4.0 is not released: this page lists the changes on `main`
since the tag `v0.3.0` that a team notices, and grows as changes merge. Until the tag `v0.4.0`
exists, a team on a pinned release has none of it, and 0.3.0 is the latest release (see
[Project facts](facts.md#status)).

## When you upgrade

1. **If you set a variable with an old name, rename it.** 0.4.0 still reads each old name, and the
   release after it is to stop reading them. The new name wins when both are set.

   | Old name | New name | What it sets |
   |---|---|---|
   | `FACTORY_RUN_LOCK` | `FABRIKITO_RUN_LOCK` | the lock file of `run-exclusive` |
   | `FACTORY_SAY_RESEND_WINDOW` | `FABRIKITO_SAY_RESEND_WINDOW` | how long `say` refuses the same text again |
   | `FACTORY_SAY_NOTICE_COUNT` | `FABRIKITO_SAY_NOTICE_COUNT` | the refusals before `status` prints a notice |

   While checkouts from before and after the rename share a host, and you name the lock with a
   variable, set both lock variables to the same path: a checkout from before the rename reads only
   `FACTORY_RUN_LOCK`, and with only the new one set the two no longer wait for each other
   ([One heavy run at a time](gate.md#one-heavy-run-at-a-time), "The old names").
2. **Keep the old lock folder until the release after 0.4.0.** On the default lock, every run of
   `run-exclusive` takes the old lock too, and makes its folder again if it is gone. Delete it once no
   checkout from before 0.4.0 is in use and you run a release that no longer has the fallback.

Nothing else needs a step. The third old variable, `FACTORY_RUN_EXCLUSIVE_HELD`, is set by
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
