# howls-orca

Plugin chứa skill **`pm-orca`** — vai PM của bộ **howls-team** chạy trên terminal **Orca** ([stablyai/orca](https://github.com/stablyai/orca), app desktop + CLI `orca`). Claude (pane gốc) chỉ lên plan, viết tài liệu, giao việc và kiểm kết quả; agy, codex (pane Orca) và muse (headless) làm phần thực thi. Ý tưởng "orchestrator viết brief tự đủ → implementer làm → orchestrator tự kiểm lại, không tin tự báo cáo" lấy từ [delegate-skills](https://github.com/amElnagdy/delegate-skills).

## Yêu cầu

- App Orca ≥ 1.4 đã cài (CLI nằm trong app: `/Applications/Orca.app/Contents/Resources/bin/orca`; không cần trên PATH).
- `jq`, `git`; CLI `agy` / `codex` / `muse` và tool account `howl` (thiếu cặp nào thì `pane.sh pick` bỏ qua provider đó).
- Pane gốc chạy claude, trong hay ngoài Orca đều được.
- Khuyên cài cùng howls-ba, howls-dev, howls-tester, howls-devops (skill mà worker nạp); howls-pm khi muốn dùng `pm-orchestrate`.

## Luồng

1. **Plan mode = gate duy nhất**: Claude tự vào plan mode, khảo sát code, viết plan gồm dòng `Team:` (dev bắt buộc; tester, devops tuỳ chọn), bảng task (ID · vai · skill · tier · wave · phụ thuộc · được sửa · Verify), kèm nội dung SRS / design khi cần. Bạn duyệt một lần.
2. Sau khi duyệt: ghi `.howl/ba/srs/<slug>.md`, `.howl/ba/design/<slug>.md` (khi có), `.howl/orca/<slug>/plan.md`.
3. Phase 0: nhánh `feat/<slug>`, config provider, kiểm skill, `worker.md`.
4. Chạy theo wave: task khác file chạy song song (tối đa 3), mỗi task một brief ≤ 15 dòng; worker commit trên nhánh phụ trong worktree riêng; Claude chạy lại gates, đọc diff rồi mới merge. Task `hard` thêm một lượt review bằng provider khác.
5. Tester / DevOps (khi bật): test case → chạy → bug → `FIX-NN` về đúng pane dev → `RETEST-NN`; tối đa 3 vòng, vòng 3 lên tier cao hơn, quá thì hỏi bạn.
6. Báo cáo ≤ 20 dòng, dọn pane + worktree. Merge vào nhánh gốc, push, tag, deploy prod chỉ khi bạn bảo.

Brief mới không cần kết quả brief trước thì pane luôn được clear (`/clear`) trước khi giao; pane không clear được thì đóng và mở pane mới.

`pm-orchestrate` (howls-pm) vẫn có thể chọn `executor: pm-orca`: khi đó pm-orchestrate giữ plan, Gate 1 / 2 và ledger, pm-orca chỉ là kênh thực thi các bước Dev / Tester / DevOps.

## Provider

Thứ tự mặc định agy > codex > muse > claude (`.howl/orca.yaml`), chỉ sang provider kế khi mọi account của provider hiện tại hết quota; quota quyết định, không phải PM (`scripts/pane.sh pick`). agy, codex chạy trong pane Orca; muse chạy headless bằng `pane.sh exec muse` (Orca chưa quan sát được lượt của muse); claude chỉ là subagent của pane gốc (dễ / vừa / tester `sonnet`, khó `opus`). Model chọn theo tier, không bao giờ ghi cứng tên model: alias `auto-<họ>` = `gemini-<version>-<họ>-high` mới nhất trong `agy models`; agy dễ / vừa / tester dùng `auto-hydrogen` (hiện `gemini-4-hydrogen-high`), khó dùng `auto-carbon`, hết capacity sang `auto-neon`. agy chỉ chạy trong pane: mở agy CLI rồi gõ brief vào ô chat (`pane.sh send`), không bao giờ chạy headless (`pane.sh open` chặn `-p` / `--print` / `--prompt`, `-i`, `--input-format` / `--output-format`, `acp`, stdin).

## Dùng gì của Orca, không dùng gì

| Việc | Cách làm |
|---|---|
| Chọn provider + account | `scripts/pane.sh pick <gemini\|claude>`: đọc quota mọi account theo `fallback`, in `PROVIDER=agy\|codex\|muse ACCOUNT=<a>`, `PROVIDER=claude ACCOUNT=subagent` (giao subagent, không mở pane) hoặc `PROVIDER=none`; `--out` đánh dấu account hết quota (lưu ở `~/.howl/quota/`) |
| Mở worker | `scripts/pane.sh open --pick <nhóm>`: kiểm quota lại, từ chối `--cmd` sai provider / account; `orca terminal split` trong tab của run (`terminal create` chỉ khi PM chạy ngoài Orca), tự thử lại khi split timeout hoặc khi tab chưa mount (mở bằng CLI không focus), chờ agent sẵn sàng, đặt nhãn pane |
| Giao + chờ | `scripts/pane.sh send` chạy nền: gửi prompt, chỉ chờ `tui-idle` khi Orca báo lượt đã bắt đầu; hết chờ mà chưa có `STATUS:` và màn hình có lỗi provider thì trả `RESULT=provider:quota\|capacity`. Nhiều brief xử lý cùng nhau chạy chung một lệnh nền. `send --clear` đưa agent của pane sang hội thoại mới trước khi gửi (agy, codex: `/clear`): bắt buộc cho brief mới không cần kết quả brief trước; không clear được thì trả `RESULT=blocked:clear` |
| Muse | `scripts/pane.sh exec muse --account <a> --cwd <dir> --prompt-file <f> <output>` chạy nền `muse exec --json`, mỗi lần một phiên mới; trả `RESULT=idle\|timeout\|provider:quota\|error`, hết quota (402) thì tự đánh dấu account |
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
