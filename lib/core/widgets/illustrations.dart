import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'motion.dart';

/// Product name shown in the wordmark, splash and window title.
const kAppName = 'Taskly';

/// The app mark: a gradient tile with a check, used on auth, splash and the sidebar.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 40, this.glow = false});
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: glow ? [BoxShadow(color: AppColors.brand.withValues(alpha: 0.45), blurRadius: size * 0.6, offset: Offset(0, size * 0.18))] : null,
      ),
      child: CustomPaint(painter: _LogoPainter()),
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final check = Path()
      ..moveTo(s * 0.27, s * 0.52)
      ..lineTo(s * 0.43, s * 0.67)
      ..lineTo(s * 0.73, s * 0.35);
    canvas.drawPath(
      check,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.11
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(Offset(s * 0.80, s * 0.20), s * 0.055, Paint()..color = Colors.white.withValues(alpha: 0.85));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Wordmark: logo + product name.
class AppWordmark extends StatelessWidget {
  const AppWordmark({super.key, this.size = 34, this.light = false});
  final double size;
  final bool light;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      AppLogo(size: size),
      SizedBox(width: size * 0.3),
      Text(
        kAppName,
        style: TextStyle(
          fontSize: size * 0.62,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.6,
          color: light ? Colors.white : context.colors.onSurface,
        ),
      ),
    ]);
  }
}

/// Which spot illustration an empty/error state shows.
enum Spot { tasks, workspace, lists, search, noResults, offline, comments, deleted, subtasks }

/// Small animated illustration for empty, error and onboarding states.
class SpotIllustration extends StatefulWidget {
  const SpotIllustration(this.spot, {super.key, this.size = 180});
  final Spot spot;
  final double size;

  @override
  State<SpotIllustration> createState() => _SpotIllustrationState();
}

class _SpotIllustrationState extends State<SpotIllustration> with SingleTickerProviderStateMixin, LoopingAnimation {
  @override
  Duration get loopDuration => const Duration(milliseconds: 3200);

  @override
  Widget build(BuildContext context) {
    final palette = _Palette.of(context);
    return SizedBox(
      width: widget.size,
      height: widget.size * 0.8,
      child: AnimatedBuilder(
        animation: loop,
        builder: (context, _) => CustomPaint(
          painter: _SpotPainter(widget.spot, Curves.easeInOut.transform(loop.value), palette),
        ),
      ),
    );
  }
}

class _Palette {
  const _Palette({required this.primary, required this.paper, required this.ink, required this.line, required this.halo, required this.dark});

  factory _Palette.of(BuildContext context) {
    final dark = context.isDark;
    return _Palette(
      primary: context.colors.primary,
      paper: dark ? const Color(0xFF24253A) : Colors.white,
      ink: dark ? const Color(0xFF3A3B57) : const Color(0xFFE3E2F1),
      line: dark ? const Color(0xFF4A4B6B) : const Color(0xFFCFCDE6),
      halo: context.colors.primary.withValues(alpha: dark ? 0.16 : 0.09),
      dark: dark,
    );
  }

  final Color primary;
  final Color paper;
  final Color ink;
  final Color line;
  final Color halo;
  final bool dark;
}

class _SpotPainter extends CustomPainter {
  _SpotPainter(this.spot, this.t, this.p);

  final Spot spot;
  final double t; // 0..1, eased, ping-pongs
  final _Palette p;

  late Canvas _c;

  Paint _fill(Color c) => Paint()..color = c;
  Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Shader _grad(Rect r, [Gradient g = AppColors.brandGradient]) => g.createShader(r);

  void _card(Rect r, {double radius = 12, Color? color, bool shadow = true}) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(radius));
    if (shadow) {
      _c.drawRRect(
        rr.shift(const Offset(0, 5)),
        Paint()
          ..color = (p.dark ? Colors.black : const Color(0xFF3B2F8F)).withValues(alpha: p.dark ? 0.35 : 0.10)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }
    _c.drawRRect(rr, _fill(color ?? p.paper));
  }

  void _bar(double x, double y, double w, {double h = 6, Color? color}) =>
      _c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(h / 2)), _fill(color ?? p.ink));

  void _sparkle(Offset o, double r, Color color) {
    final path = Path()
      ..moveTo(o.dx, o.dy - r)
      ..quadraticBezierTo(o.dx, o.dy, o.dx + r, o.dy)
      ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + r)
      ..quadraticBezierTo(o.dx, o.dy, o.dx - r, o.dy)
      ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - r)
      ..close();
    _c.drawPath(path, _fill(color));
  }

  void _badge(Offset o, double r, IconData icon, {Gradient gradient = AppColors.brandGradient}) {
    final rect = Rect.fromCircle(center: o, radius: r);
    _c.drawCircle(
      o + const Offset(0, 4),
      r,
      Paint()
        ..color = AppColors.brand.withValues(alpha: 0.30)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    _c.drawCircle(o, r, Paint()..shader = _grad(rect, gradient));
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: r * 1.15, color: Colors.white),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(_c, o - Offset(tp.width / 2, tp.height / 2));
  }

  void _checkbox(Offset o, bool checked) {
    final r = Rect.fromCenter(center: o, width: 12, height: 12);
    if (checked) {
      _c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), Paint()..shader = _grad(r));
      _c.drawPath(
        Path()
          ..moveTo(o.dx - 3, o.dy)
          ..lineTo(o.dx - 0.8, o.dy + 2.4)
          ..lineTo(o.dx + 3.4, o.dy - 2.4),
        _stroke(Colors.white, 1.8),
      );
    } else {
      _c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), _stroke(p.line, 1.6));
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    _c = canvas;
    final scale = size.width / 200;
    canvas.save();
    canvas.scale(scale);

    // Halo + orbit dots, shared by every spot.
    canvas.drawCircle(const Offset(100, 82), 64, _fill(p.halo));
    canvas.drawCircle(const Offset(100, 82), 76, _stroke(p.primary.withValues(alpha: 0.10), 1.2));
    final orbit = t * math.pi * 2;
    canvas.drawCircle(Offset(100 + 76 * math.cos(orbit), 82 + 76 * math.sin(orbit)), 3, _fill(AppColors.pink.withValues(alpha: 0.7)));
    canvas.drawCircle(Offset(100 + 76 * math.cos(orbit + math.pi), 82 + 76 * math.sin(orbit + math.pi)), 2.4, _fill(AppColors.sky.withValues(alpha: 0.8)));

    final bob = Offset(0, -4 + 8 * t);
    canvas.save();
    canvas.translate(bob.dx, bob.dy);
    switch (spot) {
      case Spot.tasks:
        _tasks();
      case Spot.subtasks:
        _subtasks();
      case Spot.workspace:
        _workspace();
      case Spot.lists:
        _lists();
      case Spot.search:
        _search(false);
      case Spot.noResults:
        _search(true);
      case Spot.offline:
        _offline();
      case Spot.comments:
        _comments();
      case Spot.deleted:
        _deleted();
    }
    canvas.restore();

    // Twinkles drift opposite to the bob for depth.
    _sparkle(Offset(38, 40 + 6 * t), 6 + 2 * t, AppColors.amber.withValues(alpha: 0.9));
    _sparkle(Offset(166, 118 - 6 * t), 5 + 2 * (1 - t), p.primary.withValues(alpha: 0.7));
    _sparkle(Offset(160, 30 + 4 * (1 - t)), 3.5, AppColors.pink.withValues(alpha: 0.7));
    canvas.restore();
  }

  void _tasks() {
    // Clipboard
    _card(const Rect.fromLTWH(62, 28, 76, 98), radius: 14);
    final clip = const Rect.fromLTWH(84, 21, 32, 14);
    _c.drawRRect(RRect.fromRectAndRadius(clip, const Radius.circular(7)), Paint()..shader = _grad(clip));
    for (var i = 0; i < 4; i++) {
      final y = 52.0 + i * 17;
      _checkbox(Offset(78, y), i < 2);
      _bar(90, y - 3, i == 3 ? 24 : 36 - i * 4.0, color: i < 2 ? p.primary.withValues(alpha: 0.35) : p.ink);
    }
    _badge(const Offset(136, 116), 15, Icons.add_rounded);
  }

  void _subtasks() {
    _card(const Rect.fromLTWH(48, 38, 104, 26), radius: 10);
    _checkbox(const Offset(62, 51), true);
    _bar(74, 48, 52, color: p.primary.withValues(alpha: 0.35));
    _c.drawPath(
      Path()
        ..moveTo(64, 66)
        ..lineTo(64, 104)
        ..lineTo(76, 104)
        ..moveTo(64, 84)
        ..lineTo(76, 84),
      _stroke(p.line, 2),
    );
    _card(const Rect.fromLTWH(78, 74, 76, 20), radius: 8);
    _checkbox(const Offset(90, 84), false);
    _bar(100, 81, 38);
    _card(const Rect.fromLTWH(78, 96, 76, 20), radius: 8);
    _checkbox(const Offset(90, 106), false);
    _bar(100, 103, 30);
  }

  void _workspace() {
    // Three fanned cards = spaces.
    void tilted(double angle, Offset at, Gradient g) {
      _c.save();
      _c.translate(at.dx, at.dy);
      _c.rotate(angle);
      final r = const Rect.fromLTWH(-34, -40, 68, 80);
      _card(r, radius: 14);
      final head = const Rect.fromLTWH(-34, -40, 68, 22);
      _c.drawRRect(
        RRect.fromRectAndCorners(head, topLeft: const Radius.circular(14), topRight: const Radius.circular(14)),
        Paint()..shader = g.createShader(head),
      );
      _bar(-24, -6, 40);
      _bar(-24, 6, 30);
      _bar(-24, 18, 36);
      _c.restore();
    }

    tilted(-0.28, const Offset(74, 88), AppColors.oceanGradient);
    tilted(0.28, const Offset(126, 88), AppColors.sunsetGradient);
    tilted(0, const Offset(100, 78), AppColors.brandGradient);
    _badge(const Offset(132, 124), 14, Icons.rocket_launch_rounded, gradient: AppColors.mintGradient);
  }

  void _lists() {
    _card(const Rect.fromLTWH(46, 30, 108, 96), radius: 14);
    const colors = [AppColors.brand, AppColors.pink, AppColors.sky, AppColors.mint];
    for (var i = 0; i < 4; i++) {
      final y = 50.0 + i * 19;
      _c.drawCircle(Offset(62, y), 4.5, _fill(colors[i]));
      _bar(74, y - 3, 62 - i * 8.0);
    }
    _badge(const Offset(150, 118), 15, Icons.playlist_add_rounded);
  }

  void _search(bool empty) {
    _card(const Rect.fromLTWH(44, 34, 92, 74), radius: 12);
    for (var i = 0; i < 3; i++) {
      final y = 52.0 + i * 16;
      _c.drawCircle(Offset(58, y + 3), 4, _fill(empty ? p.ink : AppColors.accents[i]));
      _bar(68, y, 52 - i * 10.0);
    }
    // Magnifier
    const center = Offset(128, 92);
    _c.drawCircle(center, 22, _fill(p.paper.withValues(alpha: 0.65)));
    _c.drawCircle(center, 22, Paint()
      ..shader = _grad(Rect.fromCircle(center: center, radius: 24))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6);
    _c.drawLine(center + const Offset(16, 16), center + const Offset(32, 32), Paint()
      ..shader = _grad(Rect.fromCircle(center: center, radius: 34))
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round);
    if (empty) {
      _c.drawLine(center + const Offset(-7, -7), center + const Offset(7, 7), _stroke(AppColors.coral, 3.5));
      _c.drawLine(center + const Offset(7, -7), center + const Offset(-7, 7), _stroke(AppColors.coral, 3.5));
    } else {
      _sparkle(center, 7, AppColors.amber);
    }
  }

  void _offline() {
    // Cloud
    final cloud = Path()
      ..addOval(const Rect.fromLTWH(52, 56, 48, 44))
      ..addOval(const Rect.fromLTWH(76, 38, 56, 56))
      ..addOval(const Rect.fromLTWH(112, 58, 40, 40))
      ..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(62, 72, 82, 28), const Radius.circular(14)));
    _c.drawPath(
      cloud.shift(const Offset(0, 5)),
      Paint()
        ..color = (p.dark ? Colors.black : const Color(0xFF3B2F8F)).withValues(alpha: p.dark ? 0.35 : 0.10)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    _c.drawPath(cloud, _fill(p.paper));
    // Broken plug line
    _c.drawPath(
      Path()
        ..moveTo(82, 112)
        ..lineTo(92, 104)
        ..lineTo(100, 114)
        ..lineTo(110, 104)
        ..lineTo(120, 112),
      _stroke(p.line, 3),
    );
    _c.drawCircle(const Offset(88, 76), 3.2, _fill(p.line));
    _c.drawCircle(const Offset(114, 76), 3.2, _fill(p.line));
    _c.drawArc(const Rect.fromLTWH(92, 82, 18, 12), math.pi * 1.15, math.pi * 0.7, false, _stroke(p.line, 2.6));
    _badge(const Offset(146, 46), 13, Icons.priority_high_rounded, gradient: AppColors.sunsetGradient);
  }

  void _comments() {
    void bubble(Rect r, bool mine) {
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(16));
      _c.drawRRect(
        rr.shift(const Offset(0, 5)),
        Paint()
          ..color = (p.dark ? Colors.black : const Color(0xFF3B2F8F)).withValues(alpha: p.dark ? 0.35 : 0.10)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      final paint = mine ? (Paint()..shader = _grad(r)) : _fill(p.paper);
      _c.drawRRect(rr, paint);
      final tail = mine
          ? (Path()
            ..moveTo(r.right - 22, r.bottom - 2)
            ..lineTo(r.right - 6, r.bottom + 10)
            ..lineTo(r.right - 10, r.bottom - 4))
          : (Path()
            ..moveTo(r.left + 16, r.bottom - 2)
            ..lineTo(r.left + 6, r.bottom + 10)
            ..lineTo(r.left + 26, r.bottom - 2));
      _c.drawPath(tail, paint);
    }

    bubble(const Rect.fromLTWH(42, 36, 86, 40), false);
    _bar(54, 49, 54);
    _bar(54, 60, 36);
    bubble(const Rect.fromLTWH(84, 84, 76, 34), true);
    for (var i = 0; i < 3; i++) {
      final lift = math.sin((t + i * 0.25) * math.pi * 2) * 2;
      _c.drawCircle(Offset(106 + i * 14, 101 + lift), 3.6, _fill(Colors.white));
    }
  }

  void _deleted() {
    final body = const Rect.fromLTWH(70, 52, 60, 70);
    _card(body, radius: 12);
    final lid = const Rect.fromLTWH(62, 40, 76, 12);
    _c.drawRRect(RRect.fromRectAndRadius(lid, const Radius.circular(6)), Paint()..shader = _grad(lid, AppColors.sunsetGradient));
    _c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(88, 32, 24, 10), const Radius.circular(5)), _fill(p.line));
    for (var i = 0; i < 3; i++) {
      _bar(82 + i * 15.0, 64, 5, h: 46, color: p.ink);
    }
  }

  @override
  bool shouldRepaint(covariant _SpotPainter old) => old.t != t || old.spot != spot || old.p.dark != p.dark || old.p.primary != p.primary;
}

/// Big hero artwork for the auth screens: a floating mini product UI.
class HeroBoardIllustration extends StatefulWidget {
  const HeroBoardIllustration({super.key, this.width = 420});
  final double width;

  @override
  State<HeroBoardIllustration> createState() => _HeroBoardIllustrationState();
}

class _HeroBoardIllustrationState extends State<HeroBoardIllustration> with SingleTickerProviderStateMixin, LoopingAnimation {
  @override
  Duration get loopDuration => const Duration(seconds: 5);

  @override
  Widget build(BuildContext context) {
    final w = widget.width;
    final h = w * 0.78;
    return SizedBox(
      width: w,
      height: h,
      child: AnimatedBuilder(
        animation: loop,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(loop.value);
          Offset float(double phase, double amp) => Offset(0, math.sin((t + phase) * math.pi) * amp - amp / 2);
          return Stack(clipBehavior: Clip.none, children: [
            // Main board window
            Positioned(
              left: w * 0.06,
              top: h * 0.12,
              child: Transform.translate(offset: float(0, 6), child: _GlassBoard(width: w * 0.78)),
            ),
            // Progress card
            Positioned(
              right: 0,
              top: h * 0.02,
              child: Transform.translate(offset: float(0.5, 10), child: _ProgressCard(size: w * 0.3, progress: 0.62 + 0.1 * t)),
            ),
            // Team card
            Positioned(
              left: 0,
              bottom: h * 0.02,
              child: Transform.translate(offset: float(0.25, 9), child: _TeamCard(width: w * 0.42)),
            ),
            // Done toast
            Positioned(
              right: w * 0.04,
              bottom: h * 0.12,
              child: Transform.translate(offset: float(0.75, 8), child: const _DoneToast()),
            ),
          ]);
        },
      ),
    );
  }
}

BoxDecoration _glass({double radius = 18, double opacity = 0.16}) => BoxDecoration(
      color: Colors.white.withValues(alpha: opacity),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
      boxShadow: [BoxShadow(color: const Color(0xFF1B0F5E).withValues(alpha: 0.25), blurRadius: 30, offset: const Offset(0, 14))],
    );

class _GlassBoard extends StatelessWidget {
  const _GlassBoard({required this.width});
  final double width;

  @override
  Widget build(BuildContext context) {
    Widget line(double w, [double o = 0.55]) => Container(
          width: w,
          height: 6,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: o), borderRadius: BorderRadius.circular(3)),
        );
    Widget card(Color tag, double w1, double w2) => Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(10)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 22, height: 5, decoration: BoxDecoration(color: tag, borderRadius: BorderRadius.circular(3))),
            const SizedBox(height: 7),
            Container(width: w1, height: 5, decoration: BoxDecoration(color: const Color(0xFFD9D6EE), borderRadius: BorderRadius.circular(3))),
            const SizedBox(height: 5),
            Container(width: w2, height: 5, decoration: BoxDecoration(color: const Color(0xFFE9E7F5), borderRadius: BorderRadius.circular(3))),
          ]),
        );
    final col = (width - 54) / 3;
    Widget column(String label, Color c, List<Widget> cards) => SizedBox(
          width: col,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Flexible(child: line(col * 0.5, 0.75)),
            ]),
            const SizedBox(height: 10),
            ...cards,
          ]),
        );
    return Container(
      width: width,
      padding: const EdgeInsets.all(14),
      decoration: _glass(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          for (final c in const [Color(0xFFFF6B6B), Color(0xFFFFC145), Color(0xFF3DDC97)])
            Container(margin: const EdgeInsets.only(right: 5), width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 10),
          line(width * 0.25, 0.7),
        ]),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          column('To do', const Color(0xFFCBD5E1), [card(AppColors.pink, col * 0.7, col * 0.45), card(AppColors.amber, col * 0.6, col * 0.5)]),
          const SizedBox(width: 10),
          column('Doing', AppColors.sky, [card(AppColors.sky, col * 0.75, col * 0.4)]),
          const SizedBox(width: 10),
          column('Done', AppColors.mint, [card(AppColors.mint, col * 0.55, col * 0.6), card(AppColors.violet, col * 0.7, col * 0.35)]),
        ]),
      ]),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.size, required this.progress});
  final double size;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      padding: const EdgeInsets.all(14),
      decoration: _glass(opacity: 0.2),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox.square(
          dimension: size * 0.52,
          child: Stack(alignment: Alignment.center, children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: progress,
                strokeWidth: 7,
                strokeCap: StrokeCap.round,
                color: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.2),
              ),
            ),
            Text('${(progress * 100).round()}%',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.12)),
          ]),
        ),
        const SizedBox(height: 10),
        Text('Sprint goal', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _TeamCard extends StatelessWidget {
  const _TeamCard({required this.width});
  final double width;

  @override
  Widget build(BuildContext context) {
    const colors = [Color(0xFFFFB86B), Color(0xFF6EE7B7), Color(0xFF93C5FD), Color(0xFFF9A8D4)];
    const initials = ['AK', 'RS', 'MJ', 'PN'];
    return Container(
      width: width,
      padding: const EdgeInsets.all(12),
      decoration: _glass(opacity: 0.2),
      child: Row(children: [
        SizedBox(
          width: 26.0 * 3 + 20,
          height: 30,
          child: Stack(children: [
            for (var i = 0; i < 4; i++)
              Positioned(
                left: i * 22.0,
                child: Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: colors[i], shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                  child: Text(initials[i], style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF2B2160))),
                ),
              ),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('4 online', maxLines: 1, softWrap: false, overflow: TextOverflow.fade, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
            const SizedBox(height: 4),
            Container(height: 5, width: width * 0.3, decoration: BoxDecoration(color: Colors.white54, borderRadius: BorderRadius.circular(3))),
          ]),
        ),
      ]),
    );
  }
}

class _DoneToast extends StatelessWidget {
  const _DoneToast();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: const Color(0xFF1B0F5E).withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 26,
          height: 26,
          decoration: const BoxDecoration(gradient: AppColors.mintGradient, shape: BoxShape.circle),
          child: const Icon(Icons.check_rounded, color: Colors.white, size: 17),
        ),
        const SizedBox(width: 8),
        const Text('Task completed', style: TextStyle(color: Color(0xFF1C1B2E), fontWeight: FontWeight.w700, fontSize: 12)),
      ]),
    );
  }
}

/// Slowly drifting gradient blobs behind hero sections.
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({super.key, this.child, this.gradient = AppColors.brandGradient});
  final Widget? child;
  final Gradient gradient;

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground> with SingleTickerProviderStateMixin, LoopingAnimation {
  @override
  Duration get loopDuration => const Duration(seconds: 9);

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(gradient: widget.gradient),
      child: AnimatedBuilder(
        animation: loop,
        child: widget.child,
        builder: (context, child) => CustomPaint(
          painter: _AuroraPainter(Curves.easeInOut.transform(loop.value)),
          child: child,
        ),
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    void blob(Offset c, double r, Color color) => canvas.drawCircle(
          c,
          r,
          Paint()
            ..color = color
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.55),
        );
    final w = size.width, h = size.height;
    blob(Offset(w * (0.15 + 0.1 * t), h * (0.2 + 0.05 * t)), w * 0.32, const Color(0xFF38BDF8).withValues(alpha: 0.35));
    blob(Offset(w * (0.9 - 0.12 * t), h * (0.75 - 0.08 * t)), w * 0.36, const Color(0xFFF472B6).withValues(alpha: 0.38));
    blob(Offset(w * (0.6 + 0.08 * t), h * (0.15 + 0.1 * t)), w * 0.22, const Color(0xFFFBBF24).withValues(alpha: 0.18));
    // Fine dot grid for texture.
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.08);
    for (double x = 16; x < w; x += 28) {
      for (double y = 16; y < h; y += 28) {
        canvas.drawCircle(Offset(x, y), 1.1, dot);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter old) => old.t != t;
}
