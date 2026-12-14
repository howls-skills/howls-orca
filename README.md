# howls-orca

Plugin chứa skill **`pm-orca`** — vai PM của bộ **howls-team** chạy trên terminal **Orca** ([stablyai/orca](https://github.com/stablyai/orca), app desktop + CLI `orca`). Claude (pane gốc) làm rõ quyết định, điều phối khám phá chung (`context.md`), duyệt cổng và quản lý Frontier DAG; **BA chạy trên pane `agy` model Neon (`auto-neon`)**; dev / tester / devops chạy trên pane agy / codex hoặc muse headless; script **`scripts/merge.sh`** kiểm scope, chạy lại targeted test và merge, không tốn lượt LLM.

## Yêu cầu

- App Orca ≥ 1.4 đã cài (CLI nằm trong app: `/Applications/Orca.app/Contents/Resources/bin/orca`; không cần trên PATH).
- `jq`, `git`; CLI `agy` / `codex` / `muse` và tool account `howl` (thiếu cặp nào thì `pane.sh pick` bỏ qua provider đó).
- Pane gốc chạy claude, trong hay ngoài Orca đều được.
- Khuyên cài cùng howls-ba, howls-dev, howls-tester, howls-devops (skill mà worker nạp); howls-pm khi muốn dùng `pm-orchestrate`.

## Luồng

1. **Khám phá & làm rõ**: 1 subagent `Explore` (`sonnet`) ghi `<TEAM>/context.md` (≤ 120 dòng); PM hỏi 1 lượt các quyết định mở kèm `Recommended:`.
2. **BA trên pane `agy` Neon (khi cần SRS / Design / UI)**: chạy `scripts/init.sh --slug <slug>` (chưa đổi nhánh), mở pane `ba` (`auto-neon`) gửi 1 brief `BA-<slug>` viết bản nháp `.howl/ba/*` (không commit).
3. **Plan mode = gate duy nhất**: duyệt bản nháp BA, dòng `Team:` và bảng task lát dọc theo Frontier DAG (`Verify` là targeted test nhanh).
4. **Hậu gate**: đóng pane `ba`, chạy `scripts/init.sh --slug <slug> --branch` tạo `feat/<slug>`.
5. **Frontier DAG + `merge.sh`**: task nào hết phụ thuộc và không trùng `May edit` với task đang làm hoặc đang sửa được bắn ngay (tối đa 3); mỗi task xong PM chạy `scripts/merge.sh`: kiểm worktree sạch, mọi file đổi nằm trong `May edit`, report kết thúc bằng `STATUS: DONE`, chạy lại targeted `Verify`, `merge --no-ff`, kiểm lại trên nhánh tích hợp (đỏ thì tự gỡ merge), in ≤ 12 dòng.
6. **Review 2 trục song song & cổng cuối**: sau khi các task dev merge hết, chạy song song `REVIEW-SPEC` ∥ `REVIEW-STD` (≤ 400 từ/trục), sửa gộp 1 brief `REVIEW-FIX-01`, rồi chạy 1 lần full `dev-review check` (full test suite + C1 ≥ 90% + lint + build).
7. **Tester / DevOps (khi bật)**: `TC-<module>` (mức `happy` dùng fast-path) → `RUN-<feature>` → `FIX-NN` → `RETEST-NN` → `REPORT`.
8. **Báo cáo ≤ 20 dòng & dọn dẹp**: `scripts/cleanup.sh --slug <slug>` in kế hoạch, `--apply` đóng pane, gỡ worktree sạch và nhánh đã merge. Merge vào nhánh gốc, push, tag, deploy prod chỉ khi bạn bảo.

Brief mới không cần kết quả brief trước thì pane luôn được clear (`/clear`) trước khi giao; pane không clear được thì đóng và mở pane mới.

`pm-orchestrate` (howls-pm) chọn `executor: pm-orca`: pm-orchestrate giữ sizing, Gate 1 / 2 và ledger; `pm-orca` mở pane `ba` (`auto-neon`) trước Gate 1 và thực thi Frontier DAG / `merge.sh` / review / tester / devops sau Gate 1 (`board.md` chỉ giữ `Panes`, không lặp ledger).

## Provider

Thứ tự mặc định agy > codex > muse > claude (`.howl/orca.yaml`), chỉ sang provider kế khi mọi account của provider hiện tại hết quota; quota quyết định, không phải PM (`scripts/pane.sh pick`). agy, codex chạy trong pane Orca; muse chạy headless bằng `pane.sh exec muse`; claude chỉ là subagent của pane gốc (dễ / vừa / tester `sonnet`, khó / ba `opus`). Model chọn theo vai / tier qua alias `auto-<họ>` (`gemini-<version>-<họ>-high` mới nhất trong `agy models`): agy dễ / vừa / tester dùng `auto-hydrogen`, **BA dùng `[auto-neon, auto-carbon]`**, khó dùng `[auto-carbon, auto-neon]`. agy chỉ chạy trong pane qua `pane.sh send`, không chạy headless (`pane.sh open` chặn `-p` / `--print` / `--prompt`, `-i`, `--input-format` / `--output-format`, `acp`, stdin).

## Dùng gì của Orca, không dùng gì

| Việc | Cách làm |
|---|---|
| Chọn provider + account | `scripts/pane.sh pick <gemini\|claude>`: đọc quota mọi account theo `fallback`, in `PROVIDER=agy\|codex\|muse ACCOUNT=<a>`, `PROVIDER=claude ACCOUNT=subagent` (giao subagent, không mở pane) hoặc `PROVIDER=none`; `--out` đánh dấu account hết quota (lưu ở `~/.howl/quota/`) |
| Mở worker | `scripts/pane.sh open --pick <nhóm>` (`--anchor` nhận cả `<handle>` lẫn `ANCHOR=<handle>` từ `pane.sh anchor`): kiểm quota lại, từ chối `--cmd` sai provider / account; `orca terminal split` trong tab của run (`terminal create` chỉ khi PM chạy ngoài Orca), tự thử lại khi split timeout hoặc khi tab chưa mount (mở bằng CLI không focus), chờ agent sẵn sàng (tự gửi Enter qua hộp thoại trust cho `<ROOT>`, `<ROOT>/.howl`, `<ROOT>/.howl/.wt/<slug>-*`), đặt nhãn pane |
| Đổi account / model | Mỗi pane chỉ chạy một agent suốt đời pane: hết quota, lỗi capacity hay agent thoát thì đóng pane rồi `pane.sh open` pane mới. Thoát agent rồi chạy lại trong cùng pane làm Orca không còn thấy lượt bắt đầu, `send` trả `not-started` mãi |
| Giao + chờ | `scripts/pane.sh send` chạy một lệnh nền (Bash `run_in_background: true`, hoặc gọi `$(cmd, ms > AGENT_TIMEOUT_MS)` không `await` kèm `.then` trong harness JS REPL): gửi prompt, chỉ chờ `tui-idle` khi Orca báo lượt đã bắt đầu; dòng kết quả kèm `REPORT=fresh\|none` cho biết file output có phải báo cáo của lượt này không (viết sau lúc giao, kết thúc bằng `STATUS:`). Khi có truyền file output mà Orca báo `idle` lúc `REPORT=none` nhưng màn hình vẫn cho thấy agent đang làm việc, `send` và `wait` tiếp tục chờ tới `<timeout-ms>` thay vì trả sớm. Hết chờ mà chưa có báo cáo mới và màn hình có lỗi provider thì trả `RESULT=provider:quota\|capacity`. Nhiều brief xử lý cùng nhau chạy chung một lệnh nền. `send --clear` đưa agent của pane sang hội thoại mới trước khi gửi (agy, codex: `/clear`): bắt buộc cho brief mới không cần kết quả brief trước; không clear được thì trả `RESULT=blocked:clear`. `pane.sh wait` chờ tiếp một lượt đã giao mà không gửi lại prompt (sau `timeout`, sau khi resume) |
| Kiểm + merge | `scripts/merge.sh` chạy nền, không dùng LLM: khoá (mỗi repo một lượt merge), ghim commit của worktree, kiểm worktree sạch + `<ROOT>` không có thay đổi tracked ngoài `.howl/` + file đổi trong `May edit` (tính cả hai đầu của rename; lockfile / file bí mật phải được nêu đích danh) + report + targeted `Verify`, `merge --no-ff`, kiểm lại trên nhánh tích hợp. In `STATUS: MERGED <sha>`, `REJECTED — …` (trả về dev), `CONFLICT — …` hoặc `BLOCKED — …` (lỗi phía `<ROOT>`, không phải của dev); `--verify` trả 126/127 mà từ đầu tiên của lệnh không tìm thấy qua `command -v` trong worktree thì báo lỗi gọi sai và thoát `64` (ngược lại vẫn `REJECTED`); thông báo lỗi, dòng `STATUS:` và chi tiết kiểm tra đều nằm ở `--log` |
| Muse | `scripts/pane.sh exec muse --account <a> --cwd <dir> --prompt-file <f> <output>` chạy nền `muse exec --json`, mỗi lần một phiên mới; trả `RESULT=idle\|timeout\|provider:quota\|error` kèm `REPORT=fresh\|none`, hết quota (402) thì tự đánh dấu account |
| Cỡ brief | Pane làm nối tiếp từng lượt (agy Gemini khoảng 10 giây mỗi lượt), nên brief càng nhiều mục càng lâu. Brief có nhiều mục độc lập (tài liệu cần rà, module cần test) được chia nhóm khoảng 10 phút, mỗi nhóm một pane chạy song song tới `MAX_PARALLEL`; code của một task không chia ra nhiều pane |
| PM chết vì lỗi API | `scripts/pane.sh watchdog "$ORCA_PANE_KEY"` chạy nền (PM trong Orca): thấy `API Error` ở cuối màn hình pane PM và màn hình đứng yên thì gửi một câu để PM đọc lại board / plan và chạy tiếp |
| Sau khi Orca khởi động lại | `scripts/pane.sh find <tabId>:<leafId>`: tìm lại handle (kể cả pane của tab chưa mount), thử đưa tab lên màn hình, phát hiện pane mồ côi |
| Trình duyệt (mọi vai) | Trình duyệt nhúng của Orca, tab riêng của worker, profile riêng của dự án (`howl-<project>`, không bao giờ `default`); không mở trình duyệt ngoài, không chrome-devtools hay MCP trình duyệt khác; Playwright chỉ khi brief ghi `Browser: playwright`. Google Sheets dùng chung: chỉ lọc trong filter view riêng, không đổi filter / sort chung. Luật tester ở `conventions.md` mục 3 của howls-tester |
| URL app chạy local | `orca ports` |
| Worktree | `git worktree` ở `.howl/.wt/<slug>-dev-k`; repo đăng ký với Orca, bật hiện worktree ngoài |
| Account | `howl` theo từng pane / lần chạy muse, do `pane.sh pick` chọn |

Không dùng `orca orchestration` (state nằm trong runtime Orca, không vào git; worker phải tự gọi CLI), `orca agent launch` / `orca worktree create --agent` (mở tab riêng, không nhận account theo pane, cờ bypass hay `--add-dir`), `orca account select` (chọn theo host, không theo pane), `orca artifacts share` / `orca skills share` (tạo link công khai).

## Chạy thử sau khi nâng Orca

Orca tự cập nhật thường xuyên và JSON của CLI có thể đổi. Sau mỗi lần nâng bản (hoặc sửa `scripts/pane.sh`), chạy một vòng trọn trong repo nháp:

1. Phase 0 (khối 0.2 của SKILL.md), mở `dev-1` bằng `pane.sh open` (hộp thoại trust ở `<ROOT>`, `<ROOT>/.howl`, `<ROOT>/.howl/.wt/<slug>-*` được `open` tự bấm Enter và chờ `READY=idle`; nếu hộp thoại trust của các đường dẫn đó vẫn còn thì Enter rồi `pane.sh wait <H> 60000` → `RESULT=idle`; ngoài các đường dẫn đó thì hỏi người dùng).
2. Giao một brief `T-01` nhỏ có unit test bằng `pane.sh send` → `RESULT=idle … REPORT=fresh` → `scripts/merge.sh` → `STATUS: MERGED`.
3. `pane.sh send` một câu không ghi file output → `REPORT=none`; giao `T-02` với timeout ngắn → `RESULT=timeout` → `pane.sh wait <H> <ms> <report>` → `RESULT=idle … REPORT=fresh`; chạy lại `scripts/merge.sh` lần nữa → vẫn `MERGED` (không merge lần hai).
4. Mở pane `app - local` chạy một trang tĩnh, lấy URL bằng `orca ports`.
5. Mở `tester-1`, brief dùng trình duyệt Orca với profile riêng, ra một ảnh bằng chứng khoanh đỏ.
6. So output JSON thật của `split` / `send` / `wait` / `terminal list` với `scripts/fixtures/` (shape đổi thì chép lại), chạy `bash scripts/pane.sh --self-check` và `bash scripts/merge.sh --self-check`, dọn pane + worktree, ghi bản Orca đã kiểm vào CHANGELOG.

## Cài

```bash
# từ repo howls-skills-marketplace (github.com/howls-skills/howls-skills-marketplace)
bash install.sh --main agy --workers codex,claude --scope user
```

Chi tiết vận hành: [SKILL.md](SKILL.md), [references/orca-ops.md](references/orca-ops.md), [references/providers.md](references/providers.md).
