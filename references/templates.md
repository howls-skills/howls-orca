# Mẫu file của PM

Mọi `<...>` thay bằng giá trị thật, đường dẫn tuyệt đối. `<TEAM>` = `<ROOT>/.howl/orca/<slug>`. SRS, design, task plan, ledger là của `ba-srs`, `ba-design`, `pm-orchestrate`; định dạng batch bug / fix là của `handoff.md` trong `pm-orchestrate` — không có mẫu ở đây, brief chép nguyên văn phần cần. Plan của worker: mẫu trong `<TEAM>/worker.md`.

## 1. Brief — `<TEAM>/briefs/<ID>.md` (≤ 30 dòng)

```markdown
# Brief <ID> → <pane>
- Vai: <ba | dev | tester | devops> · Worktree / branch: <đường dẫn> / <branch | không>
- Ranh giới vai: <ô "Không làm" của vai trong bảng Roles của pm-orchestrate>
- Chuẩn bị: <git merge feat/<slug> | không có>
- Quy trình: <chỉ plan → ghi <file plan>, STATUS: PLAN_READY → chờ PM "Plan duyệt" → thực hiện | thực hiện ngay>
- Mục tiêu: <1 câu — ý định của user>
- Việc: <task chép nguyên văn từ task plan | yêu cầu user nguyên văn (cửa c) | dòng batch bug giao | feature cần test>
- SRS / design: <ROOT>/.howl/ba/srs/<slug>.md §<n> · <ROOT>/.howl/ba/design/<slug>.md §<n> | không có
- Skill: <tên skill> (provider đã nạp sẵn; + override `<skill>-x-*` nếu có) · file: <đường dẫn SKILL.md trong <TEAM>/skills.tsv>
- Dự phòng: <chỉ khi skill thiếu: mục Fallback của pm-orchestrate cho vai này>
- Điểm vào: <file:symbol PM đã khảo sát> (không bao giờ ghi cho tester)
- App: <URL môi trường test | lệnh chạy local> (tester, devops)
- Batch: <bug-NN cấp cho tester | bug-NN + fix-NN cho dev | fix-NN cho retest> + định dạng chép từ handoff.md
- Được phép sửa: <file/thư mục>
- Không được sửa: <...>
- Definition of Done: <tiêu chí + lệnh phải chạy xanh + dòng report bắt buộc>
- Output: <TEAM>/<reports|reviews>/<ID>.md — dòng cuối là STATUS
```

ID theo vai:

| ID | Pane | Skill | Quy trình | Ghi chú |
|---|---|---|---|---|
| `BA-SRS`, `BA-DESIGN` | ba | `ba-srs`, `ba-design` | ngay | `.howl/ba/srs/<slug>.md`, `.howl/ba/design/<slug>.md`, `status: draft` |
| `T-nn` | dev-k | `dev-implement` | `hard` / schema / API → chỉ plan, plan ở `<ROOT>/.howl/dev/plans/T-nn.md`; `easy` / `medium` → ngay | mode `deferred` (mặc định) \| `strict`; DoD: `TEST-FIRST:` / `COVERAGE:` (`RED:` / `GREEN:` khi `strict`), `C1: <n>% \| statement-only` |
| `REVIEW-T-nn` | dev-k ≠ người code | `dev-review review` | ngay | cwd `<ROOT>`, chỉ đọc; review `git -C <ROOT> diff <merge-base>..<merge commit>` + `<TEAM>/reports/T-nn.md`; không chạy lint / test; chỉ ghi `<TEAM>/reviews/REVIEW-T-nn.md` |
| `FIX-NN` | dev-k | `dev-bugfix batch bug-NN` | tier task gốc `hard` → chỉ plan; còn lại → ngay | ghi `<ROOT>/.howl/dev/fixes/fix-NN.md`, `answers: bug-NN`; brief kèm lịch sử batch |
| `TC-<module>` | tester-k | `tester-testcase` | ngay | mức `happy \| normal \| carefully` từ `## Team`; chỉ SRS + design; cửa (c) không SRS → từ yêu cầu user, ghi `source: request` |
| `RUN-<feature>` | tester-k | `tester-run`, `tester-evidence` | ngay | App + số batch `bug-NN` do PM cấp |
| `RETEST-NN` | tester-k | `tester-run retest fix-NN` | ngay | cập nhật Status batch bug |
| `REPORT` | tester-1 | `tester-report` | ngay | gom mọi module → kết luận nghiệm thu |
| `DOCS` | dev-1 | `dev-docs` | ngay | cwd `<ROOT>`, CHANGELOG `[Unreleased]` |
| `OPS-PIPE` | devops | `devops-pipeline` | chỉ plan | gate lint / build / unit + C1 |
| `OPS-ENV`, `OPS-DEPLOY-<feature>` | devops | `devops-deploy`, `devops-monitor` | ngay | chỉ môi trường test |
| `OPS-RELEASE` | devops | `devops-release` | ngay | cwd `<ROOT>`; prod, push, tag chỉ khi user xác nhận |

## 2. Config — `<TEAM>/config.md`

```markdown
# Config — <slug>
- DOC_LANG: <...>
- Lệnh: lint `<…>` · typecheck `<…>` · build `<…>` · test `<…>` · coverage `<…>` (từ `.howl/config.yaml` `commands:` hoặc repo; không có → `pending`)
- Môi trường test: `<envs.test.url | local: <lệnh chạy app>>`
- Provider (`.howl/orca.yaml`): thứ tự `<agy > codex > claude>` cho mọi vai · model theo tier của provider đang dùng: easy `<…>` · medium `<…>` · hard plan `<…>`
- Account: agy `<acct, … | không có>` · codex `<…>` · claude `<…>`
- Team: tester `off | happy | normal | carefully` · devops `on | off`
- Task plan: <ROOT>/.howl/pm/plans/<slug>.md | không có (cửa c) · Ledger: <ROOT>/.howl/pm/runs/<slug>.md | board.md
- SRS: <ROOT>/.howl/ba/srs/<slug>.md | không có · Design: <ROOT>/.howl/ba/design/<slug>.md | không có
```

## 3. Board — `<TEAM>/board.md`

```markdown
# Board — <slug>
Bước: <flow.md 1–6 | cửa c> | Wave: <n> | Cửa vào: pm-orchestrate | gọi thẳng dev | Cập nhật: <thời gian>

## Panes
| Pane ID | Nhãn | Vai | Provider | Model | Account | Trạng thái |
|---------|------|-----|----------|-------|---------|------------|
| <P_PM> | pm - <provider> <model> - <account> | pm | <provider> | <model> | <account> | open |

## Background
| Tác vụ | Pane | Bắt đầu | Hạn timeout | Trạng thái |
|--------|------|---------|-------------|------------|

## Batches
| Bug batch | Tester | Giao dev | Fix batch | Retest | Trạng thái |
|-----------|--------|----------|-----------|--------|------------|
| bug-01 | tester-1 | dev-2 | fix-01 | RETEST-01 | open n · verified n · reopened n |

## Tasks (chỉ khi không có ledger pm-orchestrate)
| Task | Pane | Tier | Status | Plan round |
|------|------|------|--------|------------|
Status: TODO → PLANNING → PLAN_APPROVED → IN_PROGRESS → DONE → MERGED (sai phạm vi / merge lỗi → CHANGES)

## Approvals (plan worker và quyền đã duyệt thay user)

## Decisions (câu trả lời của user, đổi account, kết quả spike)
```

Nhãn pane: `<role> - <model> - <account>`. Trạng thái pane: open | closed. Tác vụ nền = ID brief + bước (plan | làm | wait); trạng thái running | returned | timeout.
