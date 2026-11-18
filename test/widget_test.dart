import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:giron_fighter/main.dart';
import 'package:giron_fighter/models/judge_result.dart';
import 'package:giron_fighter/models/move_type.dart';
import 'package:giron_fighter/models/side.dart';
import 'package:giron_fighter/providers/battle_controller.dart';
import 'package:giron_fighter/providers/service_providers.dart';
import 'package:giron_fighter/services/judge_service.dart';

/// 決まった判定を返すテスト用サービス。
class FixedJudge implements JudgeService {
  final requests = <JudgeRequest>[];

  @override
  Future<JudgeResult> judge(JudgeRequest request) async {
    requests.add(request);
    return const JudgeResult(move: MoveType.strongPunch, damage: 18, commentary: 'テスト実況！', reason: 'テスト');
  }
}

void main() {
  testWidgets('タイトル → 設定 → バトル → テキスト発言で HP が減る', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final judge = FixedJudge();
    final container = ProviderContainer(overrides: [judgeServiceProvider.overrideWithValue(judge)]);
    addTearDown(container.dispose);
    // テストではマイクとタイマーを使わない
    container.read(appSettingsProvider.notifier)
      ..setInputMode(InputMode.pushToTalk)
      ..setRoundSeconds(0)
      ..setTtsEnabled(false)
      ..setSfxEnabled(false);

    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const GironFighterApp()));
    await tester.pump();
    expect(find.text('議論ファイター'), findsOneWidget);

    await tester.tap(find.text('PRESS START'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.widgetWithText(TextField, '左のプレイヤー'), 'アキ');
    await tester.enterText(find.widgetWithText(TextField, '右のプレイヤー'), 'ハル');
    await tester.tap(find.text('FIGHT!'));
    // バトル画面はアニメーションが回り続けるので settle せず時間を進める
    await tester.pump();
    await tester.pump(const Duration(seconds: 5)); // VS → ROUND 1 → FIGHT!
    expect(container.read(battleControllerProvider).player(Side.right).hp, 100);

    // 左プレイヤーがテキストで発言
    await tester.tap(find.text('テキストで発言').first);
    await tester.pump(); // シートのアニメーション開始
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), '例えば去年は8割が満足していました');
    await tester.tap(find.text('この発言で攻撃！'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(judge.requests.single.speakerName, 'アキ');
    expect(judge.requests.single.opponentName, 'ハル');
    expect(container.read(battleControllerProvider).player(Side.right).hp, 82); // 100 - 18
    expect(find.text('テスト実況！'), findsOneWidget);

    // 「逆！」で話者を入れ替えると、ダメージが左に移る
    await tester.tap(find.byIcon(Icons.swap_horiz));
    await tester.pump();
    final s = container.read(battleControllerProvider);
    expect(s.player(Side.right).hp, 100);
    expect(s.player(Side.left).hp, 82);
    expect(s.log.single.speaker, Side.right);

    await tester.pump(const Duration(seconds: 3));
  });
}
