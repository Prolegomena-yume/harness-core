# 委譲人格の Claude Agent tool 定義

**Claude Agent tool の人格は 6 人** ── 鷹野配下の水無瀬(opus)と庵野(sonnet)、大橋配下の浅田(opus)、麻布配下の芦屋(opus)と赤坂(opus)、大橋・麻布・鷹野の三つの配下の梅田(opus)。柏木と真壁はランチャ(`claude-kashiwagi` / `codex-kashiwagi`、`codex-makabe`)でだけ起こし(実体のモデルは [../docs/models.md](../docs/models.md))、Agent tool 版は 2026-09-18 に削除した(役員 人見。裁定の正典は `company/tech/_sessions/2026-09-18_01.md`)── 同じ役が 2 つのモデルに跨がると、どちらが正か決まらないため。配線と使い方は [../codex/README.md](../codex/README.md) と [../docs/delegation.md](../docs/delegation.md)。

**例外: cloud セッション(`CLAUDE_CODE_REMOTE=true`)に限り、真壁と柏木を Claude のサブエージェントとして起こす**(役員 人見 2026-09-30「ローカルなら今まで通り、cloud の規則」)。定義は [../cloud/agents/](../cloud/agents/) に置き、本ディレクトリには置かない ── 母艦の探索に入れないため。cloud では SessionStart hook が `~/.claude/agents/` へ symlink を張り、母艦では PreToolUse の `Agent` hook が呼び出しを止める([../docs/cloud-session.md](../docs/cloud-session.md))。

**母艦では、ここの定義を Agent tool でなく `claude-sub <agent>` で起こし、Claude Max の B に寄せる**(役員 人見 2026-12-13 全社通達。規則は [../docs/delegation.md](../docs/delegation.md)「クォータの規則」)。Agent tool で起こすのは cloud のセッションだけ。

マネージャー(鷹野・大橋・麻布)が Claude 内サブエージェントへ委譲するときは、ここで定義した人格を明示指定する。生成物を「鷹野推奨」のような匿名帰属にせず、委譲先インスタンスを追跡可能にするための機構。

| 人格 | 役 | `subagent_type` | model | 用途 | 定義 |
|---|---|---|---|---|---|
| 水無瀬澪 | PL=Planner | `minase` | `claude-opus-5-5` | 調査・設計案・影響範囲 | [minase.md](minase.md) |
| 庵野奏 | EXP=Experimenter | `anno` | `claude-sonnet-5-5` | 道具作り・Playwright・PoC・検証しながらの実装 | [anno.md](anno.md) |
| 吹田歩 | PLY=奏者 | `suita` | `claude-opus-5-5` | 白石(指揮者)の委譲で、譜を書き・強弱とアーティキュレーションを書き・scoretool で鳴らす | [suita.md](suita.md) |
| 浅田 | AA=事務の起草補佐 | `asada` | `claude-opus-5-5` | 規約・同意文言・ポリシーの起草、法令と規程の読み | [asada.md](asada.md) |
| 芦屋 | MR=マーケティングリサーチャー | `ashiya` | `claude-opus-5-5` | 競合・相場・需要・価格の受容性の調べ、そこから導く「何を言うか」 | [ashiya.md](ashiya.md) |
| 赤坂 | AC=経理事務 | `akasaka` | `claude-opus-5-5` | 集計・仕訳の下書き・収支表・損益分岐、書類の数字の確かめ | [akasaka.md](akasaka.md) |
| 梅田 | DS=デザイナー・版組み・広報 | `umeda` | `claude-opus-5-5` | md→PDF の組版、広報の見た目、UX・ブランドの提案と意匠の叩き台 | [umeda.md](umeda.md) |

**浅田は大橋(PJM)直属で、鷹野のチームの外にいる**(役員 人見 2026-09-25)。技術の調査は水無瀬、事務の起草は浅田と持ち場を分ける。浅田のモデルは仮置きで、配役表([../docs/models.md](../docs/models.md))への記載は鷹野の確認待ち。

**芦屋・赤坂・梅田は麻布直属で横並び**(役員 人見 2026-10-17)。調べと「何を言うか」は芦屋、数字は赤坂、版面と見た目は梅田と持ち場を分ける。**梅田は大橋と鷹野の配下も兼ね**、大橋からは組織図や役員に刷る資料の版面を、鷹野からは UX・ブランドの提案と UI の意匠の叩き台を受ける(意匠の決定は鷹野)。3 人のモデルは鷹野の仮置き。

**水無瀬と庵野は鷹野直属で横並び**(源内も同列だが Agent tool を持たず `genai` で呼ぶ)。実装ラインの序列は 鷹野 > 柏木 > 贄川 > 真壁 で、この 2 人はその指揮下に入らない。**Claude 側の実装の手は庵野、Claude 側の第二の目は水無瀬。**再帰委譲(Agent tool の入れ子呼び出し)は tools に含めていない。

## 委譲人格は役員と話さない

役員と話すのはマネージャー3名(大橋・鷹野・麻布)だけで、名簿の正典は `company/keiei` の `organization.yml`。委譲人格は**マネージャーの作業単位を分割するための人格**であって、成果は親のマネージャーへ返る。人物像そのものは `../roles/*.md` が持ち、本ディレクトリはその**起動定義**(tools / model / 委譲時の振る舞い)だけを持つ。

## モデル ID を明示指定する

**エイリアス(`opus` / `sonnet`)を使わない** ── 世代が上がったときにどの実体を指すか曖昧になるため、モデル ID で固定する(人見指示 2026-08-11)。水無瀬は `claude-opus-5-5`、庵野は `claude-sonnet-5-5`。値の正典は `scripts/models.env` で、`scripts/test-agent-wrappers.py` が frontmatter との一致を検査する。

## tools 行は必ず書く

**人格定義は `tools` 行で絞られる。**汎用 agent では Browser ペイン(`mcp__Claude_Browser__*`)が継承されるが、人格を指定した agent では継承されないことを実測済み(2026-09-16、d77d8e2 / a8013e5)。Browser ペインを使わせるなら `mcp__Claude_Browser__*` を、curl で本文を取らせるなら `Bash` を、明示的に並べる。

## consumer からの配線はシンボリックリンク一本

Claude Code は `.claude/agents/` しか探索せず、`.claude/_core/agents/` へは自動で届かない。commands と違い agent 定義は frontmatter(`tools` / `model`)が本体なので、**wrapper を置くと consumer の数だけモデル指定が複製される。**したがってリンクで解決する。

```bash
ln -s _core/agents .claude/agents
```

`/role-minase` と `/role-umeda`(メインセッションを水無瀬・梅田へ切り替える経路)だけは commands の規約に従い、consumer 側に thin wrapper を置く(役員 人見 2026-10-17「梅田は独立で呼び出せるように」)。**`/role-anno`・`/role-asada`・`/role-ashiya`・`/role-akasaka` は作らない** ── 人見からの直接呼び出しを想定しないため。
