# Provider: agy · codex · claude

Pane gốc (PM) chạy claude; pane worker chạy provider nào cũng được. Mọi vai, mọi task dùng chung một thứ tự provider (agy > codex > claude) đọc từ `<ROOT>/.howl/orca.yaml`; file này ghi cách khởi động, chọn account, đọc quota và nơi provider tự nạp skill.

## 1. Cấu hình `<ROOT>/.howl/orca.yaml` (track git)

Phase 0 tạo với mặc định dưới đây nếu chưa có, báo user một dòng; user sửa theo dự án.

```yaml
fallback: [agy, codex, claude]      # mọi vai, mọi task: provider đầu tiên còn quota; chỉ sang provider kế khi MỌI account của provider hiện tại hết quota
accounts:                           # thứ tự ưu tiên account; auto = `hag list` / `hcx list` / `hcc list`
  agy: auto
  codex: auto
  claude: auto
models:                             # tier → model; hard = model lập plan task hard và vai ba (danh sách = thứ tự thử), code task hard dùng medium
  agy:    { easy: auto-flash, medium: auto-flash, hard: [auto-opus, auto-sonnet, auto-flash] }
  codex:  { easy: auto, medium: auto, hard: auto }
  claude: { easy: sonnet, medium: sonnet, hard: opus }
```

- Tier theo vai: tester → `easy`; devops, review → `medium`; ba → `hard` (chỉ viết tài liệu nên cả SRS / design dùng model lập plan); dev theo tier task (`easy` / `medium` / `hard` plan → `medium` code).
- agy: `auto-flash` = bản `gemini-*-flash-high` version lớn nhất (Gemini 3.8 hiện tại); `auto-opus` / `auto-sonnet` = bản opus / sonnet version lớn nhất trong `agy models` (khối 0.2 của SKILL.md). Opus / sonnet của agy chỉ dùng để lập plan task `hard` và cho vai `ba`; tier `easy`, `medium` và code task `hard` luôn dùng `auto-flash`.
- File cũ còn khoá `roles:` (provider theo vai, đã bỏ): bỏ qua khoá đó, báo user một dòng.
- `auto` (codex): không truyền `-m`, dùng model mặc định của codex.

## 2. Bảng provider

| | agy | codex | claude |
|---|---|---|---|
| Lệnh trong `--command` (sau `eval` account) | `command agy` | `command codex` | `command claude` |
| Cờ | `--model <m> --dangerously-skip-permissions --add-dir <dir>` | `[-m <m>] --dangerously-bypass-approvals-and-sandbox` | `--model <m> --dangerously-skip-permissions --add-dir <dir>` |
| Chọn account (đầu `--command`) | `eval "$(hag env <acct>)"` | `eval "$(hcx env <acct>)"` | `eval "$(hcc env <acct>)"` |
| Quota | `hag quota` — % **còn lại** (5h, weekly), theo nhóm model | `hcx quota` — % **đã dùng** (5h, 7d) | `hcc quota` — % **đã dùng** (5h, 7d) |
| Còn quota khi | > 0% còn lại cả 5h và weekly của nhóm cần | < 100% đã dùng cả 5h và 7d | < 100% đã dùng cả 5h và 7d |
| Skill global | `~/.gemini/config/skills.json` → `~/.agents/skills` (mục 4) | `~/.agents/skills` (codex đọc trực tiếp) hoặc `~/.codex/skills` | `~/.claude/skills` |
| Skill project | `<repo>/.agents/skills` | `<repo>/.agents/skills` | `<repo>/.claude/skills` (symlink) |

Nhóm quota agy: flash → "Gemini Models"; opus, sonnet → "Claude and GPT models" (chung một nhóm). `hag quota` không in nhóm nào thì coi nhóm đó còn quota.

## 3. Chọn provider + account + model cho một pane

Kiểm quota trước mỗi lần mở pane: `hag quota` (agy), `hcx quota` (codex), `hcc quota` (claude). Đổi account bằng `eval "$(hag|hcx|hcc env <acct>)"`.

1. Provider = phần tử đầu của `fallback` còn ít nhất một account có quota cho model cần. Mặc định agy > codex > claude, áp cho mọi vai và mọi task.
2. Account = account đầu tiên trong `accounts.<provider>` còn quota (bảng mục 2) cho nhóm model cần.
3. agy, lập plan task `hard` và mọi brief của vai `ba` — đi theo danh sách `models.agy.hard`: `auto-opus`, rồi `auto-sonnet`, trên bất kỳ account agy nào còn quota nhóm "Claude and GPT models" (xét hết mọi account trước khi hạ model). Nhóm này hết ở mọi account agy → `auto-flash` (Gemini 3.8), vẫn là agy, chưa đổi provider. Ghi lần hạ model vào `## Decisions`.
4. agy, tier `easy` / `medium` và code task `hard`: `auto-flash`; không tiêu quota opus / sonnet.
5. CHỈ đổi provider khi mọi account của provider hiện tại hết quota cho việc cần: agy hết → codex; codex hết → claude; dùng model cùng tier của provider mới.
6. Hết mọi provider → dừng giao việc mới, báo user giờ reset sớm nhất.
7. Ghi provider + account + model vào bảng Panes; mỗi lần đổi (lý do, từ → sang) vào `## Decisions` của `board.md`.

Hết quota giữa chừng (lệnh chờ về mà file output thiếu `STATUS:`, màn hình báo quota / rate limit / usage limit / resource exhausted): đọc màn hình xác nhận → thoát agent về shell → chọn lại theo bước 1–5 → gửi vào cùng pane `eval "$(<tool> env <acct mới>)" && command <cli> <cờ>` (orca-ops.md mục 3), đổi nhãn bằng `terminal set-pane-title` → giao "Đọc <TEAM>/worker.md, brief <file>[, plan đã duyệt <file>], tiếp tục từ trạng thái worktree hiện tại". Không reset worktree.

## 4. Skill: cài một lần, mọi provider tự nạp

Cài bộ howls-team bằng `npx skills` cho cả ba provider:

```bash
# global (bản gốc ~/.agents/skills, agy + codex đọc ở đây; claude dùng plugin hoặc symlink ~/.claude/skills)
npx skills add https://scm.howlpendragon.io.vn/howls-skills/<repo>.git -g -a claude-code -a codex -a antigravity-cli -y
# hoặc project (bản gốc <repo>/.agents/skills; symlink <repo>/.claude/skills)
npx skills add https://scm.howlpendragon.io.vn/howls-skills/<repo>.git -a claude-code -a codex -a antigravity-cli -y
```

agy không đọc `~/.gemini/antigravity-cli/skills` (thư mục `npx skills -g` ghi cho agy). Skill global cho agy: tạo một lần

```bash
printf '{"entries":[{"path":"%s/.agents/skills"}]}\n' "$HOME" > ~/.gemini/config/skills.json
```

`~/.gemini/config` dùng chung cho mọi account `hag`; `~/.claude/skills` dùng chung qua `hcc`; `~/.codex/skills` dùng chung qua `hcx`.

Skill dự án do `pm-evolve` sinh (`<core>-x-*`, `<vai>-x-*`): bản gốc `<repo>/.agents/skills/<tên>/` + symlink `<repo>/.claude/skills/<tên>` → cả ba provider tự nạp. Worktree `<ROOT>/.howl/.wt/<slug>-dev-k` checkout cùng hai thư mục này.

Mọi pane thấy toàn bộ skill howls-team (không lọc theo vai): brief ghi đúng tên skill của vai, `worker.md` cấm dùng skill vai khác.

## 5. Shell của pane

`--command` chạy trong shell tương tác của user (zsh), nên alias và function của user có hiệu lực: `claude`, `codex`, `agy` có thể đã bị bọc (thêm cờ, ép account). Luôn gọi `command <cli>` để chạy đúng binary với đúng cờ ở mục 2 và đúng account vừa `eval`. Không dùng `orca account select`: nó đổi account mặc định của cả app, không theo từng pane, và chỉ có claude / codex.
