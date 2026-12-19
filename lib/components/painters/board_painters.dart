import 'package:flutter/material.dart';

import '../../game/ludo_board_theme.dart';
import 'aurora_circuit_board_painter.dart';
import 'nusantara_board_painter.dart';
import 'ornamental_board_painter.dart';
import 'solaris_temple_board_painter.dart';
import 'static_board_painter.dart';

export 'static_board_painter.dart';
export 'aurora_circuit_board_painter.dart';
export 'solaris_temple_board_painter.dart';
export 'dynamic_pieces_painter.dart';
export 'nusantara_board_painter.dart';
export 'ornamental_board_painter.dart';

/// One painter factory for both the live board and the room thumbnails.
CustomPainter boardPainter({
  required LudoBoardThemeDefinition theme,
  required List<String> seatColorIds,
  required Set<int> activeSeats,
}) {
  switch (theme.skin) {
    case LudoBoardSkin.classic:
      return StaticBoardPainter(
        seatColorIds: seatColorIds,
        geometry: theme.geometry,
      );
    case LudoBoardSkin.auroraCircuit:
      return AuroraCircuitBoardPainter(
        seatColorIds: seatColorIds,
        geometry: theme.geometry,
        activeSeats: activeSeats,
      );
    case LudoBoardSkin.solarisTemple:
      return SolarisTempleBoardPainter(
        seatColorIds: seatColorIds,
        geometry: theme.geometry,
        activeSeats: activeSeats,
      );
    case LudoBoardSkin.nusantara:
      return NusantaraBoardPainter(
        seatColorIds: seatColorIds,
        geometry: theme.geometry,
        activeSeats: activeSeats,
      );
    case LudoBoardSkin.blossomGarden:
    case LudoBoardSkin.christmas:
      return OrnamentalBoardPainter(
        geometry: theme.geometry,
        style: theme.skin == LudoBoardSkin.christmas
            ? OrnamentalStyle.christmas
            : OrnamentalStyle.garden,
        seatColorIds: seatColorIds,
        activeSeats: activeSeats,
      );
  }
}
