# howls-orca

Plugin chứa skill **`pm-orca`** — vai PM của bộ **howls-team**, kênh thực thi bằng terminal **Orca** ([stablyai/orca](https://github.com/stablyai/orca), app desktop + CLI `orca`) cho `pm-orchestrate` (howls-pm). Cùng vai, workflow, brief và giao thức worker với [`pm-herdr`](https://scm.howlpendragon.io.vn/howls-skills/howls-herdr); chỉ khác kênh: một run (một epic) là một tab Orca, mỗi vai là một pane split trong tab đó; tab mới chỉ khi làm epic khác.

Chọn kênh nào: đang ngồi trong Herdr → `pm-herdr`. Muốn giao diện Orca (diff, app mobile, nhiều worktree một cửa sổ) → `pm-orca`.

## Yêu cầu

- App Orca ≥ 1.4 đã cài (CLI nằm trong app: `/Applications/Orca.app/Contents/Resources/bin/orca`; không cần trên PATH).
- `jq`, `git`; CLI provider (`agy` / `codex` / `claude`) và tool account (`hag` / `hcx` / `hcc`).
- Pane gốc (PM) chạy claude, trong hay ngoài Orca đều được.
- Khuyên cài cùng howls-pm, howls-ba, howls-dev, howls-tester, howls-devops.

## Cửa vào

- **User chọn `executor: pm-orca`** ở câu hỏi executor của pm-orchestrate (mỗi run đều hỏi; cần Orca đang chạy): mọi bước giao vai chạy bằng terminal Orca; hết bước 4 trả khối `### Return — orca <slug>`.
- **"chạy team orca", "pm-orca", "howls-orca"** → nạp `pm-orchestrate` với `executor: pm-orca`.
- **Gọi thẳng dev qua orca** ("giao dev qua orca …"): như cửa (c) của `pm-herdr`.

## Provider

Như `pm-herdr`: mọi vai, mọi task dùng chung thứ tự agy > codex > claude, chỉ sang provider kế khi mọi account của provider hiện tại hết quota (`hag` / `hcx` / `hcc`). agy: task dễ / vừa dùng Gemini 3.8, plan task khó dùng opus → sonnet, hết quota mới về Gemini 3.8. Cấu hình ở `.howl/orca.yaml`.

## Khác `pm-herdr`

| | pm-herdr | pm-orca |
|---|---|---|
| Mở worker | `herdr pane split` + `herdr agent start` | `orca terminal split --terminal <pane neo> --command 'cd <cwd> && …'` trong tab của run (`terminal create` chỉ để tạo tab cho một run khi PM chạy ngoài Orca) |
| Giao + chờ | `herdr agent prompt --wait` | `orca terminal send --enter --wait-submit` + `orca terminal wait --for tui-idle` (nền) |
| Hộp thoại | trạng thái `blocked` | `blockedReason` trong kết quả `wait` |
| Worktree | `.howl/.wt/<slug>-dev-k` (git) | như trái; repo đăng ký với Orca, bật hiện worktree ngoài |
| Cấu hình, thư mục team | `.howl/herdr.yaml`, `.howl/herdr/<slug>/` | `.howl/orca.yaml`, `.howl/orca/<slug>/` |
| Pane gốc | claude, codex, agy | claude |

**Trạng thái 0.1.0: thử nghiệm.** Vòng task đầy đủ với agy chưa chạy trọn (app Orca 1.4.257 tự khởi động lại giữa lượt); xem mục Hạn chế trong [CHANGELOG.md](CHANGELOG.md).

Không dùng `orca orchestration` (mailbox, còn experimental), `orca worktree create`, `orca agent launch`, `orca account select`.

## Cài

```bash
npx skills add https://scm.howlpendragon.io.vn/howls-skills/howls-orca.git -g -a claude-code -y
```

Chi tiết vận hành: [SKILL.md](SKILL.md), [references/orca-ops.md](references/orca-ops.md), [references/providers.md](references/providers.md).
