import 'dart:math' as math;

/// Small complex-number type for the simulators.
class Cx {
  final double re, im;
  const Cx(this.re, [this.im = 0]);
  static const zero = Cx(0, 0);
  Cx operator +(Cx o) => Cx(re + o.re, im + o.im);
  Cx operator -(Cx o) => Cx(re - o.re, im - o.im);
  Cx operator *(Cx o) => Cx(re * o.re - im * o.im, re * o.im + im * o.re);
  Cx operator /(Cx o) {
    final d = o.re * o.re + o.im * o.im;
    return Cx((re * o.re + im * o.im) / d, (im * o.re - re * o.im) / d);
  }

  Cx scale(double k) => Cx(re * k, im * k);
  double get abs => math.sqrt(re * re + im * im);
  double get arg => math.atan2(im, re);
  @override
  String toString() {
    String f(double v) => v.abs() < 5e-4 ? '0' : v.toStringAsFixed(3);
    if (im.abs() < 5e-4) return f(re);
    return '${f(re)} ${im >= 0 ? '+' : '-'} j${f(im.abs())}';
  }
}

/// Polynomial with coefficients in descending powers: [a_n, ..., a_1, a_0].
class Poly {
  final List<double> c;
  Poly(List<double> coeffs) : c = _trim(coeffs);

  static List<double> _trim(List<double> a) {
    var i = 0;
    while (i < a.length - 1 && a[i].abs() < 1e-14) {
      i++;
    }
    return a.isEmpty ? [0] : a.sublist(i);
  }

  int get degree => c.length - 1;
  bool get isZero => c.every((v) => v.abs() < 1e-14);

  Cx eval(Cx s) {
    var r = Cx.zero;
    for (final a in c) {
      r = r * s + Cx(a);
    }
    return r;
  }

  double evalReal(double s) {
    var r = 0.0;
    for (final a in c) {
      r = r * s + a;
    }
    return r;
  }

  Poly operator +(Poly o) {
    final n = math.max(c.length, o.c.length);
    final r = List<double>.filled(n, 0);
    for (var i = 0; i < c.length; i++) {
      r[n - c.length + i] += c[i];
    }
    for (var i = 0; i < o.c.length; i++) {
      r[n - o.c.length + i] += o.c[i];
    }
    return Poly(r);
  }

  Poly operator *(Poly o) {
    final r = List<double>.filled(c.length + o.c.length - 1, 0);
    for (var i = 0; i < c.length; i++) {
      for (var j = 0; j < o.c.length; j++) {
        r[i + j] += c[i] * o.c[j];
      }
    }
    return Poly(r);
  }

  Poly scale(double k) => Poly([for (final v in c) v * k]);

  /// All roots (Durand–Kerner).
  List<Cx> roots() {
    final n = degree;
    if (n < 1) return const [];
    final a0 = c[0];
    final a = [for (final v in c) v / a0];
    if (n == 1) return [Cx(-a[1])];
    if (n == 2) {
      final b = a[1], cc = a[2];
      final d = b * b - 4 * cc;
      if (d >= 0) {
        final sq = math.sqrt(d);
        return [Cx((-b + sq) / 2), Cx((-b - sq) / 2)];
      }
      final sq = math.sqrt(-d);
      return [Cx(-b / 2, sq / 2), Cx(-b / 2, -sq / 2)];
    }
    final p = Poly(a);
    var r = List<Cx>.generate(n, (k) {
      // start points spread on a circle
      final rad = 1 + a.skip(1).fold<double>(0, (m, v) => math.max(m, v.abs()));
      final ang = 2 * math.pi * k / n + 0.4;
      return Cx(rad * 0.5 * math.cos(ang), rad * 0.5 * math.sin(ang));
    });
    for (var it = 0; it < 800; it++) {
      var maxStep = 0.0;
      final next = <Cx>[];
      for (var i = 0; i < n; i++) {
        var den = const Cx(1);
        for (var j = 0; j < n; j++) {
          if (i != j) den = den * (r[i] - r[j]);
        }
        if (den.abs() < 1e-300) den = const Cx(1e-12, 1e-12);
        final step = p.eval(r[i]) / den;
        next.add(r[i] - step);
        maxStep = math.max(maxStep, step.abs());
      }
      r = next;
      if (maxStep < 1e-12) break;
    }
    return [for (final z in r) Cx(z.re, z.im.abs() < 1e-9 ? 0 : z.im)];
  }

  /// "1 3 2" -> s² + 3s + 2. Also accepts commas.
  static Poly? parse(String text) {
    final parts = text.trim().split(RegExp(r'[\s,;]+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return null;
    final v = <double>[];
    for (final p in parts) {
      final d = double.tryParse(p);
      if (d == null) return null;
      v.add(d);
    }
    final poly = Poly(v);
    return poly.isZero ? null : poly;
  }

  /// Polynomial from roots, e.g. poles [0, -2] -> s² + 2s.
  static Poly fromRoots(List<double> roots) {
    var p = Poly([1]);
    for (final r in roots) {
      p = p * Poly([1, -r]);
    }
    return p;
  }

  String pretty([String v = 's']) {
    final terms = <String>[];
    for (var i = 0; i < c.length; i++) {
      final a = c[i];
      if (a.abs() < 1e-12) continue;
      final pow = degree - i;
      final mag = a.abs();
      final num = (mag - 1).abs() < 1e-12 && pow > 0 ? '' : _fmt(mag);
      final sv = pow == 0 ? '' : (pow == 1 ? v : '$v${_sup(pow)}');
      terms.add('${terms.isEmpty ? (a < 0 ? '-' : '') : (a < 0 ? ' - ' : ' + ')}$num$sv');
    }
    return terms.isEmpty ? '0' : terms.join();
  }

  static String _fmt(double v) {
    if (v == v.roundToDouble() && v.abs() < 1e6) return v.toInt().toString();
    return v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  static String _sup(int n) {
    const s = ['⁰', '¹', '²', '³', '⁴', '⁵', '⁶', '⁷', '⁸', '⁹'];
    return n.toString().split('').map((d) => s[int.parse(d)]).join();
  }
}

/// Transfer function N(s)/D(s).
class TF {
  final Poly num;
  final Poly den;
  TF(this.num, this.den);

  bool get isProper => num.degree <= den.degree;
  Cx eval(Cx s) => num.eval(s) / den.eval(s);
  List<Cx> get poles => den.roots();
  List<Cx> get zeros => num.degree < 1 ? const [] : num.roots();

  TF operator *(TF o) => TF(num * o.num, den * o.den);

  /// Closed loop with unity negative feedback: G/(1+G).
  TF feedback() => TF(num, den + num);

  /// DC gain (null if a pole at the origin).
  double? get dcGain {
    final d = den.evalReal(0);
    if (d.abs() < 1e-12) return null;
    return num.evalReal(0) / d;
  }
}

// ---------------------------------------------------------------- step response

class StepMetrics {
  final double? riseTime; // 10–90 %
  final double? peakTime;
  final double overshootPct;
  final double? settlingTime; // 2 %
  final double finalValue;
  final bool stable;
  const StepMetrics({
    this.riseTime,
    this.peakTime,
    required this.overshootPct,
    this.settlingTime,
    required this.finalValue,
    required this.stable,
  });
}

class StepResult {
  final List<double> t;
  final List<double> y;
  final StepMetrics metrics;
  const StepResult(this.t, this.y, this.metrics);
}

/// Unit-step response of a proper transfer function by RK4 on its
/// controllable canonical state-space form.
StepResult stepResponse(TF g, {double? tEnd, int points = 600}) {
  final poles = g.poles;
  final stable = poles.every((p) => p.re < -1e-9);
  // time span from the slowest stable pole
  if (tEnd == null) {
    final rates = poles.where((p) => p.re < -1e-9).map((p) => -p.re).toList();
    final slow = rates.isEmpty ? 0.5 : rates.reduce(math.min);
    tEnd = stable ? (6 / slow).clamp(0.5, 300.0).toDouble() : 10.0;
    // show a few oscillations for lightly damped poles
    for (final p in poles) {
      if (p.im.abs() > 1e-6 && tEnd! < 4 * 2 * math.pi / p.im.abs()) {
        tEnd = math.min(4 * 2 * math.pi / p.im.abs(), 300.0);
      }
    }
  }
  final fast = poles.isEmpty ? 1.0 : poles.map((p) => p.abs).reduce(math.max);
  final dt0 = tEnd! / points;
  final int sub = math.max(1, (dt0 * fast / 0.05).ceil()).clamp(1, 200).toInt();
  final dt = dt0 / sub;

  // normalise
  final a0 = g.den.c[0];
  final a = [for (final v in g.den.c) v / a0];
  final n = a.length - 1;
  var b = List<double>.filled(n + 1, 0);
  final bn = [for (final v in g.num.c) v / a0];
  for (var i = 0; i < bn.length; i++) {
    b[n + 1 - bn.length + i] = bn[i];
  }
  final d = b[0];
  b = [for (var i = 0; i <= n; i++) b[i] - d * a[i]];
  // y = sum_{k} b[n-k] x_{k+1} (x1 = lowest derivative)
  List<double> f(List<double> x, double u) {
    final dx = List<double>.filled(n, 0);
    for (var i = 0; i < n - 1; i++) {
      dx[i] = x[i + 1];
    }
    var s = u;
    for (var k = 0; k < n; k++) {
      s -= a[n - k] * x[k];
    }
    if (n > 0) dx[n - 1] = s;
    return dx;
  }

  double out(List<double> x, double u) {
    var y = d * u;
    for (var k = 0; k < n; k++) {
      y += b[n - k] * x[k];
    }
    return y;
  }

  var x = List<double>.filled(n, 0);
  final ts = <double>[0];
  final ys = <double>[out(x, 1)];
  for (var i = 1; i <= points; i++) {
    for (var s = 0; s < sub; s++) {
      final k1 = f(x, 1);
      final k2 = f([for (var j = 0; j < n; j++) x[j] + dt / 2 * k1[j]], 1);
      final k3 = f([for (var j = 0; j < n; j++) x[j] + dt / 2 * k2[j]], 1);
      final k4 = f([for (var j = 0; j < n; j++) x[j] + dt * k3[j]], 1);
      x = [for (var j = 0; j < n; j++) x[j] + dt / 6 * (k1[j] + 2 * k2[j] + 2 * k3[j] + k4[j])];
    }
    var y = out(x, 1);
    if (!y.isFinite || y.abs() > 1e6) y = y.isNegative ? -1e6 : 1e6;
    ts.add(i * dt0);
    ys.add(y);
  }
  return StepResult(ts, ys, _metrics(ts, ys, stable ? (g.dcGain ?? ys.last) : ys.last, stable));
}

StepMetrics _metrics(List<double> t, List<double> y, double fv, bool stable) {
  if (!stable || fv.abs() < 1e-9) {
    return StepMetrics(overshootPct: 0, finalValue: fv, stable: stable);
  }
  double? cross(double level) {
    for (var i = 1; i < y.length; i++) {
      if ((y[i - 1] - level) * (y[i] - level) <= 0 && y[i] != y[i - 1]) {
        return t[i - 1] + (level - y[i - 1]) / (y[i] - y[i - 1]) * (t[i] - t[i - 1]);
      }
    }
    return null;
  }

  final t10 = cross(0.1 * fv), t90 = cross(0.9 * fv);
  var peak = y[0], tp = 0.0;
  for (var i = 0; i < y.length; i++) {
    if ((fv > 0 && y[i] > peak) || (fv < 0 && y[i] < peak)) {
      peak = y[i];
      tp = t[i];
    }
  }
  final os = math.max(0.0, (peak - fv) / fv * 100);
  double? tsettle;
  for (var i = y.length - 1; i >= 0; i--) {
    if ((y[i] - fv).abs() > 0.02 * fv.abs()) {
      tsettle = i + 1 < t.length ? t[i + 1] : null;
      break;
    }
    if (i == 0) tsettle = 0;
  }
  return StepMetrics(
    riseTime: (t10 != null && t90 != null) ? t90 - t10 : null,
    peakTime: os > 0.05 ? tp : null,
    overshootPct: os,
    settlingTime: tsettle,
    finalValue: fv,
    stable: true,
  );
}

/// Textbook formulas for the standard second-order system ωn²/(s²+2ζωn s+ωn²).
class SecondOrder {
  final double zeta, wn;
  const SecondOrder(this.zeta, this.wn);

  TF get tf => TF(Poly([wn * wn]), Poly([1, 2 * zeta * wn, wn * wn]));
  double? get wd => zeta < 1 ? wn * math.sqrt(1 - zeta * zeta) : null;
  double? get peakTime => (zeta > 0 && zeta < 1) ? math.pi / wd! : null;
  double get overshootPct => (zeta > 0 && zeta < 1) ? 100 * math.exp(-zeta * math.pi / math.sqrt(1 - zeta * zeta)) : (zeta <= 0 ? 100 : 0);
  double? get settlingTime2 => zeta > 0 ? 4 / (zeta * wn) : null;
  double? get riseTime0to100 =>
      (zeta > 0 && zeta < 1) ? (math.pi - math.acos(zeta)) / wd! : null; // 0–100 % (underdamped)
  String get kind => zeta <= 0
      ? 'Undamped (ζ = 0): sustained oscillation'
      : zeta < 1
          ? 'Underdamped (0 < ζ < 1)'
          : (zeta - 1).abs() < 1e-6
              ? 'Critically damped (ζ = 1)'
              : 'Overdamped (ζ > 1)';
  List<Cx> get poles => tf.poles;
}

// ---------------------------------------------------------------- frequency response

class BodePoint {
  final double w, magDb, phaseDeg;
  const BodePoint(this.w, this.magDb, this.phaseDeg);
}

class BodeResult {
  final List<BodePoint> pts;
  final double? gainCrossover; // rad/s where |G| = 0 dB
  final double? phaseCrossover; // rad/s where phase = -180°
  final double? gainMarginDb;
  final double? phaseMarginDeg;
  const BodeResult(this.pts, this.gainCrossover, this.phaseCrossover, this.gainMarginDb, this.phaseMarginDeg);
}

BodeResult bode(TF g, {double? wMin, double? wMax, int points = 400}) {
  final crit = [...g.poles, ...g.zeros].map((p) => p.abs).where((v) => v > 1e-9).toList();
  final lo = crit.isEmpty ? 1.0 : crit.reduce(math.min);
  final hi = crit.isEmpty ? 1.0 : crit.reduce(math.max);
  wMin ??= math.pow(10, (math.log(lo) / math.ln10).floor() - 1).toDouble();
  wMax ??= math.pow(10, (math.log(hi) / math.ln10).ceil() + 1).toDouble();
  final pts = <BodePoint>[];
  double? prev;
  var offset = 0.0;
  for (var i = 0; i <= points; i++) {
    final w = wMin * math.pow(wMax / wMin, i / points);
    final v = g.eval(Cx(0, w));
    var ph = v.arg * 180 / math.pi;
    if (prev != null) {
      while (ph + offset - prev > 180) {
        offset -= 360;
      }
      while (ph + offset - prev < -180) {
        offset += 360;
      }
    }
    ph += offset;
    prev = ph;
    pts.add(BodePoint(w, 20 * math.log(math.max(v.abs, 1e-300)) / math.ln10, ph));
  }
  // align the low-frequency phase with the textbook convention (start in (-360, 0] for type-N systems)
  final shift = (pts.first.phaseDeg > 90) ? -360.0 : 0.0;
  final p2 = [for (final p in pts) BodePoint(p.w, p.magDb, p.phaseDeg + shift)];

  double? interp(double Function(BodePoint) f, double level) {
    for (var i = 1; i < p2.length; i++) {
      final a = f(p2[i - 1]) - level, b = f(p2[i]) - level;
      if (a == 0) return p2[i - 1].w;
      if (a * b < 0) {
        final la = math.log(p2[i - 1].w), lb = math.log(p2[i].w);
        return math.exp(la + (lb - la) * a / (a - b));
      }
    }
    return null;
  }

  final wgc = interp((p) => p.magDb, 0);
  final wpc = interp((p) => p.phaseDeg, -180);
  double? gm, pm;
  if (wpc != null) gm = -20 * math.log(g.eval(Cx(0, wpc)).abs) / math.ln10;
  if (wgc != null) {
    final ph = p2.reduce((a, b) => (a.w - wgc).abs() < (b.w - wgc).abs() ? a : b).phaseDeg;
    pm = 180 + ph;
  }
  return BodeResult(p2, wgc, wpc, gm, pm);
}

// ---------------------------------------------------------------- root locus

class RootLocus {
  final List<List<Cx>> branches; // one list of points per closed-loop pole
  final List<double> gains;
  final List<Cx> openPoles, openZeros;
  final double? criticalK; // gain where a branch crosses the jω axis
  final double? crossingW; // frequency of that crossing
  const RootLocus(this.branches, this.gains, this.openPoles, this.openZeros, this.criticalK, this.crossingW);
}

/// Closed-loop poles of 1 + K·N/D = 0 for K from 0 to kMax.
RootLocus rootLocus(TF g, {double? kMax, int steps = 220}) {
  final poles = g.poles, zeros = g.zeros;
  final radius = [...poles, ...zeros].fold<double>(1, (m, p) => math.max(m, p.abs));
  // choose kMax so the locus reaches well out (or near the zeros)
  if (kMax == null) {
    kMax = 1.0;
    for (var i = 0; i < 60; i++) {
      final r = (g.den + g.num.scale(kMax!)).roots();
      final far = r.fold<double>(0, (m, p) => math.max(m, p.abs));
      final nearZeros = zeros.isNotEmpty && (g.num.degree == g.den.degree);
      if (far > 4 * radius && !nearZeros) break;
      if (nearZeros && i > 25) break;
      kMax = kMax * 1.6;
    }
  }
  final gains = <double>[0];
  for (var i = 1; i <= steps; i++) {
    gains.add(kMax! * math.pow(i / steps, 3)); // denser near K = 0
  }
  final n = g.den.degree;
  final branches = List.generate(n, (_) => <Cx>[]);
  List<Cx>? prev;
  double? kc, wc;
  var kPrev = 0.0;
  for (final k in gains) {
    var r = (g.den + g.num.scale(k)).roots();
    if (r.length != n) continue;
    if (prev != null) {
      // match each new root to the nearest previous one
      final used = List.filled(n, false);
      final ordered = List<Cx?>.filled(n, null);
      for (var i = 0; i < n; i++) {
        var best = -1;
        var bd = double.infinity;
        for (var j = 0; j < n; j++) {
          if (used[j]) continue;
          final dd = (r[j] - prev[i]).abs;
          if (dd < bd) {
            bd = dd;
            best = j;
          }
        }
        used[best] = true;
        ordered[i] = r[best];
      }
      r = [for (final z in ordered) z!];
      for (var i = 0; i < n; i++) {
        if (kc == null && prev[i].re < -1e-9 && r[i].re >= -1e-9) {
          // interpolate to where the real part is zero
          final f = (-prev[i].re) / (r[i].re - prev[i].re);
          kc = kPrev + (k - kPrev) * f;
          wc = (prev[i].im.abs() + (r[i].im.abs() - prev[i].im.abs()) * f);
        }
      }
    }
    for (var i = 0; i < n; i++) {
      branches[i].add(r[i]);
    }
    prev = r;
    kPrev = k;
  }
  return RootLocus(branches, gains, poles, zeros, kc, wc);
}

/// Routh array first column sign changes = number of right-half-plane roots.
int rhpRoots(Poly p) => p.roots().where((r) => r.re > 1e-9).length;

// ---------------------------------------------------------------- PID

/// C(s) = Kp + Ki/s + Kd·s/(Tf·s + 1)
TF pidController(double kp, double ki, double kd, {double tf = 0.01}) {
  if (ki.abs() < 1e-12) {
    // Kp + Kd s/(Tf s + 1) = (Kp Tf s + Kp + Kd s)/(Tf s + 1)
    return TF(Poly([kp * tf + kd, kp]), Poly([tf, 1]));
  }
  // [Kp s (Tf s+1) + Ki (Tf s+1) + Kd s²] / [s (Tf s+1)]
  return TF(Poly([kp * tf + kd, kp + ki * tf, ki]), Poly([tf, 1, 0]));
}
