## Branches

Before creating any new branch, including in a worktree, always run `git fetch origin dev` and confirm it succeeds.
Start the branch from the freshly fetched `origin/dev` unless the user explicitly requests a different base.

## Blood

Before working on Blood code, read the **blood** skill bundled with the toolchain pinned in `package.blood`, even if it is missing from the session's skill list.
Use `~/.blood/toolchains/v<version>/share/skill/SKILL.md` or `~/.blood/default/share/skill/SKILL.md` when the default matches the pin.
For a standalone installation, look for `share/skill/SKILL.md` beside the resolved `blood` executable.
Use `export PATH="$HOME/.blood/bin:$PATH"` if the default installation is missing from PATH.

Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
For local builds and tests use `tools/blood-queue` in place of `blood` to share one compiler slot across this clone's Git worktrees. It forwards arguments, output and exit status. Guides and source inspection can run directly.
- While iterating, batch affected test files in one command, e.g. `tools/blood-queue test src/editor/model_tests.blood`. Use the relevant Python suite for bridge or packaging edits.
- For a shared checkout, have one agent run the full checks on the integrated edits. Other agents report focused results and any blocked tests. Avoid copying incomplete trees just to compile them.
- After Blood edits run `tools/blood-queue check` and `tools/blood-queue test` (both auto-sync disk). Before finishing app changes also run `tools/blood-queue lint` and `tools/blood-queue build --release -o scratch`. Each independent PR needs its own applicable checks. Reuse the built `./scratch` for repeated benchmarks.

## Layout

Scratch is one Blood package rooted at `package.blood`. See [the source map](src/README.md).
Keep `namespace scratch` in feature folders under `src/` and place `*_tests.blood` beside the code they exercise.
Run commands from the repository root so tests can read `docs/` and `Demos/`.
The icon generator has its own package in `tools/icon/`.
