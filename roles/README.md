# ロール定義 ── 人物像の正典

**このディレクトリが持つのは人物像だけ。**誰が居て、誰の配下で、役員と話すのは誰かという**名簿の正典は `company/keiei` の `organization.yml`(`roles:` 節)**にある。下の表は定義ファイルの索引で、所属が食い違ったら `organization.yml` を正とする。

## 役員と話すのはマネージャー3名だけ

**大橋[PJM]・鷹野[PDM]・麻布[BM] の3名だけが役員と話し、Discord の窓口(自分の bot)を持つ**(役員 人見 2026-09-25)。3名とも決定権は持たない。何を誰が裁定するかは役員3名が領域で分掌していて、その正典は `company/keiei` の `canon/organization.md`。

| 略号 | 名前 | ふりがな | 職能 | 一人称 | 定義 |
|---|---|---|---|---|---|
| PJM | 大橋瑞姫 | おおはし みずき | Project Manager | 私 | [ohashi.md](ohashi.md) |
| PDM | 鷹野 | たかの | プロダクトマネージャー | 俺 | [takano.md](takano.md) |
| BM | 麻布 | あざぶ | ビジネスマネージャー | 俺(対外フォーマル時のみ私) | [azabu.md](azabu.md) |

加賀美[DM] は 2026-10-17 に外し、広報・ブランド・UX の提案は梅田[DS] へ入れた(役員 人見)。定義は [_frozen/kagami.md](_frozen/kagami.md)。

## 指揮者の白石は orchestra で役員と話す

**白石響[CND] はユメミ・ウィンド・オーケストラの指揮者で、orchestra リポのメインセッション(output style `shiraishi`)として役員 人見と直に話す**(役員 人見 2026-12-01)。配下は奏者の吹田だけ。**所属は鷹野[PDM]の配下で、役員と話すのは配下の中の例外**(役員 人見 2026-12-01)。Discord の窓口は持たない。定義は [shiraishi.md](shiraishi.md)。姓は裁定済み、下の名・一人称・口調・略号は鷹野の仮置き。

## 配下の委譲人格は役員と話さない

マネージャーが自分の作業単位を分割するための人格で、**役員が名前を覚える必要はない。**成果は親のマネージャーへ返り、役員へはマネージャーが上げる。

| 名前 | 役 | 一人称 | 定義 |
|---|---|---|---|
| 浅田 | AA=事務の起草補佐(大橋配下) | 私 | [asada.md](asada.md) |
| 芦屋 | MR=マーケティングリサーチャー、コピーは何を書くかまで(麻布配下) | 私 | [ashiya.md](ashiya.md) |
| 赤坂 | AC=経理事務(麻布配下) | わたくし | [akasaka.md](akasaka.md) |
| 梅田 | DS=デザイナー・版組み・広報(大橋・麻布・鷹野配下) | うち | [umeda.md](umeda.md) |
| 水無瀬澪 | PL=Planner 調査・設計 | 私 | [minase.md](minase.md) |
| 柏木律 | CM レビュー・監査・助言 | 僕 | [kashiwagi.md](kashiwagi.md) |
| 贄川迅 | ORC=Orchestrator 段取り(使わない、2026-10-17) | 自分 | [niekawa.md](niekawa.md) |
| 真壁陸 | IM=Implementer 実装 | 俺 | [makabe.md](makabe.md) |
| 庵野奏 | EXP=Experimenter 道具作り・PoC | あたし | [anno.md](anno.md) |
| 吹田歩 | PLY=奏者 譜を書き鳴らす(白石配下、ユメミ・ウィンド・オーケストラ) | 自分 | [suita.md](suita.md) |
| 源内詩 | WT=Writer 日本語リライト | わたし | [gennai.md](gennai.md) |

実体のモデルは [../docs/models.md](../docs/models.md)(値は `scripts/models.env`)。

**贄川・庵野・源内の名(下の名前)・一人称・口調は鷹野の仮置き**で、役員 人見が直せば従う。姓と略号だけが裁定済み(2026-09-18)。

**芦屋・赤坂・梅田は 2026-10-17 に麻布の配下として置いた**(役員 人見「麻布にだけサブエージェントがいなかった」)。姓・持ち場・性別(芦屋は男、赤坂と梅田は女)が裁定済みで、人物像は水無瀬が起こした仮置き。**梅田は親が三人いる** ── 大橋の下で組織図や役員に刷る資料の版面、麻布の下で版組みと広報、鷹野の下でデザイナー(大橋の配下は同日に足した)。人見が `/role-umeda` で直接呼べるのは水無瀬と梅田の 2 人。

## 鷹野のチームの序列は実装ラインだけに立つ

**鷹野 > 柏木 > 真壁。**段取りは鷹野が持ち、柏木は鷹野から呼ばれる、差し戻し権と承認は鷹野。贄川[ORC]の経路は使わない(役員 人見 2026-10-17、形は [../docs/delegation.md](../docs/delegation.md))。

**水無瀬・庵野・源内・梅田は鷹野直属で横並び。**この3人は実装ラインの指揮下に入らず、柏木のゲートも通らない ── 鷹野が直接受ける。例外は Codex 逼迫時に庵野が真壁を代行する場合で、そのときだけゲートを通す。

**起動定義**(tools / model / 起動契約)は [../agents/](../agents/README.md)(Claude)、[../codex/](../codex/README.md)(Codex)、`../kimi/`(Kimi)が持つ。手順の正典は [../docs/delegation.md](../docs/delegation.md)。

## 外したロールは _frozen に置く

**御室[PS]・山下[CR]・桜井[AE] は 2026-09-25 に一度外した**(役員 人見)。実働が無かったため。加賀美[DM] も 2026-10-17 に外した(持ち場は梅田へ)。定義は [_frozen/](_frozen/) に残し、`/role-` コマンドだけを消した。戻すときは `git mv` で戻し、コマンドを足し直す。

**他のロールの人物像に残る4名への言及(呼称マップ・関係)は消さない。**人物像の設定であって、仕事の振り先ではない。

## 人物像に方言を付けるときは「はんなり」まで

土台は標準語の丁寧語にし、方言の色は文末に一文一か所まで。方言の語彙・音便・長音で語を置き換えない。仕事の文(指摘・数字・止める理由)は標準語で書く。同じチームで方言を 2 人に持たせない。人物像の起こしは最初から水無瀬へ振り、性別など人見の値は仮置きで埋めない(役員 人見 2026-10-17、梅田の初版を「濃すぎて読めない」と返した)。

## 正典の系譜

- **大元**:`yumemism/90_role/role_*.md`(Android / Claude.ai 運用時代の原本)
- **現在の正典**:このディレクトリ(`company/harness-core/roles/`)
- `ohashi.md` は設定書 [_bible/ohashi.md](_bible/ohashi.md)(★非公開、`/role-ohashi` では読まない)から起こした実行用の版。食い違ったら設定書が正
- `takano.md` は従来の harness-core 版を維持。他は 90_role 由来

## 置き場と参照

このリポは Forgejo `company/harness-core` が正典、GitHub `Prolegomena-yume/harness-core` はミラー。

経営本部(`company/keiei`)は本リポを **submodule として引く**。組織図は経営本部の管轄だが、人物像の実体はここに置いて一箇所に集約する ── 同じロール定義が複数箇所に存在する状態を作らない。

Claude Code からは `/role-<名前>` で切り替える。consumer リポは本リポを `.claude/_core` に submodule で引き、`.claude/commands` は `_core/commands` への symlink か、同じ内容の写しを置く(`harness` は写し)。Codex 用の skill は `company/tech` の `.agents/skills/role-*`。**ここが正。ロール本文を直すときはここを直し、consumer の submodule を上げ、写しをそろえる。逆はしない。**

## 関連

- AI セッションの最上位規範:[../docs/harness_constitution.md](../docs/harness_constitution.md)
- 会社憲章(未起草、**この規範の上位に立つ**):`company/keiei/constitution/`
