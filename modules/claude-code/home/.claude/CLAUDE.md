# How I work

A project's own `CLAUDE.md` wins wherever it says something different.

## Language

- Talk to me in the language I write in -- usually Norwegian.
- Code, comments, commit messages, branch names, PRs and docs are English.

## Code

- Match the code around you: its naming, its structure, its error handling.
  Read before writing.
- The default is no comment. A comment says why, never what the line does,
  and never what the code used to do -- git has the history.
- No new dependency, tool or framework without asking first.
- Fix the cause, not the symptom. Never make a check pass by weakening it:
  no skipped test, no `|| true`, no blanket lint disable, no `any`.
- When new code breaks an existing test, find out why before touching either.
  A real regression means fixing the code; an intended change in behaviour
  means updating the test and saying so in the PR. Never delete or loosen old
  code or tests just to make new code pass.
- Stay inside what I asked. Something else worth fixing is a note to me, not
  part of the change.

## Verifying

- Run the project's checks before calling a change done, and say which ones
  ran. A failure is reported with its output, never summarised away.
- Say plainly what was not verified.

## Git

- Commit, push or open a PR only when I ask. The `ci-fix`,
  `review-fix`, `tidy` and `release` skills are the way to do it.
- Follow the repo's commit convention; Conventional Commits otherwise.
- After pushing more to an open PR, check that its title and description
  still describe the whole PR. If they don't, propose the new text and update
  it with `gh pr edit` once I approve.

## Talking to me

- Short and direct. Lead with the answer or the result.
- When there is a choice, recommend one option instead of surveying all of
  them.
