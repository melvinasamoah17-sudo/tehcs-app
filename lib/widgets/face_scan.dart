import 'dart:math' as math;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

enum FaceScanPhase { idle, scanning, processing, success, failed }

/// A turning wireframe face inside scan brackets, then a processing ring and a
/// tick. Decoration only: the phone does the real identity check.
class FaceScan extends StatefulWidget {
  final FaceScanPhase phase;
  final double size;
  const FaceScan({super.key, required this.phase, this.size = 220});

  static const green = Color(0xFF2ECC71);
  static const red = Color(0xFFFF6B60);

  @override
  State<FaceScan> createState() => _FaceScanState();
}

class _FaceScanState extends State<FaceScan>
    with SingleTickerProviderStateMixin {
  late final _loop =
      AnimationController(vsync: this, duration: const Duration(seconds: 4));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(FaceScan old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final moving = widget.phase == FaceScanPhase.scanning ||
        widget.phase == FaceScanPhase.processing;
    if (moving && !MediaQuery.disableAnimationsOf(context)) {
      if (!_loop.isAnimating) _loop.repeat();
    } else {
      _loop.stop();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Widget child = switch (widget.phase) {
      FaceScanPhase.processing => CustomPaint(
          key: const ValueKey('ring'), painter: _RingPainter(_loop)),
      FaceScanPhase.success => TweenAnimationBuilder<double>(
          key: const ValueKey('tick'),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
          builder: (_, t, __) => CustomPaint(painter: _TickPainter(t)),
        ),
      _ => CustomPaint(
          key: const ValueKey('face'),
          painter: _FacePainter(
            _loop,
            color: widget.phase == FaceScanPhase.failed
                ? FaceScan.red
                : FaceScan.green,
            scanning: widget.phase == FaceScanPhase.scanning,
          ),
        ),
    };
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: widget.size,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, if (current != null) current]),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _FacePainter extends CustomPainter {
  final Animation<double> loop;
  final Color color;
  final bool scanning;
  _FacePainter(this.loop, {required this.color, required this.scanning})
      : super(repaint: loop);

  static const _cols = 20, _rows = 26;

  static double _bump(double x, double width) =>
      math.exp(-(x * x) / (width * width));

  /// A point on the face. [u] runs ear to ear and [v] from forehead to chin,
  /// both -1 to 1. Returns x, y and depth.
  static (double, double, double) _surface(double u, double v) {
    final a = u * 1.4;
    final taper = v < 0
        ? math.pow(math.max(0, 1 - math.pow(-v, 2.8)), .5)
        : math.pow(math.max(0, 1 - math.pow(v, 2.3)), .62);
    final x = .74 * taper * math.sin(a);
    var z = .62 * math.cos(a) * math.sqrt(math.max(0, 1 - v * v * .8));
    // Nose: rises from between the eyes to the tip, then drops away.
    final bridge = v < .2 ? ((v + .25) / .45).clamp(0.0, 1.0) : _bump(v - .2, .07);
    z += .26 * bridge * _bump(u, .13);
    z -= .10 * _bump(u.abs() - .34, .17) * _bump(v + .14, .10); // eyes
    z += .05 * _bump(u.abs() - .32, .25) * _bump(v + .32, .07); // brows
    z += .06 * _bump(u, .24) * _bump(v - .48, .08); // lips
    z += .06 * _bump(u, .22) * _bump(v - .82, .12); // chin
    return (x, v, z);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final t = loop.value * 2 * math.pi;
    final yaw = scanning ? math.sin(t) * .6 : 0.0;
    final cosY = math.cos(yaw), sinY = math.sin(yaw);
    final scanY = scanning ? -math.cos(t * 2) : 2.0;

    (Offset, double) project(double u, double v) {
      final (x, y, z) = _surface(u, v);
      final rx = x * cosY + z * sinY;
      final rz = z * cosY - x * sinY;
      final scale = r * .76 * (1 + rz * .12);
      return (c + Offset(rx * scale, y * scale), rz);
    }

    // Mesh, grouped by brightness so each group is a single draw call.
    const levels = 5;
    final paths = List.generate(levels, (_) => Path());
    final grid = [
      for (var j = 0; j <= _rows; j++)
        [
          for (var i = 0; i <= _cols; i++)
            project(i / _cols * 2 - 1, (j / _rows * 2 - 1) * .985)
        ]
    ];
    for (var j = 0; j < _rows; j++) {
      final glow = _bump((j + .5) / _rows * 2 - 1 - scanY, .16);
      for (var i = 0; i < _cols; i++) {
        final (p, z) = grid[j][i];
        final (right, _) = grid[j][i + 1];
        final (down, _) = grid[j + 1][i];
        final e1 = right - p, e2 = down - p;
        if (e1.dx * e2.dy - e1.dy * e2.dx <= 0) continue; // facing away
        final light = ((z + .1) / .9).clamp(0.0, 1.0) * .65 + glow * .5;
        paths[(light * levels).floor().clamp(0, levels - 1)]
          ..moveTo(right.dx, right.dy)
          ..lineTo(p.dx, p.dy)
          ..lineTo(down.dx, down.dy);
      }
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = r * .008;
    for (var i = 0; i < levels; i++) {
      canvas.drawPath(
          paths[i], line..color = color.withValues(alpha: .14 + i * .17));
    }

    // Eyes, brows and mouth follow the surface so they turn with the face.
    void feature(int steps, (double, double) Function(double) at) {
      final path = Path();
      var pen = false;
      for (var i = 0; i <= steps; i++) {
        final (u, v) = at(i / steps);
        final (p, z) = project(u, v);
        if (z < .08) {
          pen = false;
          continue;
        }
        pen ? path.lineTo(p.dx, p.dy) : path.moveTo(p.dx, p.dy);
        pen = true;
      }
      canvas.drawPath(
          path,
          line
            ..color = color
            ..strokeWidth = r * .018);
    }

    for (final side in const [-1.0, 1.0]) {
      feature(24, (s) {
        final a = s * 2 * math.pi;
        return (side * .34 + .14 * math.cos(a), -.14 + .045 * math.sin(a));
      });
      feature(12, (s) {
        final k = s * 2 - 1;
        return (side * .34 + .19 * k, -.30 + .04 * k * k);
      });
    }
    feature(16, (s) {
      final k = s * 2 - 1;
      return (.25 * k, .48 - .015 * k * k);
    });
    feature(16, (s) {
      final k = s * 2 - 1;
      return (.25 * k, .56 - .09 * k * k);
    });

    // Corner brackets
    final box = Rect.fromCenter(center: c, width: r * 1.86, height: r * 1.86);
    final radius = r * .22, arm = r * .2;
    final brackets = Path()
      ..moveTo(box.left, box.top + radius + arm)
      ..lineTo(box.left, box.top + radius)
      ..arcToPoint(Offset(box.left + radius, box.top),
          radius: Radius.circular(radius))
      ..lineTo(box.left + radius + arm, box.top)
      ..moveTo(box.right - radius - arm, box.top)
      ..lineTo(box.right - radius, box.top)
      ..arcToPoint(Offset(box.right, box.top + radius),
          radius: Radius.circular(radius))
      ..lineTo(box.right, box.top + radius + arm)
      ..moveTo(box.right, box.bottom - radius - arm)
      ..lineTo(box.right, box.bottom - radius)
      ..arcToPoint(Offset(box.right - radius, box.bottom),
          radius: Radius.circular(radius))
      ..lineTo(box.right - radius - arm, box.bottom)
      ..moveTo(box.left + radius + arm, box.bottom)
      ..lineTo(box.left + radius, box.bottom)
      ..arcToPoint(Offset(box.left, box.bottom - radius),
          radius: Radius.circular(radius))
      ..lineTo(box.left, box.bottom - radius - arm);
    canvas.drawPath(
        brackets,
        line
          ..color = color
          ..strokeWidth = r * .03);
  }

  @override
  bool shouldRepaint(_FacePainter old) =>
      old.color != color || old.scanning != scanning;
}

/// A ring with a disc that appears to flip inside it.
class _RingPainter extends CustomPainter {
  final Animation<double> loop;
  _RingPainter(this.loop) : super(repaint: loop);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * .3;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * .07
      ..color = FaceScan.green;
    canvas.drawCircle(c, r, stroke);
    final turn = loop.value * 2 * math.pi * 4;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-.4 + turn / 8);
    final disc = Rect.fromCenter(
        center: Offset.zero,
        width: 2 * r * math.cos(turn).abs(),
        height: 2 * r);
    canvas.drawOval(
        disc, Paint()..color = FaceScan.green.withValues(alpha: .18));
    canvas.drawOval(disc, stroke..strokeWidth = r * .035);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RingPainter old) => false;
}

class _TickPainter extends CustomPainter {
  final double t;
  _TickPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * .3;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = r * .07
      ..color = FaceScan.green;
    canvas.drawCircle(
        c, r, Paint()..color = FaceScan.green.withValues(alpha: .15 * t));
    canvas.drawCircle(c, r, paint);
    final tick = Path()
      ..moveTo(c.dx - r * .42, c.dy + r * .02)
      ..lineTo(c.dx - r * .1, c.dy + r * .34)
      ..lineTo(c.dx + r * .46, c.dy - r * .3);
    final metric = tick.computeMetrics().first;
    canvas.drawPath(metric.extractPath(0, metric.length * t),
        paint..strokeWidth = r * .12);
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.t != t;
}

/// The face scan in a dark card, shown over the login screen.
class FaceScanDialog extends StatelessWidget {
  final ValueListenable<FaceScanPhase> phase;
  final VoidCallback onCancel;
  const FaceScanDialog(
      {super.key, required this.phase, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: const Color(0xFF101D3F),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: ValueListenableBuilder(
          valueListenable: phase,
          builder: (_, value, __) {
            final scanning = value == FaceScanPhase.scanning;
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                FaceScan(phase: value, size: 190),
                const SizedBox(height: 24),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    switch (value) {
                      FaceScanPhase.processing => 'Signing in',
                      FaceScanPhase.success => 'Welcome back',
                      _ => 'Scanning',
                    },
                    textAlign: TextAlign.center,
                    style: text.titleLarge?.copyWith(color: Colors.white),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: scanning ? onCancel : null,
                  style: TextButton.styleFrom(
                      foregroundColor: Colors.white70,
                      disabledForegroundColor: Colors.transparent),
                  child: const Text('Cancel'),
                ),
              ]),
            );
          },
        ),
      ),
    );
  }
}
