#!/usr/bin/env bash
# dleam-build-seed.sh place の test。cargo も rustc も偽物(PATH の先頭)、種は手で組む。実の build・ネットワークには出ない。
# 使い方: bash scripts/test-dleam-build-seed.sh
set -uo pipefail
core="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SEEDSH="$core/scripts/dleam-build-seed.sh"
n=0; fail=0
ok()  { n=$((n+1)); echo "ok $n - $1"; }
nok() { n=$((n+1)); echo "not ok $n - $1"; fail=1; }
chk() { local d="$1"; shift; if "$@"; then ok "$d"; else nok "$d"; fi; }

sbx="$(mktemp -d)"; trap 'rm -rf "$sbx"' EXIT
mkdir -p "$sbx/bin"
printf '#!/usr/bin/env bash\necho "rustc 9.9.9 (fake)"\n' > "$sbx/bin/rustc"; chmod +x "$sbx/bin/rustc"
export PATH="$sbx/bin:$PATH"
export DLEAM_BUILD_SEED_DIR="$sbx/seed"
export DLEAM_CORE_REPO="$sbx/no-such-repo"   # 裏の make は repo が無くて何もせず落ちる(test の中で build を走らせない)

mkwt() { # <dir>: dleam-core の worktree の形
  mkdir -p "$1/host/src"; printf '[package]\nname="wbxcore"\n' > "$1/host/Cargo.toml"; echo 'lock-v1' > "$1/host/Cargo.lock"
}
mkseed() { # <profile> <lock の中身>
  local d="$DLEAM_BUILD_SEED_DIR/$1"
  mkdir -p "$d/deps" "$d/.fingerprint/a-1" "$d/build/a-1/out" "$d/build/a-2"
  echo rlib > "$d/deps/liba-1.rlib"; echo rmeta > "$d/deps/liba-1.rmeta"; echo so > "$d/deps/liba-1.so"; echo dep > "$d/deps/a-1.d"
  echo fp > "$d/.fingerprint/a-1/lib-a.json"; echo exe > "$d/build/a-2/build_script_build-0123456789abcdef"; ln -f "$d/build/a-2/build_script_build-0123456789abcdef" "$d/build/a-2/build-script-build"
  echo out > "$d/build/a-1/output"; echo h > "$d/build/a-1/out/x.h"; : > "$d/.cargo-lock"
  { sha256sum "$sbx/wt1/host/Cargo.lock" | cut -d' ' -f1; echo "rustc 9.9.9 (fake)"; } > "$d/.dleam-seed-stamp"
  [ -n "${2:-}" ] && { echo "$2"; echo "rustc 9.9.9 (fake)"; } > "$d/.dleam-seed-stamp"
  return 0
}

mkwt "$sbx/wt1"
inode() { stat -c %i "$1"; }
realcopy() { [ "$(inode "$1")" != "$(inode "$2")" ] && cmp -s "$1" "$2"; }

# 1. 合う種 → 置く
mkseed debug; mkseed release
"$SEEDSH" place "$sbx/wt1" 2>"$sbx/err1"; rc=$?
chk "合う種: exit 0" [ "$rc" -eq 0 ]
t="$sbx/wt1/host/target/debug"
chk "rlib・rmeta・so は hardlink" [ "$(inode "$t/deps/liba-1.rlib")" = "$(inode "$DLEAM_BUILD_SEED_DIR/debug/deps/liba-1.rlib")" -a "$(inode "$t/deps/liba-1.rmeta")" = "$(inode "$DLEAM_BUILD_SEED_DIR/debug/deps/liba-1.rmeta")" -a "$(inode "$t/deps/liba-1.so")" = "$(inode "$DLEAM_BUILD_SEED_DIR/debug/deps/liba-1.so")" ]
chk "build-script の実行物は hardlink" [ "$(inode "$t/build/a-2/build_script_build-0123456789abcdef")" = "$(inode "$DLEAM_BUILD_SEED_DIR/debug/build/a-2/build_script_build-0123456789abcdef")" ]
for f in .fingerprint/a-1/lib-a.json build/a-1/output build/a-1/out/x.h deps/a-1.d .cargo-lock; do
  chk "実 copy(別 inode・同じ中身): $f" realcopy "$t/$f" "$DLEAM_BUILD_SEED_DIR/debug/$f"
done
chk "stamp は置かない" [ ! -e "$t/.dleam-seed-stamp" ]
chk "release も置く" [ -f "$sbx/wt1/host/target/release/deps/liba-1.rlib" ]
# 置いた先の書き換えが種に届かない(実 copy 側)
echo changed > "$t/build/a-1/output"; chk "実 copy の書き換えは種に届かない" [ "$(cat "$DLEAM_BUILD_SEED_DIR/debug/build/a-1/output")" = out ]

# 2. 既に target がある → 触らない
echo keep > "$sbx/wt1/host/target/marker"; "$SEEDSH" place "$sbx/wt1" 2>/dev/null; chk "既存の target は触らない" [ "$(cat "$sbx/wt1/host/target/marker")" = keep ]

# 3. dleam-core の worktree でない → 何もせず exit 0
mkdir -p "$sbx/other"; "$SEEDSH" place "$sbx/other" 2>/dev/null; rc=$?; chk "別のリポ: exit 0・host/target を作らない" [ "$rc" -eq 0 -a ! -e "$sbx/other/host/target" ]

# 4. Cargo.lock が合わない → 置かず、知らせ 1 行、exit 0
mkwt "$sbx/wt2"; echo 'lock-v2' > "$sbx/wt2/host/Cargo.lock"
"$SEEDSH" place "$sbx/wt2" 2>"$sbx/err2"; rc=$?
chk "lock 不一致: exit 0・target を作らない" [ "$rc" -eq 0 -a ! -e "$sbx/wt2/host/target" ]
chk "lock 不一致: 知らせが出る" grep -q '合わない' "$sbx/err2"

# 5. rustc の版が合わない
mkwt "$sbx/wt3"; mkseed debug "$(sha256sum "$sbx/wt3/host/Cargo.lock" | cut -d' ' -f1)"; mkseed release "$(sha256sum "$sbx/wt3/host/Cargo.lock" | cut -d' ' -f1)"
printf '#!/usr/bin/env bash\necho "rustc 1.0.0 (other)"\n' > "$sbx/bin/rustc"
"$SEEDSH" place "$sbx/wt3" 2>"$sbx/err3"; rc=$?
chk "rustc 不一致: exit 0・置かない" [ "$rc" -eq 0 -a ! -e "$sbx/wt3/host/target" ]
printf '#!/usr/bin/env bash\necho "rustc 9.9.9 (fake)"\n' > "$sbx/bin/rustc"

# 6. 種が無い・壊れている(stamp 無し)
rm -rf "$DLEAM_BUILD_SEED_DIR/debug" "$DLEAM_BUILD_SEED_DIR/release"; mkwt "$sbx/wt4"
"$SEEDSH" place "$sbx/wt4" 2>/dev/null; rc=$?; chk "種が無い: exit 0・target を作らない" [ "$rc" -eq 0 -a ! -e "$sbx/wt4/host/target" ]
mkdir -p "$DLEAM_BUILD_SEED_DIR/debug"; mkwt "$sbx/wt5"
"$SEEDSH" place "$sbx/wt5" 2>/dev/null; rc=$?; chk "stamp の無い種: exit 0・置かない" [ "$rc" -eq 0 -a ! -e "$sbx/wt5/host/target" ]

# 7. DLEAM_SEED_OFF=1・引数なし
mkwt "$sbx/wt6"; DLEAM_SEED_OFF=1 "$SEEDSH" place "$sbx/wt6"; chk "DLEAM_SEED_OFF=1 は何もしない" [ ! -e "$sbx/wt6/host/target" ]
"$SEEDSH" place >/dev/null 2>&1; chk "引数なしの place も exit 0" [ $? -eq 0 ]

# 8. makabe・kashiwagi の立ち上げが place を 1 回呼ぶ(行が在る)
for f in claude-makabe.sh claude-kashiwagi.sh; do
  chk "$f に place の呼びが 1 つ" [ "$(grep -c 'dleam-build-seed.sh" place' "$core/scripts/$f")" -eq 1 ]
done
echo "1..$n"; [ "$fail" -eq 0 ] && echo "ALL OK" || { echo "FAILED"; exit 1; }
