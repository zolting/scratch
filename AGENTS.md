## Blood

Before working on Blood code, read the **blood** skill bundled with the toolchain pinned in `package.blood`, even if it is missing from the session's skill list.
Use `~/.blood/toolchains/v<version>/share/skill/SKILL.md` or `~/.blood/default/share/skill/SKILL.md` when the default matches the pin.
For a standalone installation, look for `share/skill/SKILL.md` beside the resolved `blood` executable.
Use `export PATH="$HOME/.blood/bin:$PATH"` if the default installation is missing from PATH.

Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
Run `blood check` and `blood test` after edits (both auto-sync disk).
Run `blood lint` and `blood build --release -o scratch` before finishing app changes.

## Layout

Scratch is one Blood package rooted at `package.blood`. See [the source map](src/README.md).
Keep `namespace scratch` in feature folders under `src/` and place `*_tests.blood` beside the code they exercise.
Run commands from the repository root so tests can read `docs/` and `Demos/`.
The icon generator has its own package in `tools/icon/`.
