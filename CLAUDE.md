# howls-orca

Plugin `howls-orca` (repo + thư mục giữ tên này) chứa một skill tên `pm-orca` (`SKILL.md` ở gốc, `name: pm-orca`); marketplace `howls-skills` ở repo riêng: https://scm.howlpendragon.io.vn/howls-skills/howls-skills.git.

## Nguồn version

- `SKILL.md` frontmatter → `metadata.version`.
- Sau khi release: sync `version` của entry `howls-orca` trong `.claude-plugin/marketplace.json` của repo marketplace.

## Quy tắc bump version + changelog (bắt buộc)

- Mọi commit sửa nội dung ⇒ cùng commit đó nâng version + thêm mục `CHANGELOG.md`. Không bump khi chỉ sửa `CLAUDE.md`, `.gitignore`.
- Semver: patch = fix, docs, refactor không đổi hành vi; minor = thêm skill/reference/flag/tính năng, đổi hành vi tương thích ngược; major = đổi schema JSON, tên config/env, tên skill, flag CLI, hành vi mặc định.
- Nhiều thay đổi một commit ⇒ lấy mức cao nhất, bump một lần.
- Mục changelog: `## [x.y.z] - YYYY-MM-DD` (ngày hôm nay, ISO), nhóm `### Added / Changed / Fixed / Removed`, mỗi dòng nói việc gì thay đổi cho người dùng.
- Sau khi commit: `git tag v<version>`.
- Commit message theo Conventional Commits, tiếng Việt.

## Quy ước

- Tên skill theo hiến pháp của `pm-evolve` (howls-pm): `<vai>-<chức năng>`; skill này là `pm-orca`, plugin/repo vẫn là `howls-orca`. Giữ "howls-orca" trong câu kích hoạt.
- Skill các vai được tham chiếu theo tên mới: `ba-srs`, `ba-design`, `dev-codemap`, `dev-implement`, `dev-bugfix`, `dev-review`, `dev-docs`, `tester-testcase`, `tester-run`, `tester-evidence`, `tester-report`, `devops-pipeline`, `devops-deploy`, `devops-release`, `devops-monitor`, `pm-orchestrate`.
- Không ghi cứng tên model: chọn từ `agy models` theo số version.
