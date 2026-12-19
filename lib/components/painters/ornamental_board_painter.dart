import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../game/classic_board.dart';
import '../../game/ludo_board_geometry.dart';
import '../../game/ludo_palette.dart';
import '../../game/ludo_rules.dart';

/// The playable layer is shared. Only the palette and the clipped artwork
/// around each nest vary between these two boards.
enum OrnamentalStyle {
  garden(
    Color(0xfffcf1da),
    Color(0xff92734e),
    Color(0xffffde95),
    Color(0xff38675a),
    Color(0xff080e4f),
    _garden,
  ),
  christmas(
    Color(0xffeffaff),
    Color(0xff476682),
    Color(0xffffd681),
    Color(0xff092838),
    Color(0xff23615f),
    _winter,
  );

  const OrnamentalStyle(
    this.tile,
    this.grout,
    this.gold,
    this.outer,
    this.inner,
    this.decorate,
  );
  final Color tile, grout, gold, outer, inner;
  final void Function(Canvas) decorate;
}

Paint _ink(Color color) => Paint()..color = color;
Paint _line(Color color, double width) => _ink(color)
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeWidth = width;
Color _mix(Color a, Color b, double amount) => Color.lerp(a, b, amount)!;

class OrnamentalBoardPainter extends CustomPainter {
  const OrnamentalBoardPainter({
    required this.geometry,
    required this.style,
    required this.seatColorIds,
    required this.activeSeats,
  });

  final LudoBoardGeometry geometry;
  final OrnamentalStyle style;
  final List<String> seatColorIds;
  final Set<int> activeSeats;

  @override
  void paint(Canvas canvas, Size size) {
    final extent = geometry.boardExtent;
    canvas.save();
    canvas.scale(size.width / extent, size.height / extent);
    canvas.drawRect(Rect.fromLTWH(0, 0, extent, extent), _ink(style.grout));
    final colors = List.generate(4, (seat) {
      final player = LudoPalette.style(
        seat < seatColorIds.length
            ? seatColorIds[seat]
            : LudoPalette.defaultForSeat(seat),
      );
      return activeSeats.contains(seat)
          ? player.base
          : _mix(style.grout, style.tile, .56);
    });
    final starts = <int, int>{};
    for (var seat = 0; seat < 4; seat++) {
      starts[ClassicBoard.startOffsetForSeat(seat)] = seat;
      _nest(canvas, seat, colors[seat]);
      for (var i = 0; i < LudoRules.goalPosition; i++) {
        final lane = geometry.homeLaneCellBounds(seat, i);
        _tile(canvas, lane, _mix(colors[seat], style.tile, .26));
        final direction = (geometry.boardCenter - lane.center).direction;
        canvas.save();
        canvas.translate(lane.center.dx, lane.center.dy);
        canvas.rotate(direction);
        canvas.drawPath(
          Path()
            ..moveTo(-3, -8)
            ..lineTo(4, 0)
            ..lineTo(-3, 8),
          _line(const Color(0x99ffffff), 3),
        );
        canvas.restore();
      }
    }
    for (var i = 0; i < ClassicBoard.size; i++) {
      final cell = geometry.outerTrackCellBounds(i);
      final start = starts[i];
      final safe = LudoRules.safeGlobalPositions.contains(i);
      _tile(
        canvas,
        cell,
        start != null && activeSeats.contains(start)
            ? _mix(colors[start], style.tile, .65)
            : safe
            ? style.gold
            : style.tile,
      );
      if (start != null && activeSeats.contains(start)) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(cell.deflate(3), const Radius.circular(4)),
          _line(colors[start], 4),
        );
      }
      if (safe) _star(canvas, cell.center, 12, const Color(0xff533a22));
    }
    _goal(canvas, colors);
    canvas.restore();
  }

  void _tile(Canvas canvas, Rect cell, Color color) {
    final shape = RRect.fromRectAndRadius(
      cell.deflate(1),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_mix(color, Colors.white, .4), color],
        ).createShader(cell),
    );
    canvas.drawRRect(shape.deflate(1), _line(const Color(0x8cffffff), 1.4));
  }

  void _nest(Canvas canvas, int seat, Color color) {
    final bounds = geometry.baseAreaBounds(seat);
    final center = bounds.center;
    canvas.save();
    canvas.clipRect(bounds);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          radius: .72,
          colors: [style.inner, style.outer],
        ).createShader(bounds),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds.deflate(8), const Radius.circular(22)),
      _line(style.gold, 1.6),
    );
    canvas.drawCircle(center, 83, _ink(const Color(0x550c1920)));
    canvas.drawCircle(center, 80, _ink(style.gold));
    canvas.drawCircle(center, 77, _ink(_mix(color, Colors.black, .22)));
    canvas.drawCircle(center, 74, _ink(color));
    canvas.drawCircle(center, 65, _ink(style.tile));
    canvas.drawCircle(center, 62, _line(style.gold, 2));
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(bounds.width / 240);
    style.decorate(canvas);
    canvas.restore();
    for (var id = 1; id <= 4; id++) {
      final slot = geometry.baseSlotCenter(seat, id);
      canvas.drawCircle(slot, 17, _ink(_mix(color, style.tile, .82)));
      canvas.drawCircle(slot, 17, _line(color, 2.8));
    }
    canvas.restore();
  }

  void _goal(Canvas canvas, List<Color> colors) {
    final bounds = geometry.goalAreaBounds;
    final corners = [
      bounds.topLeft,
      bounds.bottomLeft,
      bounds.bottomRight,
      bounds.topRight,
    ];
    for (var seat = 0; seat < 4; seat++) {
      final wedge = Path()
        ..addPolygon([
          corners[seat],
          geometry.boardCenter,
          corners[(seat + 1) % 4],
        ], true);
      canvas.drawPath(wedge, _ink(_mix(colors[seat], style.tile, .12)));
      canvas.drawPath(wedge, _line(style.gold, 2.5));
      final goal = geometry.goalCenter(seat);
      canvas.drawCircle(goal, 13, _ink(_mix(colors[seat], Colors.black, .25)));
      canvas.drawCircle(goal, 13, _line(style.tile, 2));
    }
    canvas.drawCircle(geometry.boardCenter, 17, _ink(style.outer));
    canvas.drawCircle(geometry.boardCenter, 17, _line(style.gold, 2.5));
    _star(canvas, geometry.boardCenter, 12, style.gold);
  }

  @override
  bool shouldRepaint(OrnamentalBoardPainter oldDelegate) =>
      geometry != oldDelegate.geometry ||
      style != oldDelegate.style ||
      !listEquals(seatColorIds, oldDelegate.seatColorIds) ||
      !setEquals(activeSeats, oldDelegate.activeSeats);
}

void _star(Canvas canvas, Offset center, double radius, Color color) {
  final path = Path()
    ..addPolygon(
      List.generate(
        10,
        (i) =>
            center +
            Offset.fromDirection(
              (i / 5 - .5) * math.pi,
              radius * (i.isEven ? 1 : .48),
            ),
      ),
      true,
    );
  canvas.drawPath(path, _line(const Color(0xfffef3ce), 2));
  canvas.drawPath(path, _ink(color));
}

void _garden(Canvas canvas) {
  // Two sprays tucked between the gold frame and the 83-unit home rim.
  final stem = Path()
    ..moveTo(-85, -81)
    ..cubicTo(-38, -105, 26, -109, 77, -74);
  final vein = _line(const Color(0xffe6c889), 1.5);
  final leaf = _ink(const Color(0xff45836b));
  final fold = _ink(const Color(0xff90b886));
  for (var side = 0; side < 2; side++) {
    canvas.save();
    canvas.rotate(side * math.pi);
    for (var axis = 0; axis < 2; axis++) {
      canvas.save();
      if (axis == 1) {
        canvas.rotate(math.pi / 2);
        canvas.scale(1, -1);
      }
      canvas.drawPath(stem, vein);
      for (final (x, y, angle, scale) in const [
        (-67.0, -89.0, -.54, 1.15),
        (-64.0, -91.0, .25, 1.05),
        (-36.0, -98.0, -.32, .82),
        (-21.0, -100.0, .48, .72),
        (16.0, -98.0, -.24, .73),
        (37.0, -93.0, .84, .83),
        (60.0, -84.0, -.26, 1.0),
      ]) {
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(angle);
        canvas.scale(scale);
        canvas.drawPath(_leaf, leaf);
        canvas.drawPath(_leafFold, fold);
        canvas.restore();
      }
      canvas.drawCircle(
        const Offset(33, -94),
        2.3,
        _ink(const Color(0xffffde95)),
      );
      canvas.restore();
    }
    canvas.translate(-82, -82);
    if (side == 1) {
      canvas.scale(.78);
      canvas.rotate(.72);
    }
    _blueRose(canvas);
    canvas.restore();
  }
}

final _leafFold = Path()
  ..moveTo(0, 0)
  ..quadraticBezierTo(10, -12, 27, 0)
  ..quadraticBezierTo(12, -3, 0, 0);
final _leaf = Path()
  ..moveTo(0, 0)
  ..quadraticBezierTo(10, -12, 27, 0)
  ..quadraticBezierTo(10, 14, 0, 0);

// A broad cupped petal with a turned-back edge. Overlap progressively
// smaller petals to wind the blue folds into a tight spiral at the heart.
final _rosePetal = Path()
  ..moveTo(-26, 8)
  ..cubicTo(-32, -4, -26, -25, -13, -26)
  ..cubicTo(-4, -26, -4, -33, 9, -29)
  ..cubicTo(19, -26, 26, -14, 25, -5)
  ..cubicTo(17, -19, -17, -19, -26, 8);
final _roseFold = Path()
  ..moveTo(-25, -15)
  ..cubicTo(-20, -29, -12, -24, -4, -29)
  ..cubicTo(7, -35, 17, -26, 20, -20)
  ..cubicTo(6, -34, -12, -20, -25, -15);

void _blueRose(Canvas canvas) {
  final blue = Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xff9adfff),
        Color(0xff529eff),
        Color(0xff254dd1),
        Color(0xff112583),
      ],
    ).createShader(const Rect.fromLTRB(-32, -30, 32, -5));
  final rim = _ink(const Color(0xc0cef7ff));
  canvas.drawCircle(Offset.zero, 26, _ink(const Color(0xff183caa)));
  canvas.save();
  for (var i = 0; i < 13; i++) {
    canvas.drawPath(_rosePetal, blue);
    canvas.drawPath(_roseFold, rim);
    canvas.rotate(1.87);
    canvas.scale(i < 3 ? .97 : .83);
  }
  canvas.restore();
}

void _winter(Canvas canvas) {
  const pearl = Color(0xffe6f9ff);
  const gold = Color(0xffffd275);
  const red = Color(0xffdf3942);
  const green = Color(0xff3f987c);

  // The garland and its lights are part of the static picture.
  final garland = Path()
    ..moveTo(-120, -109)
    ..quadraticBezierTo(0, -68, 120, -109);
  canvas.drawPath(garland, _line(const Color(0xff092e2c), 16));
  for (var i = -20; i <= 20; i++) {
    final x = i * 6.0;
    final y = -88 - x * x / 700;
    final branch = Offset(x, y);
    final tilt = x < 0 ? 1.0 : -1.0;
    canvas.drawLine(branch, branch + Offset(tilt * 12, -12), _line(green, 3));
    canvas.drawLine(
      branch,
      branch + Offset(tilt * 10, 8),
      _line(const Color(0xff6eb295), 2.6),
    );
    canvas.drawLine(
      branch,
      branch + Offset(tilt * 15, -3),
      _line(const Color(0xff216f59), 3),
    );
  }
  for (var i = -3; i <= 3; i++) {
    final x = i * 30.0;
    final light = Offset(x, -88 - x * x / 700);
    final hue = i.isEven ? gold : red;
    canvas.drawCircle(
      light,
      14,
      Paint()
        ..shader = RadialGradient(
          colors: [hue, hue.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: light, radius: 14)),
    );
    canvas.drawCircle(light, 4.3, _ink(_mix(hue, Colors.white, .45)));
  }
  for (final side in [-1.0, 1.0]) {
    final x = side * 93;
    final center = Offset(x, side < 0 ? -54 : -48);
    final hue = side < 0 ? red : gold;
    canvas.drawLine(Offset(x, -92), center, _line(gold, 1.6));
    canvas.drawRect(
      Rect.fromCenter(
        center: center - const Offset(0, 17),
        width: 10,
        height: 8,
      ),
      _ink(gold),
    );
    canvas.drawCircle(
      center,
      16,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.4, -.5),
          radius: .8,
          colors: [
            _mix(hue, Colors.white, .65),
            hue,
            _mix(hue, Colors.black, .45),
          ],
          stops: const [0, .45, 1],
        ).createShader(Rect.fromCircle(center: center, radius: 16)),
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: center - const Offset(0, 5),
        width: 32,
        height: 17,
      ),
      0,
      math.pi,
      false,
      _line(pearl, 2),
    );
    _snowflake(canvas, Offset(side * 87, 76), 20);
    _snowflake(canvas, Offset(side * 48, 87), 8);
    _snowflake(canvas, Offset(side * 98, 16), 8);
  }
  final snow = Path()
    ..moveTo(-120, 86)
    ..quadraticBezierTo(-85, 109, -50, 104)
    ..cubicTo(5, 97, 15, 84, 58, 99)
    ..quadraticBezierTo(86, 107, 120, 88)
    ..lineTo(120, 120)
    ..lineTo(-120, 120)
    ..close();
  canvas.drawPath(snow, _ink(const Color(0xff96c6d9)));
  canvas.save();
  canvas.translate(0, 6);
  canvas.drawPath(snow, _ink(pearl));
  canvas.restore();
}

void _snowflake(Canvas canvas, Offset center, double radius) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(radius / 20);
  final ice = _line(const Color(0xffc7ecfa), 2.4);
  for (var i = 0; i < 6; i++) {
    canvas.drawLine(Offset.zero, const Offset(0, 20), ice);
    canvas.drawPath(
      Path()
        ..moveTo(-5, 15)
        ..lineTo(0, 10)
        ..lineTo(5, 15),
      ice,
    );
    canvas.rotate(math.pi / 3);
  }
  canvas.restore();
}
