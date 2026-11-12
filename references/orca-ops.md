# Vận hành Orca

Cú pháp gốc của CLI: `orca --help` và `orca skills get orca-cli --full` (khớp version app đang cài). File này chỉ ghi cách PM dùng chúng. `orca` = giá trị `ORCA` trong `<TEAM>/team.env` (CLI có thể không nằm trên PATH); `<H>` = handle `term_…` của pane ở bảng Panes. Đã kiểm với Orca 1.4.257 trên macOS.

## 1. Lệnh chuẩn

```bash
# Giao việc — MỘT lệnh Bash run_in_background: true
orca terminal send --terminal <H> --text "Plan duyệt. Thực hiện brief <TEAM>/briefs/T-03.md, ghi report <TEAM>/reports/T-03.md" --enter --wait-submit 10 --json \
  && orca terminal wait --terminal <H> --for tui-idle --timeout-ms <AGENT_TIMEOUT_MS> --json

# Chẩn đoán (chỉ khi lệnh nền đã thoát: timeout, idle thiếu STATUS, sự cố)
orca terminal list --json                          # handle + worktreeId của pane còn sống
orca worktree ps --json                            # agents[].state: working | idle | …, theo worktree
orca terminal read --terminal <H> --screen --json  # khung hình hiện tại (hộp thoại, dòng trạng thái)
orca terminal read --terminal <H> --limit 200 --json   # lịch sử output

# Nhãn pane, đóng pane
orca terminal set-pane-title --terminal <H> --title "dev-1 - <provider> <model> - <acct>" --json   # nhãn pane; mất khi app khởi động lại → đặt lại
orca terminal close --terminal <H> --json          # đóng MỘT pane team bạn đã mở; KHÔNG dùng `--tab` (tab có thể chứa pane PM) hay `--worktree … --all`

# Trả lời hộp thoại (chỉ sau khi đã đọc màn hình)
orca terminal send --terminal <H> --enter --json           # Enter trần
orca terminal send --terminal <H> --text $'\e[B' --json     # mũi tên xuống ($'\e[A' lên); rồi Enter bằng lệnh riêng
orca terminal send --terminal <H> --text "1" --json        # phím số
orca terminal send --terminal <H> --interrupt --json       # ctrl+c
```

Kết quả `terminal wait`: `satisfied: true` = agent về idle; `satisfied: false` + `blockedReason` = agent đang hiện hộp thoại (trả về ngay, không chờ hết timeout); `error.code: "timeout"` = hết giờ, agent còn working.

## 2. Chờ theo sự kiện, không polling

- Mỗi lần giao việc là MỘT lệnh Bash chạy nền (`run_in_background: true`) theo mẫu mục 1. Harness báo bạn khi lệnh thoát.
- `send` phải trả `stages` có `turn_started`. Chỉ có `input_accepted` = chưa chứng minh agent nhận lượt: KHÔNG gửi lại; đọc màn hình (`--screen`) trước.
- Giữa chừng KHÔNG gọi `terminal read/show/wait`, KHÔNG `sleep`. Làm việc khác hoặc chờ lệnh nền báo về.
- Worker chỉ dừng khi: `PLAN_READY` | `NEED_INPUT` | `BLOCKED` | `DONE` — ghi vào file output rồi về idle.
- Song song = nhiều lệnh nền, mỗi pane một lệnh. Ghi từng lệnh vào bảng `## Background` của `board.md` (bắt đầu, hạn timeout).
- Bash background có trần thấp hơn `AGENT_TIMEOUT_MS` → dùng giá trị trần làm `--timeout-ms`.

Khi lệnh nền thoát, xem output:
- `satisfied: true` → đọc file output trong brief (plan, report, review…).
- `blockedReason` → mục 3.
- `timeout` → `orca terminal read --terminal <H> --screen --json`.
  - Vẫn đang working → chạy nền lại riêng `orca terminal wait --terminal <H> --for tui-idle --timeout-ms <AGENT_TIMEOUT_MS> --json` (không `send` lại).
  - 2 lần timeout liên tiếp cho cùng task → báo user.
- Idle mà file output chưa có dòng `STATUS:` → đọc màn hình, rồi giao nền "Tình trạng <ID>? Ghi file nếu đã xong". Không giao lại từ đầu.

## 3. Xử lý sự cố

- `send` lỗi `agent_prompt_blocked`: agent đang hiện hộp thoại quyền / trust; prompt CHƯA được gửi. Đọc màn hình, trả lời hộp thoại (mục 5) bằng `--text` và `--enter` ở hai lệnh riêng, rồi giao lại.
- `send` lỗi hoặc mất phản hồi giữa chừng: KHÔNG gửi lại mù quáng — lặp đúng lệnh cũ kèm `--retry-request <requestId>` mà receipt đã báo; không có id → đọc màn hình trước.
- `blockedReason: agent-trust-workspace`: hộp thoại trust thư mục → áp mục 5. agy và codex chọn sẵn "Yes" → Enter trần. claude chọn sẵn "No, exit" → gửi `$'\e[B'`, đọc lại màn hình thấy con trỏ ở "Yes", rồi Enter trần. Sau đó `terminal wait … --for tui-idle --timeout-ms 60000`.
- `blockedReason: agent-sign-in-prompt` lúc khởi động: thường tự qua trong vài giây (agent đang đăng nhập bằng account của `eval`). `wait` lại một lần; vẫn vậy → đọc màn hình; cần đăng nhập thật → hỏi user.
- `blockedReason: agent-update-prompt` (codex "Update available", mặc định là "Update now"): KHÔNG Enter. Gửi phím số của "Skip" (`--text "2"`), đọc lại màn hình. Cập nhật CLI là việc của user.
- `blockedReason: agent-hooks-review-prompt` (codex "Hooks need review"): quyết định trust hook là của user → hỏi user, để nguyên trạng thái.
- `blockedReason: agent-interactive-prompt`: hộp thoại khác (màn hình chào, chọn model…). Đọc màn hình; chỉ là thông báo "Press enter to continue" → Enter trần; ngoài danh sách tự duyệt mục 5 → hỏi user.
- Mọi hộp thoại: đọc `--screen` TRƯỚC, không bao giờ Enter theo vòng lặp.
- `terminal_handle_stale` hoặc lệnh lỗi giữa chừng: thường là app Orca vừa thoát / khởi động lại (pane và handle vẫn sống nhờ daemon). `orca status --json`; `runtime.state: not_running` → `orca open --json`; rồi chạy nền lại riêng `terminal wait` với handle cũ (không `send` lại). Handle không còn trong `orca terminal list --json` → pane đã mất, mở pane mới (dòng dưới). `paneTitle` không giữ qua lần khởi động lại, đừng dựa vào nó.
- App Orca thoát lặp lại trong lúc worker chạy, hoặc worker đứng ở "Running command…" mà không có tiến trình con (`pgrep -P <pid agent>` rỗng): lỗi đã gặp với agy trên Orca 1.4.257, chưa rõ nguyên nhân. Dừng giao việc mới, báo user; đề xuất chuyển vai đó sang provider khác hoặc chạy run bằng `pm-herdr` / `subagents`.
- Agent chết, pane còn ở shell prompt: gửi lại lệnh khởi động vào chính pane đó — `orca terminal send --terminal <H> --text 'eval "$(<tool> env <acct>)" && command <cli> <cờ>' --enter --json` (provider + model + account đang ghi ở bảng Panes), `wait` tới idle. Pane đã mất → split pane mới trong tab của run theo SKILL.md mục 0.4 (không mở tab mới), cập nhật bảng Panes. Gửi lại `<TEAM>/worker.md` + brief hiện tại, ghi chú trên board (agent mới không nhớ ngữ cảnh cũ).
- Lệnh khởi động báo lỗi cờ (vd codex `--ask-for-approval … cannot be used with …`): lệnh đã chạy qua alias của shell. Luôn gọi `command <cli>`.
- Tester `NEED_INPUT` vì thiếu tài khoản test → hỏi user, ghi `<ROOT>/.howl/tester/.env` quyền `0600`, thêm vào `.gitignore`, giao lại; đăng nhập lỗi / OTP / 2FA / captcha → nhờ user đăng nhập tay trên trình duyệt của pane đó.
- Worker báo không có skill brief ghi: skill chưa cài cho provider đó (providers.md mục 4) → giao "Đọc <đường dẫn file: của brief> và làm theo"; báo user lệnh `npx skills add … -a <agent>` (skill chỉ nạp lúc start, cài xong phải khởi động lại agent).
- agy không đọc được file trong `<ROOT>/.howl`: cách chính là `--add-dir <ROOT>/.howl` lúc start (kiểm lại flag). Vẫn lỗi → copy file cần thiết (`worker.md`, `config.md`, brief, SRS, design, plan…) vào `<worktree>/.howl/orca/<slug>/` (exclude khỏi git như `<TEAM>`), dùng đường dẫn đó trong brief; bạn đọc output ở đó bằng đường dẫn tuyệt đối.
- Lint / test / grep chạy ở `<ROOT>` quét cả `.howl/.wt/` (vd test trùng) → chạy lệnh trong worktree; cần sửa ignore của tool → hỏi user.

## 4. Plan gate (dựa trên file)

Worker start bypass quyền. Không bật plan mode của provider (cách bật khác nhau giữa agy, codex, claude và tốn tool call): gate nằm ở file plan + `worker.md`. Chỉ brief cần plan (SKILL.md § 6 nguyên tắc 4: tier `hard`, chạm schema / public API / dependency, `OPS-PIPE`) đi qua: prompt "CHỈ lập plan" → plan ra file → bạn duyệt → prompt "Plan duyệt. Thực hiện". `T-nn` / `FIX-NN` tier `easy` / `medium` và mọi brief còn lại (`BA-*`, `REVIEW-*`, `TC-*`, `RUN-*`, `RETEST-*`, `REPORT`, `DOCS`, `OPS-ENV`, `OPS-DEPLOY-*`, `OPS-RELEASE`) thực hiện ngay; kiểm diff mục 4.5 là gate.

### 4.2 Lập plan
Prompt "Đọc <TEAM>/worker.md, rồi CHỈ lập plan cho brief <TEAM>/briefs/<ID>.md (ghi file plan, `STATUS: PLAN_READY`, dừng)". Worker ghi plan vào file plan của brief (`T-nn`: `<ROOT>/.howl/dev/plans/<ID>.md`; còn lại `<TEAM>/plans/<ID>.md`; mẫu trong `<TEAM>/worker.md`), dòng cuối `STATUS: PLAN_READY`, rồi dừng. `worker.md` cấm sửa file khác trước khi được duyệt; bước kiểm diff mục 4.5 bắt vi phạm.

### 4.3 Tiêu chí duyệt (đủ cả bốn)
- Chỉ đụng file brief cho phép.
- Không thêm dependency, không đổi schema / public API ngoài design.
- Phủ Definition of Done và các dòng SRS / batch của brief; logic mới có test viết trước và gate C1 (`dev-implement`), bug có unit test hồi quy (`dev-bugfix`).
- Không đổi quyết định của SRS / design / task plan đã duyệt (đổi → trả về pm-orchestrate, SKILL.md § Hợp đồng pm-orchestrate).

Plan đụng danh sách "PHẢI hỏi user" ở mục 5 → hỏi user.

### 4.4 Duyệt / trả sửa
- **Duyệt**: prompt "Plan duyệt. Thực hiện brief <TEAM>/briefs/<ID>.md, ghi report <TEAM>/reports/<ID>.md".
- **Duyệt task hard** (plan bằng model tier `hard`, code bằng model tier `medium` của cùng provider):
  1. Thoát agent (`orca terminal send --terminal <H> --text "/exit" --enter --json`, hoặc `--interrupt` lặp nếu cần); `orca terminal read --terminal <H> --screen --json` tới khi thấy shell prompt.
  2. `orca terminal send --terminal <H> --text 'command <cli> <cờ providers.md mục 2 với model tier medium>' --enter --json` rồi `orca terminal wait --terminal <H> --for tui-idle --timeout-ms 90000 --json` (cùng pane, account giữ nguyên trong env pane).
  3. `orca terminal set-pane-title --terminal <H> --title "<name> - <provider> <model medium> - <acct>" --json`, cập nhật Model ở bảng Panes.
  4. Prompt "Đọc <TEAM>/worker.md, plan đã duyệt <file plan của brief>, thực hiện brief <TEAM>/briefs/<ID>.md, ghi report <TEAM>/reports/<ID>.md".
- **Trả sửa**: prompt nhận xét một dòng (dài → append vào brief rồi trỏ tới). Tối đa `MAX_PLAN_ROUNDS` vòng, quá → hỏi user.
- Ghi mỗi lần duyệt / trả sửa vào `## Approvals` của `board.md` (brief, vòng, kết quả). Quá `MAX_PLAN_ROUNDS` mà tự quyết thay user → thêm `Ruling:` vào ledger pm-orchestrate.

### 4.5 Sau DONE
- `git -C <wt> status --short` và `git -C <wt> diff --stat feat/<slug>...HEAD` chỉ chứa file brief cho phép; không lockfile / dependency mới.
- Sai phạm vi → không merge, brief sửa trỏ rõ file thừa. Thấy dấu hiệu việc thuộc "PHẢI hỏi user" đã bị làm → dừng giao việc cho worker đó, báo user.

Không có hộp thoại nào chặn một lệnh sai trước khi nó chạy: giới hạn chỉ nằm ở brief ("Được phép sửa" / "Không được sửa"), `worker.md` và bước kiểm diff này.

## 5. Chính sách duyệt quyền thay user

Mặc định phải hỏi user trước khi trả lời mọi hộp thoại của agent khác. Danh sách "ĐƯỢC tự duyệt" dưới đây là uỷ quyền tường minh của user cho vai PM, chỉ ghi đè mặc định đó trong đúng phạm vi liệt kê.

Bạn ĐƯỢC tự duyệt:
- Trust thư mục `<ROOT>`, `<ROOT>/.howl`, `<ROOT>/.howl/.wt/<slug>-dev-k`, `<ROOT>/.howl/.wt/<slug>-devops` (và `<ROOT>/.howl` qua `--add-dir`).
- Deploy lên môi trường **test** và gọi app test (Playwright / HTTP) khi Gate 1 bật DevOps / Tester, đúng `envs.test` của `.howl/config.yaml`.
- Plan của worker đạt đủ tiêu chí mục 4.3.
- Hộp thoại quyền hiếm gặp phát sinh (agy bypass thường không hỏi): đọc/tìm file trong dự án; tạo/sửa file trong phạm vi brief và trong `<TEAM>`; chạy test, lint, typecheck, build, formatter; `git status/diff/log/add/commit`; `git merge` giữa các nhánh `feat/<slug>*`; cài dependency đúng lockfile hiện có mà không sửa lockfile (vd `npm ci`, `pnpm install --frozen-lockfile`).

Bạn PHẢI hỏi user trước khi duyệt:
- Thêm, xoá, nâng cấp dependency; sửa lockfile.
- Lệnh gọi mạng ngoài việc cài dependency và môi trường test (curl, deploy prod, gọi API thật).
- Xoá hàng loạt (`rm -rf` ...), sửa file ngoài dự án và các worktree của team.
- Đụng secrets, `.env`, credentials; DB hoặc migration trên môi trường thật.
- `git push`, `reset --hard`, `rebase`, force, xoá nhánh (trừ `branch -d` nhánh phụ khi dọn mục 6); sửa CI hoặc hạ tầng.
- Bất cứ điều gì bạn không chắc. Khi nghi ngờ: để nguyên trạng thái blocked và hỏi user.

Worker bypass không hỏi quyền: danh sách "PHẢI hỏi user" được giữ bằng `worker.md` (worker dừng với `STATUS: NEED_INPUT`), brief và bước kiểm diff mục 4.5.

Ghi mọi quyết định duyệt vào `## Approvals` của `board.md`.

## 6. Đóng pane và dọn dẹp

- **Brief xong** (`DONE` đã kiểm): KHÔNG đóng; pane ở lại `idle` chờ việc kế của cùng vai (SKILL.md § 5 Vòng đời).
- **Vai hết việc trong run** (`ba` sau Gate 1; pane mà task plan còn lại không có việc cho model của nó): bước 1–2 cho riêng pane đó. Worktree giữ lại cho pane cùng slot sau.
- **Cuối run** (tự động, sau khi merge nhánh phụ cuối bước 4 xanh; merge lỗi → không dọn): cả mục. Dùng giá trị thật từ `<TEAM>/team.env` và `board.md`:

1. `git -C <wt> status --short` cho từng `<ROOT>/.howl/.wt/<slug>-dev-k` và `<ROOT>/.howl/.wt/<slug>-devops`. Còn thay đổi chưa commit → báo user, bỏ qua worktree đó.
2. Pane còn ghi `open` trong bảng Panes → đóng đúng các pane đó, không đụng pane khác (đóng pane là kết thúc agent bên trong), đánh `closed` ở bảng Panes:
   ```bash
   orca terminal close --terminal <H> --json
   ```
3. `git worktree remove <wt>` cho từng worktree. Lệnh từ chối → báo user nguyên văn lỗi, KHÔNG thêm `--force`.
4. `git -C <ROOT> branch -d <nhánh>` cho từng `feat/<slug>-dev-k` / `feat/<slug>-devops` có worktree đã gỡ. Chỉ `-d`, không `-D`; nhánh chưa merge → giữ, báo user.
5. Repo vẫn đăng ký trong Orca (không gỡ); giữ `feat/<slug>` và thư mục `<TEAM>` (`.howl/orca/<slug>/`). Merge vào `<BASE>`, push vẫn là việc của user.
6. Ghi vào `## Decisions` của `board.md`: `worktree: removed n / kept n (lý do)`, nhánh phụ đã xoá / giữ; dùng đúng dòng này cho mục **orca** của khối Return.

## 7. Quota, account, đổi provider

Theo [providers.md](providers.md) mục 3: chọn provider đầu tiên trong `fallback` còn account có quota (agy > codex > claude, chung mọi vai), model theo tier; hết mọi account → provider kế trong `fallback` (agy > codex > claude mặc định); hết mọi provider → dừng giao việc mới, báo user giờ reset sớm nhất. Ghi account / provider đang dùng vào bảng Panes; mọi lần đổi (lý do, từ → sang) vào `## Decisions` của `board.md`.
