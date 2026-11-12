# Changelog

Format theo [Keep a Changelog](https://keepachangelog.com), version theo [Semantic Versioning](https://semver.org).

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
