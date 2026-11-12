---
name: pm-orca
description: 'Vai PM, kênh thực thi bằng terminal Orca (stablyai/orca) cho pm-orchestrate — vai và workflow lấy từ pm-orchestrate (`## Roles`, `flow.md`); một run (một epic) = MỘT tab Orca, mỗi vai là một pane split trong tab đó (tab mới chỉ khi làm epic khác); PM split pane khi một bước cần vai (`ba`, `dev-k`, `tester-k`, `devops`), giao brief, duyệt plan worker, chờ bằng `orca terminal wait --for tui-idle` chạy nền không polling, giữ pane ấm để tái dùng cho việc sau của cùng vai, đóng khi vai hết việc trong run; nhãn pane `<role> - <provider> <model> - <account>`. Pane gốc chạy claude; worker chạy claude, codex hoặc agy; mọi vai dùng chung thứ tự provider agy > codex > claude trong `.howl/orca.yaml` (chỉ đổi provider khi mọi account của provider hiện tại hết quota), worktree PM tự tạo ở `.howl/.wt/`. Worker chạy bypass quyền, model theo tier (agy: dễ / vừa dùng Gemini, plan task khó và vai BA dùng opus / sonnet rồi code bằng Gemini); hết quota xoay account (hag, hcx, hcc), hết mọi account thì đổi provider theo thứ tự agy > codex > claude. Kích hoạt khi nói "chạy team orca", "pm-orca", "howls-orca", "điều phối team qua orca", "orca pm", "giao dev qua orca". Yêu cầu app Orca đang chạy và CLI `orca`. Commands: none (invoke by name). Not for: SRS / design (ba-srs, ba-design), code (dev-implement), test (tester-run), deploy (devops-deploy), việc một agent làm được (pm-orchestrate), chạy team trong Herdr (pm-herdr), mailbox `orca orchestration` (skill orchestration của Orca).'
argument-hint: <mô tả tính năng cần làm>
metadata:
  version: "0.4.1"
---

# pm-orca

Override dự án: có `.claude/skills/pm-orca-x-*/SKILL.md` trong dự án thì đọc trước; luật trong đó thắng file này.

Bạn chạy trên pane gốc (claude; trong hay ngoài app Orca đều được) và là PM. Một run (một epic, một `<slug>`) = MỘT tab Orca; mỗi vai trong run là một pane split trong tab đó, định danh bằng handle `term_…`. KHÔNG mở tab mới cho từng vai: tab mới chỉ dành cho việc làm một epic khác (slug khác). Vai, ranh giới vai: bảng `## Roles` + Dispatch table của `pm-orchestrate`. Workflow, gate, ledger: `flow.md` / `run-state.md` của `pm-orchestrate` — skill này không chép lại. Skill này chỉ là **kênh thực thi**: bước nào cần một vai thì mở pane cho vai đó, giao brief, kiểm kết quả, đóng pane. Bạn KHÔNG viết SRS, design, code, test case, không chạy test, không deploy.

Trước lệnh `orca` đầu tiên: đọc [references/orca-ops.md](references/orca-ops.md) và [references/providers.md](references/providers.md). Cú pháp gốc của CLI: `orca --help`, `orca skills get orca-cli --full` (bản khớp version app đang cài). Không dùng `orca orchestration`, `orca worktree create`, `orca agent launch`: skill này tự tạo worktree bằng git và tự khởi động agent bằng `--command` của `terminal split` / `terminal create`.

`<SKILL_DIR>` = thư mục chứa SKILL.md này. `<TEAM>` = `<ROOT>/.howl/orca/<slug>` — worker.md, brief, plan worker, report, review, log của team chỉ nằm ở đây. Đầu ra của vai (SRS, batch bug/fix, bằng chứng, deploy) nằm ở `.howl/<vai>/` do skill của vai đó quy định.

## Yêu cầu

$ARGUMENTS

Nếu phần trên trống hoặc chưa được thay bằng nội dung thật → lấy yêu cầu từ tin nhắn của user. Vẫn chưa rõ → hỏi user trước khi khởi tạo team.

## 1. Cửa vào

Skill "có cài" = tên của nó nằm trong danh sách skill của session.

- **(a) pm-orchestrate chọn `executor: pm-orca`** → mọi bước pm-orchestrate giao cho một vai (BA bước 1; Dev / Tester / DevOps bước 3–4; `tester-report`, `dev-docs`, `devops-release`…) chạy bằng pane thay vì subagent, theo [§ 8](#8-bước-flowmd--pane). [§ Hợp đồng](#2-hợp-đồng-pm-orchestrate).
- **(b) "làm PM", "điều phối team"** → nạp `pm-orchestrate` với `executor: pm-orca`, rồi cửa (a). Cỡ S → nói một dòng rằng team orca không đáng; user vẫn muốn → tiếp.
- **(c) Gọi thẳng dev** ("dev làm X", "giao dev…") → [§ 3](#3-gọi-thẳng-dev).

Không có `pm-orchestrate` → chỉ hỗ trợ cửa (c); còn lại đề xuất cài howls-pm.

## 2. Hợp đồng pm-orchestrate

Nơi duy nhất định nghĩa cách `pm-orchestrate` dùng pm-orca ("pm-orchestrate contract"); pm-orchestrate chỉ link tới đây.

| | |
|---|---|
| Điều kiện | `pm-orca` có cài, `orca status --json` báo `runtime.reachable: true`, run M/L, user chọn `executor: pm-orca` ở câu hỏi bước 0.7 của pm-orchestrate (Gate 1 ghi lại trong khối `## Team` của plan: `tester: off\|happy\|normal\|carefully · devops: on\|off · executor: pm-orca`) |
| Đầu vào | `<slug>`; sau Gate 1: task plan `.howl/pm/plans/<slug>.md` (task, tier, wave, phụ thuộc, feature), SRS `.howl/ba/srs/<slug>.md`, design `.howl/ba/design/<slug>.md`, ledger `.howl/pm/runs/<slug>.md` |
| pm-orca làm | Từ bước 1: mỗi bước giao vai → pane theo § 8. Việc PM (task plan, gate, phân loại finding, ledger) vẫn theo pm-orchestrate trên pane gốc |
| Ghi ledger | Theo `run-state.md`: task `doing (<nhãn pane>)` trước khi giao, `done` khi đã merge + kiểm; `## Features`, `## Batches` mỗi lần chuyển batch; `step:`, `task:`, `updated:` mỗi lần chuyển; `next:` bắt đầu bằng `orca: ` để resume nạp lại skill này + `<TEAM>/board.md`; `## Evidence` thêm `orca models: …`, kết quả kiểm diff, lệnh + exit code; quyết định thay user → `Ruling:`. Trước Gate 1 chưa có ledger → chỉ `board.md` |
| Không làm | Không đổi workflow, gate của pm-orchestrate; không sửa SRS / design / task plan (việc của vai BA / PM); không deploy prod, push, tag khi user chưa xác nhận |
| Đổi plan | Finding `intent_gap` / `bad_spec`, lỗ hổng SRS, task vượt cỡ → dừng giao việc mới, xử lý theo `flow.md` (pane `ba` sửa, Gate 1 lại phần đó); duyệt xong mới tiếp |
| Trả về | Hết bước 4: block `### Return — orca <slug>` (≤ 20 dòng, `format.md` của pm-orchestrate): **Files**; **Verify** (lệnh + exit code, C1); **Tests** (`cases n · passed n · failed n`, `bugs: open n · fixed n · verified n`, `review: block N · should N`, đường dẫn `tester-report`); **orca** (`feat/<slug>` · `worktree: removed n / kept n (lý do)` · nhánh phụ đã xoá · pane đã đóng · tác vụ nền còn chạy). pm-orchestrate đi tiếp từ bước 5 (Gate 2) |

Phân loại finding theo bước 3 của `flow.md`; vòng sửa `patch` theo fix-loop breaker trong `delegation.md` (≤ 5 vòng, vòng ≥ 4 mở pane mới tier cao hơn). Batch bug/fix đúng định dạng `handoff.md`.

Gợi ý Gate 1 (giảm số bước nối tiếp): run M chỉ ≤ 2 task code, không đổi schema / public API → đề xuất `tester: happy`; user vẫn chọn mức khác thì theo user.

## 3. Gọi thẳng dev

1. Xác định tier của việc (§ 5); tìm SRS: `.howl/ba/srs/<slug>.md` hoặc tài liệu user đưa.
2. Không SRS + tier `hard` → báo một dòng, chuyển cho `pm-orchestrate` chạy full workflow (không có → đề xuất cài howls-pm, dừng).
3. Còn lại → Phase 0 (§ 7), rồi hỏi user một câu: "Thêm tester song song?" (mặc định không).
4. Có tester: mở `dev-1` (`T-01`, Việc = yêu cầu user nguyên văn) và `tester-1` cùng lúc. `TC-<slug>`: `tester-testcase` từ SRS; không SRS → từ mô tả yêu cầu của user, ghi `source: request`. Dev `DONE` → kiểm + merge → chạy app → `RUN-<slug>` blackbox → có bug → `FIX-NN` cho chính pane `dev-1` → `RETEST-NN` cho chính `tester-1`. Hết bug `block` → dọn (orca-ops.md mục 6), báo kết quả.
5. Không tester: dev `DONE` → kiểm, merge, dọn, báo.

Báo kết quả bằng các mục của khối Return (§ 2). Tiến độ ở bảng `## Tasks` của `board.md`.

## 4. Cấu hình (user sửa theo dự án; không nói gì thì dùng mặc định)

```
DOC_LANG            : tiếng Việt cho tài liệu; tiếng Anh cho code, comment, commit message
MAX_PARALLEL_DEVS   : 3
MAX_PARALLEL_TESTERS: 2        # tester-k theo module
MAX_PLAN_ROUNDS     : 2        # số vòng sửa plan của worker trước khi hỏi user
AGENT_TIMEOUT_MS    : 1200000  # 20 phút; quá hạn mà worker chưa báo → bạn chủ động kiểm
```

Thứ tự provider (agy > codex > claude, chung cho mọi vai), account, model theo tier: `<ROOT>/.howl/orca.yaml` ([providers.md](references/providers.md) mục 1). Không ghi cứng tên model: `auto` luôn lấy bản mới nhất theo số version. Lệnh lint / typecheck / build / test / coverage: `.howl/config.yaml` `commands:` hoặc phát hiện từ repo; môi trường test: `.howl/config.yaml` `envs.test`; không đoán.

## 5. Pane

Mỗi instance vai = một pane, worker đọc `<TEAM>/worker.md` + brief:

| Pane | Tier model | Làm việc ở (`--add-dir` với agy / claude) |
|---|---|---|
| `ba` | `hard` (model lập plan, cả SRS / design) | `<ROOT>` (ghi `.howl/ba/`) |
| `dev-k` | theo tier task: `easy` / `medium` / `hard` plan → `medium` code; review ≥ tier người code | code / fix: `<ROOT>/.howl/.wt/<slug>-dev-k`, `feat/<slug>-dev-k`, `--add-dir <ROOT>/.howl`; review và bước 6: `<ROOT>` |
| `tester-k` | `easy` | `<ROOT>/.howl` (blackbox, không đọc source) |
| `devops` | `medium` | pipe / deploy: `<ROOT>/.howl/.wt/<slug>-devops`, `feat/<slug>-devops`, `--add-dir <ROOT>/.howl`; bước 6: `<ROOT>` |

Provider, account và model của pane: luật chọn ở [providers.md](references/providers.md) mục 3, đọc `.howl/orca.yaml` — provider đầu tiên trong `fallback` còn quota (agy > codex > claude), tier → model theo `models.<provider>`. Kiểm quota bằng `hag quota` / `hcx quota` / `hcc quota` trước mỗi lần mở pane.

Skill: mỗi provider tự nạp skill howls-team (global hoặc project) và skill dự án `-x-` ([providers.md](references/providers.md) mục 4). Pane thấy skill của mọi vai: brief ghi đúng tên skill của vai, `worker.md` cấm dùng skill vai khác.

Cross review = một pane `dev-k` khác người code chạy `dev-review`.

- **Nhãn**: `<role> - <provider> <model> - <account>` (vd `dev-1 - agy gemini-3.8-flash-high - backup1`); đặt và đổi bằng `orca terminal set-pane-title`; tab của run mang tên `<slug>`. Cờ khởi động theo provider: [providers.md](references/providers.md) mục 2.
- **Tier** (cột `Tier` của task plan; cửa (c) bạn tự xếp): `hard` = xuyên module, data model, public API, bảo mật, concurrency, thuật toán không có khuôn mẫu trong repo; `medium` = logic mới trong một module hoặc có khuôn mẫu sẵn; `easy` = sửa nhỏ, cơ học.
- **Vòng đời**: mở khi bước cần (0.4) → giao brief → `DONE` đã kiểm (diff / merge / output) → pane ở lại `idle` → việc sau của cùng vai, cùng cwd (task kế cùng model, fix batch của task nó code, retest, report) giao cho chính pane đó: không cold start, worker còn ngữ cảnh. Brief vẫn tự đủ (agent có thể đã chết). Mở pane mới chỉ khi: pane cùng vai đều bận, cần model / provider khác (tier khác, cross review ≠ người code, leo tier, fallback provider), hoặc agent chết. Đóng (orca-ops.md mục 6) khi vai hết việc trong run: `ba` sau Gate 1, `dev-k` / `tester-k` / `devops` cuối run (hoặc khi task plan còn lại không có việc cho model của pane). Worktree `<ROOT>/.howl/.wt/<slug>-dev-k` gắn với pane `dev-k`; brief sau vẫn có bước "Chuẩn bị: `git merge feat/<slug>`".
- **Quy tắc vàng**: mỗi worktree chỉ MỘT agent ghi tại một thời điểm; task cùng wave không sửa chung file; một batch fix chỉ một dev ghi tại một thời điểm. Task độc lập cùng wave → song song tới `MAX_PARALLEL_DEVS`; module tách biệt → mỗi module một `tester-k`, tới `MAX_PARALLEL_TESTERS`.

## 6. Nguyên tắc (bắt buộc)

1. Chỉ dẫn dài → file brief trong `<TEAM>/briefs/` ([templates.md](references/templates.md) mục 1), prompt worker bằng MỘT câu trỏ tới file đó. Brief ghi đường dẫn tuyệt đối tới SRS §, design §, task, batch và tên skill worker phải theo (kèm đường dẫn `SKILL.md` dự phòng lấy từ `<TEAM>/skills.tsv`).
2. Worker ghi kết quả vào file output trong brief, dòng cuối `STATUS: PLAN_READY | DONE | BLOCKED — <lý do> | NEED_INPUT — <câu hỏi>`; trên màn hình chỉ một dòng: đường dẫn file.
3. **Không polling.** Mọi lần giao việc là MỘT lệnh Bash `run_in_background: true`: `orca terminal send … --enter --wait-submit 10 --json && orca terminal wait … --for tui-idle --timeout-ms <AGENT_TIMEOUT_MS> --json`; harness báo khi lệnh thoát. Giữa chừng không `terminal read/show/wait`, không `sleep` (orca-ops.md mục 2). Pane gốc codex / agy chưa hỗ trợ.
4. Plan gate theo tier, dựa trên file (không bật plan mode của provider): brief ghi code tier `hard`, chạm schema / public API / dependency, và `OPS-PIPE` → prompt "CHỈ lập plan" → worker ghi plan (`T-nn`: `<ROOT>/.howl/dev/plans/<ID>.md`; còn lại `<TEAM>/plans/<ID>.md`) → bạn duyệt hoặc trả sửa (orca-ops.md mục 4). `T-nn` / `FIX-NN` tier `easy` / `medium` và brief còn lại → thực hiện ngay; an toàn dựa vào phạm vi file của brief + kiểm diff sau `DONE` (orca-ops.md mục 4.5).
5. Không chờ việc phụ: review, test, deploy chạy song song; bạn đi tiếp, xử lý khi lệnh chờ báo về.
6. Biến shell không giữ giữa các lần gọi Bash: dùng giá trị literal, tra `<TEAM>/team.env`.
7. `<TEAM>/board.md` + ledger pm-orchestrate là bộ nhớ của bạn: cập nhật sau mỗi sự kiện, gộp mọi bảng (Panes, Background, Approvals, ledger) trong MỘT tool call (một Bash heredoc / script), không mỗi bảng một lượt. Mất ngữ cảnh → đọc lại cả hai + `team.env`.
8. Không tin báo cáo mù quáng: tự kiểm `git log`, `git diff --stat`, test, file batch trước khi merge, chuyển batch, ghi `done` hay đóng pane. Output thiếu dòng `skills:` hoặc dòng đó thiếu `SKILL.md` core của skill brief ghi → không nhận, prompt lại chính pane đó: đọc skill rồi làm lại phần lệch.
9. Ranh giới vai: brief chỉ giao việc trong cột "Làm" của vai, chép ô "Không làm" vào brief; tester không bao giờ nhận đường dẫn source.

## 7. Phase 0 — Khởi tạo (lần đầu một bước cần pane)

### 0.1 Kiểm tra
- Có đủ `jq`, `git` và CLI `orca` (khối 0.2 tự tìm: PATH, rồi `/Applications/Orca.app/Contents/Resources/bin/orca`); app Orca ≥ 1.4 chạy được (`orca open` tự mở). Mỗi provider trong `.howl/orca.yaml` (`fallback`) cần CLI của nó (`agy` / `codex` / `claude`) và tool account (`hag` / `hcx` / `hcc`); provider thiếu CLI → bỏ khỏi fallback, ghi `## Decisions`; không còn provider nào → hỏi user.
- `git status --short` không có gì ngoài `.howl/`; có → hỏi user (commit hay stash).
- `<TEAM>/board.md` đã có → hỏi user: tiếp tục (đọc board + `team.env` + ledger, đối chiếu handle ở bảng Panes với `orca terminal list --json` (handle giữ nguyên khi app Orca khởi động lại), làm tiếp từ `next:`, bỏ 0.2–0.3) hay đổi slug. Nhánh `feat/<slug>*` hoặc thư mục `.howl/.wt/<slug>-*` đã có → dừng, hỏi user, không tự xoá.

### 0.2 Branch, cấu hình provider, skill, worker.md (MỘT lệnh Bash; chưa mở pane worker)

Chạy nguyên khối bằng bash như dưới (`bash -c "$(cat <<'SH' … SH)"`): shell của tool có thể là zsh, zsh không tách biến thành từ (`for s in $CORE`) nên báo thiếu skill sai.

```bash
bash -c "$(cat <<'SH'
set -euo pipefail
SKILL_DIR="<SKILL_DIR>"; SLUG="<slug>"
ROOT=$(git rev-parse --show-toplevel); REPO=$(basename "$ROOT"); BASE=$(git branch --show-current)
TEAM="$ROOT/.howl/orca/$SLUG"; CFG="$ROOT/.howl/orca.yaml"

mkdir -p "$TEAM"/{briefs,plans,reports,reviews}
EXCLUDE="$(git rev-parse --path-format=absolute --git-common-dir)/info/exclude"
mkdir -p "$(dirname "$EXCLUDE")"
grep -qxF '.howl/orca/' "$EXCLUDE" 2>/dev/null || echo '.howl/orca/' >> "$EXCLUDE"
grep -qxF '.howl/.wt/' "$EXCLUDE" 2>/dev/null || echo '.howl/.wt/' >> "$EXCLUDE"

# Orca: tìm CLI, mở runtime, đăng ký repo, cho hiện worktree do git tạo (PM tự tạo ở .howl/.wt/)
ORCA=$(command -v orca || echo /Applications/Orca.app/Contents/Resources/bin/orca)
"$ORCA" status --json | jq -e '.result.runtime.reachable' >/dev/null || "$ORCA" open --json >/dev/null
RID=$("$ORCA" repo list --json | jq -r --arg p "$ROOT" '.result.repos[]|select(.path==$p)|.id')
[ -n "$RID" ] || RID=$("$ORCA" repo add --path "$ROOT" --json | jq -r '.result.repo.id')
"$ORCA" repo set --repo "id:$RID" --external-worktree-visibility show --json | jq -e '.ok' >/dev/null

# Cấu hình provider: chưa có .howl/orca.yaml → chép .howl/herdr.yaml (cùng schema; khoá roles cũ bị bỏ qua) nếu có, không thì mặc định (providers.md mục 1)
[ -f "$CFG" ] || [ ! -f "$ROOT/.howl/herdr.yaml" ] || { cp "$ROOT/.howl/herdr.yaml" "$CFG"; echo "đã chép herdr.yaml → $CFG"; }
[ -f "$CFG" ] || { awk '/^```yaml$/{f=1;next} /^```$/{if(f)exit} f' "$SKILL_DIR/references/providers.md" > "$CFG"; echo "đã tạo $CFG (mặc định)"; }
cat "$CFG"

# agy auto-*: bản có số version lớn nhất (sort -V), không ghi cứng tên
if command -v agy >/dev/null; then
  MODELS=$(command agy models 2>/dev/null | awk '{print $1}')
  newest() { echo "$MODELS" | grep -E "^gemini-[0-9][0-9.]*-$1(-high)?\$" | sort -V | tail -1 || true; }
  echo "agy auto: flash=$(newest flash) opus=$(echo "$MODELS" | grep -i opus | sort -V | tail -1 || true) sonnet=$(echo "$MODELS" | grep -i sonnet | sort -V | tail -1 || true)"
fi
for t in agy:hag codex:hcx claude:hcc; do
  command -v "${t%%:*}" >/dev/null && command -v "${t##*:}" >/dev/null && echo "provider ${t%%:*}: có" || echo "provider ${t%%:*}: thiếu CLI/tool account"
done

# Skill core mỗi provider tự nạp được (global + project; providers.md mục 4). skills.tsv = tên → SKILL.md dự phòng cho dòng file: của brief
CORE="ba-srs ba-design dev-codemap dev-implement dev-bugfix dev-review dev-docs tester-testcase tester-run tester-evidence tester-report devops-pipeline devops-deploy devops-release devops-monitor"
AGY_G=$(jq -r '.entries[]?.path' "$HOME/.gemini/config/skills.json" 2>/dev/null | sed "s|^~|$HOME|" || true)
PJ="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json"
CLAUDE_P=$( [ -f "$PJ" ] && jq -r '.plugins|to_entries[]|select(.key|test("^howls-"))|.value[0].installPath+"/skills"' "$PJ" || true)
: > "$TEAM/skills.tsv"
for p in agy codex claude; do
  case $p in
    agy)    dirs="$ROOT/.agents/skills $AGY_G" ;;
    codex)  dirs="$ROOT/.agents/skills $HOME/.agents/skills ${CODEX_HOME:-$HOME/.codex}/skills" ;;
    claude) dirs="$ROOT/.claude/skills ${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills $CLAUDE_P" ;;
  esac
  miss=""
  for s in $CORE; do
    f=""; for d in $dirs; do [ -f "$d/$s/SKILL.md" ] && { f="$d/$s/SKILL.md"; break; }; done
    if [ -n "$f" ]; then grep -q "^$s	" "$TEAM/skills.tsv" || printf '%s\t%s\n' "$s" "$f" >> "$TEAM/skills.tsv"; else miss="$miss $s"; fi
  done
  [ -n "$miss" ] && echo "skill $p: thiếu$miss" || echo "skill $p: đủ"
done

git switch -c "feat/$SLUG"

sed -e "s|{{ROOT}}|$ROOT|g" -e "s|{{TEAM}}|$TEAM|g" -e "s|{{SLUG}}|$SLUG|g" -e "s|{{BASE}}|$BASE|g" \
    "$SKILL_DIR/assets/worker.md" > "$TEAM/worker.md"

cat > "$TEAM/team.env" <<EOF
SLUG='$SLUG'
ROOT='$ROOT'
REPO='$REPO'
BASE='$BASE'
TEAM='$TEAM'
ORCA='$ORCA'
RID='$RID'
EOF
cat "$TEAM/team.env"; grep -l '{{' "$TEAM/worker.md" || echo "worker.md OK"
SH
)"
```

Khối dừng giữa chừng hoặc worker.md còn `{{` → dừng, báo user kèm output. Không chạy lại cả khối khi branch đã tạo. Provider của một vai thiếu skill core → báo user lệnh `npx skills add https://scm.howlpendragon.io.vn/howls-skills/<repo>.git -a <claude-code|codex|antigravity-cli> -y` (agy global: thêm `~/.gemini/config/skills.json`, providers.md mục 4); trong lúc chờ vẫn giữ provider theo `fallback` (thiếu skill KHÔNG phải lý do đổi provider, chỉ hết quota mới đổi), brief của vai đó dùng dòng `file:` từ `skills.tsv`. Skill không có ở provider nào → brief ghi dòng `Dự phòng` theo mục Fallback của pm-orchestrate; ghi danh sách vào `## Decisions`.

### 0.3 Viết `<TEAM>/config.md` và `<TEAM>/board.md` ([templates.md](references/templates.md) mục 2–3). Có ledger → `## Evidence` thêm `orca providers: <vai> <provider> <model> · …`, `next: orca: …`. Báo user một dòng: đã khởi tạo, provider + model theo vai, provider thiếu skill core (kèm lệnh `npx skills add … -a <agent>`).

### 0.4 Công thức "Mở pane cho một vai"

Một run = một tab. Pane team đầu tiên của run tạo ra tab (hoặc split từ pane PM); mọi pane sau là split trong chính tab đó.

```bash
set -euo pipefail
ORCA="<ORCA trong team.env>"
# dev-k / devops: tạo worktree nếu chưa có (<WT> = <ROOT>/.howl/.wt/<slug>-dev-k | <ROOT>/.howl/.wt/<slug>-devops, nhánh feat/<slug>-dev-k | feat/<slug>-devops)
[ -d "<WT>" ] || git -C <ROOT> worktree add -b "<nhánh>" "<WT>" "feat/<slug>"
# CMD: mọi pane thuộc tab ở <ROOT>, nên LUÔN `cd <thư mục làm việc của vai (§ 5)>` trước. Shell là zsh tương tác của user:
# LUÔN `command <cli>` để bỏ qua alias / function; <tool> = hag | hcx | hcc
CMD='cd <cwd của vai> && eval "$(<tool> env <acct>)" && command <agy|codex|claude> <cờ theo providers.md mục 2>'

# (a) Run CHƯA có pane team nào:
#     PM chạy trong Orca ($ORCA_TERMINAL_HANDLE có giá trị) → tab của PM là tab của run: đặt tên tab rồi split pane PM sang phải
"$ORCA" terminal rename --terminal "$ORCA_TERMINAL_HANDLE" --title "<slug>" --json | jq -c '.ok'
H=$("$ORCA" terminal split --terminal "$ORCA_TERMINAL_HANDLE" --direction vertical --command "$CMD" --json | jq -r '.result.split.handle')
#     PM chạy ngoài Orca → tạo tab của run bằng pane đầu tiên
H=$("$ORCA" terminal create --worktree "path:<ROOT>" --title "<slug>" --command "$CMD" --json | jq -r '.result.terminal.handle')
# (b) Run ĐÃ có pane team → split pane team mở gần nhất (<ANCHOR>): pane team thứ hai của tab do (a)-ngoài-Orca tạo dùng vertical, còn lại horizontal
H=$("$ORCA" terminal split --terminal "<ANCHOR>" --direction <vertical|horizontal> --command "$CMD" --json | jq -r '.result.split.handle')

echo "PANE=$H"
"$ORCA" terminal set-pane-title --terminal "$H" --title "<name> - <provider> <model> - <acct>" --json | jq -c '.ok'
"$ORCA" terminal wait --terminal "$H" --for tui-idle --timeout-ms 90000 --json | jq -c '.result.wait // .error'
```

Chỉ chạy MỘT trong ba dòng `H=` theo tình huống. `vertical` = chia trái / phải, `horizontal` = chia trên / dưới.

- Nhãn pane chỉ để người nhìn: pane đầu tiên của một tab có thể không giữ `paneTitle` (đã gặp trên Orca 1.4.257), và nhãn mất khi app khởi động lại. Nguồn đúng là handle + nhãn ở bảng Panes của `board.md`.
- `$H` rỗng/`null` → dừng, báo user. KHÔNG `terminal create` thêm tab cho vai thứ hai trở đi; `terminal create` chỉ dùng ở (a)-ngoài-Orca, một lần mỗi run. Run khác (slug khác) → tab riêng của nó.
- `wait` trả `satisfied: true` → agent sẵn sàng. `satisfied: false` + `blockedReason` → đọc màn hình rồi xử lý theo orca-ops.md mục 3; KHÔNG bấm Enter khi chưa đọc (mặc định của hộp thoại có thể là "Update now"). Ghi pane (handle, nhãn) vào bảng Panes.
- Giao việc: pane đã mở cùng vai, cùng provider + model, đang `idle` → giao thẳng, không split thêm (§ 5 Vòng đời). Brief cần plan: "Đọc <TEAM>/worker.md, rồi CHỈ lập plan cho brief <TEAM>/briefs/<ID>.md (ghi file plan, `STATUS: PLAN_READY`, dừng)". Brief thực hiện ngay: "Đọc <TEAM>/worker.md, rồi thực hiện brief <TEAM>/briefs/<ID>.md". Chờ theo nguyên tắc 3 (§ 6).

## 8. Bước flow.md → pane

| Bước `flow.md` | Pane mở | Brief | Đóng khi |
|---|---|---|---|
| 1 BA | `ba` | `BA-SRS`, `BA-DESIGN` | Gate 1 duyệt (sửa SRS / design trước Gate 1 dùng lại pane) |
| 3 DevOps | `devops` | `OPS-PIPE` → merge `feat/<slug>-devops`; `OPS-ENV` | cuối run (giữ cho `OPS-DEPLOY-*`) |
| 3 Dev, mỗi task theo wave | `dev-k` (pane `idle` cùng model trước) | `T-nn` (`dev-implement`, mode `deferred` mặc định) | cuối run; merge + unit test xanh thì pane nhận task kế / fix |
| 3 cross review | `dev-k` ≠ người code (pane `idle` có sẵn trước) | `REVIEW-T-nn` | review ghi xong; finding `patch` → pane đã code task đó |
| 3 feature đủ task merge | `devops` (tắt → pane `app - local` chạy app) | `OPS-DEPLOY-<feature>` | deploy + health xanh → ledger `ready` |
| 3 Tester | `tester-k` (một pane / module cho cả run) | `TC-<module>` đầu bước 3; `RUN-<feature>` khi `ready` | cuối run |
| 4 fix loop | `dev-k` đã code task lỗi (đóng / bận → pane mới) | `FIX-NN` (`dev-bugfix batch bug-NN`) | fix batch đã kiểm + merge + deploy lại → pane `idle` |
| 4 retest | `tester-k` đã chạy `RUN` | `RETEST-NN` | batch bug cập nhật `verified` / `reopened` |
| trước Gate 2 | `tester-1` đang mở | `REPORT` (`tester-report`) | report ghi xong |
| 6 | `dev-1`, `devops` (còn mở thì dùng lại) | `DOCS` (`dev-docs`), `OPS-RELEASE` (`devops-release`; prod chỉ khi user xác nhận) | output ghi xong |

- `DONE` của `T-nn` / `FIX-NN` / `OPS-PIPE`: kiểm diff đúng phạm vi + dòng `TEST-FIRST:` / `COVERAGE:` (hoặc `RED:` / `GREEN:` khi `strict`) + C1 ≥ 90% hoặc `C1: statement-only` (orca-ops.md mục 4.5), merge, chạy unit test. Conflict hoặc đỏ → `git merge --abort`, brief sửa cho chính pane đó. Xanh → ledger `done` + evidence + files.
- Batch bug từ tester → kiểm theo `handoff.md` (Testcase_ID, severity, evidence tồn tại); dòng thực ra là câu hỏi SRS → route BA. Bạn cấp số `NN` trong brief để các tester không trùng. Cùng dòng `reopened` hai lần → pane dev tier cao hơn kèm lịch sử batch.
- Hết bước 4: merge mọi nhánh phụ còn commit vào `feat/<slug>`, chạy lại unit test, tự kiểm `git log --oneline <BASE>..feat/<slug>`, `git diff --stat <BASE>...feat/<slug>`; dọn theo orca-ops.md mục 6; in khối Return. Conflict hoặc đỏ → `git merge --abort`, không dọn, báo user.
- KHÔNG merge vào `<BASE>`, KHÔNG push, KHÔNG deploy prod khi user chưa xác nhận.

## 9. Giao tiếp với user
- Chỉ làm phiền user ở Gate của pm-orchestrate, câu hỏi cửa (c), câu hỏi mở, quyền cần duyệt, leo thang. Gom câu hỏi một lượt, đánh số, kèm đề xuất mặc định.
- Cập nhật tiến độ 1–3 dòng khi xong mỗi wave, mỗi feature `ready`, mỗi vòng batch.

## 10. Đọc khi nào

| File | Khi nào |
|---|---|
| [references/orca-ops.md](references/orca-ops.md) | Trước lệnh `orca terminal` đầu tiên; khi duyệt plan, timeout, blocked, worker hỏi quyền, agent chết; khi đóng pane và dọn (mục 6) |
| [references/providers.md](references/providers.md) | Phase 0; trước khi mở pane (provider, account, cờ); khi hết quota; cách chờ theo pane gốc |
| [references/templates.md](references/templates.md) | Khi viết brief, `config.md`, `board.md` |
| [assets/worker.md](assets/worker.md) | Không cần đọc — khối 0.2 tự sinh `<TEAM>/worker.md`. Chỉ mở khi user muốn sửa giao thức worker |
