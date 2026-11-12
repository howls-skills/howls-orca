# Changelog

Format theo [Keep a Changelog](https://keepachangelog.com), version theo [Semantic Versioning](https://semver.org).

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
