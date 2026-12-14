# howls-orca

Plugin `howls-orca` (repo + directory keep this name) contains one skill named `pm-orca` (`SKILL.md` at the root, `name: pm-orca`); the `howls-skills` marketplace lives in its own repo: https://github.com/howls-skills/howls-skills-marketplace (backup on scm.howlpendragon.io.vn). Skills are installed with that repo's `install.sh`.

## Version source

- `SKILL.md` frontmatter → `metadata.version`.
- After a release: sync the `version` of the `howls-orca` entry in `.claude-plugin/marketplace.json` of the marketplace repo.

## Version bump + changelog rules (mandatory)

- Every commit that changes content ⇒ the same commit bumps the version and adds a `CHANGELOG.md` entry. No bump when only `CLAUDE.md` or `.gitignore` changes.
- Semver: patch = fix, docs, refactor with no behaviour change; minor = new skill/reference/flag/feature, backward-compatible behaviour change; major = changing a JSON schema, a config/env name, the skill name, a CLI flag, or default behaviour.
- Several changes in one commit ⇒ take the highest level, bump once.
- Changelog entry: `## [x.y.z] - YYYY-MM-DD` (today, ISO), groups `### Added / Changed / Fixed / Removed`, each line says what changed for the user.
- Before committing: `bash scripts/pane.sh --self-check`, `bash scripts/merge.sh --self-check`, `bash scripts/init.sh --self-check` and `bash scripts/cleanup.sh --self-check`. After an Orca upgrade or a change to `scripts/pane.sh`: rerun the round-trip in the README section "Chạy thử sau khi nâng Orca", refresh `scripts/fixtures/*.json` from the real output and record the Orca version in the changelog.
- After committing: `git tag v<version>`.
- Commit messages follow Conventional Commits, in Vietnamese.

## Conventions

- Skill content (SKILL.md, references, assets, script comments) and CLAUDE.md in English; README + CHANGELOG follow DOC_LANG (Vietnamese, full diacritics). Documents a worker produces in a project follow that project's `DOC_LANG`.
- Skill names follow the `pm-evolve` constitution (howls-pm): `<role>-<function>`; this skill is `pm-orca`, the plugin/repo stays `howls-orca`. Keep "howls-orca" in the trigger phrases, and keep the Vietnamese trigger phrases in the description.
- Role skills are referenced by name: `ba-srs`, `ba-design`, `ba-ui`, `dev-codemap`, `dev-implement`, `dev-bugfix`, `dev-review`, `dev-docs`, `tester-testcase`, `tester-run`, `tester-evidence`, `tester-report`, `devops-pipeline`, `devops-deploy`, `devops-release`, `devops-monitor`, `pm-orchestrate`.
- Never hard-code model names: pick from `agy models` by version number.
- Orca JSON shapes are parsed only in `scripts/pane.sh`; SKILL.md and references call the script instead of repeating `jq` paths.
