#!/usr/bin/env bash
# 真壁[IM]を Claude sonnet(effort high)で起こすランチャ ── codex weekly 逼迫時の実装代替経路。
# 役員 人見「リセットを待つ択は無い」、docs/delegation.md の枠の規則「codex が減りすぎ → 実装は庵野
# (この時だけ柏木のゲートを通す)」の実装。庵野 2026-09-22 作成、claude-kashiwagi.sh と同じ型。
#
# 契約は codex-agent.sh makabe(gpt-6-luna 経路)と同じ入出力を保つ:
#   - -f <task.md> でタスク本文、-C で作業ルート(worktree)、--log、--dry-run
#   - footer は codex 経路と同じ字面で `変更ファイル数:` と `makabe_commit_sha:` を出す
#     (起動時と終了時の worktree の HEAD を比較するだけ。checkpoint commit も squash 後の 1 本も拾う、H1)
#   - --model <id> は受けるが記録だけ(sol 指定が来ても model は変わらない)。ゲート 2 の P0 を直す巡は `--p0`
#     (贄川が付ける)── その巡だけ MAKABE_CLAUDE_P0_MODEL(opus)/ MAKABE_CLAUDE_P0_EFFORT(high)で起こす。
#     他の巡は常に sonnet(役員 人見 2026-10-11)
#
# 差分(意図的):
#   - engine は claude -p --model <MAKABE_CLAUDE_MODEL> --effort <MAKABE_CLAUDE_EFFORT>
#     --dangerously-skip-permissions(既定値は scripts/models.env、2026-09-24 時点で claude-sonnet-5 / high。
#     codex の --dangerously-bypass-approvals-and-sandbox に相当)。
#   - **PreToolUse hook(worktree-guard-claude-makabe.sh)で Write/Edit/NotebookEdit と Bash 経由の
#     書き込みの両方を作業ルートの外(~/.codex-agents/**・~/canonical/**・~/.claude/**・~/.codex/**・
#     ~/bin/**)へは block する**(--dangerously-skip-permissions 下では acceptEdits の cwd スコープが
#     効かないため、hook が唯一の担保。claude-kashiwagi の worktree-guard-claude.sh と同じ縛りを
#     Write/Edit/NotebookEdit にも広げた形)。
#   - commit は `git-as makabe commit ...`(GIT_AUTHOR/COMMITTER を真壁に固定、codex-agent.sh と同じ)。
#   - **main / master の上では起動しない**(作業木の HEAD の branch が main / master なら exit 2、--dry-run でも。
#     kimi-makabe.sh と同じ門と文言、detached HEAD は通す。役員 人見 2026-10-03 の裁定 案 C)。
#   - **事後ガードの ref 変化は名義で見分ける**(案 A): main / master の値が run の間に変わっても、worktree は
#     refs/heads/* を共有するので別窓(鷹野・人見)の操作かもしれない。run の間に積まれた reflog のうち、この launcher が
#     真壁に与える committer 名義(下の GIT_COMMITTER_EMAIL)のエントリがあるときだけ権限逸脱(exit 3)。別名義だけなら
#     警告 1 行で footer は通常どおり。reflog が無い・起動時の値が reflog に見つからないときは従来どおり「変化 = 逸脱」
#     (判定は lib/git-run-diff.sh の git_ref_guard)。
#   - **途中で発言を足せる**(庵野 2026-10-07、役員 人見): claude -p を --input-format stream-json --output-format stream-json で
#     起こし、標準入力を開いたまま lib/makabe-stream.py が持つ。最初の発言は prompt、以降は <run_dir>/inbox.fifo に
#     `makabe-send <run_dir|最新> "<本文>"`(scripts/makabe-send.sh)が書いた発言を中継する。type=result を受けて
#     残りの発言が無ければ標準入力を閉じて終わる(1 起動 = 1 session は従来どおり)。last.json はその result 行
#     (--output-format json の単一オブジェクトと同じ形)、全行は <run_dir>/stream.jsonl。
#   - 巡ループ・ゲート番号の概念を持たない(makabe は codex 版でも supports_loop=0)。--resume は受けない
#     ── 続きは贄川が新しい指示書(前 run の sha を明記)で起こし直す(codex/makabe.md の「終端の見方」)。
#
#   - **契約モード(--contract <dir> --batch <名>、庵野 2026-11-13、役員 人見)**: brief・result を tech の
#     `_contract/yyyy-mm-dd_NN/` に置く契約(docs/delegation.md「契約の置き場」)のための口。run_dir に契約の MCP
#     (lib/contract-mcp.py)の設定を書いて --mcp-config で渡し(--strict-mcp-config で他の MCP は載せない)、最初の指示を
#     「brief_get で読み、終わりは result_put」にする。path を持つのは MCP だけで、モデルは道具だけを使う。
#     そのかわり **Write / Edit / NotebookEdit は作業ルートの外を一律に block する**(scripts/hooks/write-guard-claude.py、
#     --dangerously-skip-permissions の下でも効く)。-f の今の形(BRIEF に result.md の絶対 path を書く)は従来のまま ──
#     その形は worktree の外に 1 つ書かせるので、外を一律に塞ぐのは契約モードだけ。
#
# env:
#   MAKABE_MODEL(渡されても記録のみ、実際は models.env の MAKABE_CLAUDE_MODEL か、--p0 のとき MAKABE_CLAUDE_P0_MODEL) /
#   MAKABE_EFFORT(既定は models.env の MAKABE_CLAUDE_EFFORT、--p0 のときは MAKABE_CLAUDE_P0_EFFORT)
#
# 使い方: claude-makabe.sh [-C dir] -f <task.md> [--log path] [--p0] [--model id] [--effort level] [--dry-run]
#         claude-makabe.sh [-C dir] --contract <契約のフォルダ> --batch <便名> [...]   ← 契約モード(下)
# -f は複数可(codex-agent.sh と同じ、末尾のファイルを task 本文として読む)。task 引数(-f 以外)も付けられる。

set -euo pipefail

usage() {
  cat <<'USAGE'
使い方: claude-makabe.sh [options] [task...]

options:
  -f, --file <path>   タスク本文をファイルから読む。複数指定可
  -C, --cd <dir>       作業ルート(既定: 起動時ディレクトリの git toplevel)。main / master / staging / canon の上では起動しない
      --log <path>     ログ出力先
      --p0             ゲート 2 の P0 を直す巡。model と effort を models.env の MAKABE_CLAUDE_P0_MODEL / _EFFORT(opus / high)にする
      --model <id>     記録のみ(model は変わらない。通常は claude sonnet、--p0 のときは opus。env MAKABE_MODEL でも指定可)
      --effort <level> reasoning effort(既定 high、env MAKABE_EFFORT でも指定可。--p0 でもこちらが優先)
      --contract <dir> 契約のフォルダ(tech の _contract/yyyy-mm-dd_NN/)。--batch と一緒に付ける契約モード。
                       <dir>/<便名>/brief.md が無ければ die。-f は付けなくてよい(付ければ追加の本文として続ける)
      --batch <名>     便名(/ \ : 空白 .. を含まない)。brief_get / result_put の対象
      --dry-run        起動コマンドを組み立てて stdout に出し、claude を起動せず exit 0(検算用)
  -h, --help           この usage を表示

task と --file が無い場合は標準入力からタスク本文を読む。
--resume / --rounds は無い(1 起動 = 1 session、makabe は元々巡ループを持たない)。

走っている間は <run_dir>/inbox.fifo へ `makabe-send <run_dir|最新> "<本文>"` で途中の訂正を送れる
(送った本文は <run_dir>/sent/ に残る。result 済みの run には送れない)。
起動時の run_dir(${CODEX_AGENT_STATE_DIR:-~/.codex-agents}/runs/makabe-<ts>-<pid>-<rand>)を
CODEX_AGENT_RUN_DIR で export する。起動時に claude-acct.sh pick で Claude Max の a / b を選び(a が残り 5% 以下なら b)、
選んだ側の dir で取った rates を <run_dir>/rates.json に、選んだ結果を <run_dir>/account.json に残す(両方尽きたら exit 75)。
env: CLAUDE_ACCT_DISABLE=1 で従来どおり(a だけ)。詳細は scripts/lib/claude-acct.py の冒頭。
USAGE
}

die() {
  echo "エラー: $*" >&2
  exit 2
}

resolve_self() {
  local source_path="${BASH_SOURCE[0]}"
  local source_dir link_target
  while [ -L "$source_path" ]; do
    source_dir="$(cd -P "$(dirname "$source_path")" && pwd)"
    link_target="$(readlink "$source_path")"
    if [[ "$link_target" = /* ]]; then
      source_path="$link_target"
    else
      source_path="$source_dir/$link_target"
    fi
  done
  source_dir="$(cd -P "$(dirname "$source_path")" && pwd)"
  printf '%s/%s\n' "$source_dir" "$(basename "$source_path")"
}

script_path="$(resolve_self)"
CORE="$(dirname "$(dirname "$script_path")")"
# shellcheck source=models.env
source "$CORE/scripts/models.env"
# shellcheck source=lib/git-run-diff.sh
source "$CORE/scripts/lib/git-run-diff.sh"
# shellcheck source=lib/protected-refs.sh
source "$CORE/scripts/lib/protected-refs.sh"
# shellcheck source=lib/batch-inbox.sh
source "$CORE/scripts/lib/batch-inbox.sh"
# shellcheck source=lib/claude-acct-launch.sh
source "$CORE/scripts/lib/claude-acct-launch.sh"
# shellcheck source=lib/contract-launch.sh
source "$CORE/scripts/lib/contract-launch.sh"
[ -f "$CORE/roles/makabe.md" ] || die "人物像の正典が見つからない: $CORE/roles/makabe.md"
[ -f "$CORE/claude/makabe.md" ] || die "Claude 起動契約が見つからない: $CORE/claude/makabe.md"

# 便を Claude デスクトップの scope から切り離し、systemd --user の service に載せて上限(MemoryMax)を掛ける
# (lib/unit-wrap.sh、案 A。2026-11-22 03:52 に真壁の重い試し 7 本が母艦を OOM にして desktop が落ちた再発防止)。
# 上限は母艦 30GB で「真壁 2 本 + 柏木 1 本 + 鷹野の Claude + desktop」が同時でも足りる値(根拠は docs/delegation.md の担保)。
# 上書き: MAKABE_UNIT_MEMORY_MAX(既定 8G)/ MAKABE_UNIT_MEMORY_SWAP_MAX(既定 2G)。
# 退避口 NIEKAWA_NO_UNIT=1。--dry-run は組み立てを見るだけなので wrap しない。wrap したらここで終わる。
if [ -f "$CORE/scripts/lib/unit-wrap.sh" ]; then
  _unit_skip=0
  for _a in "$@"; do [ "$_a" = "--dry-run" ] && _unit_skip=1; done
  if [ "$_unit_skip" -eq 0 ]; then
    # shellcheck source=lib/unit-wrap.sh
    source "$CORE/scripts/lib/unit-wrap.sh"
    if NIEKAWA_UNIT_MEMORY_MAX="${MAKABE_UNIT_MEMORY_MAX:-8G}" \
       NIEKAWA_UNIT_MEMORY_SWAP_MAX="${MAKABE_UNIT_MEMORY_SWAP_MAX:-2G}" \
       niekawa_unit_wrap "makabe" "$script_path" "$@"; then
      exit "$NIEKAWA_UNIT_WRAP_EXIT_CODE"
    fi
  fi
fi

command -v claude >/dev/null 2>&1 || die 'claude が見つからない。PATH を確認してください'
command -v python3 >/dev/null 2>&1 || die 'JSON 解析に必要な python3 が見つからない'

invocation_dir="$(pwd -P)"
if default_root="$(git -C "$invocation_dir" rev-parse --show-toplevel 2>/dev/null)"; then
  :
else
  default_root="$invocation_dir"
fi

root_input="$default_root"
log_path=""
model_requested="${MAKABE_MODEL:-}"
effort="${MAKABE_EFFORT:-}"
p0=0
task_files=()
task_args=()
dry_run=0
contract_dir=""
batch_name=""

while [ "$#" -gt 0 ]; do
  case "$1" in
    -f|--file)
      [ "$#" -ge 2 ] || die "$1 には path が必要"
      task_files+=("$2")
      shift 2
      ;;
    -C|--cd)
      [ "$#" -ge 2 ] || die "$1 には dir が必要"
      root_input="$2"
      shift 2
      ;;
    --log)
      [ "$#" -ge 2 ] || die "$1 には path が必要"
      log_path="$2"
      shift 2
      ;;
    --model)
      [ "$#" -ge 2 ] || die "$1 には id が必要"
      model_requested="$2"
      shift 2
      ;;
    --effort)
      [ "$#" -ge 2 ] || die "$1 には level が必要"
      effort="$2"
      shift 2
      ;;
    --p0)
      p0=1
      shift
      ;;
    --resume|--rounds)
      die "$1 はこの経路(claude-makabe)では受けない ── 続きは新しい指示書で起こし直す"
      ;;
    --contract)
      [ "$#" -ge 2 ] || die "$1 には dir が必要"
      contract_dir="$2"
      shift 2
      ;;
    --batch)
      [ "$#" -ge 2 ] || die "$1 には便名が必要"
      batch_name="$2"
      shift 2
      ;;
    --dry-run)
      dry_run=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      task_args+=("$@")
      break
      ;;
    -*) die "不明な option: $1" ;;
    *)
      task_args+=("$1")
      shift
      ;;
  esac
done

# effort の優先順: --effort / MAKABE_EFFORT > (--p0 なら P0 の値、無ければ通常の値)
if [ -z "$effort" ]; then
  if [ "$p0" -eq 1 ]; then effort="$MAKABE_CLAUDE_P0_EFFORT"; else effort="$MAKABE_CLAUDE_EFFORT"; fi
fi
[ -n "$effort" ] || die "--effort に空文字は指定できない"
[ -d "$root_input" ] || die "作業ルートが見つからない: $root_input"
root="$(cd "$root_input" && pwd -P)"

# model は --model / MAKABE_MODEL(gpt-6-sol 等)で変わらない ── 要求は記録だけ残す。通常は sonnet、
# ゲート 2 の P0 を直す巡(贄川が --p0 を付ける)だけ MAKABE_CLAUDE_P0_MODEL(opus)。
if [ "$p0" -eq 1 ]; then
  model="$MAKABE_CLAUDE_P0_MODEL"
else
  model="$MAKABE_CLAUDE_MODEL"
fi

git_repo=0
git_root=""
if git_root="$(git -C "$root" rev-parse --show-toplevel 2>/dev/null)"; then
  git_repo=1
fi
[ "$git_repo" -eq 1 ] || die "claude-makabe は git リポジトリ外では起動できない: $root"

# main / master の上では起動しない(kimi-makabe.sh と同じ、役員 人見 2026-10-03 の裁定 案 C)。
# 作業木の HEAD の branch だけを動かしてよい、を起動の門で保証する。detached HEAD は通す(kimi 版と同じ)。
# --dry-run でも断る(この位置は dry-run の前)。
current_branch="$(git -C "$root" symbolic-ref --short -q HEAD 2>/dev/null || true)"
case "$current_branch" in
  *) if is_protected_branch "$current_branch"; then die "作業ルートが $current_branch の上にある: $root ── 作業 branch の worktree を -C に渡す($(protected_branches_label) には触らない)"; fi ;;
esac
# tech のリポは作業ルートにしない(tech の CLAUDE.md は鷹野宛てで、真壁が起きると指示が混線する。役員 人見 2026-11-19)。
# 起動してよいのは庵野と梅田だけ。path でなく origin の URL で見る(tech の worktree・別 clone も同じ扱い)。
if is_tech_repo "$root"; then
  die "tech では真壁を起こさない(CLAUDE.md が鷹野宛で混線する): $root ── 製品のリポの作業木を -C に渡す"
fi

# 契約モードの検査(run_dir を作る前)。--contract と --batch は対、便名は path に使えない形を断り、brief.md が無ければ die。
contract_require 真壁
contract_mode=0
if [ -n "$contract_dir" ] || [ -n "$batch_name" ]; then
  [ -n "$contract_dir" ] && [ -n "$batch_name" ] || die "--contract と --batch は一緒に付ける"
  contract_check_args "$contract_dir" "$batch_name"
  contract_mode=1
fi

for task_file in "${task_files[@]}"; do
  [ -f "$task_file" ] || die "タスクファイルが見つからない: $task_file"
  [ -r "$task_file" ] || die "タスクファイルを読めない: $task_file"
done

# ゲート 2 の担保(ランチャ側、BRIEF-gate2-launcher-guard、鷹野の裁定 2026-10-11)。luna 経路は codex-agent.sh が
# 「ゲート 2 の記録がある便では --model sol が無いと die」。claude 経路も同じ判定・同じ記録(<便>/gates.tsv の gate=2)で
# 「--p0 が無いと die」する。便の外(NIEKAWA_INBOX 無し)は素通し。贄川自身の検収の P0 の差し戻し(ゲート 2 の記録が無い巡)は
# --p0 なしで通る。die は run_dir・log を作る前(残骸を残さない)。
if [ -n "${NIEKAWA_INBOX:-}" ] && [ "$p0" -eq 0 ] && gate_has_gate2_record "$(dirname -- "$NIEKAWA_INBOX")/gates.tsv"; then
  die "ゲート 2 の後の真壁は --p0 を付けて起こす(opus): codex-makabe --p0(便: $(dirname -- "$NIEKAWA_INBOX"))"
fi

timestamp="$(date '+%Y%m%d-%H%M%S')"
agent_state_dir="${CODEX_AGENT_STATE_DIR:-$HOME/.codex-agents}"
run_id="makabe-$timestamp-$$-$RANDOM"
run_dir="$agent_state_dir/runs/$run_id"
mkdir -p "$run_dir"
run_dir="$(cd -P "$run_dir" && pwd)"

log_path_was_default=0
# 契約モードは <contract>/<便>/logs/ へ(log_path の既定と launcher.out)。それ以外は従来どおり。
if [ -n "$contract_dir" ] && [ -n "$batch_name" ]; then
  contract_logs_setup makabe "$run_id"
fi
if [ -z "$log_path" ]; then
  log_path="$agent_state_dir/logs/$run_id.log"
  log_path_was_default=1
fi
mkdir -p "$(dirname "$log_path")"
if [ "$log_path_was_default" -eq 1 ]; then
  : > "$log_path" 2>/dev/null || true
fi

# Claude Max 2 枚の選択(scripts/claude-acct.sh)。a の枠(5h・週・この model の系統の週)が残り 5% 以下なら b を選ぶ。
# 選んだ側と枠を <run_dir>/account.json に、その側の dir で取った rates を <run_dir>/rates.json に残す(資格の値は書かない)。
# 両方尽きたら起動せず exit 75(--dry-run は結果を出して通す)。CLAUDE_ACCT_DISABLE=1 で従来どおり(既定の rates だけ)。
acct_select "$run_dir" "$model" "makabe/claude"
echo "[makabe/claude] $acct_summary"
if [ "$acct_exhausted" -eq 1 ] && [ "$dry_run" -ne 1 ]; then
  echo "persona: makabe"
  echo "engine: claude"
  echo "run_dir: $run_dir"
  echo "account: 両方尽きた(a・b とも枠が線以下)"
  echo "枠切れ: 両方尽きた(account.json 参照)── 起動しなかった。リセットを待つか枠を見て起こし直す"
  exit 75
fi

export CODEX_AGENT_RUN_DIR="$run_dir"

task_path="$run_dir/task.md"
if [ "$contract_mode" -eq 1 ]; then
  {
    contract_task_text makabe "$batch_name"
    for task_file in "${task_files[@]}"; do
      cat "$task_file"
      printf '\n'
    done
    if [ "${#task_args[@]}" -gt 0 ]; then
      printf '%s\n' "${task_args[*]}"
    fi
  } > "$task_path"
elif [ "${#task_files[@]}" -eq 0 ] && [ "${#task_args[@]}" -eq 0 ]; then
  if [ -t 0 ]; then
    usage >&2
    exit 2
  fi
  cat > "$task_path"
else
  {
    for task_file in "${task_files[@]}"; do
      cat "$task_file"
      printf '\n'
    done
    if [ "${#task_args[@]}" -gt 0 ]; then
      printf '%s\n' "${task_args[*]}"
    fi
  } > "$task_path"
fi
LC_ALL=C grep -q '[^[:space:]]' "$task_path" || die "タスク本文が空白のみ"

role_content=""
if [ -f "$CORE/roles/makabe.md" ]; then
  role_content="$(cat "$CORE/roles/makabe.md")"
fi
claude_contract=""
if [ -f "$CORE/claude/makabe.md" ]; then
  claude_contract="$(cat "$CORE/claude/makabe.md")"
fi
codex_contract=""
if [ -f "$CORE/codex/makabe.md" ]; then
  # 受け方・commit 規律・exec の作法・出力契約は codex/makabe.md が正典(claude/makabe.md は差分だけ持つ)。
  codex_contract="$(cat "$CORE/codex/makabe.md")"
fi
system_prompt="$role_content"
if [ -n "$codex_contract" ]; then
  system_prompt="$system_prompt
$codex_contract"
fi
if [ -n "$claude_contract" ]; then
  system_prompt="$system_prompt
$claude_contract"
fi

git_name="真壁"
export GIT_AUTHOR_NAME="$git_name" GIT_COMMITTER_NAME="$git_name"
export GIT_AUTHOR_EMAIL="makabe@ai.yumemism.dev" GIT_COMMITTER_EMAIL="makabe@ai.yumemism.dev"

# 作業ルートの外への書き込みを block する hook(Write/Edit/NotebookEdit + Bash、carve-out は常時有効)。
export CLAUDE_MAKABE_ROOT="$root"
hooks_dir="$CORE/scripts/hooks"
settings_path="$run_dir/settings.json"
python3 - "$hooks_dir" "$settings_path" "$contract_mode" "$root" "makabe" "$CORE" <<'PY'
import json
import os
import shlex
import sys

hooks_dir, out_path, contract_mode, root = sys.argv[1], sys.argv[2], sys.argv[3] == "1", sys.argv[4]
radio_role, core_dir = sys.argv[5], sys.argv[6]
guard = f"{hooks_dir}/worktree-guard-claude-makabe.sh"
settings = {
    "hooks": {
        "PreToolUse": [
            {
                "matcher": "Write",
                "hooks": [{"type": "command", "command": guard, "timeout": 10}],
            },
            {
                "matcher": "Edit",
                "hooks": [{"type": "command", "command": guard, "timeout": 10}],
            },
            {
                "matcher": "NotebookEdit",
                "hooks": [{"type": "command", "command": guard, "timeout": 10}],
            },
            {
                "matcher": "Bash",
                "hooks": [{"type": "command", "command": guard, "timeout": 10}],
            },
        ],
        "Stop": [
            {"hooks": [{"type": "command", "command": f"{hooks_dir}/commit-stop-claude-makabe.sh", "timeout": 10}]}
        ],
    }
}
if contract_mode:
    # 契約モード: 作業ルートの外への Write/Edit/NotebookEdit を一律に block(禁止プレフィックスでなく「中だけ許可」)。
    # 旧 guard は Bash だけに絞る(Write/Edit は新 guard が持つ)。root は command の引数で渡す(env に頼らない)。
    wg = f"{hooks_dir}/write-guard-claude.py {shlex.quote(root)}"
    settings["hooks"]["PreToolUse"] = [
        {"matcher": "Write|Edit|MultiEdit|NotebookEdit", "hooks": [{"type": "command", "command": wg, "timeout": 10}]},
        {"matcher": "Bash", "hooks": [{"type": "command", "command": guard, "timeout": 10}]},
    ]
# 無線(harness-radio)の読む口。利用者の settings(~/.claude・~/.claude-b)にも同じ handler があり、command の字面が
# 同じなら Claude Code が 1 回にまとめる(測った: _drafts/harness-radio/r2-results.md)。正典の core の位置なら利用者の字面に揃える。
# RADIO_ROLE は流れを裁定・工事だけに絞る(真壁・柏木には base の進みと告知を出さない)。
_canon = os.path.expanduser("~/canonical/tech/.claude/_core")
if os.path.realpath(core_dir) == os.path.realpath(_canon):
    radio_cmd = 'bash "$HOME/canonical/tech/.claude/_core/hooks/radio.sh"'
else:
    radio_cmd = 'bash "%s/hooks/radio.sh"' % core_dir
for _ev in ("UserPromptSubmit", "PostToolBatch", "SessionStart"):
    settings["hooks"][_ev] = [{"hooks": [{"type": "command", "command": radio_cmd, "timeout": 5}]}]
settings["env"] = {"RADIO_ROLE": radio_role}
with open(out_path, "w") as f:
    json.dump(settings, f, ensure_ascii=False, indent=2)
PY

# 契約モードの MCP 設定(path を持つのは MCP のプロセスだけ。モデルの env には CONTRACT_DIR を渡さない)
mcp_config_path=""
if [ "$contract_mode" -eq 1 ]; then
  mcp_config_path="$run_dir/mcp.json"
  write_contract_mcp_config "$mcp_config_path" "$CORE" "$contract_dir" "$batch_name" "brief_get,result_get,result_put,result_append"
fi

prompt_lines_path="$run_dir/prompt.md"
{
  printf '真壁として、この経路(claude-makabe、%s, effort %s%s)で起こされた。1 起動 = 1 session、巡ループは無い。\n' "$model" "$effort" "$([ "$p0" -eq 1 ] && printf ', ゲート 2 の P0 を直す巡')"
  printf 'run_dir: %s\n' "$run_dir"
  printf '途中で鷹野から訂正・追加の発言(user 発言)が届くことがある。届いたら最新の指示として従う。\n'
  printf '作業ルート(-C): %s\n' "$root"
  if [ -n "$model_requested" ] && [ "$model_requested" != "$model" ]; then
    printf '\n(注記: --model %s が指定されたが、この経路では %s を使う。記録のみ)\n' "$model_requested" "$model"
  fi
  printf '\n## 今回のタスク\n\n'
  cat "$task_path"
} > "$prompt_lines_path"
prompt_size="$(wc -c < "$prompt_lines_path" | tr -d ' ')"
if [ "$prompt_size" -gt 102400 ]; then
  prompt_arg="まず $prompt_lines_path を読む"
else
  prompt_arg="$(cat "$prompt_lines_path")"
fi

if [ "$dry_run" -eq 1 ]; then
  echo "[makabe/claude] dry-run root=$root run_dir=$run_dir model=$model effort=$effort p0=$p0 model_requested=${model_requested:-(無し)}"
  echo "[makabe/claude] settings: $settings_path"
  if [ "$contract_mode" -eq 1 ]; then
    echo "[makabe/claude] contract: dir=$contract_dir batch=$batch_name mcp-config=$mcp_config_path(Write/Edit/NotebookEdit は作業ルートの外を block)"
  fi
  echo "[makabe/claude] account: ${acct_label} ${acct_email:-(email 不明)}(pick: $run_dir/account.json)"
  echo "[makabe/claude] command prefix: ${acct_prefix[*]:-(無し、a は何も足さない)} claude -p ..."
  echo "[makabe/claude] input: stream-json(inbox: $run_dir/inbox.fifo、送り口 makabe-send)"
  echo "--- prompt ---"
  cat "$prompt_lines_path"
  exit 0
fi

# dleam-core の worktree なら、依存を作り終えた種を host/target へ置く(1 回目の build を速くする)。
# 何があっても便は止めない(place は exit 0、ここでも || true)。作業ルートが dleam-core でなければ place は何もしない。
if [ -x "$CORE/scripts/dleam-build-seed.sh" ]; then "$CORE/scripts/dleam-build-seed.sh" place "$root" || true; fi

# status は NUL 区切りの record(lib/git-run-diff.sh の git_status_records)にして run_dir のファイルへ置く ── bash 変数は NUL を持てず、
# 改行区切りだと引用符付きパス・改名・空の status(clean)で path を切り損ねる(2026-10-03 の exit 1 の原因)。
git_status_records "$root" > "$run_dir/pre_status.z"
pre_head="$(git -C "$git_root" rev-parse --verify HEAD 2>/dev/null || true)"
# Stop hook(commit-stop-claude-makabe.sh)は別プロセスなのでこの bash 変数を読めない。
# ファイルへ写しておく(役員 人見 2026-09-24)。
printf '%s' "$pre_head" > "$run_dir/pre_head.txt"
declare -A pre_prot_head=() pre_prot_log_n=()
for _b in "${PROTECTED_BRANCHES[@]}"; do
  pre_prot_head["$_b"]="$(git -C "$git_root" rev-parse --verify "refs/heads/$_b" 2>/dev/null || true)"
done
# 事後ガードが「run の間に積まれた reflog」を切り出すための件数(reflog は worktree 間で共有される)。
for _b in "${PROTECTED_BRANCHES[@]}"; do
  pre_prot_log_n["$_b"]="$(git_ref_log_count "$git_root" "refs/heads/$_b")"
done

echo "[makabe/claude] Claude 起動 root=$root log=$log_path model=$model effort=$effort"

round_json="$run_dir/last.json"
stderr_log="$run_dir/stderr.log"
current_child_pid=""
claude_status=0

on_term() {
  echo "[makabe/claude] SIGTERM/SIGINT を受けた" >&2
  if [ -n "$current_child_pid" ]; then
    kill -TERM -- "-$current_child_pid" 2>/dev/null || kill -TERM "$current_child_pid" 2>/dev/null || true
  fi
  exit 3
}
trap on_term TERM INT

# 標準入力を stream-json で開いたまま持つ(lib/makabe-stream.py)。最初の発言は prompt、途中の発言は inbox.fifo から。
# --replay-user-messages: 流した発言(最初の prompt も makabe-send の訂正も)を stream.jsonl に user 行として残す(証拠)。
# b を選んだときだけ先頭に `claude-acct.sh exec b --` を付ける(exec が ymos secret exec 経由で B の 1 年 token を子の env にだけ入れる。argv には載らない。~/.claude-b は枠を読むだけ)
claude_args=("${acct_prefix[@]}" claude -p --model "$model" --effort "$effort" --dangerously-skip-permissions)
claude_args+=(--input-format stream-json --output-format stream-json --verbose --replay-user-messages)
claude_args+=(--append-system-prompt "$system_prompt" --settings "$settings_path")
if [ "$contract_mode" -eq 1 ]; then
  claude_args+=(--mcp-config "$mcp_config_path" --strict-mcp-config)
fi

inbox_fifo="$run_dir/inbox.fifo"
stream_json="$run_dir/stream.jsonl"
first_prompt_path="$run_dir/first-prompt.txt"
printf '%s' "$prompt_arg" > "$first_prompt_path"
mkfifo -m 600 "$inbox_fifo"
: > "$stream_json"
rm -f "$run_dir/closed"

set +e
setsid python3 "$CORE/scripts/lib/makabe-stream.py" \
  --cwd "$root" --fifo "$inbox_fifo" --lock "$run_dir/inbox.lock" --closed "$run_dir/closed" \
  --pidfile "$run_dir/driver.pid" --stream "$stream_json" --last-json "$round_json" \
  --stderr-log "$stderr_log" --first-prompt-file "$first_prompt_path" -- "${claude_args[@]}" \
  < /dev/null > /dev/null 2>>"$stderr_log" &
current_child_pid=$!
echo "[makabe/claude] 途中の訂正: makabe-send $run_dir \"<本文>\""
wait "$current_child_pid"
claude_status=$?
current_child_pid=""
set -e
touch "$run_dir/closed"
rm -f "$run_dir/driver.pid"

{
  echo "=== claude result(json、全行は $stream_json) ==="
  cat "$round_json"
  echo
  if [ -s "$stderr_log" ]; then
    echo "=== claude stderr ==="
    cat "$stderr_log"
  fi
} >> "$log_path"

session_id="不明"
is_error=0
parse_err="$run_dir/parse.err"
if python3 - "$round_json" "$run_dir/parse.env" > "$run_dir/last-message.md" 2>"$parse_err"; then
  :
else
  echo "警告: Claude JSON を解析できない(parse.err 参照)" >&2
fi <<'PY'
import json
import sys

json_path, env_path = sys.argv[1], sys.argv[2]
try:
    with open(json_path) as f:
        data = json.load(f)
    session_id = data.get("session_id", "") or ""
    is_error = bool(data.get("is_error", False))
    result = data.get("result", "") or ""
except (OSError, ValueError) as error:
    sys.stderr.write(f"Claude JSON を解析できない: {error}\n")
    with open(env_path, "w") as f:
        f.write("session_id=不明\nis_error=1\n")
    sys.exit(1)
with open(env_path, "w") as f:
    f.write(f"session_id={session_id or '不明'}\n")
    f.write(f"is_error={1 if is_error else 0}\n")
print(result, end="")
PY

if [ -f "$run_dir/parse.env" ]; then
  # shellcheck disable=SC1091
  source "$run_dir/parse.env"
  is_error="${is_error:-0}"
fi
printf '%s\n' "$session_id" > "$run_dir/session_id"

# 変更ファイル数 ── 作業木の status 差分(comm -3)と、HEAD が動いた場合の commit 済み差分の両方を見る
# (checkpoint commit / squash で worktree が clean に戻ると status 差分だけでは拾えないため、H1 の形に
# 合わせて codex-agent.sh と同じ理屈を単一リポジトリ向けに簡略化して持つ)。
# status は NUL 区切りの record(`XY<空白>path`)で比べる。comm -z -3 は 2 本目だけの record の頭に tab を
# 付けるので剥がしてから 3 文字(XY と空白)を落とす。空の path は数えない(bash の連想配列は空キーで落ちる)。
git_status_records "$root" > "$run_dir/post_status.z"
post_head="$(git -C "$git_root" rev-parse --verify HEAD 2>/dev/null || true)"

declare -A changed_seen=()
changed_files=()
add_changed() {
  local path="$1"
  [ -n "$path" ] || return 0
  if [ -z "${changed_seen[$path]+present}" ]; then
    changed_seen["$path"]=1
    changed_files+=("$path")
  fi
}
while IFS= read -r -d '' rec; do
  rec="${rec#$'\t'}"
  add_changed "${rec:3}"
done < <(LC_ALL=C comm -z -3 "$run_dir/pre_status.z" "$run_dir/post_status.z")

if [ -n "$post_head" ] && [ "$post_head" != "$pre_head" ]; then
  before_head="$pre_head"
  if [ -z "$before_head" ]; then
    before_head="$(git -C "$git_root" hash-object -t tree /dev/null)"
  fi
  while IFS= read -r -d '' path; do
    add_changed "$path"
  done < <(git -C "$git_root" diff --name-only -z --no-renames "$before_head" "$post_head" 2>/dev/null || true)
fi

if [ "${#changed_files[@]}" -gt 0 ]; then
  printf '%s\n' "${changed_files[@]}" > "$run_dir/changed-files.txt"
else
  : > "$run_dir/changed-files.txt"
fi

# 事後ガード ── main/master の ref 移動(push 相当)だけを見る。作業ルートの外への書き込みは
# worktree-guard-claude-makabe.sh が実行前に block している(こちらは事後の確認)。
# worktree は refs/heads/* を共有するので、別窓(鷹野・人見)の main への commit・merge・pull でも値は変わる。
# 値の変化だけで逸脱にすると別窓の操作を真壁の逸脱と誤記録する(2026-10-03)ため、run の間に積まれた reflog の
# うち、この launcher が真壁に与えた committer 名義(上の GIT_COMMITTER_EMAIL)のエントリがあるときだけ逸脱にする。
# 別名義だけなら警告 1 行で続行。reflog が無い・起動時の値が見つからないときは従来どおり「変化 = 逸脱」。
violations=()
for _b in "${PROTECTED_BRANCHES[@]}"; do
  post_prot_head="$(git -C "$git_root" rev-parse --verify "refs/heads/$_b" 2>/dev/null || true)"
  if guard_msg="$(git_ref_guard "$git_root" "refs/heads/$_b" "${pre_prot_head[$_b]}" "${pre_prot_log_n[$_b]}" "$post_prot_head" "$GIT_COMMITTER_EMAIL")"; then
    :
  else
    violations+=("$guard_msg")
  fi
done

echo "persona: makabe"
echo "engine: claude"
echo "account: $acct_label ${acct_email:-(email 不明)}"
echo "session_id: $session_id"
echo "run_dir: $run_dir"
echo "log: $log_path"
echo "git diff --stat"
git -C "$git_root" diff --stat || true
echo "変更ファイル数: ${#changed_files[@]}"

# 真壁の終端に commit sha を機械可読な行で載せる(役員 人見 2026-09-21、H1。codex-agent.sh と同じ理屈 ──
# 起動時と終了時の worktree の HEAD を比較するだけ。squash 前の checkpoint commit も、squash 後の
# 1 本も、同じ理屈で拾う)。
if [ -n "$post_head" ] && [ "$post_head" != "$pre_head" ]; then
  echo "makabe_commit_sha: $post_head"
else
  echo "makabe_commit_sha: (無し)"
fi

if [ "${#violations[@]}" -gt 0 ]; then
  echo "権限逸脱"
  printf '  - %s\n' "${violations[@]}"
  exit 3
fi
if [ "$claude_status" -ne 0 ]; then
  exit "$claude_status"
fi
if [ "$is_error" = "1" ]; then
  exit 1
fi
exit 0
