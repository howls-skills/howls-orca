# Changelog

Format theo [Keep a Changelog](https://keepachangelog.com), version theo [Semantic Versioning](https://semver.org).

## [0.6.0] - 2026-11-18

Cô đọng theo luật "mỗi luật một chủ" của `pm-orchestrate` 6.0.0. Chưa chạy lại vòng thử trên Orca thật; `pane.sh --self-check` qua (11 filter), khối Phase 0.2 và recipe 0.4 giữ nguyên từng chữ.

### Changed

- Brief dùng bộ khoá chung của `pm-orchestrate` `references/delegation.md`: `Definition of Done` đổi thành `Verify`, `SRS / design` đổi thành `Sources`; `templates.md` chỉ thêm các khoá riêng của pane (Worktree / branch, Prepare, Process, Fallback, Entry points, App, Browser, Output).
- Định nghĩa tier, bốn lý do dừng, kiểm bug batch và luật "reopened hai lần" trỏ về `pm-orchestrate`; ở đây chỉ giữ phần riêng của pane (tier → `models.<provider>`, các thao tác phải hỏi người dùng).
- `worker.md`: plan có dòng `Verify`; dev chỉ viết test ở điểm đặt test đã chốt, thiếu thì báo `design gap:`; câu hỏi mở kèm `Recommended:`; worker commit trên nhánh của mình, không bao giờ push.
- Khối Return ghi `review: block N · nit N`.
- Mô tả skill rút từ 984 xuống ≤ 450 ký tự.

### Removed

- Phần giải thích vì sao không dùng tính năng gốc của Orca (đã có trong README); lệnh cấm vẫn còn, một dòng.
- Ghi chú lịch sử ("last verified", phiên bản Orca từng gặp lỗi, gợi ý chuyển sang `pm-herdr`).

### Fixed

- Plan của task `T-nn` nằm ở `.howl/dev/plans/<slug>-t<n>.md` như `dev-implement` quy định (trước ghi `T-nn.md`, trùng tên giữa các run).

## [0.5.0] - 2026-11-13

### Added

- `scripts/pane.sh`: một chỗ duy nhất đọc JSON của CLI Orca. `open` mở pane (tự thử lại khi split timeout, chờ agent sẵn sàng, đặt nhãn, in `PANE=… KEY=<tabId>:<leafId>`), `send` giao việc và chỉ chờ `tui-idle` khi Orca báo lượt đã bắt đầu, `find` tìm lại pane sau khi app khởi động lại, `anchor` chọn pane lớn nhất của tab để split. Có `--self-check` chạy trên mẫu JSON ở `tests/fixtures/`.
- Tester dùng trình duyệt nhúng của Orca với profile riêng: brief có dòng `Browser:`; `worker.md` cho phép vai tester gọi lệnh trình duyệt `orca` khi brief ghi `Browser: orca`.
- Lấy URL app chạy local (pane `app - local`) bằng `orca ports`.
- Khối Phase 0.2 in `orca.yaml WARNING` cho khoá `roles:` cũ và alias model không còn hỗ trợ (vd `auto-pro` → dùng `auto-flash`).
- README: mục "Chạy thử sau khi nâng Orca".

### Changed

- Nội dung skill (`SKILL.md`, `references/`, `assets/worker.md`) và `CLAUDE.md` chuyển sang tiếng Anh; tài liệu worker sinh ra vẫn theo `DOC_LANG` của dự án.
- `pm-orca` là kênh pane chính, bỏ nhãn thử nghiệm; mô tả nhận thêm cụm kích hoạt chung "làm PM", "điều phối team", "gọi thẳng dev", "dev làm X", "giao dev" (chuyển từ `pm-herdr`, nay deprecated) và rút còn dưới 1024 ký tự.
- Mở pane và giao việc đi qua `pane.sh` thay cho khối bash mẫu; pane mới split từ pane lớn nhất của tab thay vì pane mở gần nhất.
- Resume: đối chiếu pane theo `Key` (`<tabId>:<leafId>`), chỉ nhận pane còn kết nối và không mồ côi; pane mồ côi của run được đóng trước khi mở pane mới.
- Bảng Panes của `board.md` có thêm cột `Key`; `## Batches` của board chỉ dùng khi không có ledger pm-orchestrate; nhãn pane thống nhất `<role> - <provider> <model> - <account>`.
- Hợp đồng pm-orchestrate: executor theo câu trả lời bước 0.7 cho mọi cỡ run (trước ghi "run M/L").
- Ghi rõ lý do không dùng `orca orchestration`, `orca agent launch`, `orca worktree create --agent`, `orca account select`; cài skill bằng `install.sh` của repo marketplace (nguồn chuẩn GitHub).
- `worker.md` cấm worker dùng skill `orca-cli`, `orchestration`, `orca-computer-use` và các lệnh `orca terminal | orchestration | worktree | agent | account | repo`.
- "handoff" trong run là `## Handoff` của ledger, không phải full handoff của skill `orca-cli`.

### Fixed

- CORE của Phase 0.2 thiếu `ba-ui`.
- Chuỗi `send && wait` có thể chờ sai khi agent chưa nhận lượt, dẫn tới gửi prompt lần hai.
- `agent_prompt_blocked` khi prompt đã nằm sẵn trong ô nhập của agent: hướng dẫn bấm Enter, không gửi lại.
- README còn ghi trạng thái 0.1.0; `providers.md` ghi sai phạm vi của `orca account`; mục trỏ tới phần "chờ theo pane gốc" không còn tồn tại.

### Đã kiểm

- Orca 1.4.258, macOS, PM chạy claude trong Orca. Một vòng trọn trong repo nháp: Phase 0 → `pane.sh open` (in-orca, split, `--no-wait`) → brief `T-01` cho `dev-1` (agy `gemini-3.8-flash-high`, account phụ qua `hag env`, HOME giả) → `STATUS: DONE` (test viết trước, RED → GREEN, commit) → PM kiểm diff, merge, unit test xanh → `tester-1` (agy, account chính) dùng trình duyệt Orca với profile `isolated`, ra ảnh bằng chứng khoanh đỏ → đóng pane, gỡ worktree.
- `tui-idle` nhận đúng agy (Orca ghi `agentIdentity: antigravity`) kể cả khi chạy dưới `hag env`; app Orca không tự thoát; không gặp lại lỗi agy đứng ở "Running command…" của bản 0.1.0.
- `tests/fixtures/` của `send`, `wait` (idle / blocked / timeout), `terminal list` và cây layout lấy từ output thật; `split.json`, `create.json`, `split-timeout.json` là mẫu dựng theo đường dẫn mà `pane.sh open` đã đọc đúng khi chạy thật.
- Chưa kiểm: `--mode new-tab` (PM ngoài Orca), nhánh `--retry-split`, `pane.sh find` sau khi app khởi động lại thật, worker codex và claude, vòng fix / retest và run nhiều wave. Một lượt giao việc cho agy có thể quá 10 phút: giữ `AGENT_TIMEOUT_MS` 20 phút.

## [0.4.1] - 2026-11-12

### Fixed

- Khối Phase 0.2 kiểm skill codex ở cả `~/.agents/skills` (codex đọc trực tiếp thư mục này, `npx skills -g -a codex` không còn symlink sang `~/.codex/skills`); trước đây báo `skill codex: thiếu …` sai.

## [0.4.0] - 2026-11-12

### Fixed

- Khối Phase 0.2 chạy bằng `bash -c "$(cat <<'SH' … SH)"`: shell của tool là zsh thì `for s in $CORE` / `for d in $dirs` không tách từ, báo `skill agy: thiếu …` sai dù `~/.agents/skills` đủ skill, PM bỏ agy sang claude.
- Thiếu skill core không còn là lý do đổi provider: giữ provider theo `fallback`, brief dùng dòng `file:` từ `skills.tsv`, báo user lệnh cài. Chỉ hết quota mới đổi provider.

### Changed

- Vai `ba` dùng tier `hard` (model lập plan) thay `medium`: agy `auto-opus` → `auto-sonnet` → `auto-flash`, codex `auto`, claude `opus`.

## [0.3.0] - 2026-11-12

### Changed

- **BREAKING:** một run (một epic) = một tab Orca; mỗi vai là một pane `orca terminal split` trong tab đó, thư mục làm việc đặt bằng `cd` đầu `--command`. Trước đây mỗi vai một tab. Tab mới chỉ khi làm epic khác. PM chạy trong Orca thì split ngay từ pane của PM.
- Nhãn pane đặt bằng `terminal set-pane-title`; tab mang tên `<slug>`. Đóng từng pane bằng `terminal close --terminal`, không dùng `--tab`.

## [0.2.0] - 2026-11-12

### Changed

- **BREAKING:** bỏ provider theo vai (khoá `roles:` trong `.howl/orca.yaml`). Mọi vai, mọi task dùng chung thứ tự `fallback` agy > codex > claude; chỉ sang provider kế khi mọi account của provider hiện tại hết quota (`hag quota` / `hcx quota` / `hcc quota`). File cũ còn `roles:` thì khoá đó bị bỏ qua.
- **BREAKING:** model agy mặc định: `easy` và `medium` dùng `auto-flash` (Gemini 3.8 flash-high); lập plan task `hard` thử `auto-opus` → `auto-sonnet` trên mọi account agy còn quota nhóm "Claude and GPT models", hết nhóm này mới hạ xuống `auto-flash`; code task `hard` dùng `auto-flash`. Bỏ `auto-pro` (agy không còn bản pro).
- Khối Phase 0.2 in `agy auto: flash=… opus=… sonnet=…`.
- Cửa vào (a): executor do user chọn ở câu hỏi bước 0.7 của `pm-orchestrate` (howls-pm ≥ 5.0.0), không còn tự chọn.

## [0.1.0] - 2026-11-12

### Added

- Skill `pm-orca`: kênh thực thi của `pm-orchestrate` bằng terminal Orca (stablyai/orca), song song với `pm-herdr`. Cùng hợp đồng, brief, `worker.md`, plan gate và giao thức file `STATUS:` như `pm-herdr` 14.0.1.
- Worktree do PM tạo bằng git ở `<ROOT>/.howl/.wt/`; Phase 0 đăng ký repo với Orca và bật hiện worktree ngoài (`repo set --external-worktree-visibility show`).
- Account theo pane qua `terminal create --command 'eval "$(hag|hcx|hcc env <acct>)" && command <cli> …'`; cấu hình `.howl/orca.yaml` (cùng schema `.howl/herdr.yaml`, Phase 0 chép nếu có).
- Chờ bằng `orca terminal send … --wait-submit` + `orca terminal wait --for tui-idle` chạy nền; hộp thoại của agent nhận qua `blockedReason`.

### Hạn chế

- Pane gốc chỉ hỗ trợ claude. Chưa dùng `orca orchestration` (experimental).
- Đã kiểm với Orca 1.4.257 trên macOS: Phase 0, mở pane trong worktree `.howl/.wt/`, account theo pane, `blockedReason`, một vòng prompt → idle với agy (task ghi file). claude và codex mới kiểm tới bước khởi động + hộp thoại.
- CHƯA đạt: vòng task đầy đủ (ghi file + commit + report `STATUS: DONE`). Hai lần thử với agy, app Orca tự thoát rồi bật lại giữa lượt và agy đứng ở "Running command…"; chưa rõ nguyên nhân. Vì vậy `pm-orchestrate` không tự chọn `pm-orca`, chỉ dùng khi user yêu cầu.
