import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../config/progression_config.dart';
import '../../services/gameplay_functions.dart';

mixin LudoProgressionMixin on ChangeNotifier {
  FirebaseFirestore get db;
  GameplayFunctions get gameplayFunctions;
  User? get user;

  ProgressionConfig get progressionConfig;
  set progressionConfig(ProgressionConfig value);

  bool get progressionConfigLoaded;
  set progressionConfigLoaded(bool value);

  int get profileXp;
  set profileXp(int value);

  int get profileCoins;
  set profileCoins(int value);

  int get rewardedMatches;
  set rewardedMatches(int value);

  int get rewardedWins;
  set rewardedWins(int value);

  int get rewardedPodiums;
  set rewardedPodiums(int value);

  LevelProgress get levelProgress => progressionConfig.progressForXp(profileXp);

  Future<void> loadProgressionConfig() async {
    progressionConfig = ProgressionConfig.defaults;
    try {
      final snapshot = await db
          .collection('appConfig')
          .doc('progression')
          .get();
      if (snapshot.exists && snapshot.data() != null) {
        progressionConfig = ProgressionConfig.fromMap(snapshot.data()!);
      }
    } catch (error) {
      if (kDebugMode) debugPrint('Progression config fallback: $error');
    } finally {
      progressionConfigLoaded = true;
      notifyListeners();
    }
  }

  Future<void> clearMyActiveGame({String? expectedGameId});

  final _settling = <String, Future<void>>{};

  Future<void> settleMatch(String matchId) {
    final uid = user?.uid;
    if (uid == null || matchId.isEmpty) return Future.value();
    final key = '$uid/$matchId';
    return _settling.putIfAbsent(
      key,
      () => _settle(uid, matchId).whenComplete(() {
        _settling.remove(key);
      }),
    );
  }

  Future<void> _settle(String uid, String matchId) async {
    try {
      final result = await gameplayFunctions.claimMatchReward(matchId);
      if (user?.uid != uid) return;
      if (result['awarded'] == true) {
        profileXp += (result['xp'] as num?)?.toInt() ?? 0;
        profileCoins += (result['coins'] as num?)?.toInt() ?? 0;
        rewardedMatches += 1;
        final placement = (result['placement'] as num?)?.toInt() ?? 0;
        if (placement == 1) rewardedWins += 1;
        if (placement >= 1 && placement <= 3) rewardedPodiums += 1;
        notifyListeners();
      } else if (result['duplicate'] != true) {
        return;
      }
    } on FirebaseFunctionsException catch (error) {
      // Deleted waiting rooms and ineligible legacy results have no reward.
      // Keep the resume pointer on transient failures for the next reconnect.
      if (!const {
        'not-found',
        'failed-precondition',
        'permission-denied',
      }.contains(error.code)) {
        if (kDebugMode) debugPrint('Progression claim deferred: ${error.code}');
        return;
      }
    } catch (error) {
      if (kDebugMode) debugPrint('Progression claim deferred: $error');
      return;
    }
    if (user?.uid == uid) await clearMyActiveGame(expectedGameId: matchId);
  }
}
