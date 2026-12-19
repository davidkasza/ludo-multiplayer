import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_game/audio/audio_catalog.dart';
import 'package:ludo_game/components/game_controls/rolling_dice_ui.dart';
import 'package:ludo_game/components/painters/board_painters.dart';
import 'package:ludo_game/components/waiting_room/board_style_selector.dart';
import 'package:ludo_game/controllers/ludo_controller.dart';
import 'package:ludo_game/game/ludo_board_theme.dart';
import 'package:ludo_game/game/ludo_palette.dart';
import 'package:ludo_game/game/ludo_rules.dart';
import 'package:ludo_game/models/ludo_models.dart';
import 'package:ludo_game/screens/game_screen.dart';

class _User extends Fake implements User {
  @override
  String get uid => 'A';
}

// Drive the real screen from a restored snapshot, without Firebase plugins.
class _Match extends Fake with ChangeNotifier implements LudoController {
  _Match(this.game);
  @override
  final LudoGame game;
  @override
  final User user = _User();
  @override
  String gameId = 'ABCDE';
  @override
  int profileCoins = 120;
  @override
  final turnSecondsNotifier = ValueNotifier<int>(25);
  @override
  final moveAnimationFrameNotifier = ValueNotifier<double>(0);
  @override
  bool get isMyPlayerAiControlled => false;
  @override
  bool get canSelectPiece => true;
  @override
  bool get canRoll => false;
  @override
  bool get isDicePresentationActive => false;
  @override
  bool isDiceRolling = false;
  @override
  double diceRollInitialProgress = 0;
  @override
  int diceRollDurationMs = 800;
  @override
  String? get diceAnimationKey => null;
  @override
  String? diceRollingPlayerId;
  @override
  int? visualDiceValue;
  @override
  bool get shouldShowRerollControl => false;
  @override
  ActiveMove? visualActiveMove;
  @override
  int get visualMoveElapsedMs => 0;
  @override
  String get visualTurnPlayerId => 'A';
  @override
  bool get isVisualMyTurn => true;
  @override
  int get myPlayerIndex => 0;
  @override
  LudoChat? get realtimeChat => null;
  @override
  DateTime get estimatedServerNow => DateTime(2026);
  @override
  List<String> get seatColorIds => LudoPalette.colorIds;
  @override
  LudoColorStyle colorStyleForSeat(int seat) =>
      LudoPalette.style(seatColorIds[seat]);
  @override
  LudoColorStyle colorStyleForPlayer(String id) =>
      colorStyleForSeat(getPlayerIndex(id));
  @override
  String getPlayerDisplayTitle(String id) => game.playerNames[id] ?? id;
  @override
  String resolvedPresenceState(String id) => PlayerPresence.online;
  @override
  String presenceLabelForPlayer(String id) => 'Online';
  @override
  int getPlayerIndex(String id) => game.playerSeats[id] ?? -1;
  @override
  bool isPlayerVisuallyFinished(String id) => false;
  @override
  bool isPlayerAiControlled(String id) => false;
  @override
  List<LudoPiece> getMyPieces() => game.pieces['A']!;
  @override
  bool isValidMove({required LudoPiece piece, required int diceValue}) =>
      LudoRules.isValidMove(piece, diceValue);
  int? moved;
  @override
  Future<void> movePiece(int pieceId) async {
    moved = pieceId;
  }
}

LudoGame _restore(String board, int count) {
  final ids = ['A', 'B', 'C', 'D'].take(count).toList();
  final seats = LudoGame.seatLayoutForMaxPlayers(count);
  final game = LudoGame.fromMap({
    'players': ids,
    'currentTurn': 'A',
    'status': 'playing',
    'boardId': board,
    'maxPlayers': count,
    'playerNames': {'A': 'Alex', 'B': 'Robin', 'C': 'Morgan', 'D': 'Chris'},
    'playerSeats': {for (final i in ids) i: seats[ids.indexOf(i)]},
    'diceValue': 2,
    'hasRolled': true,
    'turnPhase': 'waitingForMove',
    'pieces': {
      for (final id in ids)
        id: [
          {'id': 1, 'pos': 0, 'inHome': false},
          {'id': 2, 'pos': 5, 'inHome': false},
          {'id': 3, 'pos': -1, 'inHome': false},
          {'id': 4, 'pos': 2, 'inHome': true},
        ],
    },
  });
  return LudoGame.fromMap(game.toMap());
}

void main() {
  test(
    'ornamental themes reuse geometry and only repaint when inputs change',
    () {
      OrnamentalBoardPainter painter(String id, Set<int> seats) =>
          boardPainter(
                theme: LudoBoardThemeResolver.resolve(id),
                seatColorIds: LudoPalette.colorIds,
                activeSeats: seats,
              )
              as OrnamentalBoardPainter;
      final garden = painter(' BLOSSOMGARDEN ', {0, 2});
      final winter = painter('Christmas', {0, 2});
      expect(garden.style, OrnamentalStyle.garden);
      expect(winter.style, OrnamentalStyle.christmas);
      expect(garden.shouldRepaint(painter('blossomGarden', {2, 0})), isFalse);
      expect(garden.shouldRepaint(winter), isTrue);
      expect(winter.shouldRepaint(painter('christmas', {0, 1, 2})), isTrue);
      for (final id in ['blossomGarden', 'christmas']) {
        expect(AudioCatalog.musicContextForBoardId(id), MusicContext.classic);
        expect(
          LudoBoardThemeResolver.resolve(id).geometry,
          same(LudoBoardThemeResolver.classic.geometry),
        );
      }
    },
  );

  testWidgets('scroll to and select both new previews', (tester) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: BoardStyleSelector(
              selectedBoardId: 'classic',
              enabled: true,
              seatColorIds: LudoPalette.colorIds,
              maxPlayers: 4,
              onSelected: (id) => selected = id,
            ),
          ),
        ),
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(-550, 0));
    await tester.pumpAndSettle();
    for (final theme in [
      LudoBoardThemeResolver.blossomGarden,
      LudoBoardThemeResolver.christmas,
    ]) {
      await tester.tap(find.text(theme.displayName));
      expect(selected, theme.id);
    }
  });

  for (final theme in LudoBoardThemeResolver.availableThemes) {
    testWidgets(
      '${theme.displayName} restores in portrait with playable edge cells',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        for (final count in [2, 3, 4]) {
          tester.view.physicalSize = count == 3
              ? const Size(390, 844)
              : const Size(320, 568);
          final c = _Match(_restore(theme.id, count));
          expect(c.game.boardId, theme.id);
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData.dark(),
              home: GameScreen(
                controller: c,
                cheatDiceValue: 0,
                onCheatDiceChanged: (_) {},
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 200));
          expect(tester.takeException(), isNull);
          expect(find.text('YOUR TURN!'), findsOneWidget);
          expect(
            tester.widget<RollingDiceUI>(find.byType(RollingDiceUI)).value,
            2,
          );
          final layer = find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is DynamicPiecesPainter,
          );
          final rect = tester.getRect(layer);
          expect(rect.width, rect.height);
          expect(rect.width, greaterThan(180));
          final geometry = theme.geometry;
          final scale = rect.width / geometry.boardExtent;
          final start = geometry.outerTrackCenter(11);
          // Just inside the hit circle on the side facing the next tile.
          await tester.tapAt(
            rect.topLeft + (start + const Offset(20, 0)) * scale,
          );
          await tester.pump();
          expect(c.moved, 1);
          await tester.pumpWidget(const SizedBox.shrink());
          c.dispose();
        }
      },
    );
  }
}
