#!/usr/bin/env bash
# dleam-build-seed.sh ── dleam-core の「依存を作り終えた target」を種にして、新しい worktree へ置く。
#
# 目的: 便が 12 本ほど同時に走る母艦で、worktree ごとの 1 回目の cargo build(依存の再コンパイルと target の書き)を省く。
# 根拠: tech の _drafts/build-cache/result-anno-1202.md(PoC)と result-anno-1202b.md(関門の 4 試験)。
#
# 使い方:
#   dleam-build-seed.sh make            種を作る(origin/staging の host を debug と release で build、stamp を付けて rename で入れ替え)
#   dleam-build-seed.sh place <worktree> <worktree>/host/Cargo.toml があり host/target が無いときだけ、種を置く
#
# 守ること:
#   - place は何があっても exit 0(便の立ち上げを止めない)。種が無い・壊れている・別 filesystem・stamp が合わない、は 1 行の知らせだけ。
#   - hardlink にするのは deps/ の *.rlib・*.rmeta・*.so と build-script の実行物だけ(関門の結果、result-anno-1202b.md)。
#     .fingerprint/・build/ のそれ以外・.d・.cargo-lock 類は実 copy で置く(cargo が build script の再実行でその場書きするため)。
#   - make は fetch の後、今の種が $REF の Cargo.lock と rustc に合う profile は作らない(枝が Cargo.lock を変えていても空回りしない)。flock で 2 本同時に作らない。build は systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G の中。
#
# env:
#   DLEAM_BUILD_SEED_DIR   種の置き場(既定 ~/.cache/dleam-build-seed)
#   DLEAM_CORE_REPO        make が読む dleam-core の clone(既定 ~/yumemism_repo/dleam-core)
#   DLEAM_SEED_REF         make が build する ref(既定 origin/staging。便の枝の元は staging で、origin/main には Cargo.lock が無い)
#   DLEAM_SEED_OFF=1       place を何もしない
set -u

SEED_DIR="${DLEAM_BUILD_SEED_DIR:-$HOME/.cache/dleam-build-seed}"
REPO="${DLEAM_CORE_REPO:-$HOME/yumemism_repo/dleam-core}"
REF="${DLEAM_SEED_REF:-origin/staging}"
PROFILES=(debug release)
STAMP_NAME=".dleam-seed-stamp"
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/$(basename "${BASH_SOURCE[0]}")"

note() { echo "[dleam-build-seed] $*" >&2; }

lock_sha() { sha256sum "$1" | cut -d' ' -f1; }

# 種の stamp: 1 行目 = Cargo.lock の sha256、2 行目 = rustc -V
write_stamp() { # <file> <Cargo.lock> <host dir>
  { lock_sha "$2"; (cd "$3" && rustc -V); } > "$1"
}

cmd_make() {
  mkdir -p "$SEED_DIR" || { note "make: $SEED_DIR を作れない"; return 1; }
  exec 9>"$SEED_DIR/.lock"
  if ! flock -n 9; then note "make: 別の make が走っている、何もしない"; return 0; fi
  command -v systemd-run >/dev/null 2>&1 || { note "make: systemd-run が無い、上限なしでは build しない"; return 1; }
  [ -d "$REPO/.git" ] || [ -f "$REPO/.git" ] || { note "make: $REPO が git リポジトリでない"; return 1; }

  # 途中で殺された swap の取り戻し(<p> が無く <p>.old だけが残った形)
  local q
  for q in "${PROFILES[@]}"; do [ -d "$SEED_DIR/$q" ] || { [ -d "$SEED_DIR/$q.old" ] && mv "$SEED_DIR/$q.old" "$SEED_DIR/$q"; }; done
  # 古い origin/staging で作り続けないため 1 回 fetch(落ちても続ける)
  git -C "$REPO" fetch -q origin staging 2>/dev/null || note "make: fetch が落ちた、手元の $REF で続ける"
  # 今の種が $REF の Cargo.lock と rustc に合っていれば、その profile は作らない(便の枝が Cargo.lock を変えていても空回りしない)
  local want_lock want_rustc todo=()
  want_lock="$(git -C "$REPO" show "$REF:host/Cargo.lock" 2>/dev/null | sha256sum | cut -d' ' -f1)"
  want_rustc="$(cd "$REPO" && rustc -V 2>/dev/null)"
  [ -n "$want_rustc" ] && git -C "$REPO" cat-file -e "$REF:host/Cargo.lock" 2>/dev/null || { note "make: $REF の host/Cargo.lock か rustc が引けない"; return 1; }
  for q in "${PROFILES[@]}"; do
    if [ -f "$SEED_DIR/$q/$STAMP_NAME" ] && [ "$(sed -n 1p "$SEED_DIR/$q/$STAMP_NAME")" = "$want_lock" ] && [ "$(sed -n 2p "$SEED_DIR/$q/$STAMP_NAME")" = "$want_rustc" ]; then
      note "make: $q の種は $REF に合っている、作らない"
    else todo+=("$q"); fi
  done
  [ "${#todo[@]}" -eq 0 ] && return 0

  local work="$SEED_DIR/.work"
  rm -rf "$work"; mkdir -p "$work"
  # 作業木を増やさず(git worktree に登録しない)、ref の host/ だけを取り出す。
  git -C "$REPO" archive "$REF" host guest scripts | tar -x -C "$work" || { note "make: $REF の host guest scripts を取り出せない"; rm -rf "$work"; return 1; }
  [ -f "$work/host/Cargo.lock" ] || { note "make: $REF に host/Cargo.lock が無い"; rm -rf "$work"; return 1; }

  local p rc=0
  for p in "${todo[@]}"; do
    local flag=""; [ "$p" = release ] && flag="--release"
    note "make: $p を build($REF、systemd-run の上限 8G/swap 2G)"
    ( cd "$work/host" && systemd-run --user --scope -q -p MemoryMax=8G -p MemorySwapMax=2G \
        nice -n 10 cargo build --locked $flag ) >&2 || { note "make: $p の build が落ちた"; rc=1; break; }
    local new="$SEED_DIR/$p.new"
    rm -rf "$new"
    cp -a "$work/host/target/$p" "$new" || { note "make: $p の copy が落ちた"; rm -rf "$new"; rc=1; break; }
    # wbxcore の物は便ごとに作り直るので種から除く。incremental は便ごとのキャッシュで種に入れない。
    ( cd "$new" && rm -rf incremental wbxcore wbxcore.d examples deps/wbxcore-* deps/libwbxcore* .fingerprint/wbxcore-* build/wbxcore-* )
    write_stamp "$new/$STAMP_NAME" "$work/host/Cargo.lock" "$work/host"
    rm -rf "$SEED_DIR/$p.old"
    [ -d "$SEED_DIR/$p" ] && mv "$SEED_DIR/$p" "$SEED_DIR/$p.old"
    mv "$new" "$SEED_DIR/$p"
    rm -rf "$SEED_DIR/$p.old"
  done
  rm -rf "$work"
  [ "$rc" -eq 0 ] && note "make: 完了 $(du -sh "$SEED_DIR" 2>/dev/null | cut -f1)"
  return "$rc"
}

cmd_place() {
  local wt="${1:-}"
  [ "${DLEAM_SEED_OFF:-0}" = 1 ] && return 0
  [ -n "$wt" ] && [ -f "$wt/host/Cargo.toml" ] || return 0   # dleam-core の worktree でなければ何もしない
  [ -e "$wt/host/target" ] && return 0                         # 既に target がある所には触らない
  [ -f "$wt/host/Cargo.lock" ] || return 0

  local want_lock want_rustc
  want_lock="$(lock_sha "$wt/host/Cargo.lock")"
  want_rustc="$(cd "$wt/host" && rustc -V 2>/dev/null)"
  [ -n "$want_rustc" ] || { note "place: rustc -V が引けない、種を置かない"; return 0; }

  local target="$wt/host/target" placed=0 mismatch=0 p
  mkdir -p "$target" || { note "place: $target を作れない"; return 0; }
  for p in "${PROFILES[@]}"; do
    local src="$SEED_DIR/$p"
    [ -d "$src" ] && [ -f "$src/$STAMP_NAME" ] || { note "place: $p の種が無い(普通の build になる)"; mismatch=1; continue; }
    if [ "$(sed -n 1p "$src/$STAMP_NAME")" != "$want_lock" ] || [ "$(sed -n 2p "$src/$STAMP_NAME")" != "$want_rustc" ]; then
      note "place: $p の種は Cargo.lock か rustc と合わない(普通の build になる)"; mismatch=1; continue
    fi
    if [ "$(stat -c %d "$src")" != "$(stat -c %d "$target")" ]; then
      note "place: $p の種が別の filesystem(普通の build になる)"; continue
    fi
    if copy_seed "$src" "$target/$p"; then placed=$((placed+1)); else
      note "place: $p の置きが落ちた、片付けて普通の build にする"; rm -rf "$target/$p"
    fi
  done
  # 何も置けなかったなら、自分で作った空の target を消す(cargo が普通に作る)
  [ "$placed" -eq 0 ] && rmdir "$target" 2>/dev/null
  [ "$placed" -gt 0 ] && note "place: 種を ${placed} 件置いた($wt/host/target)"
  # 種が古い(stamp 不一致・無し)なら裏で make を起こす。flock で重ならず、失敗しても何も起きない。
  if [ "$mismatch" -eq 1 ]; then
    ( setsid nohup "$SELF" make >> "$SEED_DIR/make.log" 2>&1 < /dev/null & ) >/dev/null 2>&1
  fi
  return 0
}

# 種を置く: hardlink は「作られたら二度と書き換わらない大きい物」だけ、残りは実 copy(関門の結果、result-anno-1202b.md)。
#   hardlink: deps/ の *.rlib・*.rmeta・*.so と、build/<pkg>-<hash>/ の build-script の実行物(build_script_build-<hash>・build-script-build)
#   実 copy : .fingerprint/・build/ のそれ以外(output・stderr・invoked.timestamp・out/)・deps/*.d・.cargo-lock 類
# 実 copy にする理由: cargo は build script の再実行(CFLAGS などの env の変化)で output・stderr・out/*.h・.fingerprint/*・deps/*.d を
# その場(同じ inode)で書き換える ── 種と他の worktree が一斉に壊れる。.cargo-lock 類は flock の対象で、共有すると別 worktree の build が互いを待つ。
# 実 copy は cp -a(ns の mtime を保つ。tar の既定は秒に丸めて cargo の新旧の比べを狂わせうる)。
copy_seed() { # <src> <dst>
  local src="$1" dst="$2"
  mkdir -p "$dst" || return 1
  (
    cd "$src" || exit 1
    find . -mindepth 1 -type d -printf '%P\0' | (cd "$dst" && xargs -0 -r mkdir -p) || exit 1
    find . \( -type f -o -type l \) ! -name "$STAMP_NAME" \
      \( -path './deps/*' \( -name '*.rlib' -o -name '*.rmeta' -o -name '*.so' \) -o -regextype posix-extended -regex './build/[^/]*/build[-_]script[-_]build(-[0-9a-f]+)?' \) \
      -printf '%P\0' | xargs -0 -r cp -al --parents -t "$dst" || exit 1
    find . \( -type f -o -type l \) ! -name "$STAMP_NAME" \
      ! \( -path './deps/*' \( -name '*.rlib' -o -name '*.rmeta' -o -name '*.so' \) -o -regextype posix-extended -regex './build/[^/]*/build[-_]script[-_]build(-[0-9a-f]+)?' \) \
      -printf '%P\0' | xargs -0 -r cp -a --parents -t "$dst" || exit 1
  )
}

case "${1:-}" in
  make)  shift; cmd_make "$@"; exit $? ;;
  place) shift; cmd_place "$@" || true; exit 0 ;;
  *) echo "使い方: dleam-build-seed.sh make | place <worktree>" >&2; exit 2 ;;
esac
