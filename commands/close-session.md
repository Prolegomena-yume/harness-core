---
description: セッションを締める。同義語で自然発火(締めて/終わる/閉じる/サマリ起こす/定時)。サマリ1本を書いて git-as commit、push は役職者(managers)、memory 索引に1行足す
---

# close-session

**発動:**「締めて」「終わる」「閉じる」「サマリ起こす」「定時」など、明示的な締めの発話。返信が長く来ないだけの暗黙的な終了では発動しない。

## 形式は正典を直接読む

正典は `company/keiei` の `_sessions/README.md`(session-v1)。各リポの `_sessions/README.md` は同じ形式を指すだけの薄いポインタ(例:`company/tech/_sessions/README.md`)。**節構成・decision 行(`— 領域:.../ 裁定:.../ 反映:...`)の文法・書かないもの(確定事項の再掲、作業ログの逐一)はここへ写さない** ── 正典を直接開いて従う。

実例(節の形と decision 行の実物):`company/tech/_sessions/2026-09-23_01.md`、`company/tech/_sessions/2026-09-22_02.md`。

## 手順

1. **サマリ 1 本を書く。**今のリポの `_sessions/` 直下に `YYYY-MM-DD_NN.md`。日付ディレクトリは作らない。NN はそのリポ・その日の既存ファイルの続き番号(無ければ `01`)。会社の現在値を動かす決定を含む回は `company/keiei` の `_sessions/` にも decision 行を立てる(正典が指示する場合のみ)
2. **memory を更新する。**Claude Code の auto memory の規則どおり、索引(`MEMORY.md`)は 1 行 1 ポインタで足す。新しい学び・裁定・落とし穴があれば `memory/<slug>.md` を添えて索引から繋ぐ。無ければ索引更新だけで良い。置き場は各リポの `.claude/memory/`(`autoMemoryDirectory`)で、worktree のセッションでも main checkout(`~/canonical/<repo>/.claude/memory/`)に落ちる
3. **(母艦)`git-as <自ロール>` で commit。**サマリと、この回に書き換わった `.claude/memory/` を commit に含める ── memory は main checkout 側にあるので、worktree の回はそちらで別に commit する。author/committer は役名(例 `git-as 鷹野 commit ...`)。**push は役職者の職務** ── 役職者は `company/keiei` の `organization.yml` の `managers`(大橋・鷹野・麻布)。役職者のセッションなら push まで行う。配下の人格(`members`)のセッションなら commit で止め、push が要ることを親の役職者へ申し送る(役員 人見 2026-10-10。元は真壁に push させないための一文だった)
4. **commit した直後に `discord/session-post <サマリの path>` を走らせる。**push の有無には依存しない ── 他ロールの回で push が無くても走らせる。#session への投稿はこの道具が持つ(設計は `company/tech` の `discord.md`)。**失敗しても締めは止めない。**失敗した場合はその旨を報告に書く

## 注意

- 締めの合図でも、走っている便・CI・委譲が残っていれば close-session を呼ばない。「n 本走っている、終わってから締める」と返す(2026-10-13、session-post-guard が止まるたびに block した)
- この session が `_contract/yyyy-mm-dd_NN/` の契約を開いていれば、サマリの NN はその契約の NN を使う。開いていなければ、手順 1 の NN は、cloud でなくても書く直前に pull と ls で決め、`_contract/` の同じ日の番号とも重ねない。Write の返りが created でなく updated なら他人のサマリを潰したと疑い、`git status` を見る(2026-10-25・11-10)

## cloud の締めは別の形

**`CLAUDE_CODE_REMOTE=true` のときは、上の手順 1・3・4 を次のとおり読み替える**(役員 人見 2026-10-01「サマリも memory と同じく Forgejo の tech main に直接 push する、PR にしない」。形は `docs/cloud-session.md`「cloud の締め」):

- **手順 1 の NN は、決める前に Forgejo の main を見て続き番号にする。**cloud の clone は古く、並行セッションと同じ名前になりうる。`git fetch forgejo main && git ls-tree --name-only FETCH_HEAD _sessions/ | tail -3`
- **手順 3 は自分では commit せず、`_sessions/` のサマリと memory をそのまま worktree に置く。**代わりに `bash ~/canonical/tech/.claude/_core/hooks/memory-sync.sh </dev/null` を走らせる(前景、数秒)。サマリと memory が Forgejo の tech の main に直接載り、続けて**対象の path だけを session の branch に commit して `git push origin HEAD:<branch>` する**(Anthropic の Stop の git 検査が求める「commit して origin の branch に push」に応える副産物。正典は Forgejo の main、GitHub に PR は立てない)。**Stop の hook は並列に走り、Anthropic の検査と順序が付かないので、締めの中で先にこれを済ませる**(Stop で初めて走らせると、その回の検査は「未 commit」で止まる)。結果は `tail -5 ~/.cache/harness-memory-sync/sync.log` で見る: `pushed ...` は Forgejo の main に載った、`branch: pushed HEAD ...` は session の branch に載った、`conflict: _sessions/...` は同じ名前を先に上げられている(NN を付け直してもう一度)、`branch: ... (real work; nothing done)` は session の branch に本物の作業が残っていて branch に何もしなかった(警告はそのまま残る、正しい)、`branch: push to origin/... failed` は non-FF か通信(force しない。状況を鷹野へ)、`branch: commit failed` は署名か hook
- **手順 4 の `session-post` は、この push が済んだ後に走らせる**(1 行目の URL が Forgejo の main の `_sessions/` を指すため、載る前は 404)
