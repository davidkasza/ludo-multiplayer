import 'dart:async';

import 'package:flutter/material.dart';

import '../audio/app_audio_controller.dart';
import '../audio/audio_catalog.dart';
import '../components/end_game.dart';
import '../components/lobby.dart';
import '../components/presentation/victory_celebration.dart';
import '../components/waiting_room.dart';
import '../controllers/ludo_controller.dart';
import '../game/ludo_presentation.dart';
import '../models/ludo_models.dart';
import 'game_screen.dart';
import 'profile_screen.dart';

class LudoApp extends StatefulWidget {
  const LudoApp({super.key});

  @override
  State<LudoApp> createState() => _LudoAppState();
}

class _LudoAppState extends State<LudoApp> with WidgetsBindingObserver {
  final LudoController _controller = LudoController();
  late final AppAudioController _audioController;

  String playerName = '';
  String selectedBoard = 'classic';
  bool isTestMode = false;
  int cheatDiceValue = 0;
  String lastSystemEventId = '';
  bool showProfile = false;
  bool _profileNameApplied = false;
  Timer? _playerNameSaveTimer;
  final Set<String> _observedPlayingRooms = <String>{};

  @override
  void initState() {
    super.initState();

    _audioController = AppAudioController();
    unawaited(_initializeAudio());
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_gameListener);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _gameListener();
      }
    });
  }

  Future<void> _initializeAudio() async {
    await _audioController.initialize();
    if (mounted) _syncAudioPresentation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.reconnectCurrentGame());
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _playerNameSaveTimer?.cancel();
      _playerNameSaveTimer = null;

      unawaited(_persistPlayerName());
      unawaited(_controller.markPresenceOffline());
    }
  }

  void _gameListener() {
    _syncAudioPresentation();

    if (_controller.game != null &&
        _controller.gameId.isNotEmpty &&
        _controller.shouldShowGameScreen) {
      _observedPlayingRooms.add(_controller.gameId);
    }

    if (!_profileNameApplied && _controller.profileLoaded) {
      _profileNameApplied = true;

      if (playerName.isEmpty && _controller.profileName.isNotEmpty && mounted) {
        setState(() => playerName = _controller.profileName);
      }
    }

    if (!mounted) return;

    _showSystemEventIfNeeded();
  }

  void _syncAudioPresentation() {
    final currentGame = _controller.game;
    final isShowingMatch =
        currentGame != null && _controller.shouldShowGameScreen;
    final musicContext = isShowingMatch
        ? AudioCatalog.musicContextForBoardId(currentGame.boardId)
        : MusicContext.menu;
    unawaited(_audioController.setMusicContext(musicContext));

    final activeRoll = currentGame?.activeDiceRoll;
    if (!isShowingMatch ||
        !_controller.isDiceRolling ||
        activeRoll == null ||
        _controller.diceAnimationKey != activeRoll.key) {
      return;
    }

    final elapsedMs =
        (_controller.diceRollInitialProgress * _controller.diceRollDurationMs)
            .round();
    unawaited(
      _audioController.playDiceRoll(
        actionKey: '${_controller.gameId}:${activeRoll.key}',
        elapsedMs: elapsedMs,
        rollDurationMs: _controller.diceRollDurationMs,
      ),
    );
  }

  void _showSystemEventIfNeeded() {
    final event = _controller.game?.systemEvent;
    if (event == null || event.id.isEmpty || event.id == lastSystemEventId) {
      return;
    }

    lastSystemEventId = event.id;
    final myId = _controller.user?.uid ?? '';
    final isRecent =
        DateTime.now().millisecondsSinceEpoch - event.createdAtMs <
        const Duration(seconds: 12).inMilliseconds;

    if (!isRecent || event.playerId == myId) return;

    final playerName = _controller.getPlayerDisplayTitle(event.playerId);
    final String message;
    final IconData icon;

    switch (event.type) {
      case GameSystemEvent.aiTakeover:
        message = '$playerName did not respond. AI has taken over.';
        icon = Icons.smart_toy;
        break;
      case GameSystemEvent.playerReconnected:
        message = '$playerName has reconnected and taken back control.';
        icon = Icons.wifi_rounded;
        break;
      case GameSystemEvent.playerForfeited:
        message = '$playerName forfeited. AI will finish the match.';
        icon = Icons.flag_rounded;
        break;
      default:
        return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  void _handlePlayerNameChanged(String value) {
    setState(() => playerName = value);

    _playerNameSaveTimer?.cancel();

    final normalized = value.trim();
    if (normalized.isEmpty || normalized.length > 15) return;

    final uid = _controller.user?.uid;
    _playerNameSaveTimer = Timer(const Duration(milliseconds: 700), () {
      if (_controller.user?.uid != uid || _controller.googleAuthBusy) return;
      unawaited(_controller.updateProfileName(normalized));
    });
  }

  bool _enteringRoom = false;

  Future<void> _enterRoom(
    Future<void> Function() enter, {
    bool resume = false,
  }) async {
    if (_enteringRoom || _controller.game != null) return;
    _enteringRoom = true;
    final uid = _controller.user?.uid;
    try {
      if (!resume) await _persistPlayerName();
      if (!mounted || uid != _controller.user?.uid) return;
      await enter();
    } finally {
      _enteringRoom = false;
    }
  }

  Future<void> _persistPlayerName() async {
    if (_controller.googleAuthBusy) return;
    _playerNameSaveTimer?.cancel();
    _playerNameSaveTimer = null;

    final normalized = playerName.trim();
    if (normalized.isEmpty || normalized.length > 15) return;

    await _controller.updateProfileName(normalized);
  }

  @override
  void dispose() {
    _playerNameSaveTimer?.cancel();

    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_gameListener);
    _controller.dispose();
    _audioController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        unawaited(_audioController.handleUserInteraction());
      },
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final game = _controller.game;

          if (!_controller.profileLoaded || !_controller.activeGameChecked) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          if (_controller.shouldShowEndGame) {
            final shouldCelebrate = LudoPresentation.shouldCelebrateVictory(
              matchWasObservedInProgress: _observedPlayingRooms.contains(
                _controller.gameId,
              ),
              authoritativeMatchFinished: game?.status == 'finished',
              presentationComplete: true,
              localPlayerWon: game?.winnerUid == (_controller.user?.uid ?? ''),
            );
            return VictoryCelebration(
              key: ValueKey('victory:${_controller.gameId}'),
              enabled: shouldCelebrate,
              winnerColor: _controller
                  .colorStyleForPlayer(game?.winnerUid ?? '')
                  .bright,
              child: EndGame(
                controller: _controller,
                onQuit: () {
                  showProfile = false;
                  _controller.quitToMenu();
                },
              ),
            );
          }

          if (game != null && game.status == 'waiting') {
            return WaitingRoom(
              controller: _controller,
              onQuit: _controller.leaveGame,
              onStartGame: _controller.startGame,
            );
          }

          if (game != null && _controller.shouldShowGameScreen) {
            return GameScreen(
              controller: _controller,
              cheatDiceValue: cheatDiceValue,
              onCheatDiceChanged: (value) {
                setState(() => cheatDiceValue = value);
              },
            );
          }

          if (showProfile) {
            return ProfileScreen(
              controller: _controller,
              audioController: _audioController,
              initialPlayerName: playerName,
              onNameChanged: (value) {
                setState(() => playerName = value);
              },
              onBack: () {
                setState(() => showProfile = false);
              },
            );
          }

          final resumableGame = _controller.resumableGame;
          final currentUserId = _controller.user?.uid ?? '';

          return Lobby(
            playerName: playerName,
            onPlayerNameChanged: _handlePlayerNameChanged,
            onOpenProfile: () {
              if (!_enteringRoom) setState(() => showProfile = true);
            },
            resumableGame: resumableGame,
            resumableGameId: _controller.activeGameId,
            resumableGameAiControlled:
                resumableGame != null &&
                resumableGame.aiControlledPlayers.contains(currentUserId),
            onContinueGame: () => _enterRoom(
              () => _controller.continueActiveGame(),
              resume: true,
            ),
            onCreateGame: () => _enterRoom(
              () =>
                  _controller.createGame(playerName, selectedBoard, isTestMode),
            ),
            onPlayComputer: () => _enterRoom(
              () => _controller.createSoloGame(
                playerName,
                selectedBoard,
                isTestMode,
              ),
            ),
            onQuickMatch: () => _enterRoom(
              () => _controller.randomJoinGame(
                playerName,
                selectedBoard,
                isTestMode,
              ),
            ),
            onJoinGame: (code) =>
                _enterRoom(() => _controller.joinGame(playerName, code)),
            statusMessage: _controller.statusMessage,
          );
        },
      ),
    );
  }
}
