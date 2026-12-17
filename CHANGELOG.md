# Changelog

Format theo [Keep a Changelog](https://keepachangelog.com), version theo [Semantic Versioning](https://semver.org).

## [Unreleased]

## [5.0.0] - 2026-12-17

### Changed

- **BREAKING:** brief `DOCS` là bắt buộc, chạy một lần mỗi run sau lần merge cuối và trước Gate 2: dev chạy `dev-docs sync <slug>` trên nhánh tích hợp, build wiki và chạy `wiki.mjs check --base` tới khi đạt. Trước đây brief này là tuỳ chọn.
- Khối `### Return — orca <slug>` và báo cáo cuối run nêu kết quả `wiki.mjs check`; pane và worktree chỉ được dọn sau khi bước tài liệu đạt.

## [4.3.0] - 2026-12-15

### Changed

- Brief mẫu trong `references/templates.md` trỏ SRS và design tới `.howl/ba/srs/<slug>.html`, `.howl/ba/design/<slug>.html`; file `.md` của run cũ vẫn được đọc nguyên trạng.
- Brief `BA-<slug>` dặn BA viết SRS và design dạng HTML theo `references/html-doc.md` của `howls-lib`: có đoạn tóm tắt dễ hiểu và sơ đồ Mermaid kèm chú thích.
- Brief `REPORT` dặn tester ghi đường dẫn báo cáo `Report_*.html` và, khi tính năng có giao diện, chụp màn hình tính năng đã hoàn thành vào `.howl/pm/reports/<slug>.assets/`; `assets/worker.md` cho phép tester ghi vào thư mục ảnh đó khi brief ghi trong `May edit`.
- Khối `### Return — orca <slug>` gửi về `pm-orchestrate` nêu báo cáo tester và thư mục ảnh để PM hoàn thiện báo cáo run `.howl/pm/reports/<slug>.html`.

## [4.2.0] - 2026-12-14

### Added

- `scripts/init.sh --preflight [--root <ROOT>] [--slug <slug>]`: kiểm tra Phase 0.1 chỉ đọc (git repo, `jq`, `git`, `orca` ≥ 1.4, cây sạch ngoài `.howl/`, `board.md` đã có), một dòng mỗi kiểm tra và dòng `preflight: ok` / `preflight: n problem(s)`.
- `scripts/cleanup.sh --slug <slug> [--root <ROOT>] [--apply]`: dọn cuối run theo `references/orca-ops.md` § 5 — mặc định chỉ in kế hoạch; `--apply` đóng pane `open` trong `board.md`, gỡ worktree `<slug>-dev-<n>` / `<slug>-devops` sạch (không `--force`), `git branch -d` nhánh đã merge (không `-D`); không đụng `<slug>-int`, nhánh tích hợp, `<TEAM>` và worktree của slug khác trùng tiền tố; in dòng tổng kết để chép vào ledger.

### Fixed

- `pane.sh --self-check` hỏng ở bản cài (`install.sh` chỉ chép `scripts/`, không chép `tests/`): dời fixture từ `tests/fixtures/` sang `scripts/fixtures/`, self-check đọc `$HERE/fixtures`.

## [4.1.0] - 2026-12-11

Sửa các lỗ hổng vận hành của script và tài liệu rút ra từ đợt audit 9 run thật ngày 9–11/12. Đã thử trên Orca 1.4.302, agy 1.5.16 (`pane.sh --self-check` 93 filter với fixture màn hình `agy` thật, `merge.sh --self-check` 22 ca, `init.sh --self-check` 4 kiểm tra).

### Added

- `pane.sh open` tự gửi Enter xác nhận hộp thoại `blocked:agent-trust-workspace` và chờ `tui-idle` (60 giây) khi `--cwd` là `<ROOT>`, `<ROOT>/.howl` hoặc `<ROOT>/.howl/.wt/<slug>-*` (kèm `--root`, và `--slug` cho worktree).
- `pane.sh open --anchor` chấp nhận cả giá trị có tiền tố `ANCHOR=<handle>` (output nguyên dòng của `pane.sh anchor`) bên cạnh `<handle>` trần.
- Pre-flight Phase 0.1 kiểm tra `<ROOT>` là git repo trước khi chạy `pm-orca`; thư mục không phải git repo chuyển sang `pm-orchestrate` với `executor: subagents`.
- `references/orca-ops.md` § 4 bổ sung quy trình chạy song song khi `<ROOT>` đang bận ở nhánh của run khác bằng integration worktree riêng `<ROOT>/.howl/.wt/<slug>-int` (`merge.sh --root <IT>`).

### Changed

- Giao việc và chờ kết quả (`SKILL.md`, `references/orca-ops.md` § 1, § 4) hỗ trợ cả hai môi trường PM: Bash `run_in_background: true` hoặc gọi `$(cmd, ms > AGENT_TIMEOUT_MS)` không `await` kèm `.then(...)` trong harness JS REPL; cấm hạ timeout dưới `AGENT_TIMEOUT_MS`.
- `scripts/merge.sh` ghi thêm dòng `STATUS:` cuối cùng và các dòng chi tiết từng bước kiểm tra vào cuối file `--log`.
- `MAX_PARALLEL` (3) được quy định rõ là tổng số pane đang mở cộng số subagent đang chạy, ghi đè hạn mức subagent chung.
- Làm rõ `--pick claude` là chọn nhóm model Claude (opus/sonnet) trên pane `agy`, còn `PROVIDER=claude` mới điều phối subagent Claude Code.
- Subagent `claude` (`references/providers.md` § 6) phải `touch <report>.sent` trước mỗi lệnh `Agent` / `SendMessage` để xét `REPORT=fresh`, và luôn mở subagent mới qua `Agent` cho brief mới (`SendMessage` chỉ dùng cho vòng sửa của cùng brief).
- Lệnh `Verify` trong bảng task và brief phải giữ các giới hạn chạy test của user và repo, yêu cầu dòng `RED: <cmd> exit <n>` / `GREEN: <cmd> exit 0` có dấu hai chấm khớp `--require '^(- )?RED:'` / `'^(- )?GREEN:'`.
- `assets/worker.md` bắt buộc worker chờ mọi lệnh nền đã bật chạy xong và commit xong rồi mới ghi file report ở bước cuối cùng của lượt.

### Fixed

- `pane.sh send` và `pane.sh wait` (khi có truyền file output) tiếp tục chờ tới `<timeout-ms>` nếu Orca báo `idle` lúc `REPORT=none` nhưng màn hình terminal vẫn còn dấu hiệu agent đang làm việc (`esc to cancel`, spinner, `Running (`, khay tác vụ nền `running`, bộ đếm task/subagent), tránh trả `RESULT=idle REPORT=none` sớm giữa lượt.
- `scripts/merge.sh` loại trừ `.howl/` khi kiểm tra thay đổi tracked chưa commit trên `<ROOT>` (`:(exclude).howl/`), không còn báo `BLOCKED` khi sổ trạng thái của PM trong `.howl/` vừa đổi.
- `scripts/merge.sh` khi `--verify` trong worktree trả mã `126` hoặc `127` chỉ thoát mã `64` (báo lỗi gọi sai ra `stderr`, không in `STATUS:`) nếu từ đầu tiên của `--verify` không tìm thấy qua `command -v` trong worktree; nếu lệnh runner tồn tại nhưng trả `126`/`127` (ví dụ thiếu dependency test trong worktree) thì vẫn trả `REJECTED` về worker, và cả hai nhánh đều ghi thông báo kết quả vào `--log`.
- `scripts/merge.sh` chỉ bắt đầu trích xuất `unasked decisions` từ tiêu đề markdown (`# Unasked decisions`) hoặc dòng khoá có dấu hai chấm (`Unasked decisions:`), không còn bắt nhầm câu văn xuôi nhắc cụm từ này ở phần trên của report.
- `pane.sh watchdog` chỉ được khởi động trong phiên Bash-tool và bị cấm dưới harness JS REPL (nơi tiến trình nền chạy vô hạn giữ công cụ chờ của PM không trả về).

### Removed

- Bỏ bảng `## Background` và trạng thái `Background state` khỏi `<TEAM>/board.md` (cả chạy độc lập lẫn dưới `pm-orchestrate`); khi resume phiên hoặc nhận nhắc từ watchdog, PM đối chiếu các task đang `doing` / `IN_PROGRESS` với bảng `## Panes` để gắn lại `pane.sh wait`.

## [4.0.0] - 2026-12-09

Chuyển việc cơ học từ LLM sang script và vá các lỗ của máy trạng thái (pane, report, merge) tìm ra khi rà theo chuỗi bước.

### Added

- `scripts/merge.sh`: kiểm và merge một task dev / devops đã `DONE` mà không tốn lượt LLM. Thứ tự: khoá (mỗi repo một lượt merge), ghim commit của worktree, worktree sạch, `<ROOT>` đúng nhánh tích hợp, mọi file đổi nằm trong `--may-edit` (tính cả hai đầu của rename; lockfile và file kiểu `.env*` / `*.pem` / `*.key` phải được nêu đích danh), report có `STATUS: DONE` + dòng `skills:` + các dòng `--require`, chạy `--verify` trong worktree, `merge --no-ff`, chạy lại `--verify` / `--typecheck` trên nhánh tích hợp. In ≤ 12 dòng, log test ghi vào `--log`. Chạy lại được an toàn: tiêu đề merge commit kết thúc bằng tên report (`… (T-03)`), nên merge mà lần chạy trước của chính task ấy để lại (bị dừng trước khi kiểm) được kiểm lại chứ không merge lần hai; cùng commit đó nhưng đã vào nhánh tích hợp dưới tên task khác thì là `REJECTED — nothing to merge`. Tên lockfile / file bí mật được so không phân biệt hoa thường. Có `--self-check` (19 ca trên repo tạm).
- `pane.sh wait <handle> <timeout-ms> [<output-file>]`: chờ tiếp một lượt đã giao mà không gửi lại prompt (sau `RESULT=timeout`, sau khi resume phiên, sau khi trả lời hộp thoại); trả cùng dòng `RESULT` và exit code như `send`, vẫn dò lỗi quota / capacity trên màn hình.
- Token `REPORT=fresh|none` ở cuối dòng kết quả của `send`, `wait`, `exec`: `fresh` khi file output được viết sau lúc giao và kết thúc bằng dòng `STATUS:`. Mốc lúc giao là file `<output-file>.sent` do `send` / `exec` ghi, `wait` đọc lại (vòng sửa hay câu hỏi status không viết brief mới nên không lấy giờ của brief).
- `pane.sh --self-check`: thêm 18 ca (71 filter), trong đó 12 ca chạy cả chuỗi giao / chờ lượt qua một Orca giả.

### Changed

- **BREAKING:** bỏ subagent `merger` (`sonnet`); PM chạy `scripts/merge.sh` như một lệnh nền (`references/orca-ops.md` § 4). Kết quả: `STATUS: MERGED <sha>` · `REJECTED — <lý do>` (task chưa merge được, trả về dev) · `CONFLICT — <files>` · `BLOCKED — <lý do>` (lỗi phía `<ROOT>`: sai nhánh, còn thay đổi tracked, khoá bị giữ, không gỡ được merge; không phải lỗi của dev). Không còn kết quả `RED`.
- **BREAKING:** mỗi pane chỉ chạy một agent suốt đời pane. Đổi account / model, hoặc agent thoát về shell: đóng pane rồi `pane.sh open` pane mới, thay cho thoát agent và khởi động lại trong cùng pane (quota giữa chừng, lỗi capacity, agent chết).
- Pane `dev-k` / `devops` chỉ nhận task kế khi task đang giữ đã `MERGED`; guard chồng lấn `May edit` của Frontier DAG tính cả task `CHANGES`.
- `Prepare: git merge <INTEGRATION>` bắt buộc khi worktree đã có từ trước brief (dùng lại pane, vòng sửa) hoặc `Depends` khác `-`.
- Vòng sửa sau `REJECTED` / `CONFLICT` có giới hạn: vòng 3 lên một tier trên pane mới, vẫn chưa `MERGED` thì hỏi người dùng. Worker dừng hai lần liền mà không ghi report (`REPORT=none`) thì hỏi người dùng thay vì nhắc mãi. Trạng thái task có một bảng ánh xạ sang ledger của `pm-orchestrate` (`TODO` = `todo`, `IN_PROGRESS` / `CHANGES` = `doing`, `MERGED` = `done`).
- Các chỗ tài liệu gọi `orca terminal wait` thô (sau `timeout`, sau `agent_prompt_blocked`, sau hộp thoại trust, sau khi Orca khởi động lại) chuyển sang `pane.sh wait`; resume và watchdog có luật cho dòng `## Background` còn `running`.
- Usage của `pane.sh` in cả khối chú thích đầu file, không còn ghi cứng dải dòng.

### Fixed

- Thoát agent bằng `/exit` gửi như prompt rồi khởi động lại trong cùng pane làm Orca không còn thấy lượt của pane bắt đầu: mọi `pane.sh send` sau đó trả `not-started` dù agent vẫn trả lời (tái hiện trên Orca 1.4.287, agy 1.5.26). Tài liệu không còn đường đi nào dẫn tới trạng thái này; `not-started` lặp lại thì đóng pane, mở pane mới.
- `RESULT=idle` không còn bị hiểu là "đã có báo cáo": file output cũ hơn lúc giao hoặc thiếu `STATUS:` cho `REPORT=none`. `exec muse` không còn tính report viết từ lần chạy trước.
- Merge đỏ không còn nằm lại trên nhánh tích hợp: `merge.sh` gỡ bằng `reset --merge` về đúng commit đã ghim, và chỉ khi `HEAD` vẫn là merge của chính nó.

Đã chạy trên Orca 1.4.287 (agy 1.5.26) trong repo nháp: `open` (hộp thoại trust) → `wait` → `send` → `REPORT=fresh` → `merge.sh` → `MERGED`; `REPORT=none` với lượt không ghi report; `timeout` → `wait` → `REPORT=fresh`; đóng pane + mở pane mới → `send` chạy lại bình thường. Shape JSON của `split` / `send` / `wait` / `terminal list` / `terminal read` khớp `tests/fixtures/`, không phải sửa fixture. Chưa chạy lại chặng `app - local` và tester của vòng thử (code đường đó không đổi).

## [3.0.0] - 2026-12-04

Tối ưu mạnh token và tốc độ theo các đòn bẩy của Matt Pocock, đồng thời chuyển vai BA sang pane `agy` chạy model Neon.

### Added

- `scripts/init.sh`: tách khối bash Phase 0.2 ra khỏi `SKILL.md`, hỗ trợ chạy 2 pha (`--slug <slug>` trước Gate 1 không đổi nhánh để mở pane `ba`, `--branch` / `--keep-branch` sau Gate 1), bổ sung `ba-ui` vào danh sách `CORE` của `skills.tsv` và có `--self-check`.
- Khoá model riêng cho vai BA trong `.howl/orca.yaml`: `models.agy.ba: [auto-neon, auto-carbon]` (nhóm quota `gemini`; fallback `auto` trên codex/muse, `opus` trên subagent claude).
- Ghi chú khám phá dùng chung `<TEAM>/context.md` (≤ 120 dòng do 1 subagent `sonnet` Explore viết trước BA) làm con trỏ cho cả pane `ba` và mọi pane `dev-k`.
- Subagent `merger` (`sonnet`) trong `references/orca-ops.md` §4: tự kiểm diff, chạy lại targeted `Verify` trong worktree, `merge --no-ff`, kiểm lại targeted test + typecheck và trả về PM ≤ 12 dòng — giữ log nặng ngoài context của PM.
- Brief `BA-<slug>`, `REVIEW-SPEC`, `REVIEW-STD` (chạy song song 2 trục, ≤ 400 từ/trục) và `REVIEW-FIX-01` trong `references/templates.md`.

### Changed

- **BREAKING:** chuyển vai BA ra khỏi pane gốc Claude sang pane `ba` (`agy` model `auto-neon`) ở cả chế độ chạy độc lập lẫn khi được `pm-orchestrate` gọi; đóng pane `ba` ngay sau khi duyệt Gate 1.
- **BREAKING:** thay vòng đồng bộ cứng theo Wave bằng **Frontier DAG** (task nào có `Depends` đã merge và `May edit` không chồng lấn được bắn ngay tối đa `MAX_PARALLEL`).
- **BREAKING:** chuyển review từ từng task sang **1 lượt review 2 trục song song trên nhánh tích hợp** (`Spec` ∥ `Standards`, có thể giữ `REVIEW-T-nn` tuỳ chọn cho task `hard` có contract phụ thuộc); full test suite + C1 chạy 1 lần ở integration check thay vì chạy lại sau mỗi merge.
- Khi được `pm-orchestrate` gọi, `<TEAM>/board.md` chỉ còn giữ `## Panes` và `## Background` (loại bỏ sổ sách kép với ledger `.howl/pm/runs/<slug>.md`).
- Viết lại `assets/worker.md` theo hướng khẳng định (giảm mạnh mật độ phủ định), tách rõ luật commit theo vai (`ba` / `reviewer` / `tester` không commit) và ghi rõ `dev` bỏ qua file `.howl/dev/plans/<task>.md` khi chạy dưới brief của `pm-orca`.
- Rút gọn `description` của `pm-orca` xuống ≤ 260 ký tự.

## [2.0.1] - 2026-12-03

### Fixed

- Cấm agy headless đủ mọi mode: ngoài `-p` / `--print` / stdin, nay cấm cả `--prompt`, `-i` / `--prompt-interactive`, `--input-format` / `--output-format`, `agy acp`. agy chỉ chạy bằng agy CLI trong pane (hoặc app Antigravity), brief gõ vào ô chat.
- `pane.sh open` từ chối `--cmd` chạy agy headless (chặn trước mọi lệnh Orca, không đổi JSON shape nên không chạy lại round-trip Orca); `--self-check` thêm 6 case (53 filter).

## [2.0.0] - 2026-11-26

### Changed

- **BREAKING:** model mặc định agy: dễ / vừa / tester `auto-hydrogen` (hiện `gemini-4-hydrogen-high`, trước là Gemini Flash / `auto-sonnet` cho tester); khó `[auto-carbon, auto-neon]` (trước Opus → Sonnet). Pane tester và task khó giờ dùng quota nhóm Gemini; nhóm quota theo model của pane.
- **BREAKING:** alias agy theo họ model: `auto-<họ>` = `gemini-<version>-<họ>-high` mới nhất (`auto-hydrogen`, `auto-carbon`, `auto-neon`, `auto-argon`, `auto-flash`); bỏ `auto-gemini`. Phase 0 in model của từng alias trong `orca.yaml`, báo alias không resolve được.

### Added

- Quy tắc: agy chỉ chạy trong pane Orca, brief gõ vào ô chat qua `pane.sh send`; cấm chạy agy headless (`--print`, `-p`, stdin).

## [1.0.0] - 2026-11-26

Bản gọn hấp thu ý tưởng của [delegate-skills](https://github.com/amElnagdy/delegate-skills): Claude chỉ lên plan, viết tài liệu, giao việc và tự kiểm kết quả; agy, codex, muse thực thi. SKILL.md + references + worker.md từ 11.357 xuống khoảng 6.300 từ. Kiểm trên Orca 1.4.269, codex-cli 0.167.2, Muse Code 1.4.25: `pane.sh --self-check` qua (47 filter); pane codex và agy: `send`, `send --clear`, `send` đều `RESULT=idle`; `exec muse` thật trả `RESULT=provider:quota` (account đang 402).

### Added

- Chạy độc lập: pm-orca tự vào plan mode, plan + nội dung SRS / design là gate duy nhất; sau khi duyệt ghi `.howl/ba/srs`, `.howl/ba/design` (khi có) và `.howl/orca/<slug>/plan.md`. Dòng `Team:` trong plan bật tester, devops (dev bắt buộc).
- Provider muse: `fallback` mặc định `agy, codex, muse, claude`. Muse chạy headless bằng `pane.sh exec muse …` (Orca 1.4.269 chưa quan sát được lượt của muse trong pane), hết quota / 402 thì tự đánh dấu account.
- Clear cho pane codex (`/clear`); nguyên tắc từ delegate-skills: "surface, don't absorb", dừng hỏi khi scope đổi, mang quyết định đã chốt sang các brief sau.

### Changed

- **BREAKING:** bỏ hợp đồng bắt buộc với pm-orchestrate, entry gọi thẳng dev, vòng plan-only của worker, pane cross-review cho mỗi task (chỉ task `hard` mới có review bằng provider khác), Gate 2. pm-orchestrate vẫn chọn được `executor: pm-orca` (mục "Called by pm-orchestrate").
- **BREAKING:** brief ≤ 15 dòng với khoá cố định; STATUS bỏ `PLAN_READY`; `MAX_PARALLEL_DEVS` / `MAX_PARALLEL_TESTERS` gộp thành `MAX_PARALLEL` 3; task `hard` code luôn bằng model tier `hard`.
- Clear bắt buộc: brief mới không cần kết quả brief trước luôn `send --clear`; agent không có lệnh clear hoặc clear không xác nhận được → `RESULT=blocked:clear`, PM đóng pane và mở pane mới (trước đây bỏ qua clear và vẫn gửi).
- Fix loop tối đa 3 vòng, vòng 3 mở pane tier cao hơn.
- **BREAKING:** model mặc định của agy (task dễ / vừa) đổi từ Gemini 3.8 Flash sang Gemini 4 Hydrogen: alias `auto-flash` thay bằng `auto-gemini` = model `gemini-<phiên bản>-<họ>-high` có phiên bản cao nhất trong `agy models`, không còn giới hạn ở họ flash. `orca.yaml` cũ ghi `auto-flash` vẫn chạy (đọc như `auto-gemini`) và Phase 0 in cảnh báo đổi tên.
- Watchdog nhắc PM đọc lại `board.md`, `plan.md`, `team.env` (cộng ledger khi có).

### Removed

- Copy `.howl/herdr.yaml` sang `orca.yaml`, cảnh báo khoá `roles:`, mục duyệt thay user (orca-ops § 5 cũ; danh sách câu được / phải hỏi chuyển vào § 3).

## [0.11.0] - 2026-11-24

### Changed

- **BREAKING:** tool account đổi từ `hag` / `hcx` sang `howl` (howls-ai): `pane.sh pick` đọc `howl agy quota` / `howl gpt quota` và `howl <agy|gpt> list`, `--cmd` của pane phải bắt đầu bằng `eval "$(howl agy|gpt env <acct>)"`. Biến override `HAG` / `HCX` thay bằng `HOWL`.
- Fixture quota đổi tên `quota-howl-agy*.txt` / `quota-howl-gpt*.txt`; `pane.sh --self-check` qua (31 filter).

## [0.10.0] - 2026-11-21

Pane agy không còn mang ngữ cảnh của brief trước sang brief mới. Kiểm trên Orca 1.4.258 với agy 1.5.13: `pane.sh --self-check` qua (31 filter); 9 ca test với `orca` giả; vòng thật trên một pane agy: brief A, rồi `send --clear` brief B chạy ở hội thoại mới (lượt đầu 16.364 token ngữ cảnh, bằng một pane vừa mở), câu hỏi tiếp không `--clear` vẫn ở hội thoại của B; sau `/clear` model và thư mục `--add-dir` giữ nguyên.

### Added

- `pane.sh send --clear <handle> …`: trước khi gửi prompt, đưa agent của pane sang hội thoại mới (agy: `/clear`). Pane đang làm việc, đang có hộp thoại, hoặc Orca từ chối thì không gửi prompt và trả `RESULT=blocked:clear` (exit 3). Agent chưa có lệnh tương ứng (codex) thì bỏ qua bước clear và vẫn gửi prompt. Lệnh được ghi thẳng vào terminal: gửi một lệnh slash như prompt (`orca terminal send … --enter`) thì Orca chờ một lượt không bao giờ bắt đầu, và từ đó mọi lần giao việc cho pane ấy đều trả `not-started`.

### Changed

- Brief mới giao cho pane đang `idle` bắt đầu ở hội thoại mới (`send --clear`); trước đây pane giữ ngữ cảnh của brief trước và gửi lại toàn bộ ở mỗi lượt. PM chỉ giữ hội thoại khi worker thực sự cần: prompt nối tiếp brief pane vừa làm ("Plan approved …", plan bị trả lại, yêu cầu sửa, hỏi trạng thái), hoặc brief mới là phần nối trực tiếp của brief cuối cùng pane làm (`FIX-NN` của task pane code ở brief đó, `RETEST-NN` của lượt `RUN` pane chạy ở brief đó).
- `worker.md`: giữa hai brief pane có thể bị clear, không còn gì của hội thoại cũ.

## [0.9.0] - 2026-11-20

Đo vì sao pane agy chạy lâu, từ cơ sở dữ liệu hội thoại của agy (53 brief của ngày 19–20/11, 2.865 lượt gọi model): model chiếm 89% thời gian chạy, lệnh và hook 11%; một brief có trung vị 33 lượt chạy nối tiếp (p90 113), mỗi lượt trung bình 12 giây; 9/53 brief vượt hạn chờ 20 phút. Orca, `pane.sh` và bước kiểm quota chiếm không đáng kể. `pane.sh` không đổi (`--self-check` qua, 28 filter) nên không chạy lại vòng thử trên Orca.

Đã đo thử trên agy 1.5.13 và không đưa vào bản này:

- Thêm vào `worker.md` một dòng yêu cầu gộp nhiều lệnh vào một lượt: 6 lần chạy trên hai bài thử không giảm số lượt (7–13 lượt khi không có dòng này, 11 lượt khi có).
- Đổi tier `easy` sang bản flash `-medium` / `-low`: thời gian chờ token đầu không giảm (4,8–13,7 giây so với 7,6–10,5 giây của `-high`), nên mặc định giữ `-high`. Tổng thời gian thì ngắn hơn vì model nghĩ ít hơn, kết quả đúng như nhau: bài rà 24 mục `-high` 2,9–5,0 phút, `-medium` 2,4–2,5 phút, `-low` 1,4–2,0 phút; bài rà ba tài liệu với mã `-high` 6,5–12,5 phút, `-medium` 4,8 phút, `-low` 3,3 phút. Chưa đo trên task viết code.

### Changed

- PM chia brief theo thời gian làm: brief liệt kê nhiều mục độc lập (tài liệu cần rà, module cần test, lỗi ở các tệp không liên quan) được chia nhóm khoảng 10 phút, mỗi nhóm một pane chạy song song tới `MAX_PARALLEL_DEVS` / `MAX_PARALLEL_TESTERS` (dùng pane `idle` trước, mở pane mới khi mọi pane đang bận); code của một task không chia ra nhiều pane. Mốc: rà một tài liệu khoảng 150 dòng với mã mất 2–3 phút. Brief chạm `AGENT_TIMEOUT_MS` mà worker còn làm là brief quá to: brief cùng loại sau đó chia theo thời gian brief này đã chạy. Trước đây một brief rà 15 tài liệu chạy 29 phút trên một pane.

## [0.8.0] - 2026-11-20

Sửa theo các lỗi gặp ở run ngày 19–20/11: mở pane không kiểm quota, mở pane claude, mở Chrome ngoài khi đang ở trong Orca. Kiểm trên Orca 1.4.258: `pane.sh --self-check` qua (28 filter); `pick` chạy với quota thật của hai account agy và một account codex; một vòng thật trong repo nháp: `open --pick gemini` mở pane agy, giao brief, nhận `STATUS: DONE`, đóng pane; `open --pick claude` (nhóm Claude/GPT của agy và codex đều hết quota) trả exit 7 và không mở pane, cùng brief đó chạy bằng subagent `sonnet` ra `STATUS: DONE`. JSON của Orca không đổi nên các fixture `.json` giữ nguyên; thêm sáu fixture `quota-*.txt` (output thật của `hag quota` / `hcx quota`, đã ẩn email).

### Added

- `pane.sh pick <gemini|claude> [--root <ROOT>] [--out <provider>[:<account>[:<phút>]]]...`: đọc quota (`hag quota` / `hcx quota`) theo nhóm model cần dùng, đi theo `fallback` và `accounts` của `.howl/orca.yaml`, in các dòng `out: …` rồi một dòng cuối `PROVIDER=agy|codex ACCOUNT=<a>`, `PROVIDER=claude ACCOUNT=subagent` hoặc `PROVIDER=none` (exit 2). Provider thiếu CLI hoặc tool account bị bỏ qua.
- Đánh dấu hết quota: `pick --out` ghi account (hoặc mọi account của provider) là hết quota cho nhóm đó trong N phút (mặc định 60) ở `~/.howl/quota/`, dùng khi pane dừng vì lỗi quota mà `hag quota` chưa in nhóm đó.
- Placeholder `{{ORCA}}` (đường dẫn CLI `orca` của run) và `{{REPO}}` (tên repo, dùng cho profile `howl-<repo>`) trong `worker.md`.
- `worker.md` có dòng trang web cho mọi vai: mở trong tab riêng của trình duyệt nhúng Orca (`tab create --profile`, giữ `browserPageId`, truyền `--page`), profile ghi ở dòng `Browser:` của brief, không có thì profile `howl-<repo>` (chưa có thì tạo một lần), không bao giờ `default`; cấm Playwright (trừ `Browser: playwright`), chrome-devtools / MCP trình duyệt khác, `open <url>`; trình duyệt Orca lỗi thì không đổi sang trình duyệt khác: tester dừng với `STATUS: BLOCKED — browser: …`, dev ghi vào báo cáo rồi làm tiếp bằng các bằng chứng khác. Thêm luật Google Sheets dùng chung: chỉ lọc trong filter view riêng, không đổi filter / sort chung.
- Nguyên tắc 10 của SKILL.md: luật trình duyệt và sheet dùng chung áp cho cả pane gốc.

### Changed

- **BREAKING:** `pane.sh open` của pane agent phải có `--pick <gemini|claude>`; thiếu `--pick` thì dừng. `open` kiểm quota lại, từ chối `--cmd` khởi động provider / account khác, thêm `PROVIDER=… ACCOUNT=…` vào dòng kết quả; khi quota trả claude thì không mở pane, in `PANE=none PROVIDER=claude ACCOUNT=subagent` và exit 7. Pane `--no-wait` (như `app - local`) không cần `--pick`.
- **BREAKING:** claude không còn chạy trong pane worker. Khi agy và codex đều hết quota, PM giao cùng brief cho một subagent claude của pane gốc (tool `Agent`, model theo bảng tier của `pm-orchestrate` `delegation.md`: dễ `sonnet`, vừa / khó `opus`, tester `sonnet`; không bao giờ `fable`, không bỏ trống `model`). Subagent được ghi vào bảng Panes (`agent:<name>`, account `subagent`), duyệt plan qua `SendMessage`, tính chung vào `MAX_PARALLEL_DEVS` / `MAX_PARALLEL_TESTERS`.
- Provider + account của mọi lần khởi động agent (pane mới, khởi động lại, đổi model, đổi account) lấy từ `pane.sh pick`, không còn do PM tự đọc quota. Hết quota giữa chừng hoặc hết model khi lỗi capacity: `pick --out` rồi làm theo câu trả lời.
- Task khó không còn được plan trên flash: bỏ bước hạ xuống `auto-flash` khi nhóm "Claude and GPT models" hết trên mọi account agy. Mặc định `models.agy.hard` thành `[auto-opus, auto-sonnet]` (danh sách giờ chỉ là thứ tự thử khi lỗi capacity).
- Vai dev được dùng trình duyệt Orca để tái hiện lỗi lúc chạy (`dev-bugfix`); dòng `Browser:` của brief áp cả cho trường hợp này.

### Removed

- `accounts.claude`, `models.claude` và tool `hcc` khỏi skill. File `.howl/orca.yaml` cũ còn các khoá này, hoặc còn `auto-flash` trong `models.agy.hard`, thì khối 0.2 in `orca.yaml WARNING` và bỏ qua.
- Hướng dẫn hộp thoại trust thư mục của claude trong `orca-ops.md` (không còn pane claude).

### Fixed

- PM mở pane mà không kiểm quota: giờ `pane.sh open` tự kiểm và từ chối account sai.
- PM mở pane claude khi agy / codex hết quota: giờ là subagent.
- Worker mở Chrome ngoài khi đang chạy trong Orca: `worker.md` cấm mọi trình duyệt ngoài trình duyệt nhúng của Orca.

## [0.7.1] - 2026-11-19

### Fixed

- `pane.sh --self-check` chạy từ bản đã cài (không kèm `tests/fixtures`) báo `fail provider-capacity`. Các kiểm mới của 0.7.0 giờ bỏ qua fixture thiếu như các filter cũ, và lệnh kết thúc bằng `self-check: no fixtures`. Chức năng `open` / `send` / `find` / `watchdog` không đổi.

## [0.7.0] - 2026-11-19

Sửa theo ba sự cố của run benchmark ngày 18/11 (tab Orca chưa mount, agy 503 đứng 70 phút, pane PM đứng 4 giờ sau lỗi mạng) và chi phí PM. Kiểm trên Orca 1.4.258: `pane.sh --self-check` qua (18 filter), watchdog chạy thật trên một pane thử; phần thử lại khi tab chưa mount và phát hiện lỗi provider mới kiểm bằng CLI giả lập. Dòng `term_unmounted` trong fixture `list.json` và các fixture `screen-*.json` viết tay theo dạng JSON thật.

### Added

- Khoá tuỳ chọn `models.<provider>.tester` trong `.howl/orca.yaml`: model của vai tester (agy `auto-sonnet`, codex `auto`, claude `sonnet`). File cũ thiếu khoá thì dùng các giá trị này.
- `pane.sh watchdog <key pane PM>` (key = `$ORCA_PANE_KEY`): chạy nền từ Phase 0 khi PM ở trong Orca; lượt chạy của PM chết vì `API Error` thì tự gửi một câu để PM đọc lại ledger và chạy tiếp. Theo pane bằng key nên vẫn chạy sau khi app Orca khởi động lại; dừng lúc dọn dẹp cuối run.
- `pane.sh send` nhận thêm đường dẫn tệp output: hết chờ mà tệp chưa có dòng `STATUS:` mới và màn hình có lỗi provider thì trả `RESULT=provider:quota|capacity` (exit 6).
- Fixture `screen-503.json`, `screen-quota.json`, `screen-api.json`, `screen-api-resumed.json`.

### Changed

- **BREAKING:** không còn pane `ba`. Pane gốc giữ hai vai PM và BA: tự viết SRS, design và phần thêm vào `DESIGN.md` bằng `ba-srs`, `ba-design`, `ba-ui`, cả ở bước 1 lẫn khi sửa SRS / design giữa run. Bỏ brief `BA-SRS`, `BA-DESIGN`; Phase 0 (nhánh, team, watchdog) chạy khi cần pane đầu tiên, tức sau Gate 1.
- **BREAKING:** pane `tester-k` không còn dùng tier `easy` (Gemini flash trên agy) mà dùng `models.<provider>.tester`. Nhóm quota của model đó hết trên mọi account agy thì sang provider kế, không hạ xuống flash.
- Lỗi 503 / "No capacity" / "Model unavailable" / overloaded được xử lý như hết quota của model: PM đọc màn hình xác nhận một lần rồi thoát agent, lấy model kế trong danh sách của tier hoặc provider kế, không chờ thêm một vòng timeout và không hỏi người dùng.
- `pane.sh open`: tách pane không ra handle và pane neo đang `orphaned` (tab mở bằng CLI không focus) thì tự `orca terminal switch` rồi thử lại một lần. `pane.sh find` tìm được pane của tab chưa mount qua `recordedPaneKey` (trước đây báo `STATE=lost`) và cũng thử mount trước khi báo `orphaned`.
- Pane `orphaned` còn brief đang chạy thì giữ lại và làm việc qua handle; chỉ đóng pane `orphaned` đang rảnh.
- `pane.sh send` in `RESULT=… PANE=<handle>`. Các brief có kết quả được xử lý cùng nhau (plan-only của một wave, review của một wave, `TC-*` nhiều module) chạy chung một lệnh nền; PM xử lý mỗi lần chờ trả về trong tối đa hai message.
- Brief `RUN-*` / `RETEST-*` có case web bắt buộc có dòng `Browser:`.
- PM được duyệt thay người dùng việc đo coverage ngoài cây của `dev-implement` (tải một công cụ đo); `worker.md` ghi đây không phải lý do dừng.
- Phase 0 gợi ý một lần: pane PM chạy model cao hơn bậc `medium` thì đổi bằng `/model` để giảm chi phí.

### Removed

- Dòng "Gate 1 hint" (đề xuất `tester: happy` cho run M nhỏ): mức Tester theo rủi ro nay thuộc `pm-orchestrate` `flow.md` bước 2.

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
