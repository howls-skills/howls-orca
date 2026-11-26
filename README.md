# howls-orca

Plugin chứa skill **`pm-orca`** — vai PM của bộ **howls-team**, kênh thực thi chính bằng terminal **Orca** ([stablyai/orca](https://github.com/stablyai/orca), app desktop + CLI `orca`) cho `pm-orchestrate` (howls-pm). Một run (một epic) là một tab Orca: pane gốc là PM kiêm BA (tự viết SRS, design, `DESIGN.md`; không mở pane BA), còn Dev, Tester, DevOps mỗi vai một pane split trong tab đó (agy hoặc codex), hoặc một subagent claude của pane gốc khi cả hai hết quota; tab mới chỉ khi làm epic khác. `pm-herdr` (howls-herdr) đã deprecated, chỉ còn sửa lỗi.

## Yêu cầu

- App Orca ≥ 1.4 đã cài (CLI nằm trong app: `/Applications/Orca.app/Contents/Resources/bin/orca`; không cần trên PATH).
- `jq`, `git`; CLI provider `agy` / `codex` và tool account `howl` (thiếu cặp nào thì `pane.sh pick` bỏ qua provider đó).
- Pane gốc (PM) chạy claude, trong hay ngoài Orca đều được. claude chỉ là pane gốc và subagent của nó, không bao giờ có pane worker.
- Khuyên cài cùng howls-pm, howls-ba, howls-dev, howls-tester, howls-devops.

## Cửa vào

- **User chọn `executor: pm-orca`** ở câu hỏi executor của pm-orchestrate (mỗi run đều hỏi; cần Orca đang chạy): bước BA do pane gốc tự làm, mọi bước giao cho Dev / Tester / DevOps chạy bằng pane Orca; hết bước 4 trả khối `### Return — orca <slug>`.
- **"làm PM", "điều phối team", "chạy team orca", "pm-orca", "howls-orca"** → nạp `pm-orchestrate` với `executor: pm-orca`.
- **Gọi thẳng dev** ("dev làm X", "giao dev …"): mục 3 của [SKILL.md](SKILL.md), tuỳ chọn thêm tester song song.

## Provider

Pane worker chỉ chạy agy hoặc codex; claude không bao giờ có pane: khi agy và codex đều hết quota cho việc cần làm, cùng brief đó được giao cho một subagent claude của pane gốc (tool `Agent`, model theo bảng tier của `pm-orchestrate` `references/delegation.md`: dễ `sonnet`, vừa / khó `opus`, tester `sonnet`). Mọi vai, mọi task dùng chung thứ tự agy > codex > claude, chỉ sang provider kế khi mọi account của provider hiện tại hết quota. Quota quyết định, không phải PM: `scripts/pane.sh pick <gemini|claude>` đọc `howl agy quota` / `howl gpt quota` theo nhóm model cần dùng (`claude` = opus / sonnet cho pane tester và plan task khó; `gemini` = flash cho mọi việc khác), đi theo `fallback` và `accounts` của `.howl/orca.yaml`, in provider + account phải dùng; `pane.sh open --pick` kiểm lại và từ chối account khác. Pane dừng vì lỗi quota mà `howl agy quota` chưa báo thì đánh dấu account đó hết bằng `pick --out`. agy: task dễ / vừa và phần code của task khó dùng Gemini flash bản mới nhất; plan task khó dùng opus → sonnet, không bao giờ về flash; vai tester dùng sonnet (khoá `models.<provider>.tester`). Lỗi 503 / hết capacity: thử model kế trong danh sách của tier, hết model thì `pick --out` sang provider kế. Cấu hình ở `.howl/orca.yaml`.

## Dùng gì của Orca, không dùng gì

| Việc | Cách làm |
|---|---|
| Chọn provider + account | `scripts/pane.sh pick <gemini\|claude>`: đọc quota mọi account theo `fallback`, in `PROVIDER=agy\|codex ACCOUNT=<a>`, `PROVIDER=claude ACCOUNT=subagent` (giao subagent, không mở pane) hoặc `PROVIDER=none`; `--out` đánh dấu account hết quota (lưu ở `~/.howl/quota/`) |
| Mở worker | `scripts/pane.sh open --pick <nhóm>`: kiểm quota lại, từ chối `--cmd` sai provider / account; `orca terminal split` trong tab của run (`terminal create` chỉ khi PM chạy ngoài Orca), tự thử lại khi split timeout hoặc khi tab chưa mount (mở bằng CLI không focus), chờ agent sẵn sàng, đặt nhãn pane |
| Giao + chờ | `scripts/pane.sh send` chạy nền: gửi prompt, chỉ chờ `tui-idle` khi Orca báo lượt đã bắt đầu; hết chờ mà chưa có `STATUS:` và màn hình có lỗi provider thì trả `RESULT=provider:quota\|capacity`. Nhiều brief xử lý cùng nhau chạy chung một lệnh nền. `send --clear` đưa agent của pane sang hội thoại mới trước khi gửi (agy: `/clear`): dùng cho mọi brief mới, trừ khi brief nối tiếp việc pane vừa làm |
| Cỡ brief | Pane làm nối tiếp từng lượt (agy flash khoảng 10 giây mỗi lượt), nên brief càng nhiều mục càng lâu. Brief có nhiều mục độc lập (tài liệu cần rà, module cần test) được chia nhóm khoảng 10 phút, mỗi nhóm một pane chạy song song tới `MAX_PARALLEL_DEVS` / `MAX_PARALLEL_TESTERS`; code của một task không chia ra nhiều pane |
| PM chết vì lỗi API | `scripts/pane.sh watchdog "$ORCA_PANE_KEY"` chạy nền (PM trong Orca): thấy `API Error` ở cuối màn hình pane PM và màn hình đứng yên thì gửi một câu để PM đọc lại ledger và chạy tiếp |
| Sau khi Orca khởi động lại | `scripts/pane.sh find <tabId>:<leafId>`: tìm lại handle (kể cả pane của tab chưa mount), thử đưa tab lên màn hình, phát hiện pane mồ côi |
| Trình duyệt (mọi vai) | Trình duyệt nhúng của Orca, tab riêng của worker, profile riêng của dự án (`howl-<project>`, không bao giờ `default`); không mở trình duyệt ngoài, không chrome-devtools hay MCP trình duyệt khác; Playwright chỉ khi brief ghi `Browser: playwright`. Google Sheets dùng chung: chỉ lọc trong filter view riêng, không đổi filter / sort chung. Luật tester ở `conventions.md` mục 3 của howls-tester |
| URL app chạy local | `orca ports` |
| Worktree | `git worktree` ở `.howl/.wt/<slug>-dev-k`; repo đăng ký với Orca, bật hiện worktree ngoài |
| Account | `howl` theo từng pane, do `pane.sh pick` chọn |

Không dùng `orca orchestration` (state nằm trong runtime Orca, không vào git; worker phải tự gọi CLI), `orca agent launch` / `orca worktree create --agent` (mở tab riêng, không nhận account theo pane, cờ bypass hay `--add-dir`), `orca account select` (chọn theo host, không theo pane), `orca artifacts share` / `orca skills share` (tạo link công khai).

## Chạy thử sau khi nâng Orca

Orca tự cập nhật thường xuyên và JSON của CLI có thể đổi. Sau mỗi lần nâng bản (hoặc sửa `scripts/pane.sh`), chạy một vòng trọn trong repo nháp:

1. Phase 0 (khối 0.2 của SKILL.md), mở `dev-1` bằng `pane.sh open`.
2. Giao một brief `T-01` nhỏ có unit test bằng `pane.sh send` → `STATUS: DONE` → kiểm diff → merge.
3. Mở pane `app - local` chạy một trang tĩnh, lấy URL bằng `orca ports`.
4. Mở `tester-1`, brief dùng trình duyệt Orca với profile riêng, ra một ảnh bằng chứng khoanh đỏ.
5. Chép output JSON thật của `split` / `send` / `wait` / `terminal list` vào `tests/fixtures/`, chạy `bash scripts/pane.sh --self-check`, dọn pane + worktree, ghi bản Orca đã kiểm vào CHANGELOG.

## Cài

```bash
# từ repo howls-skills-marketplace (github.com/howls-skills/howls-skills-marketplace)
bash install.sh --main agy --workers codex,claude --scope user
```

Chi tiết vận hành: [SKILL.md](SKILL.md), [references/orca-ops.md](references/orca-ops.md), [references/providers.md](references/providers.md).
