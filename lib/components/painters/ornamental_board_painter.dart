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
    Color(0xffafc898),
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
  // Opposite sprays follow the rim, leaving the central four slots clear.
  for (var side = 0; side < 2; side++) {
    canvas.save();
    canvas.rotate(side * math.pi);
    for (var axis = 0; axis < 2; axis++) {
      canvas.save();
      if (axis == 1) {
        canvas.rotate(math.pi / 2);
        canvas.scale(1, -1);
      }
      canvas.drawPath(
        Path()
          ..moveTo(-94, -88)
          ..quadraticBezierTo(-19, -127, 70, -75),
        _line(const Color(0xffe6c889), 2),
      );
      for (var i = 0; i < 7; i++) {
        final t = i / 7;
        canvas.save();
        canvas.translate(-68 + 140 * t, -98 + 36 * t * t - 16 * t);
        canvas.rotate(i.isEven ? -.57 + t * .6 : .97);
        final leaf = Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(10, -11, 24, 0)
          ..quadraticBezierTo(8, 12, 0, 0);
        canvas.drawPath(
          leaf,
          _ink(i.isEven ? const Color(0xffbed592) : const Color(0xff79ad85)),
        );
        canvas.drawLine(
          Offset.zero,
          const Offset(19, 0),
          _line(const Color(0xffeff1b7), 1),
        );
        canvas.restore();
      }
      canvas.restore();
    }
    _blossom(
      canvas,
      const Offset(-83, -80),
      side == 0 ? 31 : 25,
      const Color(0xffe87987),
    );
    _blossom(canvas, const Offset(-49, -97), 16, const Color(0xffffc99c));
    _blossom(canvas, const Offset(-98, -43), 14, const Color(0xffffe2bf));
    _blossom(canvas, const Offset(86, -84), 18, const Color(0xffed96a0));
    canvas.restore();
  }
}

void _blossom(Canvas canvas, Offset center, double radius, Color tint) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(radius / 30);
  final petal = Path()
    ..moveTo(0, 1)
    ..cubicTo(-24, -18, -12, -36, 0, -28)
    ..cubicTo(12, -36, 24, -18, 0, 1);
  final paint = Paint()
    ..shader = LinearGradient(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      colors: [tint, const Color(0xfffff8e8)],
    ).createShader(petal.getBounds());
  for (var i = 0; i < 5; i++) {
    canvas.drawPath(petal, paint);
    canvas.drawPath(petal, _line(const Color(0x94fff6da), 1));
    canvas.drawLine(
      Offset.zero,
      const Offset(-3, -17),
      _line(const Color(0x70fff5ce), 1.6),
    );
    canvas.rotate(2 * math.pi / 5);
  }
  canvas.drawCircle(Offset.zero, 6, _ink(const Color(0xffa75632)));
  for (var i = 0; i < 8; i++) {
    canvas.drawCircle(
      Offset.fromDirection(i * math.pi / 4, 6),
      2,
      _ink(const Color(0xffffd276)),
    );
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
