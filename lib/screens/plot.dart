import 'dart:math' as math;

import 'package:flutter/material.dart';

class PlotSeries {
  final List<Offset> points;
  final Color color;
  final double width;
  final bool dashed;
  final String label;
  const PlotSeries(this.points, this.color, {this.width = 2, this.dashed = false, this.label = ''});
}

enum MarkerShape { cross, circle, dot }

class PlotMarker {
  final Offset at;
  final MarkerShape shape;
  final Color color;
  final double size;
  const PlotMarker(this.at, this.shape, this.color, {this.size = 6});
}

/// Simple line chart: axes, grid, optional log-x, horizontal/vertical guide lines and markers.
class LinePlot extends StatelessWidget {
  final List<PlotSeries> series;
  final List<PlotMarker> markers;
  final String xLabel, yLabel;
  final bool logX;
  final double? xMin, xMax, yMin, yMax;
  final List<double> hLines, vLines;
  final double height;
  final bool equalAspect; // for s-plane plots

  const LinePlot({
    super.key,
    required this.series,
    this.markers = const [],
    this.xLabel = '',
    this.yLabel = '',
    this.logX = false,
    this.xMin,
    this.xMax,
    this.yMin,
    this.yMax,
    this.hLines = const [],
    this.vLines = const [],
    this.height = 240,
    this.equalAspect = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _PlotPainter(this, scheme.onSurface, scheme.outlineVariant, Theme.of(context).textTheme.bodySmall!),
      ),
    );
  }
}

class _PlotPainter extends CustomPainter {
  final LinePlot p;
  final Color ink, grid;
  final TextStyle text;
  _PlotPainter(this.p, this.ink, this.grid, this.text);

  double _tx(double x) => p.logX ? math.log(math.max(x, 1e-300)) / math.ln10 : x;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 48.0, bottom = 34.0, top = 8.0, right = 10.0;
    final w = size.width - left - right, h = size.height - top - bottom;
    if (w <= 10 || h <= 10) return;

    // ranges
    final all = [for (final s in p.series) ...s.points, for (final m in p.markers) m.at]
        .where((o) => o.dx.isFinite && o.dy.isFinite && (!p.logX || o.dx > 0))
        .toList();
    var x0 = p.xMin ?? (all.isEmpty ? 0 : all.map((o) => o.dx).reduce(math.min));
    var x1 = p.xMax ?? (all.isEmpty ? 1 : all.map((o) => o.dx).reduce(math.max));
    var y0 = p.yMin ?? (all.isEmpty ? 0 : all.map((o) => o.dy).reduce(math.min));
    var y1 = p.yMax ?? (all.isEmpty ? 1 : all.map((o) => o.dy).reduce(math.max));
    for (final v in p.hLines) {
      if (p.yMin == null) y0 = math.min(y0, v);
      if (p.yMax == null) y1 = math.max(y1, v);
    }
    for (final v in p.vLines) {
      if (p.xMin == null && !p.logX) x0 = math.min(x0, v);
      if (p.xMax == null && !p.logX) x1 = math.max(x1, v);
    }
    var lx0 = _tx(x0), lx1 = _tx(x1);
    if ((lx1 - lx0).abs() < 1e-12) {
      lx0 -= 1;
      lx1 += 1;
    }
    if ((y1 - y0).abs() < 1e-12) {
      y0 -= 1;
      y1 += 1;
    }
    if (p.yMin == null || p.yMax == null) {
      final pad = (y1 - y0) * 0.08;
      if (p.yMin == null) y0 -= pad;
      if (p.yMax == null) y1 += pad;
    }
    if (p.equalAspect) {
      // same scale on both axes
      final sx = (lx1 - lx0) / w, sy = (y1 - y0) / h;
      if (sx > sy) {
        final c = (y0 + y1) / 2, half = sx * h / 2;
        y0 = c - half;
        y1 = c + half;
      } else {
        final c = (lx0 + lx1) / 2, half = sy * w / 2;
        lx0 = c - half;
        lx1 = c + half;
      }
    }
    Offset map(Offset o) => Offset(
          left + (_tx(o.dx) - lx0) / (lx1 - lx0) * w,
          top + (y1 - o.dy) / (y1 - y0) * h,
        );

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 0.7;
    final axisPaint = Paint()
      ..color = ink.withValues(alpha: 0.7)
      ..strokeWidth = 1;

    void label(String s, Offset at, {bool alignRight = false, bool center = false}) {
      final tp = TextPainter(text: TextSpan(text: s, style: text), textDirection: TextDirection.ltr)..layout();
      final dx = alignRight ? at.dx - tp.width : (center ? at.dx - tp.width / 2 : at.dx);
      tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
    }

    // y grid
    for (final v in _ticks(y0, y1, 5)) {
      final y = top + (y1 - v) / (y1 - y0) * h;
      canvas.drawLine(Offset(left, y), Offset(left + w, y), gridPaint);
      label(_fmt(v), Offset(left - 4, y), alignRight: true);
    }
    // x grid
    if (p.logX) {
      for (var e = lx0.floor(); e <= lx1.ceil(); e++) {
        for (final m in [1, 2, 5]) {
          final lv = e + math.log(m) / math.ln10;
          if (lv < lx0 - 1e-9 || lv > lx1 + 1e-9) continue;
          final x = left + (lv - lx0) / (lx1 - lx0) * w;
          canvas.drawLine(Offset(x, top), Offset(x, top + h), m == 1 ? axisPaint : gridPaint);
          if (m == 1) label(_fmt(math.pow(10, e).toDouble()), Offset(x, top + h + 10), center: true);
        }
      }
    } else {
      for (final v in _ticks(lx0, lx1, 6)) {
        final x = left + (v - lx0) / (lx1 - lx0) * w;
        canvas.drawLine(Offset(x, top), Offset(x, top + h), gridPaint);
        label(_fmt(v), Offset(x, top + h + 10), center: true);
      }
    }
    // zero axes
    if (y0 < 0 && y1 > 0) {
      final y = top + y1 / (y1 - y0) * h;
      canvas.drawLine(Offset(left, y), Offset(left + w, y), axisPaint);
    }
    if (!p.logX && lx0 < 0 && lx1 > 0) {
      final x = left + (-lx0) / (lx1 - lx0) * w;
      canvas.drawLine(Offset(x, top), Offset(x, top + h), axisPaint);
    }
    canvas.drawRect(Rect.fromLTWH(left, top, w, h), axisPaint..style = PaintingStyle.stroke);
    axisPaint.style = PaintingStyle.fill;

    // guide lines
    final guide = Paint()
      ..color = Colors.redAccent.withValues(alpha: 0.8)
      ..strokeWidth = 1;
    for (final v in p.hLines) {
      final y = top + (y1 - v) / (y1 - y0) * h;
      if (y >= top && y <= top + h) _dash(canvas, Offset(left, y), Offset(left + w, y), guide);
    }
    for (final v in p.vLines) {
      final x = left + (_tx(v) - lx0) / (lx1 - lx0) * w;
      if (x >= left && x <= left + w) _dash(canvas, Offset(x, top), Offset(x, top + h), guide);
    }

    // series
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(left, top, w, h));
    for (final s in p.series) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.width
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      final path = Path();
      var started = false;
      for (final o in s.points) {
        if (!o.dx.isFinite || !o.dy.isFinite || (p.logX && o.dx <= 0)) {
          started = false;
          continue;
        }
        final m = map(o);
        if (!started) {
          path.moveTo(m.dx, m.dy);
          started = true;
        } else {
          path.lineTo(m.dx, m.dy);
        }
      }
      if (s.dashed) {
        for (final metric in path.computeMetrics()) {
          var d = 0.0;
          while (d < metric.length) {
            canvas.drawPath(metric.extractPath(d, math.min(d + 6, metric.length)), paint);
            d += 10;
          }
        }
      } else {
        canvas.drawPath(path, paint);
      }
    }
    for (final mk in p.markers) {
      final c = map(mk.at);
      final paint = Paint()
        ..color = mk.color
        ..strokeWidth = 2
        ..style = mk.shape == MarkerShape.dot ? PaintingStyle.fill : PaintingStyle.stroke;
      switch (mk.shape) {
        case MarkerShape.cross:
          canvas.drawLine(c + Offset(-mk.size, -mk.size), c + Offset(mk.size, mk.size), paint);
          canvas.drawLine(c + Offset(-mk.size, mk.size), c + Offset(mk.size, -mk.size), paint);
        case MarkerShape.circle:
        case MarkerShape.dot:
          canvas.drawCircle(c, mk.size, paint);
      }
    }
    canvas.restore();

    // axis titles
    if (p.xLabel.isNotEmpty) label(p.xLabel, Offset(left + w, size.height - 6), alignRight: true);
    if (p.yLabel.isNotEmpty) label(p.yLabel, Offset(left + 4, top + 8));
  }

  void _dash(Canvas c, Offset a, Offset b, Paint paint) {
    final len = (b - a).distance;
    final dir = (b - a) / len;
    for (var d = 0.0; d < len; d += 9) {
      c.drawLine(a + dir * d, a + dir * math.min(d + 5, len), paint);
    }
  }

  static List<double> _ticks(double a, double b, int target) {
    final span = b - a;
    if (span <= 0 || !span.isFinite) return const [];
    final raw = span / target;
    final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final norm = raw / mag;
    final step = (norm < 1.5 ? 1 : norm < 3 ? 2 : norm < 7 ? 5 : 10) * mag;
    final out = <double>[];
    for (var v = (a / step).ceil() * step; v <= b + step * 1e-6; v += step) {
      out.add(v.abs() < step * 1e-9 ? 0 : v);
    }
    return out;
  }

  static String _fmt(double v) {
    final a = v.abs();
    if (a == 0) return '0';
    if (a >= 1000 || a < 0.01) return v.toStringAsExponential(0);
    if (a >= 10) return v.toStringAsFixed(0);
    if (a >= 1) return v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
    return v.toStringAsFixed(2);
  }

  @override
  bool shouldRepaint(covariant _PlotPainter old) => true;
}
