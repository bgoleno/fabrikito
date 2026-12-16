---
title: "`gh pr checks --json startedAt` gives a queued check the time it was created, not the time it started"
applies: gh, GitHub Actions
checked: "gh 2.106.1 on checks from GitHub Actions jobs on hosted runners, read while a job was queued and again once it ran; the job's two times read again from the REST API, 2026-12"
source: "#716"
---

## The fact

For a check that comes from a GitHub Actions job, `gh pr checks --json startedAt` prints a time
in each state it was read in: queued, in progress and finished. While the job waits for a runner
(`state` is `QUEUED`), `startedAt` is the time the job was created. When the job starts, the value
changes to the time it started.

Seen on six jobs of one workflow run, created in the same second: all six had the same `startedAt`
while queued. Four of them then showed a time 3 to 5 seconds later. The two that had to wait for a
runner showed a time 4 minutes 9 seconds and 4 minutes 12 seconds later.

The REST API's object for a workflow job keeps the two apart, as `created_at` and `started_at`.

`completedAt` of a check that has not finished is not empty: it is the zero time,
`0001-01-01T00:00:00Z`.

Not checked: a check that does not come from a GitHub Actions job (a check run an app made, a
commit status), and what the REST API gives as `started_at` while the job is still queued.

## How to see it

There is no command to run here: each reading is a `gh` call that reads from GitHub, so it needs the
network. Two readings were `gh pr checks <number> --json name,state,startedAt,completedAt` on one
pull request, the first while one of its jobs waited for a runner and the second once that job ran.
The third was the REST API's object for that job, `repos/<owner>/<repo>/actions/jobs/<job id>`, read
with `gh api` after the job ended. None of them changes anything on GitHub.

What they gave for that job, named `probe (4)`:

- 3 seconds after the jobs were created: `state` `QUEUED`, `startedAt` `2026-12-16T08:07:27Z`,
  `completedAt` `0001-01-01T00:00:00Z`;
- about 5 minutes later: `state` `IN_PROGRESS`, `startedAt` `2026-12-16T08:11:36Z`, `completedAt`
  `0001-01-01T00:00:00Z`;
- the job object: `created_at` `2026-12-16T08:07:27Z`, `started_at` `2026-12-16T08:11:36Z`.

## What it costs

A measurement of how long a job waited for a runner that reads `startedAt` while the job is queued
gets the time it was created. The wait comes out as nothing, however long the job then waits. A
duration worked out from the `completedAt` of a check that has not finished starts from the year 1.

## Instead

`startedAt` read once `state` is no longer `QUEUED` is the time the job started. The REST API's job
object, read after the job has started, gives the wait itself: `started_at` less `created_at`.
