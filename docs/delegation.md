# 委譲プロトコル ── 鷹野が真壁を直に起こし、柏木はゲート 1 回

**鷹野[PDM]が BRIEF を書いて真壁[IM]を起こし、真壁が実装し、終端で柏木[CM]がゲート 2 を 1 回だけ監査し、鷹野が検収して merge する。**段取りに専任の人格を置かない。一番足りない予算は壁時計で、贄川[ORC]が段取りを持っていた頃は段取りの代金が実装を上回っていた(F4 で $48.6 対 $24.8)。直書きの最初の 2 便は見積の 1/7〜1/5 で閉じた(役員 人見 2026-09-25 に始め、2026-10-17 に全便へ。形の正典は `company/tech/_drafts/plan/61-stage-baton-7.md`「直書きの形」)。**贄川[ORC]の経路は使わない。**

| 人格 | 実体 | model | 職務 | 起こし方 |
|---|---|---|---|---|
| 鷹野[PDM] | Claude(GUI) | Fable | 人見との要件定義、BRIEF 起草、真壁と柏木の起動、検収、merge / push | ── |
| 水無瀬[PL] | Claude | `claude-opus-5-5` | 調査、設計案、影響範囲。鷹野直属 | Agent tool `subagent_type: minase` |
| 柏木[CM] | **Claude Opus 5.5(effort xhigh)= 実行経路 C、既定(役員 人見 2026-11-12)** / Codex `gpt-6.1-sol`(`KASHIWAGI_ROUTE=codex`、astra は既定から退役、役員 人見 2026-09-24) | レビュー・監査・助言。ゲート 2(便の終端)を便に 1 回。worktree の中だけ書ける(P2 の自己 commit) | 鷹野が `KASHIWAGI_ROUTE=opus claude-kashiwagi --no-loop -C <worktree> --gate 2 -f gate2-<便>.md` ── 経路は役員 人見 2026-09-21 23:55(PoC:Opus 5 / 5、K3 2 / 5、`_sessions/2026-09-21_09`)。`KASHIWAGI_ROUTE=opus` は経路名で、model は models.env の `KASHIWAGI_OPUS_MODEL`。cloud セッションでは鷹野が Agent tool `subagent_type: kashiwagi`(1 便 1 回、読み取り専用、cloud 専用) |
| 真壁[IM] | **Claude sonnet(effort high)= 既定、ゲート 2 の P0 を直すラウンドは opus(high)** / Opus の上書き(`MAKABE_CLAUDE_MODEL=claude-opus-5-5`)/ Codex `gpt-6-luna`(`MAKABE_ROUTE=codex`、effort max)。既定にしたのは 役員 人見 2026-10-11、根拠は tech の `_drafts/bench/luna-max-vs-haiku-xhigh/results.md` | `claude-sonnet-5-5` | 実装、テスト、実測 | 鷹野が `claude-makabe -C <worktree> -f <BRIEF>` を bg で。どの model で起こすかは下の「真壁の model は便で選ぶ」。cloud セッションでは鷹野が Agent tool `subagent_type: makabe`(Sonnet 5.5、cloud 専用、[cloud-session.md](cloud-session.md)。役員 人見 2026-09-30) |
| 庵野[EXP] | Claude | `claude-sonnet-5-5`。**Runpod を触る便は opus**(Agent tool の `model: opus`、役員 人見 2026-11-19) | 道具作り、Playwright、PoC、検証しながらの実装。鷹野直属 | Agent tool `subagent_type: anno` |
| 源内[WT] | Gemini 4 Neon (High) | `gemini-4-neon-high` | 納品物の日本語調整・リライト。commit しない | `genai <in.md> <out.md>`(K3 のフォールバックは使わない) |

model と effort の値は `scripts/models.env`、モデルの特性と配役の理由、プロンプトの書き方は [models.md](models.md)。

**序列は実装ラインだけに立つ ── 鷹野 > 柏木 > 真壁。**柏木は鷹野から起こされ、**承認権は持たない**(承認は鷹野の検収)。**差し戻し権は鷹野**(真壁を起こし直すのは鷹野)。**水無瀬・庵野・源内は鷹野直属で横並び**、柏木のゲートを通らない ── 例外は Codex 逼迫時に庵野が真壁を代行する場合だけ。

判断(What)は人見、要件と段取りは鷹野、手は真壁、目は柏木。**鷹野はラウンドごとの中継をしない** ── 手は起動、終端の受領、柏木の起動、検収、merge の 5 つだけ。

## 親の鷹野の GOAL ── 人見の出した GOAL をデリバリーするまで

**親の鷹野の GOAL は、人見が最初に出した GOAL を達成し、リリース前の層を通して昇格し、要れば deploy するまで。**設計を振る、要件を決める、BRIEF を書く、レビューさせる、はそのための手段にすぎない。途中では、不可逆なミスを弾くこと、次の鷹野が保守できるかを天秤にかけること、最短を目指すことをする(役員 人見 2026-11-13)。

- **テストが保証するのは 3 つだけ。**仕様整合性(doc に準拠した test が、doc どおりの結果を得る)、Critical 検出性(製品の根幹の安全性に関わる所を、仕様にかかわらず担保する)、機能充足性(依頼の機能が、異常系を含めて適切に動くことを確かめる)。どれにも当たらない test は置かない。テストのテスト(壊しビルド・ミューテーション・分岐を全部覆うための行)は置かない(役員 人見 2026-12-14「test自体が保証なのに、それに保証をつけて、それが高いって何」)
- **CI は 4 段で回す。厚くするのは単体テストと結合テスト。雲の代金が出るのは E2E だけ。**便を branch に分けるのは、壁時計を稼ぐためとドメインを分けるため(役員 人見 2026-12-14、EC2 は月 $10 で止まる。keiei の canon/infra.md)
  - **コミットごと**:Lint(型の検査を含む)だけ。母艦
  - **merge 前**:便を鷹野の統合ブランチ(`staging`、下の「yumemism git flow」)へ入れる時、その便の単体テスト。母艦
  - **契約の最後**:結合テスト。front・核・Postgres を 1 台の上で起こして繋ぎ目を見る。PG の regress と isolation もここ。母艦
  - **リリース前に 1 回だけ**:E2E。2 台の HA・切り替え・Router と手でクラスタを立てて畳む所まで、台が複数要る物だけ。雲。1 台で 2 時間に収まる中身にする
  - 製品の穴で赤の試験は、緩めず quarantine にも入れず赤のまま残し、製品の便を起こす
- **承認した便の数は、承認した数のまま。後出しで割らない・足さない。**承認した 1 便を後から割らなければならない設計は、その時点で落とし、便の中に収まる設計を求め直す(役員 人見 2026-12-15「あとから割らなきゃいけない設計はその時点で落として。後出ししないこと」)。**人見は大体いないので、後からの承認は取れない前提で計画する**(役員 人見 2026-12-15「私大体いないから後からの承認なんて取れないと思ってね」)。契約を起こす時に、承認の中で終わる便の数と代金にしておく。走らせてから数が足りないと分かったら、足さずにその便の中で収めるか、止めて GOAL.md に書く。P0 のラウンドと載せ直しは、その便の中の手で数に入れない。見つかった製品の穴は GOAL.md に書いて人見に上げ、自分で便を足さない。試験の契約で見つかった製品の穴は、その契約で直さず別契約にする(役員 人見 2026-12-15「製品の直しってテストを作り直すのに関係ないじゃんね。別契約であるべきで」)(役員 人見 2026-12-15「6便は6便だよ。ふつうに。その増え方されると『だから予算も伸びるよね』と言わざるを得ない」。契約 2026-12-14_03 は 6 便の承認を 20 便前後に膨らませ、クォータを使い切った)
- **便を起こす前に、人見の GOAL に効くかを見る。**GOAL の便が全部統合ブランチに載ったら、次の手はデリバリーにする。flaky テストの縛り直し・P1 の受け皿・CI の鍵の番を GOAL より先に回さない(Dleam は 11-12 11:10 に GOAL の便が全部 main に入り、00:50 に全段 CI も通ったのに、親は flaky テストの便を起こし続けた)
- **本番へ入れる「次は人見の一声」を書く前に、サーバで効くまでの手(設定 1 行の便・infra の配線・deb の入れ替え)を全部並べる。**一声の後にイシューが出たら、直しの便を重ねず、イシューの大きさ(幅・頻度・止まるか消えるか)と締め切りを並べて「入れて後で直す」か「止める」かを 1 行で出す(役員 人見 2026-11-01)
- **直す道が一つで人見の What が要らない不具合(publish を塞ぐもの)は、聞いて止めずに BRIEF を書いて起こし、動いてから報告する**(役員 人見 2026-11-12「止めないで。やって。」)
- **方向を試すだけの便は起こさない。**便は最初から製品として作る。測って終わる一回りを組まず、その先の段にそのまま載る形で出す。予算で質が届かないと見えたら、起こす前に金額と一緒に人見へ出す(役員 人見 2026-11-14「『方向性を試すもの』ならやるな、ってこと。最初からプロダクトを作れ」、TTS の c-base-r1 を $10 の測る一回りで起こした件)
- **未完の feature を分割して完了にしない。**閉じない理由(別待ち)を明示して未完のまま持つ。切り出しが要るなら先に人見の裁定を取る(役員 人見 2026-08-27、裁定 #79)
- **親は長く回さない。**状態はバトンの md だけに置く。最初の圧縮が来たとき、または 24 時間経ったときのどちらか早いほうで、新しいセッションへ渡す。圧縮された親は GOAL と裁定を落とす
- **手を離す turn は、timer を張るか締める。**bg の便を見るなら `scripts/timer.sh 1800 <label> <log>`(タイムアウトが数時間の便は 3000。起きすぎても進みは無い、役員 人見 2026-11-22)、人見の答えを待つなら `scripts/timer.sh 3000 wait-hitomi` を run_in_background で張る。50 分鳴って答えが無ければ close-session で締める。会話だけの turn も同じ。tech では Stop hook `hooks/turn-end-guard.sh` が、子孫に timer.sh が無く、その turn に close-session も無い turn end を 1 回弾く(`claude -p` は外す)。元の形は 30 分で起き、裁定が返らなければ自分を閉じた段のバトン(tech `_drafts/plan/59-stage-baton.md` の 9・14・33 行、2026-09-21)。起床に ScheduleWakeup は使わない(役員 人見 2026-09-17「timer.sh 1800 規定」)。サーバを落とすスクリプトを背景で流すときは、終わりだけを待たず「最後の進みの行から N 分」でも起きて中を見る(2026-10-14、B・W を 45 分落としたままにした)
- **idle compaction は切ってある**(母艦の `~/.claude/settings.json` の `"idleCompaction": false`)。1 時間 idle の後に再開しても、勝手には圧縮されない

## 契約の置き場 ── tech の `_contract/yyyy-mm-dd_NN/`

**人見から GOAL を受けた親は、tech に `_contract/yyyy-mm-dd_NN/` を開き、契約と便を全部そこに置く**(役員 人見 2026-11-13。11-13 より後に開く契約から)。

- `GOAL.md`:人見との契約(親ゴール・障害・デリバリーの定義)、便の配置、便ごとに 1 行の進捗。親の状態はここだけに置き、バトンの代わりにする。新しい親はまずこれを読む
- 便ごとのフォルダ `<便名>/`:`brief.md`(鷹野)、`result.md`(真壁)、`gate.md`(柏木の所見)
- NN は契約を開くときに取る。その日の `_sessions/` と `_contract/` の両方で重ならない番号にし、締めのサマリも同じ NN を使う。親が替わっても同じフォルダを引き継ぐ
- commit は製品のリポを真壁が、tech の `_contract/` を鷹野がする
- 製品のリポには `briefs/` を新しく作らない。製品のリポに置くのはコードと SPEC・README の更新だけ
- `_contract/` は意味検索の索引から外してある(harness の `isDocPath`)
- **brief・result・gate は契約の MCP の道具で渡す。**真壁・柏木は `claude-makabe --contract <_contract/yyyy-mm-dd_NN> --batch <便名>`(柏木は `claude-kashiwagi`)で起こす。brief は鷹野が `<便名>/brief.md` に先に置く(無ければランチャが断る)。モデルは path を持たず、`brief_get` で読み、真壁は `result_put`(途中は `result_append`)、柏木は `gate_put` で書く。契約モードでは Write・Edit・NotebookEdit が `-C` の worktree の外を断る(真壁も柏木も同じ縛り)。Bash の sandbox は入れない(PG・npm・systemd-run が壊れる、2026-11-13 の調べ)
- **GOAL.md の便の進捗は、put と append のたびに機械が 1 行書き換える。**行は `- <便名>:` で始まり、`brief 有り / result 有り MM-DD HH:MM / gate 有り MM-DD HH:MM` を持つ。親が同じ行に書いた配置などは残る。行が無い便は `## 便の進捗` の節の末尾に足される

## yumemism git flow ── 便は `staging` へ、本番は `canon` から

**本番に出すリポは `staging` と `canon` の 2 本で回す。**git flow の develop を `staging`、master を `canon` と呼び、release ブランチは置かない(web アプリで版を束ねないため)。`main` は置かない(役員 人見 2026-10-22 に musearch、2026-11-19 に Dleam を「margeしたのはstagingに、最終的にはcanonへ」で切り替え、同日この節を正典にした)。

- **feature**:`staging` から切り、`staging` へ merge する。便の branch(`impl/*`・`fix/*` ほか)はここに入り、その便の test だけで merge する
- **hotfix**:`canon` から切り、`canon` と `staging` の両方へ merge する
- **昇格**:`staging` をそのまま `canon` へ merge して push する。E2E(上の「CI は 4 段で回す」)はここで 1 回回り、本番(deploy・deb・サーバ)は通った `canon` から出す。合図は役員 人見、merge と本番への入れは鷹野[PDM]
- **Forgejo**:既定ブランチ(clone・PR の向き先)は `staging`。`staging`・`canon` は shukan だけが push でき、旧 `main` は保護で push 不可にする(残すと古い手順で誰かが打つ)。GitHub のミラーを持つリポ(musearch)は `branch_filter` を `canon,staging` にする
- **切り替えの手**:Forgejo で main を `canon` に改名し、同じ commit から `staging` を切る(本番のブランチが別にあるリポは、main → `staging`、本番のブランチ → `canon`)。CI の `on.push.branches`・dispatch の既定 ref・リポの README か CLAUDE.md の「ブランチ」の節を同じ日に直す
- **今の対象**:musearch・Dleam。doc のリポ(tech・keiei)と harness-core は deploy が無いので `main` 1 本のまま
- CD(merge で自動 deploy)は人見が後で詰める(2026-10-22)

## BRIEF ── 「現在地」「どこまで」「失敗例」の 3 節とタイムアウト

**BRIEF は段取りの専任がいない前提で書く。**真壁が BRIEF 1 本で作業域・完了条件・検収の手を読み取れること。長さは真壁の model で変える ── Sonnet には 1〜2 画面に刻み、api と画面を分ける(Sonnet は戻りが多かった、09-25)。Opus には刻まず、親の設計書と「どこまで」を渡して細かい設計を任せる(役員 人見 2026-10-12)。

| 節 | 何を書くか |
|---|---|
| 親ゴール + 障害 | 1 行 + 箇条書き(`company/keiei` の書き方の規約) |
| 便 | `便: <名>` の 1 行。柏木の依頼文の名(`gate2-<便>.md`)と記録が辿れるように |
| 現在地 | 動いているもの(sha)、未完のもの、正典の所在、既に決まった裁定 |
| どこまで | 完了の定義(外から見える状態で番号付き)、しないこと、触らない領域 |
| 失敗例 | 過去に踏んだ穴、同型の作業で出た誤り |
| タイムアウト | 経過時間で書く。大きい便で 2 時間、面だけなら 1 時間が上限(実測:便 V 86 分、面だけ約 25 分。役員 人見 2026-10-13)。撮る page は 4〜6 枚に絞り、全 page の見た目は鷹野が撮る |

- **完了条件と test の合否に数を使わない。**秒・ms・回数の上限だけでなく、比・率・百分率の「N 以上(以下)でなければ赤」も置かない。合否は真か偽かの性質(待ちの数え・順の記録・届いたか)だけで縛り、数は log と results の測りの節に「結果 n%」と出すだけにする。新しい test は、その便の中で直す前の commit で赤・直した後で緑を 1 回見る。flaky テストは線を動かすのでなく、数の線を外して性質で縛り直す。検収で数の assert を見つけたら直してから merge(役員 人見 2026-11-13、11-27「数字はboolじゃないから、『〇〇以上(あるいは以下)ではないと赤』があるのがおかしい。logとして結果n%、とでるだけで良いだろう」)
- **flaky テストを書かない。**sleep で待ってから見る test、負荷やサーバの速さで結果が変わる test のこと。待つのは「条件が成るまで」の形だけで、上限の時間は成らなかった時に落とすためだけに使う(境の例:1.2 秒 sleep してから「消した segment がある」を見るのは不可。「消せる位置まで WAL が進んだか」を 0.1 秒ごとに見て 30 秒で成らなければ落とすのは可)。柏木はゲート 2 で sleep の後の assert を P0 として差し戻す。今ある flaky テストは持ち主が直す。「既知の flaky テスト」と呼んで通すために便を起こさない。デリバリーの目的を曲げない(役員 人見 2026-11-27、WAL を分ける工事で flaky テストを通すのに 50 便を使った経緯)
- **試験は母艦で流し、雲は E2E だけ。**単体テストと結合テストは母艦で流す。母艦は他のセッションの VM・build とホストを分け合うので、重い試験は unit の上限(下の「並列は worktree、担保は 3 つ」)に載せ、本数を RAM で決める。11-28 の「試験を母艦で流さない」(Router の r11c の検収が母艦で 4 回落ちた)は、binbox の台の代金で 12 月に EC2 が $200 を越えたので戻した(役員 人見 2026-12-14)
- **速さの数は、的を置いたインスタンスでだけ取る。**母艦と binbox のインスタンス(EC2 c8a)は build とテストの正しさのための場所で、速さを測る場所ではない。便の BRIEF に「結果 n」として µs や cpu-s を書かせない。前後の比べも、的と並べる数も、的を置いたインスタンス(例:Lightsail の基準の CPU)で、測りの便を分けて取る(役員 人見 2026-12-07「毎回EC2でやって、LSでは〜〜とか言ってんの金の無駄では。EC2で測る意味は？」。c8a ではネイティブが wasm の塊より速く囲いの重さ 0.6% と出たが、Lightsail では順が逆で囲いは 8% だった)
- **build は、書き換えたコードの正しさを確かめるのに要る物だけ。**触った所の build だけを打つ(host だけ触ったなら guest も PG も焼かない)。スクリプトの重い当て直し(W1 など)は、当ての道を替えた便だけで流す。共有の鍵(flock)で build を待たせない(役員 人見 2026-12-07「コードの正しさ書き直す為に必要なビルドだけにしなさい。鍵待ちとか訳分からないことをすべきではない」)
- **Postgres・OS の仕組みを前提に書くときは、手元か lab で 1 回確かめてから書く。**確かめていなければ「違えば止めて返す」と書く(dleam-guard、2026-10-13)
- **主語を書く ──「ゲート 2 は鷹野が起こす。真壁は柏木を起こさない」「真壁はサブエージェントを起こさない」。**BRIEF は真壁への指示書で、主語の無い「通す」は真壁の手と読まれる(yumemi-016-c2、2026-11-12)。Sonnet の真壁が Agent の子に振って turn を終え、子ごと消えた(2026-10-17)

## 真壁の model は便で選ぶ

**既定は Sonnet 5.5(`claude-makabe` を上書きなしで)。前面(フロント)の便も Sonnet。**クォータの規則で替えるほか、便の性格で選ぶ。**K3(`kimi-makabe`)は当面使わない**(役員 人見 2026-10-17)。

- **Opus 5.5** ── 設計を真壁に任せる便(`MAKABE_CLAUDE_MODEL=claude-opus-5-5 claude-makabe …`。models.env の既定は触らない。役員 人見 2026-10-12)
- **タイムアウトで止まった便の引き継ぎ** ── 書きかけを `git-as 真壁` で commit に残し、Opus の真壁に「読んで、合っていれば使い、違えば直す」の引き継ぎ BRIEF で渡す(10-13)
- **ゲート 2 の P0 を直すラウンド** ── `claude-makabe --p0`(opus high、値は models.env の `MAKABE_CLAUDE_P0_MODEL` / `_EFFORT`。役員 人見 2026-10-11)

- **Hydrogen・Sonnet・Opus の使い分け**(役員 人見 2026-12-08)── Hydrogen(agy の Gemini 4)は中身が決まった便(置き換え、日本語で書き切った実装をコードにする)。速く、壁時計が縮む。Sonnet は簡単な実装に絞る(安いが、結局 Opus より遅くなる)。Opus は判断が要る便、難しく自走が要る便、Hydrogen では不安な便。Hydrogen の API は契約 tech `_contract/2026-12-08_02` の M1 で作る

## 柏木の model は真壁の対ベンダー

**柏木は、真壁と違う会社の model で起こすのを既定にする。**真壁が Opus・Sonnet なら柏木は Neon(agy の Gemini 4)、真壁が Hydrogen なら柏木は Opus。Claude のクォータが多いので、Opus どうしの組み合わせも運用では許す(役員 人見 2026-12-08「極力、柏木は真壁の対ベンダーで起こす。Opus実装ならneon、Hydrogen実装ならOpus」)。Neon の API は契約 tech `_contract/2026-12-08_02` の M1 で作り、それまでは Opus。

## フロントだけの便はゲートを掛けない

**画面(フロント)だけを替える便には、柏木のゲート 2 を掛けない。**鷹野の検収と、その便の test だけで統合ブランチへ入れる(役員 人見 2026-12-08「フロントのみの実装はゲート不要」)。API・認可・データの形・計量・設定に 1 か所でも触れる便は、フロントだけと数えない。

## 1 便の流れ ── ゲートは 1 回、検収は鷹野

1. **鷹野が BRIEF を書く**(ファイル)。worktree は基点(本番に出すリポは `staging`、ほかは main)から鷹野が切る ── claude-makabe は main / master / staging / canon の上では起動しない。tech(origin が company/tech)も作業ルートにしない
2. **真壁を bg で起こす** ── `claude-makabe -C <worktree> -f <BRIEF>`。**真壁の便どうしは並べて起こす**(壁時計が一番貴重、役員 人見 2026-10-17)。走っている間の訂正は `makabe-send`(下の「走っている真壁に訂正を送る」)。起こす**直前**に `ls -td ~/.codex-agents/runs/makabe-* | head` と、同じ件の生きているセッションの最新を見る。同じ範囲が起きていれば起こさず、渡した側に一問返す。起こしたセッションへの依頼文には「終わりは次の手を 1 行で」と書く(2026-10-22、同じ範囲の真壁が 8 本並んだ)
3. **終端を受ける** ── footer の `makabe_commit_sha:` で commit まで届いたかを見る。`(無し)` なら同じ BRIEF で起こし直す
4. **柏木のゲート 2** ── 依頼文 `gate2-<便>.md` を scratchpad に書き(run_dir の下に置かない)、`KASHIWAGI_ROUTE=opus claude-kashiwagi --no-loop -C <worktree> --gate 2 -f <scratchpad>/gate2-<便>.md`。依頼文の file を渡さないと「タスク本文が空白のみ」で起きない(10-12)。所見は柏木の footer の `^run_dir:` の行から run_dir を取り、`<run_dir>/last-message.md` を読む。所要は 7〜10 分。起こす前に、真壁が柏木を起こしていないか(`ls -t ~/.codex-agents/runs | grep kashiwagi` と results の「ゲート」)を見る。依頼文に「test は真壁の results の件数を使う。回すなら新しく足した test file だけ、全体は回さない」を入れる(2026-10-31、27 分かかった)
5. **P0 があれば真壁を新しい session で 1 回** ── `claude-makabe --p0 -C <worktree> -f <BRIEF-r2>`(所見のパスを BRIEF-r2 に書く)。**柏木は呼び直さない**(ゲートは便に 1 回、役員 人見 2026-09-18 / 09-20)。直ったかは鷹野の検収で閉じる。ゲートの所見を直す便は、名を変えても同じ便。P0 でも P1 でも柏木をもう一度呼ばない(役員 人見 2026-11-10)
6. **鷹野が検収する** ── 報告文でなく `git diff` と実ファイル、その便が触った所と足した所の test、Playwright。全段は流さない(結合テストは契約の最後、E2E はリリース前が持つ、上の「CI は 4 段で回す」)。P1 は記録して後のリファクタリングへ、P2 は柏木が直している。検収の手は Playwright のスクリプト(庵野に振る)で、人見の手を前提に計画を書かない(役員 人見 2026-09-25)。秒の閾値の assert は上の「BRIEF」の行のとおり直してから。単体テストと結合テストは母艦で流す(上の「BRIEF」の行、役員 人見 2026-12-14)
7. **merge / push** ── 鷹野。worktree の片付けは「並列は worktree」の節の `wt-sweep`

**ゲートの「便に 1 回」はランチャが縛らない。**ランチャの `gates.tsv` の判定は `NIEKAWA_INBOX`(贄川の子として起こされたとき)が無いと働かず、直書きでは鷹野の規律だけが担保になる。**ゲート 1(plan の監査)は既定で置かない。**設計の要る便だけ、BRIEF の前に柏木へ設計を見せる(musearch 2d-1 の例)。

**品質ゲートの鎖(裁定 #60)のうち「ゲートはレビュアー所有」「P0 が残る限り承認しない」「鷹野は承認済み成果だけ受ける」は残る。**フロントだけの便にゲートは要らない ── api・検査・DDL に触れたら掛ける。

## cloud の直書き便 ── 鷹野が 1 セッションの中で真壁・柏木を Agent で起こす

**cloud セッション(`CLAUDE_CODE_REMOTE=true`)では、直書きの形を Claude のサブエージェント 2 人で再現する。**母艦の規則(Claude に真壁・柏木の Agent tool 版を置かない)は崩さず、cloud だけを例外にする(役員 人見 2026-09-30)。起動と PR は [cloud-session.md](cloud-session.md)。

- **起動:** 鷹野が `subagent_type: makabe`(Sonnet 5.5)に BRIEF と worktree のパスを渡す。worktree は鷹野が `git -C ~/yumemism_repo/musearch worktree add` で切る
- **終端:** ランチャが無いので、真壁は最終応答の末尾に footer(`persona:` / `verdict:` / `変更ファイル数:` / `makabe_commit_sha:`)を自分で書き、鷹野が `git -C <worktree> log` で独立に検証する
- **ゲートは便に 1 回:** 柏木(Opus 5.5 xhigh、読み取り専用、役員 人見 2026-11-12)をプロンプト 1 行目 `便: <id>` で呼ぶ。P2 も所見として返り、直すのは鷹野が起こす新しい真壁。P0 のときも柏木は呼び直さず、新しい真壁を所見のパス付きで 1 回
- **使用量上限:** サブエージェントも同じアカウントの weekly を食う。`rates` は cloud で動かない見込みなので、起こす前に鷹野が `/usage` を見る(cloud で使えるかは未測)
- **母艦に残る:** codex の経路、源内、DDL・deploy・DNS・印刷・Discord・メールなど母艦の secrets が要る作業

## 起動コマンド

仕様は契約の便の brief で渡す。真壁も柏木も `--contract <契約のフォルダ> --batch <便名>` が要り、無い起動はランチャが断る(`--dry-run` も)。

```bash
claude-makabe -C <worktree> --contract <契約のフォルダ> --batch <便名>                                   # 真壁(Sonnet、既定)
MAKABE_CLAUDE_MODEL=claude-opus-5-5 claude-makabe -C <worktree> --contract <契約のフォルダ> --batch <便名> # 真壁(Opus に上書き)
claude-makabe --p0 -C <worktree> --contract <契約のフォルダ> --batch <便名>                              # ゲート 2 の P0 を直すラウンド(opus)
KASHIWAGI_ROUTE=opus claude-kashiwagi --no-loop -C <worktree> --gate 2 --contract <契約のフォルダ> --batch <便名>   # 柏木のゲート 2
makabe-send <run_dir> "<本文>"                                            # 走っている真壁に訂正を送る
genai draft.md out.md                                                    # 源内。--k3 のフォールバックは使わない
harness-route                                                            # 今日の配役表(read-only、起動しない)
```

作業ルートの既定はカレントの git toplevel。`-C <dir>` で明示できる。MCP server は既定で無効(`--mcp` で有効)。**model は persona 別の既定で決まる** ── `--model` を手で足さない(claude-makabe の `--model` は記録だけで model は変わらない)。

**起動は Bash の `run_in_background` で。**シェルの `&` は不定に死ぬ。終わりは通知で受け、途中の進みは worktree の commit と `<run_dir>/stream.jsonl` で見る。待ちを `while pgrep -f` で書かない(自己一致する)。

**`--log` は付けず、ランチャの出力をファイルへ redirect しない。**契約モード(`--contract`)ではランチャがログと標準出力・標準エラーを `<contract>/<便>/logs/`(`<役>-<run_id>.log`・`.launcher.out`、tech で ignore)へ書き、それ以外は既定(`~/.codex-agents/state/logs/` と run_dir)が持つ。`~/yumemism_repo/<便>-makabe.log`・`<便>-launcher.out` の形で直下に 804 本溜まり、2026-11-19 に `_archive/repo-root-logs-20261119.tar.zst` へ寄せた

## クォータの規則 ── `rates` の消費ペースで振り先を替える

**潤沢度は Claude > Codex > Kimi > Agy。**照会は `rates claude` / `rates codex` / `rates kimi` / `rates agy`(JSON)。見るのは `verdict.weekly` ── レートリミットの経過率(壁掛け時計、`elapsed`)に対して残量(`remaining`)が線形消費の期待より 10pt 以上少なければ「減りすぎ」、10pt 以上多ければ「残り気味」、差が `pace`(役員 人見 2026-09-21、残量 % の絶対閾値から置換)。**null は「無印(±10pt 以内)」か「不明(残量かリセット時刻が取れない)」で、どちらも切替しない** ── 0 でも 100 でもない。

| 条件(`verdict.weekly`) | 切替 |
|---|---|
| agy が減りすぎ | 源内を止める。日本語の調整は待たせる(K3 のフォールバックは使わない、役員 人見 2026-10-17) |
| claude が減りすぎ | Claude は鷹野のセッションと柏木だけに絞る。庵野を使わず真壁へ ── 真壁は codex 経路(`MAKABE_ROUTE=codex`、luna max)で起こす |
| codex が減りすぎ | 真壁の経路は替えない(既定の claude のまま、`MAKABE_ROUTE=codex` を渡さない) |

**Claude Max は 2 枚 ── A = pax(20x、`~/.claude`)、B = hitomi@(5x、`~/.claude-b`)。B の残り × 0.6 で A に換算する**(20x の weekly は 5x の約 1.7 倍、人見 2026-10-25)。`harness-route` は A しか見ないので、B は `CLAUDE_CONFIG_DIR=$HOME/.claude-b rates claude` で見る。**真壁・柏木は既定で `CLAUDE_ACCT_SWITCH_AT=100` を付けて B に寄せ、codex の経路へ逃がすのは A も B も減りすぎのときだけ**(役員 人見 2026-11-12「B の max に投げれるものは以後そっちに」、10-25「かえるな」)。GUI のマネージャーのセッション(鷹野・大橋・麻布)は B に寄せる機能が無い。

**サブエージェント(庵野・水無瀬・浅田・芦屋・赤坂・梅田・吹田)は `claude-sub <agent>` で B に寄せて起こす。Agent tool で起こすのは cloud のセッションだけ**(役員 人見 2026-12-13 全社通達「サブエージェントはBの枠に寄せて使って」)。Agent tool の子は親と同じ A で走るため。`claude-sub <agent> [-C <dir>] [-f <file>]... [--effort <level>] [--resume <id>] [task...]` を Bash の `run_in_background` で起こし、終わりは通知で受ける。定義は -C の dir の `.claude/agents/<agent>.md` を読み、model はその frontmatter のまま。`CLAUDE_ACCT_SWITCH_AT` の既定は 100 で、B の 5 時間か週が止める線以下なら A で起き、B の枠切れで終わった run は A で 1 回だけ起こし直す(11-27 の裁定)。記録は `~/.codex-agents/runs/sub-<agent>-…/`(account.json・last.json)。境の例:B の週が 30%・A の週が 80% → B で起こす

**B は 5 時間の使用量上限でも尽きる。尽きても便を止めず A に寄せる**(役員 人見 2026-11-27「Bは5時間制限あるから気をつけてね。そのときは止めずにAに寄せること」)。起こす時はランチャの pick が B の 5 時間か週の使用量上限が止める線(`CLAUDE_ACCT_STOP_AT`、既定 3)以下なら A を選ぶ(理由 `b-exhausted-stay-a`。A も止める線以下の時だけ exit 75)。走っている B の便が使用量上限切れ(`hit your … limit`)で終わったら、書きかけを `git-as 真壁` で commit し、同じ便を `CLAUDE_ACCT_DISABLE=1`(A だけ)で引き継ぎの brief で起こし直す。柏木のゲートも同じ。境の例:B の 5h が 2%・A の週が 40% → A で起こす

**Claude の weekly か Fable のどちらかが 3% 以下になったら、新しい便を起こさない。**走っている便の終端で記録して閉じる(役員 人見 2026-09-22)。

**閾値の判定はランチャに入れない。**起こされた後のランチャに選択肢は無く、ランチャが別のランチャを起こす形は自己参照の事故に近づく。代わりに 2 つ ── 鷹野が起動前に `harness-route` を 1 回打って配役表を見る(read-only、起動しない)、各ランチャは起動時に自サービスの `rates` を 1 回だけ叩いて `<run_dir>/rates.json` に残す(失敗は警告だけで続行)。

## 権限 ── 常に開ける、縛りは文で

**権限は常に開ける。書かせたくないラウンドは指示文に「書くな」と書く**(人見 2026-09-13)。Codex の人格は全部 `--dangerously-bypass-approvals-and-sandbox`、claude-makabe は `--dangerously-skip-permissions` で、worktree の外への書き込みは PreToolUse hook(`worktree-guard-claude-makabe.sh`)が止める。

| 人格 | 書く範囲(契約) | commit | push |
|---|---|---|---|
| 水無瀬 | Markdown(docs / plan / spec) | 可(水無瀬名義) | 不可 |
| 柏木 | worktree の中(P2 の赤入れ、Doc) | 可(柏木名義) | 不可 |
| 真壁 | 指示された worktree | 可(真壁名義、作業 branch) | 不可 |
| 庵野 | リポ全域 | 可(庵野名義、作業 branch) | 不可 |
| 源内 | **書かない**(整えた本文を返すだけ) | ── | ── |

**`main` / `master` / `staging` / `canon` への直接 commit と push は全員不可**(守る branch の一覧は `scripts/lib/protected-refs.sh` の 1 か所)。外へ出る境界は鷹野の merge と push で越える。事後ガードは真壁・水無瀬に既定 on(現 branch への commit は逸脱にしない ── 守る branch の HEAD 移動・他 ref の移動・remote-tracking ref の移動・水無瀬の非 Markdown 書き込みだけを逸脱とする)、柏木は既定 off(自分で worktree を動かすため)。

**同じリポの他 worktree が動かしている作業 branch は「他 ref の移動」に数えない。**`git worktree list` で他 worktree の branch を除外してから判定する(BRIEF-inbox-limits、2026-09-21 ── 並列真壁が別 worktree で自分の branch に commit すると、もう一方の真壁の事後ガードが「権限逸脱: ref 変化」と誤記録した事故の再発防止)。守る branch・remote-tracking の移動は worktree 経由でも引き続き逸脱。

閉じた便の plan・findings・task を材料にレビュー・再審を回すときは、材料の中の「`<path>` に書け」の実パスの指示を剥がし、実の run_dir を read-only にする(役員 人見 2026-09-22、再審の Opus が本物の gate2.md を上書きした)。

**claude-makabe・kimi-makabe の守る branch(`main` / `master` / `staging` / `canon`)の移動は reflog の名義で見分ける。**worktree は refs を共有し、別セッション(鷹野・人見)の守る branch への commit・merge・pull でも値が動くため、run の間に積まれた reflog に真壁名義(launcher の `GIT_COMMITTER_EMAIL`)の更新があるときだけ逸脱にし、別名義だけなら警告で通す。reflog で見分けられなければ従来どおり逸脱。claude-makabe は守る branch の上では起動しない(役員 人見 2026-10-03 の裁定 案 A+C、判定は `scripts/lib/git-run-diff.sh`)。**ゲートの間は main を動かさない** ── 柏木の終端が権限逸脱で落ちる(10-14)。

## 走っている真壁に訂正を送る

**bg で起こした claude-makabe には、走っている間に訂正を送れる。**`makabe-send <run_dir> "<本文>"`(`scripts/makabe-send.sh`、`~/bin` に symlink)が `<run_dir>/inbox.fifo` へ書き、駆動役 `scripts/lib/makabe-stream.py` が claude の標準入力(stream-json)へ中継する ── 止めて起こし直さない。走っていない run(result 済み)には書かずエラーで返り、送った本文は `<run_dir>/sent/` に時刻付きで残る。**宛先の run_dir は便名を見てフルパスで渡す** ── 「最新」で決め打ちすると並べた便の別の真壁に届く。本文は長ければファイル経由。`last.json`・`parse.env`・`last-message.md`・footer は従来どおり、全行は `<run_dir>/stream.jsonl`。run が `CODEX_AGENT_STATE_DIR` を替えて起こされているときは送る側にも同じ env を渡す。

## 無線 ── 母艦のセッション同士へ、起こさずに知らせる

**母艦のセッション同士の知らせは `radio` で流す。読む hook が、次の発言かツールの区切りで未読の行だけを差す(1 回 8 行・1,500 字まで)ので、誰も起こさない**(役員 人見 2026-11-22、設計は tech `_drafts/harness-radio/design.v0.md`)。チャンネルはハーネスに 1 本、リポはリポごとに 1 本。置き場は `~/.local/state/harness-radio/`。

- **裁定の変更は、人見から聞いた役が `radio post --from <役> --kind 裁定 --ref <正典か _sessions の path> "<要旨>"` を 1 回打つ。**動いている鷹野へ 1 通ずつ SendMessage しない。正典への書き込みは今のまま要る
- **サーバ(Dleam・Forgejo・母艦など)を入れ替えるときは札を立てる。**`radio board set <サーバ> --from <役> --until <時刻> --match <字面> "<要旨>"`、終わりに `radio board clear <サーバ> --from <役> "<結果>"`。札の立ったサーバで 503 を見ても直しに走らない
- **base のブランチが進んだことは誰も流さない。**読む hook が ref を比べて出し、自分の worktree と同じ file に当たれば「重なり」と添える
- 真壁・柏木(`RADIO_ROLE=makabe|kashiwagi`)は裁定と工事だけを受ける。cloud のセッションと母艦の外には届かない。急ぎや寝ているセッションを止めたいときは今どおり SendMessage
- **親のセッションが起こした子のセッションは、親へ SendMessage で報告しない。報告・済・待ちは `radio post` で流す**(役員 人見 2026-11-27「子からのメッセージ、送るな、無線でやれ」)。親は締めた後も無線で読める
- 秘密を書かない。人見の本業を載せない。流れは母艦の全セッションの文脈に入る

## 真壁の終端は commit sha

**`.out` の footer の `makabe_commit_sha:` 行で「commit まで届いたか」を判定する。**`codex-agent.sh` / `claude-makabe.sh` が起動時と終了時の HEAD を比較して機械的に出し、モデルの報告文はパースしない。`(無し)` は起こし直し(指示は差し替えない)、届いていれば検収へ(役員 人見 2026-09-21、H1 ── 真壁は完了条件ごとに checkpoint commit を打ち、全部満たしたら 1 本へ squash する。詳細は [../codex/makabe.md](../codex/makabe.md))。claude 経路は `--resume` が無く、続きは新しい BRIEF(前 run の sha を明記)で起こし直す([../claude/makabe.md](../claude/makabe.md))。

## 並列は worktree、担保は 3 つ

**並列してよい**(役員 人見 2026-09-18、09-13 の「2 本禁止」は解除)。ファイルの隔離は worktree ── **同じ worktree に真壁を 2 本入れない。**

1. **同 persona の起動は 2 秒ずらす。**同秒起動で run_dir が衝突し `prompt.md` が上書きされる(09-13 の実測)
2. **検収の build は 1 つずつ、`systemd-run --user -p MemoryMax=…` で。**真壁が走る間に並べると OOM で desktop の scope ごと落ちる(10-14)。長い CI の置き場を tmpfs(scratchpad の /tmp)にしない
3. **codex 経路を並べる前に 1 本だけ先に走らせる。**codex の access token は 10 日有効で、競合(openai/codex#10332)が起きる時間帯は「並列中に期限が切れて 2 本が同時に refresh する」時だけ
4. **真壁・柏木は unit に載り、上限が掛かる**(`claude-makabe` 真壁 1 本 MemoryMax=8G、`claude-kashiwagi` 柏木 1 本 6G、いずれも MemorySwapMax=2G。`MAKABE_UNIT_MEMORY_MAX` 等で上書き、退避口 `NIEKAWA_NO_UNIT=1`)。母艦 30GB から desktop・鷹野の Claude・PG・OS の約 8GB を引いた約 22GB に、真壁 2 本と柏木 1 本の上限の和 22GB が収まる値。超えたら unit の中だけが落ち desktop は落ちない(2026-11-22 03:52 に重いテスト 7 本の並列で母艦が OOM になった再発防止)。**真壁の BRIEF で、重いテスト(1 本 2GB 超など)の並列は本数をメモリで決める**(上限 ÷ 1 本の RSS)

ランチャに分岐は入れない。担保は契約(本節)に焼く。

- **同じインタフェース(型・共通の検査)を触る便は、その型と検査を先に 1 便で決めてから並べる。**BRIEF の段で、同じ file の同じ関数・型を触るかを grep で見る(画像の Screen 2b・3・4、2026-10-25)
- **真壁とゲートが走る間は、同じリポの統合ブランチ(musearch は `staging`)も fetch・merge・push しない。**並べた 2 便は、先に上がった便の merge も後の便のゲートの終端まで待つ(2026-10-14・10-18)。**2 つの契約が同じ統合ブランチを使う時は、merge の前に相手の親の鷹野へ「今ゲートを掛けている便は無いか」を聞き、「無い」を受けてから入れる**(2026-11-21、Dleam の 21 と 22。片方の merge が相手のゲートの最中に staging を動かし、柏木が逸脱のフラグを出した)
- **孤児の真壁・柏木は run_dir・pid・自分が `--unit` で付けた名で名指しして止める。**広い `pgrep -f` や scope の中身では拾わない(別の便のゲートと Claude アプリを巻き添えにした、2026-09-21・10-22)。落ちた run の続きを起こす前に、その run の `claude -p` が残っていないかを見る

**便の worktree の片付けは、鷹野が便を merge した後に `scripts/wt-sweep.sh --only <worktree> --apply` を手で呼ぶ。**溜まりは引数なしの dry-run(何も消さない)で見て、一覧を検収してから `--apply` する。消すのは「HEAD が main(または origin/main)に merge 済み」「`git status --porcelain` が空(submodule 込み)」「cwd・引数にその worktree を持つプロセスが無い」「`.git/worktrees/<name>/HEAD` が 12 時間より古い」を全部満たす worktree だけで、reflog と index の mtime は判定に使わない(全 worktree が同時刻に書き換わる / `git status` が書く)。リポ本体・locked・`*/.claude/worktrees/*`(Claude のアプリが持つ worktree)・`~/.codex` などは対象外。ランチャの終端には入れない ── ランチャの cwd が worktree の中にあり、自分を使用中と判定して必ず残すか、判定を緩めて走る真壁・柏木の worktree を巻き込むかになるため。

## 判定は P0 / P1 / P2 の 3 値

| 区分 | 何 | 誰がどうする |
|---|---|---|
| **P0** | 不可逆な欠陥 ── データの形(表・一意・FK・key)、入口の配線と検査の順序、所有と認可の脆弱性、同時実行で不正な状態が残る競合、外から見える契約(URL・応答・cookie)、後の便に ALTER を強いる構造 | **差し戻し。**柏木が指摘し、鷹野が真壁を `--p0` で新しい session に 1 回起こす |
| **P1** | 技術的負債 ── 後のリファクタリングで返せる前借り | 直さない。柏木の所見に記録し、**鷹野が便の記録(results.md か `_sessions`)に必ず残す**(後のリファクタリングで使う) |
| **P2** | 不整合・追従漏れ ── 表現・命名・import・注記・件数・文面の揺れ・Doc の未更新 | **柏木が自分で直して commit する**。指摘として書き残さない |

**根本的に崩れていて修正がレビュアーの範囲を越えるものは、柏木が直さずに指摘して戻す。**柏木の差し戻しは critical(P0)だけ(役員 人見 2026-09-18)。

**P1 を r2・r3 で返さず、P1 の受け皿の便を足さない。**P1・P2 は設計の正典に残して先へ進む。例外は publish の後に変えられない外への契約(署名の字・本文の形)で、「後で破壊的に変える」が本当に起きるかを 1 行で言えるときだけ。ゲートの掛け直しは P0 を直したときだけ(役員 人見 2026-11-13、yumemi 0.16.0 で 20 便中 12 便が r2 になった)。

技術的負債は借金でありキャッシュで、必ずしも悪くない(人見 2026-09-12)。**判定の物差しは BRIEF の「どこまで」で、完璧ではない。****レビューは報告文でなく `git diff` と実ファイルから始める** ── exit 0 と完了報告は根拠にしない。空レビュー(exec 0 本のまま判定を書く)は exec ブロック数で検出する。

## 出力の上限は上位モデルにだけ効く、evidence は repo に置いてよい

**真壁の exec 出力が 10KB を超えるのは構わない。**真壁の transcript は鷹野にも柏木にも流れない。ダメなのは柏木と鷹野がそれを読むこと ── 読むのは真壁の報告、`results.md`、diff だけ。真壁の「10KB 以内」は真壁自身の文脈を守る目安で、超えた件数を違反として数えない(役員 人見 2026-09-16)。

**検証の evidence(test の全出力、tail など)は repo の `docs/evidence/` に置いてよい。**誰も全文を読まず、必要な行を `rg` / `sed -n` で参照する運用なら量は問題にならない。要約 + パスへの圧縮は要らない。

## exec の作法 ── 出力を文脈に溜めない

exec / Bash の出力はそのまま文脈に載り、以後の全 turn で再送される。

- **`cat` でファイル全文を取らない。**`rg -n` / `sed -n 'a,bp'` / `head` / `tail` / `jq` で必要範囲だけ
- **1 回の tool 出力は 10KB 以内**(真壁を除く)。test・build・型検査は `> <run_dir>/evidence/<name>.txt 2>&1` へ流し、`tail -n 30` と `rg -n 'FAIL|error'` で読む
- `git diff` は `--stat` を先に、本文はファイル単位で `git diff -- <path>`
- 検証の結果は数字と該当行だけを記録に写す。transcript は記憶媒体でない
- 真壁の worktree 外への誤書き込み(10d・10c で計 4 回)は検収で `git -C <基点> status --short` を見る

## 終端 ── 真壁の footer と柏木の所見、承認は鷹野の検収

**真壁の終端は footer(`変更ファイル数:` / `makabe_commit_sha:`)、柏木の終端は所見(`<run_dir>/last-message.md`)。**どちらも承認ではない ── 柏木の「P0 無し」も終端ではなく、承認は鷹野の独立検証(diff、test、実測の再現)で決まる。**便の記録には P1 を必ず載せる。**

**裁定の要る問いに当たったら、真壁は止まって終端に書く。**鷹野は自分で裁けるもの(How ── 既裁定の適用、実装の選択、優先順位)はその場で裁き、BRIEF に書き足して新しい session で起こす。人見の裁定が要るもの(要件の矛盾、新しい要件、不可逆 ── データの形・外向きの契約・課金)は問いをチャットに出す。**30 分で返答が無ければ「未裁定、便途中」で close session** ── summary に問いと再開の手を書く。理由:Claude の prompt cache は 60 分。30 分で見切れば close の turn まで cache 内に収まる(役員 人見 2026-09-20)。裁定は BRIEF に commit する。

## DDL は鷹野専管 ── 便の results.md に「DDL」の項を必ず置き、当てるのは承認後に鷹野

**DDL(migration と schema の差分)は不可逆なので、staging / production に当てるのは鷹野だけ。**真壁は書くだけで当てない(local の test DB は除く)。便の `results.md` に `## DDL` の項を必ず置く ── 便が書いた migration の path、変える表・列・制約・索引の要旨、schema の全体像(musearch は `db/schema.sql`)への追随の有無。DDL の無い便も `## DDL` に「無し」の 1 行を書く。鷹野は検収で `git diff --stat <基点> -- <DDL の置き場>`(musearch は `db/`)と照らし、差分があるのに項が無い・項と差分が食い違うなら差し戻す(P0 ── データの形は不可逆)。承認後、鷹野がその項を起点に migration をレビューして当て、証跡を `docs/evidence/` に残す(役員 人見 2026-09-20)。

**Why:** schema と migration の二本立ては手の規律だけで揃っていた(musearch 2b-2 の差分は schema.sql に未追随)。項を必須にすると、抜けた便はその項が書けないので抜けが見える。置き場は musearch `db/migrations/README.md`。

## commit ── author も committer も役、trailer 4 本

**commit の author と committer は役名(日本語)+ `<persona>@ai.yumemism.dev`。**`paxyuraranica` は人見本人の手の commit だけ。`git-as <役>` を使う(`--author` だけでは committer が残る)。リポの `git config user.*` は触らない。役は `minase` / `kashiwagi` / `makabe` / `anno`(源内は commit しない)。

```
feat: 何をしたか(1 行目)

Role: 真壁[IM]
Model: claude-sonnet-5-5
Session: <session id>
Brief: <BRIEF のパス>
```

`Co-Authored-By: Claude …` は書かない(人見 2026-09-13)。model は `Model:` の 1 本。

- **外の OSS へ出す commit だけは `Prolegomena-yume <288781444+Prolegomena-yume@users.noreply.github.com>` 名義。**`git-as` には無いので、鷹野がコマンドを出し人見が自分の端末で打つ。ガードを黙って回避しない(役員 人見 2026-10-06)
- **共有の checkout では commit の前に `git branch --show-current` を見る。**add は自分の file をパス指定で(`-A` を打たない)。自分の小さな commit は別の worktree から

## 起動の5点セット

1. bypass で起動する(ランチャが付ける)
2. 仕様をファイルへ落とし `-f` で渡す。**`kimi -p` の argv は 128KB で落ちる**(09-18 実測、exit 126)ので、100KB を超える prompt はファイル経由にする
3. reasoning effort はランチャの既定(値は `scripts/models.env`)。`-c model_reasoning_effort=...` を手で足さない
4. exit code だけで成功とせず、footer・`git diff --stat`・実ファイルを検証する
5. 同じ persona を同じ秒に 2 本起動しない(run_dir は pid と乱数で一意化済みだが、ログの読み違いを避ける)

## 射程 ── harness は Claude だけが触る、真壁と柏木は契約の中だけ

**codex / kimi の人格が触るのは consumer のプロダクト作業だけ。harness-core(本 submodule)と `~/.codex` `~/.claude` `~/.kimi-code` の設定は Claude 側が直す**(役員 人見 2026-09-13)。理由は 2 つ ── ランチャを直す便で走行中のランチャ自身が書き換えられ bash の逐次読みが壊れた(自己参照)、harness-core は 10 consumer が共有し codex の「正常終了したが何もしていない」失敗モードを全 consumer に効く場所で受けない。ハーネスの便は独立セッション(チップ)で切って回してよい。

**BRIEF を書いて真壁を起こし柏木のゲートを掛けるのは、`/t-contract` で起こし人見が GOAL を承認した契約の便だけ。**庵野・水無瀬への BRIEF の要らない頼みは、契約の外でもしてよい(役員 人見 2026-11-19「t-contractじゃないならBRIFを書いて委譲するな」「庵野ならbrief使わないでしょ?それならいい。真壁を起こし、柏木を使うものはt-contractであるべき」)。どちらの場合も、鷹野が自分の手で直接やるのは不可逆の作業(push、merge、`~/.codex` `~/.claude` `~/.kimi-code` の設定、削除)と doc・INFRA で、細かい作業は庵野 / 水無瀬に振ってよい ── **振ったら必ず検収する**(diff と実ファイル、test の出力)(役員 人見 2026-09-18)。契約の外の依頼が手に余る(真壁・柏木が要る)と見えたら、真壁を起こさず、鷹野が自分で `/t-contract` を使って GOAL を書き、人見の裁定を仰ぐ(役員 人見 2026-11-19)。

## 旧形 ── 贄川の段取り、orch.sh の逐次バトン、柏木が段取りを持っていた期間

**贄川[ORC]が plan・真壁の起動・ラウンドのレビュー・差し戻しを持つ形(2026-09-18〜)は旧形で、使わない(役員 人見 2026-10-17)。**`kimi-niekawa` / `claude-niekawa` / `codex-niekawa`、`from-niekawa` / `to-niekawa` のメールボックス、kimi の Stop / PreToolUse hook はランチャとして残っているが起こさない。手順は git の履歴にある。[orchestration.md](orchestration.md) の `orch.sh` / `run_turn.sh`(1 段 = 1 プロセスの逐次バトン)と、2026-09-13〜09-18 の「柏木[CM]が真壁を起こしラウンドを回す」形も旧形。

## 認証

Codex auth は local と cloud を同時に active にすると refresh token が競合する([openai/codex#15502](https://github.com/openai/codex/issues/15502))。並列の `codex exec` も同じ競合を踏む([openai/codex#10332](https://github.com/openai/codex/issues/10332))── 担保は上の「並列は worktree、担保は 3 つ」。cloud session への持ち込みは [consumer_setup.md](consumer_setup.md) §8。
