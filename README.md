# 議論ファイター（仮） / Debate Fighter

ゼミの議論を**格闘ゲーム風にリアルタイム実況**する Flutter アプリです。
机にスマホかタブレットを1台置き、2人が議論すると、発言ごとに「技」が判定されて相手の HP が減っていきます。

> 判定するのは「正しさ」じゃない。「議論のうまさ」だ。

<!-- スクリーンショット：docs/screenshots/ に画像を置いて差し替えてください -->
| タイトル | バトル | 結果 |
|:---:|:---:|:---:|
| ![タイトル](docs/screenshots/title.png) | ![バトル](docs/screenshots/battle.png) | ![結果](docs/screenshots/result.png) |

## 背景

既存の議論判定アプリの多くは「どちらが正しいか」を決める**審判**です。
でもゼミでの議論やフィードバックは、正しさを競う場というより、緊張して発言しづらい場になりがちです。

議論ファイターは審判ではなく**実況**です。
根拠を示す、鋭い質問をする、相手の意見を拾って広げる――そういった「議論のうまさ」を技として盛り上げ、
発言すること自体を楽しくすることを目指しています。

ゼミ内ハッカソン向けのプロトタイプです。

## 機能

- タイトル → プレイヤー名とお題の入力 →（声の登録）→ VS 画面 → バトル → 結果
- **顔写真**：設定画面で写真を選ぶと、ファイターの顔がその人になる（Android はカメラ撮影も可）
  - Gemini のキーがあれば、写真を Gemini に送って**顔の位置を AI で探し**、顔が真ん中に来るように切り抜く（1〜2秒）
  - ⚙ の「顔写真を AI で切り抜く」を OFF にするか、オフラインモードなら写真は端末の外に出ません（中央で切り抜き）
- **自動で聞き取る（初期設定）**：マイクを聞き続け、話の切れ目ごとに1発言として判定
  - Web：バトル前に2人の声を登録し、**声の高さで話者を自動判別**（判別できないときは交互ターン）
    - 声の高さは YIN 法で推定（倍・半分の高さに間違えにくい）。登録では高さの中心とばらつきを記録し、
      発言中のフレームごとに「どちらの声らしいか」を投票して決める。どちらからも遠いフレーム（中間の高さ・雑音）は票にしない
    - 確かに判別できた発言では、その人の登録した声を少しだけ今の声に寄せる（「逆！」で直したら元に戻す）
  - Android：交互ターン制（端末の音声認識がマイクを専有し、声の高さを測れないため）
  - 判別を間違えたら実況欄の「逆！」で直前の発言を相手側に移せる（HP も再計算）
  - 実況の読み上げ中に聞こえた音は捨てる（アプリ自身の声を拾わないため）
- **押して話す**：自分側のボタンを押している間だけ録音（設定で切り替え）
- テキスト入力でも発言できる（音声認識が失敗したときの保険）
- 制限時間（2分／3分／5分／なし）。時間切れは HP が多い方の勝ち
- 発言を AI（Gemini または Claude）に送り、技・質・実況セリフを判定
- 技名テロップ、ヒットエフェクト、画面の揺れ、効果音、実況の読み上げ（TTS）
- HP が 0 になると「K.O.!」→ 結果画面（勝者、MVP 発言、ベストカウンター、全発言のログ）

### 技一覧

| 技 | 条件 | ダメージ（質 1〜5） |
|---|---|---|
| 弱パンチ（jab） | 普通の意見 | 8 / 13 / 17 / 22 / 26 |
| 強パンチ（strong_punch） | 根拠・データ・具体例を示した | 18 / 24 / 28 / 32 / 38 |
| カウンター（counter） | 相手の前提や弱点を突く鋭い質問・指摘 | 20 / 28 / 33 / 38 / 44 |
| コンボ（combo） | 相手の意見を拾って発展させた。続けるほど倍率アップ（最大2倍） | 14 / 18 / 22 / 26 / 32 |
| 自滅（self_damage） | 脱線、でたらめ、同じ主張の繰り返し、人格攻撃。**自分の** HP が減る | 8 / 12 / 15 / 18 / 22 |

> いまはデモ向けの**短期決戦**設定です。デバッグボタン（質 4）で弱パンチ → 強パンチ → カウンターと当てると残り HP 8、4発目のコンボで K.O. になります。

- 判定（Claude またはオフライン判定）は「技」と「質（quality、1〜5）」だけを決め、ダメージは上の表で決まります（`lib/logic/damage_table.dart`）。数字の調整はこの表だけ直せば OK です
- 自滅の「質」は自滅のひどさです（悪口ほど大きい）
- HP は各 100、素のダメージは最大 50（コンボ倍率は別にかかります）
- コンボ数は同じ人が combo を続けると増え、その人が別の技を出すと 0 に戻ります（相手の発言では切れません）

### デモを止めないための仕組み

- **オフラインモード**：LLM を使わず、キーワードと「お題・直前の発言との関連」で判定します（長さだけでは評価しません）。API キーがない場合は自動でオフラインになります
- LLM がエラー・タイムアウト（初期値 12 秒）になったら、その発言だけ自動でオフライン判定に切り替えます
- LLM の返す JSON が壊れていても落ちません（フェンスの除去、正規表現での救出、値の補正）
- 音声認識が使えない・聞き取れなかったときは、テキスト入力欄が自動で開きます
- 設定の「デバッグボタン」を ON にすると、技を直接出せるボタンが出ます

## セットアップ

### 必要なもの

- Flutter **3.24.3**（Dart 3.5）で動作確認しています
- Android：Android 7.0 以上の実機（音声認識には Google の音声認識サービスが必要）。ビルドは JDK 21（Android Studio 付属）で確認
- Web：**Chrome または Edge**（音声認識は Web Speech API を使うため、他のブラウザでは使えません）

### 動かす

```bash
git clone <このリポジトリ>
cd giron_fighter
flutter pub get

# オフラインモードで動かす（API キー不要）
flutter run -d chrome
```

## API キーの渡し方

判定に使う AI は **Gemini（無料枠あり）** と **Claude（有料）** から選べます。判定の基準（プロンプト）はどちらも同じです。

| AI | キーの発行 | 料金 |
|---|---|---|
| Gemini | [Google AI Studio](https://aistudio.google.com/apikey)（Google アカウントでログイン →「API キーを作成」） | 無料枠あり（1分あたりの回数に上限。デモなら十分） |
| Claude | [Claude Console](https://platform.claude.com/) | クレジットの前払いが必要 |

API キーはコードに書かず、ビルド時に `--dart-define` で渡します。

```bash
# その場で渡す
flutter run -d chrome --dart-define=GEMINI_API_KEY=AIzaxxxx

# ファイルで渡す（おすすめ）
cp dart_defines.example.json dart_defines.json   # キーを書き込む
flutter run -d chrome --dart-define-from-file=dart_defines.json
```

`dart_defines.json` は `.gitignore` 済みなのでコミットされません。

| 変数 | 初期値 | 説明 |
|---|---|---|
| `LLM_PROVIDER` | `auto` | `gemini` / `claude` / `auto`（Gemini のキーがあれば Gemini、なければ Claude）。キーがなければオフラインモード |
| `GEMINI_API_KEY` | （なし） | Gemini API のキー |
| `GEMINI_MODEL` | `gemini-flash-lite-latest` | Gemini のモデル（最新の Flash-Lite を指す別名。通常の Flash は混雑で 503 になりやすい） |
| `GEMINI_API_URL` | `https://generativelanguage.googleapis.com/v1beta` | Gemini API のベース URL |
| `ANTHROPIC_API_KEY` | （なし） | Claude API のキー |
| `CLAUDE_MODEL` | `claude-opus-5-5` | 使うモデル。速さ重視なら `claude-haiku-5-5` など |
| `CLAUDE_EFFORT` | `low` | Claude の考える深さ（`low` / `medium` / `high`）。低いほど速い |
| `JUDGE_TIMEOUT_MS` | `12000` | これを超えたらオフライン判定に切り替える |
| `CLAUDE_API_URL` | `https://api.anthropic.com/v1/messages` | API の URL（プロキシを挟む場合に変更） |

> **注意（Web 版）**
> `--dart-define` で渡したキーは、ビルドされた JavaScript の中にそのまま入ります。
> 手元の PC でデモする分には問題ありませんが、**Web 版を公開サーバーに置くとキーが誰でも読めてしまいます**。
> 公開する場合は、キーをサーバー側に持つプロキシを用意して `CLAUDE_API_URL` / `GEMINI_API_URL` をそこに向けてください。

## 遊び方

1. タイトル画面をタップ → 2人の名前とお題を入力（プリセットあり）→ FIGHT!
2. （Web）声の登録：1人ずつボタンを押して、表示されたセリフを4秒読む
3. 「FIGHT!」のあとは普通に議論するだけ。少し黙ると1発言として判定される
4. 判定が出ると、技名・ダメージ・実況が表示され、読み上げられる（読み上げ中は聞き取りを止めています）
5. どちらかの HP が 0 になったら K.O.、時間切れなら TIME UP

タイトル右上の ⚙ から、入力方式・制限時間・オフラインモード・読み上げ・効果音・デバッグボタンを切り替えられます。

> 声の高さによる判別は簡易的なものです。声の高さが近い2人（同性どうしなど）だと間違えやすいので、
> そのときは「登録せずに始める（交互ターン制）」を選ぶか、「逆！」ボタンで直してください。

## デモ当日のチェックリスト

1. **キーを入れて起動**：`flutter run -d chrome --dart-define-from-file=dart_defines.json`
2. **⚙ → 「LLM 接続テスト」**：OK と秒数が出れば AI で判定できる。失敗・遅いときはオフラインモードに切り替える
3. **マイクの許可**：Chrome のアドレスバーでマイクを「許可」にしておく
4. **声の登録**：会場で本番の2人が登録する（声の高さが近いと警告が出るので、そのときは交互ターン制）
5. **音量**：読み上げが大きすぎるとマイクが拾いやすい。PC の音量は控えめに
6. **保険**：音声がだめならテキスト入力、それもだめなら ⚙ → 「デバッグボタン」で技を直接出せる

## 開発

```bash
flutter analyze
flutter test
```

ユニットテストは、ダメージ計算、LLM 出力（JSON）のパース、オフライン判定、LLM 呼び出し（HTTP はモック）、フォールバック、バトルの進行をカバーしています。

### フォルダ構成

```
lib/
  main.dart
  app_theme.dart
  config/      # --dart-define の読み込み（AppConfig）
  models/      # Player, MoveType, Utterance, JudgeResult, BattleState
  logic/       # ダメージ計算・JSONパース・オフライン判定（Flutter非依存、テスト対象）
  services/    # JudgeService（LLM版・オフライン版・フォールバック）、音声認識、TTS、効果音
  providers/   # Riverpod のプロバイダ（BattleController ほか）
  screens/     # title, setup, battle, result
  widgets/     # HPバー、技名テロップ、ファイター、ヒットエフェクトなど
tool/
  gen_sfx.dart # 効果音を合成して assets/sfx/ に書き出すスクリプト
```

判定の実装は `JudgeService` インターフェースで差し替えられます（`LlmJudgeService` / `OfflineJudgeService` / `FallbackJudgeService`）。

## 使用技術

- [Flutter](https://flutter.dev/) / Dart
- [flutter_riverpod](https://pub.dev/packages/flutter_riverpod)：状態管理
- [speech_to_text](https://pub.dev/packages/speech_to_text)：音声認識（日本語）
- [flutter_tts](https://pub.dev/packages/flutter_tts)：実況の読み上げ
- [audioplayers](https://pub.dev/packages/audioplayers)：効果音
- [http](https://pub.dev/packages/http)：Claude API（Anthropic Messages API）の呼び出し
- [Claude](https://www.anthropic.com/claude) / [Gemini](https://ai.google.dev/)：発言の判定と実況の生成（構造化出力で JSON を返させています）

## 素材について

- キャラクター・ステージ背景・エフェクトは、Flutter の描画機能（CustomPaint）で描いたオリジナルです
- 英数字のフォントは [Bungee](https://github.com/djrrb/Bungee)（SIL Open Font License 1.1、`assets/fonts/OFL-Bungee.txt`）です
- 効果音は `tool/gen_sfx.dart` でプログラムから合成したオリジナルです（`dart run tool/gen_sfx.dart` で再生成できます）
- 実在のゲームの画像・音声・フォントは使っていません

## ライセンス

[MIT License](LICENSE)
