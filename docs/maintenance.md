# Commit style and template updates

## Commit style

This project uses `commit_style=gitmoji` for commit subjects, PR titles and final squash
subjects. Use one Unicode emoji followed by a space and an English imperative summary,
for example `🐛 Reject expired sessions`. The small category list is in `AGENTS.md`. Keep the summary descriptive by itself.
The `ship-a-change` skill carries the final PR title into the squash commit on `main`.
This convention does not automate versions or changelogs.

To use messages without emojis, run `copier update --defaults --data commit_style=plain` from a
clean worktree; to opt into emojis, use `--data commit_style=gitmoji`. Commit the saved answer in
`.copier-answers.yml` together with the generated instructions. Later updates keep that choice.
Older projects without the answer take `gitmoji`; pass `--data commit_style=plain` on their first
update to preserve plain messages. Existing commits are never rewritten.

## Template updates

This project was generated with [Copier](https://copier.readthedocs.io) from `full-stack-blueprint`.
To take later improvements: commit or stash your work, run `copier update --defaults`, resolve
conflicts, then `make setup && make check`. The template's release notes say what each version
changes (its repository is `_src_path` in `.copier-answers.yml`).

An update rewrites the lines the template improved and keeps your changes around them; it leaves
conflict markers only where both changed the same lines. Who owns what:

| | Files | On an update |
| --- | --- | --- |
| Yours alone | `project.mk` (your make targets and check steps); the lines between `<!-- project:start -->` and `<!-- project:end -->` in `README.md` and `AGENTS.md`; every file you add (routes, migrations, tests, screens, skills, pages in `docs/`) | Never touched, never a conflict. |
| The template's | The rest of `README.md` and `AGENTS.md`, the `Makefile`, `scripts/`, `.github/`, the skills in `.agents/skills/` it shipped, the pages of `docs/` it generated and the deploy files | Brought up to date. Put what is yours in the places above instead of editing these: an edit here conflicts when the template changes the same lines. |
| Shared | The code the project grows from (`backend/src/`, `frontend/src/`, the tests) and the dependency lists | Merged. The example route and page are meant to be replaced; raise a dependency's range only when the code needs it. |

Switching between `sessions` and database-backed `oidc` requires a data migration after either
sign-in schema has been applied. Before running setup or deploying, restore previously applied
migration files from Git and remove the newly generated, unapplied sign-in bootstrap. Write a
new forward migration that preserves account IDs and references. Rehearse account mapping,
credential enrollment or revocation, and rollback on a restored copy of the database. See
[Switching sign-in modes with existing accounts](https://github.com/ebotiab/full-stack-blueprint/blob/main/docs/choosing-your-options.md#switching-sign-in-modes-with-existing-accounts).
