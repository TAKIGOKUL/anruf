import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'ui.dart';

enum LenaMood { idle, talking, listening, thinking }

/// Lena's animated face: she breathes and blinks when idle, moves her mouth
/// while she speaks, tilts her head and shows a pulsing ring while she
/// listens, and looks up while she thinks. Drawn with a painter, no assets.
class LenaAvatar extends StatefulWidget {
  final double size;
  final LenaMood mood;
  const LenaAvatar({super.key, this.size = 56, this.mood = LenaMood.idle});
  @override
  State<LenaAvatar> createState() => _LenaAvatarState();
}

class _LenaAvatarState extends State<LenaAvatar> with SingleTickerProviderStateMixin {
  // One long-running clock; every motion is a function of elapsed time.
  late final AnimationController _clock = AnimationController(vsync: this, duration: const Duration(seconds: 60))..repeat();
  final _rng = Random();
  double _nextBlink = 2.5, _blinkStart = -1;
  double _mouth = 0, _mouthTarget = 0, _lastMouthChange = 0;

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _clock,
      builder: (_, _) {
        final t = _clock.lastElapsedDuration == null ? 0.0 : _clock.lastElapsedDuration!.inMicroseconds / 1e6;
        // blinking every 2.5–5.5 s
        if (t >= _nextBlink) {
          _blinkStart = t;
          _nextBlink = t + 2.5 + _rng.nextDouble() * 3;
        }
        final bt = t - _blinkStart;
        final blink = (bt >= 0 && bt < 0.16) ? 1 - (sin(bt / 0.16 * pi)).abs() : 1.0;
        // mouth: new random target ~9 times a second while talking
        if (widget.mood == LenaMood.talking) {
          if (t - _lastMouthChange > 0.11) {
            _mouthTarget = 0.25 + _rng.nextDouble() * 0.75;
            if (_rng.nextDouble() < 0.18) _mouthTarget = 0.05; // short closures between syllables
            _lastMouthChange = t;
          }
        } else {
          _mouthTarget = 0;
        }
        _mouth += (_mouthTarget - _mouth) * 0.35;
        return CustomPaint(
          size: Size.square(widget.size),
          painter: _FacePainter(t: t, mood: widget.mood, blink: blink, mouth: _mouth),
        );
      },
    ),
  );
}

class _FacePainter extends CustomPainter {
  final double t, blink, mouth;
  final LenaMood mood;
  _FacePainter({required this.t, required this.mood, required this.blink, required this.mouth});

  static const _skin = Color(0xFFF6CFAE);
  static const _hair = Color(0xFF5A3726);
  static const _hairHi = Color(0xFF7A4B33);
  static const _lips = Color(0xFFC9575A);
  static const _ink = Color(0xFF2B1F18);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s / 2);

    // background disc
    canvas.drawCircle(c, s / 2, Paint()..color = C.amber);

    // listening: soft green rings pulse out from the edge
    if (mood == LenaMood.listening) {
      for (final d in [0.0, 0.5]) {
        final p = (t * 0.9 + d) % 1;
        canvas.drawCircle(
          c,
          s * (0.44 + 0.06 * p),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * 0.035
            ..color = C.green.withValues(alpha: (1 - p) * 0.8),
        );
      }
    }

    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: s / 2)));

    // gentle breathing bob; a tilt when listening; slight nods while talking
    final bob = sin(t * 2.1) * s * 0.012 + (mood == LenaMood.talking ? sin(t * 7.3) * s * 0.008 : 0);
    final tilt = mood == LenaMood.listening ? 0.12 + sin(t * 1.5) * 0.02 : sin(t * 0.8) * 0.025;
    canvas.translate(c.dx, c.dy + s * 0.06 + bob);
    canvas.rotate(tilt);

    // neck and shoulders
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, s * 0.33), width: s * 0.17, height: s * 0.2), Radius.circular(s * 0.05)),
      Paint()..color = _skin.withValues(alpha: 0.95),
    );
    canvas.drawOval(Rect.fromCenter(center: Offset(0, s * 0.56), width: s * 0.9, height: s * 0.42), Paint()..color = const Color(0xFF3E6E73));

    // hair behind the head
    canvas.drawOval(Rect.fromCenter(center: Offset(0, -s * 0.02), width: s * 0.62, height: s * 0.7), Paint()..color = _hair);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, s * 0.14), width: s * 0.62, height: s * 0.36), Radius.circular(s * 0.12)),
      Paint()..color = _hair,
    );

    // face
    final face = Rect.fromCenter(center: Offset(0, s * 0.0), width: s * 0.46, height: s * 0.54);
    canvas.drawOval(face, Paint()..color = _skin);

    // fringe
    final fringe = Path()
      ..moveTo(-s * 0.25, -s * 0.06)
      ..quadraticBezierTo(-s * 0.24, -s * 0.31, 0, -s * 0.3)
      ..quadraticBezierTo(s * 0.25, -s * 0.31, s * 0.25, -s * 0.04)
      ..quadraticBezierTo(s * 0.12, -s * 0.2, -s * 0.04, -s * 0.17)
      ..quadraticBezierTo(-s * 0.16, -s * 0.15, -s * 0.25, -s * 0.06)
      ..close();
    canvas.drawPath(fringe, Paint()..color = _hair);
    canvas.drawPath(
      Path()
        ..moveTo(-s * 0.1, -s * 0.27)
        ..quadraticBezierTo(s * 0.05, -s * 0.29, s * 0.16, -s * 0.2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.018
        ..strokeCap = StrokeCap.round
        ..color = _hairHi,
    );

    // eyes (look up-right while thinking; follow a slow drift otherwise)
    final look = mood == LenaMood.thinking ? Offset(s * 0.018, -s * 0.02) : Offset(sin(t * 0.6) * s * 0.008, 0);
    for (final x in [-s * 0.095, s * 0.095]) {
      final eye = Offset(x, -s * 0.01);
      final h = s * 0.055 * blink.clamp(0.08, 1.0);
      canvas.drawOval(Rect.fromCenter(center: eye, width: s * 0.075, height: h), Paint()..color = Colors.white);
      if (blink > 0.3) {
        canvas.drawCircle(eye + look, s * 0.022, Paint()..color = _ink);
        canvas.drawCircle(eye + look + Offset(s * 0.007, -s * 0.007), s * 0.006, Paint()..color = Colors.white);
      }
      // brows lift a little when she listens or talks
      final lift = (mood == LenaMood.listening ? -s * 0.012 : 0) + (mood == LenaMood.talking ? sin(t * 3) * s * 0.004 : 0);
      canvas.drawLine(
        Offset(x - s * 0.04, -s * 0.07 + lift),
        Offset(x + s * 0.04, -s * 0.078 + lift),
        Paint()
          ..strokeWidth = s * 0.016
          ..strokeCap = StrokeCap.round
          ..color = _hair,
      );
    }

    // cheeks
    for (final x in [-s * 0.14, s * 0.14]) {
      canvas.drawCircle(Offset(x, s * 0.07), s * 0.035, Paint()..color = const Color(0x33E5484D));
    }

    // mouth: a smile at rest, an opening that follows the voice while talking
    final my = s * 0.135;
    final w = s * (0.11 - 0.02 * mouth);
    if (mouth < 0.06) {
      canvas.drawPath(
        Path()
          ..moveTo(-w / 2, my)
          ..quadraticBezierTo(0, my + s * 0.04, w / 2, my),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.018
          ..strokeCap = StrokeCap.round
          ..color = _lips,
      );
    } else {
      final h = s * 0.075 * mouth;
      final r = Rect.fromCenter(center: Offset(0, my + h * 0.3), width: w, height: h + s * 0.012);
      canvas.drawOval(r, Paint()..color = const Color(0xFF6B2230));
      canvas.drawOval(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.012
          ..color = _lips,
      );
    }
    canvas.restore();

    // thinking: three dots in a little bubble
    if (mood == LenaMood.thinking) {
      for (var k = 0; k < 3; k++) {
        final a = (sin(t * 5 - k * 0.9) + 1) / 2;
        canvas.drawCircle(Offset(s * (0.7 + 0.09 * k), s * 0.16), s * 0.03, Paint()..color = C.bg.withValues(alpha: 0.35 + 0.6 * a));
      }
    }
  }

  @override
  bool shouldRepaint(_FacePainter old) => true;
}
