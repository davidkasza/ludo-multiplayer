import 'classic_grid_geometry.dart';
import 'ludo_board_geometry.dart';

enum LudoBoardSkin {
  classic,
  auroraCircuit,
  solarisTemple,
  nusantara,
  blossomGarden,
  christmas,
}

class LudoBoardThemeDefinition {
  final String id;
  final String displayName;
  final LudoBoardSkin skin;
  final LudoBoardGeometry geometry;

  const LudoBoardThemeDefinition({
    required this.id,
    required this.displayName,
    required this.skin,
    required this.geometry,
  });
}

/// Registry for supported persisted board IDs.
///
/// Board IDs select presentation only. They never change the serialized Ludo
/// topology or movement rules.
abstract final class LudoBoardThemeResolver {
  static const String classicId = 'classic';
  static const String auroraCircuitId = 'auroraCircuit';
  static const String solarisTempleId = 'solarisTemple';
  static const String nusantaraId = 'nusantara';
  static const String blossomGardenId = 'blossomGarden';
  static const String christmasId = 'christmas';

  static const LudoBoardThemeDefinition classic = LudoBoardThemeDefinition(
    id: classicId,
    displayName: 'Classic',
    skin: LudoBoardSkin.classic,
    geometry: ClassicGridGeometry(),
  );

  static const LudoBoardThemeDefinition auroraCircuit =
      LudoBoardThemeDefinition(
        id: auroraCircuitId,
        displayName: 'Aurora Circuit',
        skin: LudoBoardSkin.auroraCircuit,
        geometry: ClassicGridGeometry(),
      );

  static const LudoBoardThemeDefinition solarisTemple =
      LudoBoardThemeDefinition(
        id: solarisTempleId,
        displayName: 'Solaris Temple',
        skin: LudoBoardSkin.solarisTemple,
        geometry: ClassicGridGeometry(),
      );

  static const LudoBoardThemeDefinition nusantara = LudoBoardThemeDefinition(
    id: nusantaraId,
    displayName: 'Nusantara',
    skin: LudoBoardSkin.nusantara,
    geometry: ClassicGridGeometry(),
  );

  static const blossomGarden = LudoBoardThemeDefinition(
    id: blossomGardenId,
    displayName: 'Blossom Garden',
    skin: LudoBoardSkin.blossomGarden,
    geometry: ClassicGridGeometry(),
  );

  static const christmas = LudoBoardThemeDefinition(
    id: christmasId,
    displayName: 'Christmas',
    skin: LudoBoardSkin.christmas,
    geometry: ClassicGridGeometry(),
  );

  static const List<LudoBoardThemeDefinition> availableThemes = [
    classic,
    auroraCircuit,
    solarisTemple,
    nusantara,
    blossomGarden,
    christmas,
  ];

  static LudoBoardThemeDefinition resolve(String? boardId) {
    final key = boardId?.trim().toLowerCase();
    for (final theme in availableThemes) {
      if (theme.id.toLowerCase() == key) return theme;
    }
    return classic;
  }

  static String normalizeId(String? boardId) => resolve(boardId).id;

  static String displayNameFor(String? boardId) => resolve(boardId).displayName;

  static Map<String, String> get selectionLabels => {
    for (final theme in availableThemes) theme.id: theme.displayName,
  };
}
