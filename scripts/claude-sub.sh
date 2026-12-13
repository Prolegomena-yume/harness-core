#!/usr/bin/env bash
# サブエージェント(庵野・水無瀬・浅田…)を Claude Max の B 枠を先にして起こす薄いランチャ。
# 親ゴール: 全社通達(役員 人見 2026-12-13「サブエージェントはBの枠に寄せて使って」)。Agent tool の子は親と同じ A で走り B へ寄せられない。
#   claude-sub <agent> [-C <dir>] [-f <file>]... [--effort <level>] [--resume <session_id>] [--dry-run] [task...]
# task も -f も無ければ stdin。<agent> は `claude --agent` へそのまま渡す(定義は -C の .claude/agents/<agent>.md か ~/.claude/agents/)。
# アカウントは lib/claude-acct-launch.sh の acct_select(CLAUDE_ACCT_SWITCH_AT の既定 100 = B を先に、B が止める線以下なら A、両方尽きたら exit 75)。
# CLAUDE_ACCT_DISABLE=1 で A だけ。B の枠切れで終わった run は A で 1 回だけ同じ task を起こし直す(11-27 の裁定)。
# 状態: ${CODEX_AGENT_STATE_DIR:-~/.codex-agents}/runs/sub-<agent>-<ts>-<pid>-<rand>/(task.md・account.json・last.json・stderr.log)
set -euo pipefail

die() { echo "エラー: $*" >&2; exit 2; }
usage() { sed -n '2,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2; }

source_path="${BASH_SOURCE[0]}"
while [ -L "$source_path" ]; do
  d="$(cd -P "$(dirname "$source_path")" && pwd)"
  t="$(readlink "$source_path")"
  case "$t" in /*) source_path="$t" ;; *) source_path="$d/$t" ;; esac
done
CORE="$(cd -P "$(dirname "$source_path")/.." && pwd)"
# shellcheck source=lib/claude-acct-launch.sh
source "$CORE/scripts/lib/claude-acct-launch.sh"

agent=""; work_dir=""; effort=""; resume_id=""; dry_run=0
task_files=(); task_args=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    -C) [ "$#" -ge 2 ] || die "-C に dir が要る"; work_dir="$2"; shift 2 ;;
    -f) [ "$#" -ge 2 ] || die "-f に file が要る"; [ -f "$2" ] || die "-f の file が無い: $2"; task_files+=("$2"); shift 2 ;;
    --effort) [ "$#" -ge 2 ] || die "--effort に値が要る"; effort="$2"; shift 2 ;;
    --resume) [ "$#" -ge 2 ] || die "--resume に session_id が要る"; resume_id="$2"; shift 2 ;;
    --dry-run) dry_run=1; shift ;;
    --) shift; task_args+=("$@"); break ;;
    -*) die "不明なオプション: $1" ;;
    *) if [ -z "$agent" ]; then agent="$1"; else task_args+=("$1"); fi; shift ;;
  esac
done
[ -n "$agent" ] || { usage; exit 2; }
case "$agent" in *[!A-Za-z0-9._-]*|.*) die "agent 名が不正: $agent" ;; esac

if [ -z "$work_dir" ]; then
  work_dir="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
fi
[ -d "$work_dir" ] || die "-C の dir が無い: $work_dir"
work_dir="$(cd -P "$work_dir" && pwd)"

agent_md=""
for cand in "$work_dir/.claude/agents/$agent.md" "$HOME/.claude/agents/$agent.md"; do
  if [ -f "$cand" ]; then agent_md="$cand"; break; fi
done
[ -n "$agent_md" ] || die "agent が無い: $agent($work_dir/.claude/agents/$agent.md にも ~/.claude/agents/$agent.md にも無い)"

# frontmatter の model(acct_select の枠の系統に使う。claude には渡さない = frontmatter が効く)
model="$(awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} /^model:/{sub(/^model:[ \t]*/,""); gsub(/["\047 \t\r]/,""); print; exit}' "$agent_md")"
[ -n "$model" ] || model="claude-sonnet-5-5"

timestamp="$(date '+%Y%m%d-%H%M%S')"
state_dir="${CODEX_AGENT_STATE_DIR:-$HOME/.codex-agents}"
run_dir="$state_dir/runs/sub-$agent-$timestamp-$$-$RANDOM"
mkdir -p "$run_dir"
run_dir="$(cd -P "$run_dir" && pwd)"

task_path="$run_dir/task.md"
if [ "${#task_files[@]}" -eq 0 ] && [ "${#task_args[@]}" -eq 0 ]; then
  if [ -t 0 ]; then usage >&2; exit 2; fi
  cat > "$task_path"
else
  {
    for f in "${task_files[@]}"; do cat "$f"; printf '\n'; done
    if [ "${#task_args[@]}" -gt 0 ]; then printf '%s\n' "${task_args[*]}"; fi
  } > "$task_path"
fi
LC_ALL=C grep -q '[^[:space:]]' "$task_path" || die "タスク本文が空白のみ"

export CLAUDE_ACCT_SWITCH_AT="${CLAUDE_ACCT_SWITCH_AT:-100}"
acct_select "$run_dir" "$model" "sub/$agent"
echo "[sub/$agent] $acct_summary" >&2

build_args() {  # build_args <task_text> ; 結果は claude_args(prefix は acct_prefix)
  claude_args=("${acct_prefix[@]}" claude -p --agent "$agent" --dangerously-skip-permissions --output-format json)
  [ -z "$effort" ] || claude_args+=(--effort "$effort")
  [ -z "$resume_id" ] || claude_args+=(--resume "$resume_id")
  claude_args+=(-- "$1")
}
task_text="$(cat "$task_path")"

if [ "$dry_run" -eq 1 ]; then
  build_args "$task_text"
  echo "agent: $agent ($agent_md)"
  echo "model(frontmatter): $model"
  echo "cwd: $work_dir"
  echo "run_dir: $run_dir"
  echo "account: $acct_label ${acct_email:-}"
  [ "$acct_exhausted" -eq 0 ] || echo "枠切れ: 両方尽きた(起動すれば exit 75)"
  printf 'command:'; printf ' %q' "${claude_args[@]:0:${#claude_args[@]}-1}" "<task.md>"; printf '\n'
  exit 0
fi

if [ "$acct_exhausted" -eq 1 ]; then
  echo "agent: $agent"
  echo "run_dir: $run_dir"
  echo "account: 両方尽きた(a・b とも枠が線以下)"
  echo "枠切れ: 両方尽きた(account.json 参照)── 起動しなかった。リセットを待つか枠を見て起こし直す"
  exit 75
fi

export CODEX_AGENT_RUN_DIR="$run_dir"
last_json="$run_dir/last.json"
claude_status=0
run_claude() {
  build_args "$task_text"
  claude_status=0
  (cd "$work_dir" && "${claude_args[@]}" < /dev/null) > "$last_json" 2> "$run_dir/stderr.log" || claude_status=$?
}
echo "[sub/$agent] 起動 account=$acct_label cwd=$work_dir last.json=$last_json" >&2
run_claude

# B の枠切れで終わったら、止めずに A で 1 回だけ起こし直す(役員 人見 2026-11-27)
retried=0
if [ "$acct_label" = "b" ] && "$CORE/scripts/claude-acct.sh" is-limit "$last_json" 2>/dev/null; then
  echo "[sub/$agent] B の枠切れで終わった。A で 1 回だけ起こし直す" >&2
  cp -- "$last_json" "$run_dir/last.b-limit.json"
  retried=1
  acct_label="a"; acct_prefix=()
  if [ -x "$CORE/scripts/claude-acct.sh" ]; then acct_prefix=("$CORE/scripts/claude-acct.sh" exec a --); fi
  acct_email=""
  printf '{"label":"a","reason":"b-limit-retry","retried_from":"b"}\n' > "$run_dir/account.retry.json"
  CLAUDE_ACCT_DISABLE=1 run_claude
fi

echo "agent: $agent"
echo "run_dir: $run_dir"
if [ "$retried" -eq 1 ]; then echo "account: a (B の枠切れから起こし直し)"; else echo "account: $acct_label ${acct_email:-}"; fi
python3 - "$last_json" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
    sid, res = d["session_id"], d["result"]
    if not isinstance(sid, str) or not isinstance(res, str):
        raise ValueError("型が不正")
except (OSError, ValueError, KeyError, TypeError) as e:
    sys.exit(f"エラー: Claude JSON を解析できない: {e}; raw JSON: {sys.argv[1]}")
print(f"session_id: {sid}")
print("result:")
print(res)
PY
rc=$?
if [ "$rc" -ne 0 ]; then exit 1; fi
exit "$claude_status"
