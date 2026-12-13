#!/usr/bin/env bash
# claude-sub.sh の test。claude・rates・ymos は偽物(PATH / CLAUDE_ACCT_RATES / CLAUDE_ACCT_YMOS)、claude-acct.sh は実物。実 Claude・実ネットワークには出ない。
# 縛るもの: B を先に選ぶ / B が尽きて A / 両方尽きて 75 / B の枠切れで A に 1 回だけ起こし直す / 存在しない agent を断る / --dry-run。
# 使い方: bash scripts/test-claude-sub.sh
set -uo pipefail
core="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUB="$core/scripts/claude-sub.sh"
n=0; fail=0
ok()  { n=$((n+1)); echo "ok $n - $1"; }
nok() { n=$((n+1)); echo "not ok $n - $1"; fail=1; }
chk() { local d="$1"; shift; if "$@"; then ok "$d"; else nok "$d"; fi; }

sbx="$(mktemp -d)"; trap 'rm -rf "$sbx"' EXIT
mkdir -p "$sbx/bin"
unset CLAUDE_ACCT_DISABLE CLAUDE_CONFIG_DIR CLAUDE_ACCT_SWITCH_AT CLAUDE_ACCT_STOP_AT ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN CLAUDE_CODE_OAUTH_TOKEN
cat >"$sbx/bin/rates" <<'S'
#!/usr/bin/env bash
cat "${CLAUDE_CONFIG_DIR:?}/rates.json"
S
cat >"$sbx/bin/ymos" <<'S'
#!/usr/bin/env bash
[ "$1 $2 $3" = "secret exec -n" ] || exit 64
name="$4"; shift 5; [ "$1" = "--" ] && shift
export "$name=fake-b-token"
exec "$@"
S
# 偽の claude: 起こされた事実(token の有無・argv)を $FAKE_LOG に 1 行ずつ残す。FAKE_MODE=limit-on-b なら B(token あり)のときだけ枠切れで落ちる
cat >"$sbx/bin/claude" <<'S'
#!/usr/bin/env bash
who=a; [ -n "${CLAUDE_CODE_OAUTH_TOKEN:-}" ] && who=b
echo "$who $*" >>"$FAKE_LOG"
if [ "${FAKE_MODE:-}" = limit-on-b ] && [ "$who" = b ]; then
  echo '{"type":"result","is_error":true,"session_id":"s-b","result":"You'"'"'ve hit your session limit · resets 5pm"}'; exit 1
fi
echo '{"type":"result","is_error":false,"session_id":"s-'"$who"'","result":"ok from '"$who"'"}'
S
chmod +x "$sbx/bin/rates" "$sbx/bin/ymos" "$sbx/bin/claude"
export PATH="$sbx/bin:$PATH" CLAUDE_ACCT_RATES="$sbx/bin/rates" CLAUDE_ACCT_YMOS="$sbx/bin/ymos"
export FAKE_LOG="$sbx/fake.log" HOME="$sbx/home"; mkdir -p "$HOME"

proj="$sbx/proj"; mkdir -p "$proj/.claude/agents"
printf -- '---\nname: anno\nmodel: claude-sonnet-5-5\n---\nbody\n' >"$proj/.claude/agents/anno.md"

# new_case <name> <a 5h> <b 5h>: a・b の枠(5h・weekly 同値)を作る。run は CODEX_AGENT_STATE_DIR の下
new_case() {
  c="$sbx/$1"; mkdir -p "$c/a" "$c/b" "$c/state"; : >"$FAKE_LOG"
  printf '{"email":"a@example.com","remaining":{"5h":%s,"weekly":%s,"monthly":null}}\n' "$2" "$2" >"$c/a/rates.json"
  printf '{"email":"b@example.com","remaining":{"5h":%s,"weekly":%s,"monthly":null}}\n' "$3" "$3" >"$c/b/rates.json"
  export CLAUDE_ACCT_A_DIR="$c/a" CLAUDE_ACCT_B_DIR="$c/b" CODEX_AGENT_STATE_DIR="$c/state"
}
runs() { local n; n=$(ls -d "$c"/state/runs/sub-* 2>/dev/null | wc -l); echo "$n"; }
rundir() { ls -d "$c"/state/runs/sub-* | head -1; }
label_of() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("label"))' "$(rundir)/account.json"; }
sub() { "$SUB" "$@" >"$c/out" 2>"$c/err"; echo $? >"$c/rc"; }

# 1. A も B も十分 → SWITCH_AT 既定 100 で B を先に
new_case t1 80 80
sub anno -C "$proj" "hello task"
chk "1a B を先に選ぶ(account.json label=b)" test "$(label_of)" = b
chk "1b 偽 claude は B(token あり)で起きた" grep -q '^b ' "$FAKE_LOG"
chk "1c 引数: --agent anno・skip-permissions・json・--model なし" bash -c 'grep -q -- "--agent anno --dangerously-skip-permissions --output-format json" "$0" && ! grep -q -- "--model" "$0"' "$FAKE_LOG"
chk "1d 標準出力に account: b b@example.com と session_id と result" bash -c 'grep -q "^account: b b@example.com" "$0" && grep -q "^session_id: s-b" "$0" && grep -q "^ok from b" "$0"' "$c/out"
chk "1e rc 0" test "$(cat "$c/rc")" = 0

# 2. B が止める線以下 → A
new_case t2 80 2
sub anno -C "$proj" "hello"
chk "2a B が尽きて A で起きる" bash -c 'grep -q "^a " "$0" && ! grep -q "^b " "$0"' "$FAKE_LOG"
chk "2b label=a" test "$(label_of)" = a

# 3. 両方尽きて 75、claude は起きない
new_case t3 2 2
sub anno -C "$proj" "hello"
chk "3a exit 75" test "$(cat "$c/rc")" = 75
chk "3b claude は起こされない" test ! -s "$FAKE_LOG"

# 4. B の枠切れで終わる → A で 1 回だけ起こし直す
new_case t4 80 80
FAKE_MODE=limit-on-b sub anno -C "$proj" "hello"
chk "4a 起こしは b → a の 2 回だけ" bash -c 'test "$(wc -l <"$0")" = 2 && sed -n 1p "$0" | grep -q "^b " && sed -n 2p "$0" | grep -q "^a "' "$FAKE_LOG"
chk "4b 最終は A の result で rc 0" bash -c 'grep -q "^ok from a" "$0" && test "$(cat "$1")" = 0' "$c/out" "$c/rc"
chk "4c 起こし直しを標準出力が言う" grep -q '枠切れから起こし直し' "$c/out"
# 4d. CLAUDE_ACCT_DISABLE=1 なら A だけ(枠切れの起こし直しは無い)
new_case t4d 80 80
CLAUDE_ACCT_DISABLE=1 FAKE_MODE=limit-on-b sub anno -C "$proj" "hello"
chk "4d DISABLE=1 は A だけで 1 回" bash -c 'test "$(wc -l <"$0")" = 1 && grep -q "^a " "$0"' "$FAKE_LOG"

# 5. 存在しない agent は起動前に断る(run_dir も作らない)
new_case t5 80 80
sub nosuch -C "$proj" "hello"
chk "5a exit 2" test "$(cat "$c/rc")" = 2
chk "5b claude も run_dir も無い" bash -c 'test ! -s "$0" && test "$1" = 0' "$FAKE_LOG" "$(runs)"

# 6. --dry-run: 起こさず選んだ側とコマンドを出す
new_case t6 80 80
sub anno -C "$proj" --effort high --resume sid-1 --dry-run "hello"
chk "6a dry-run は claude を起こさない" test ! -s "$FAKE_LOG"
chk "6b account: b と --effort / --resume を含む command を出す" bash -c 'grep -q "^account: b" "$0" && grep -q -- "--effort high" "$0" && grep -q -- "--resume sid-1" "$0"' "$c/out"

echo "# $n tests"
exit "$fail"
