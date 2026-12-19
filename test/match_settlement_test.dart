import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_game/controllers/mixins/ludo_progression_mixin.dart';
import 'package:ludo_game/services/gameplay_functions.dart';

class _User extends Fake implements User {
  @override
  final String uid;
  _User(this.uid);
}

class _Claims extends Fake implements GameplayFunctions {
  final response = Completer<Map<String, dynamic>>();
  int calls = 0;
  @override
  Future<Map<String, dynamic>> claimMatchReward(String matchId) {
    calls++;
    return response.future;
  }
}

class _Profile extends ChangeNotifier with LudoProgressionMixin {
  @override
  User? user = _User('guest');
  @override
  final _Claims gameplayFunctions = _Claims();
  @override
  int profileCoins = 5,
      profileXp = 10,
      rewardedMatches = 0,
      rewardedWins = 0,
      rewardedPodiums = 0;
  String? cleared;

  @override
  Future<void> clearMyActiveGame({String? expectedGameId}) async {
    cleared = expectedGameId;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'concurrent finish snapshots settle once before clearing the pointer',
    () async {
      final p = _Profile();
      final pending = [p.settleMatch('ABCDE'), p.settleMatch('ABCDE')];
      expect(p.cleared, isNull);
      expect(p.gameplayFunctions.calls, 1);
      p.gameplayFunctions.response.complete({
        'awarded': true,
        'coins': 7,
        'xp': 20,
        'placement': 1,
      });
      await Future.wait(pending);
      expect(p.cleared, 'ABCDE');
      expect(
        [
          p.profileCoins,
          p.profileXp,
          p.rewardedWins,
          p.rewardedMatches,
          p.rewardedPodiums,
        ],
        [12, 30, 1, 1, 1],
      );
    },
  );

  test(
    'a transient claim failure leaves the pointer available for retry',
    () async {
      final p = _Profile();
      final pending = p.settleMatch('ABCDE');
      p.gameplayFunctions.response.completeError(StateError('offline'));
      await pending;
      expect(p.cleared, isNull);
      expect(p.profileCoins, 5);
    },
  );

  test('an old response cannot update the newly signed in profile', () async {
    final p = _Profile();
    final pending = p.settleMatch('ABCDE');
    p.user = _User('other');
    p.gameplayFunctions.response.complete({'awarded': true, 'coins': 7});
    await pending;
    expect(p.cleared, isNull);
    expect(p.profileCoins, 5);
  });

  test(
    'duplicate receipt clears the pointer without adding local currency',
    () async {
      final p = _Profile();
      p.gameplayFunctions.response.complete({'duplicate': true, 'coins': 7});
      await p.settleMatch('ABCDE');
      expect(p.cleared, 'ABCDE');
      expect(p.profileCoins, 5);
    },
  );
}
