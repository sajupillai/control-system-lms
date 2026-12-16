import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../control_math.dart';
import 'common.dart';
import 'plot.dart';

/// List of the interactive simulators.
class SimulatorsTab extends StatelessWidget {
  const SimulatorsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, String, Widget)>[
      (Icons.show_chart, 'Second-order step response', 'Change ζ and ωn; see overshoot, rise, peak and settling time',
          const StepSimScreen()),
      (Icons.multiline_chart, 'Bode plot', 'Magnitude and phase, gain and phase margins for any G(s)',
          const BodeSimScreen()),
      (Icons.scatter_plot, 'Root locus', 'How closed-loop poles move with gain K; stability limit',
          const RootLocusSimScreen()),
      (Icons.tune, 'PID tuner', 'Tune Kp, Ki, Kd and watch the closed-loop step response', const PidSimScreen()),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Simulators'), actions: appBarActions(context)),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        for (final it in items)
          Card(
            child: ListTile(
              leading: CircleAvatar(child: Icon(it.$1)),
              title: Text(it.$2, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(it.$3),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => it.$4)),
            ),
          ),
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'Polynomials are typed as coefficients from the highest power: '
            '"1 3 2" means s² + 3s + 2.',
            style: TextStyle(color: Colors.grey),
          ),
        ),
      ]),
    );
  }
}

String f3(double? v, [String unit = '']) => v == null || !v.isFinite ? '—' : '${v.toStringAsFixed(3)}$unit';

class _Metric extends StatelessWidget {
  final String label, value;
  const _Metric(this.label, this.value);
  @override
  Widget build(BuildContext context) => Container(
        width: 150,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        ]),
      );
}

class _SliderRow extends StatelessWidget {
  final String label;
  final double value, min, max;
  final ValueChanged<double> onChanged;
  final int decimals;
  const _SliderRow(this.label, this.value, this.min, this.max, this.onChanged, {this.decimals = 2});
  @override
  Widget build(BuildContext context) => Row(children: [
        SizedBox(width: 70, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
        Expanded(child: Slider(value: value.clamp(min, max).toDouble(), min: min, max: max, onChanged: onChanged)),
        SizedBox(width: 60, child: Text(value.toStringAsFixed(decimals), textAlign: TextAlign.right)),
      ]);
}

/// Text field for a polynomial; reports null while the text is not valid.
class PolyField extends StatefulWidget {
  final String label, initial;
  final ValueChanged<Poly?> onChanged;
  const PolyField({super.key, required this.label, required this.initial, required this.onChanged});
  @override
  State<PolyField> createState() => _PolyFieldState();
}

class _PolyFieldState extends State<PolyField> {
  late final _c = TextEditingController(text: widget.initial);
  Poly? _p;
  @override
  void initState() {
    super.initState();
    _p = Poly.parse(widget.initial);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: _p == null ? 'Type coefficients, e.g. 1 3 2' : _p!.pretty(),
          helperStyle: TextStyle(color: _p == null ? Colors.red : null),
          isDense: true,
        ),
        onChanged: (v) {
          setState(() => _p = Poly.parse(v));
          widget.onChanged(_p);
        },
      );
}

// ---------------------------------------------------------------- step response

class StepSimScreen extends StatefulWidget {
  const StepSimScreen({super.key});
  @override
  State<StepSimScreen> createState() => _StepSimScreenState();
}

class _StepSimScreenState extends State<StepSimScreen> {
  double _zeta = 0.4, _wn = 4;

  @override
  Widget build(BuildContext context) {
    final so = SecondOrder(_zeta, _wn);
    final tEnd = math.max(2.0, math.min(40.0, _zeta > 0 ? 6 / (math.min(_zeta, 1) * _wn) : 12 * math.pi / _wn));
    final r = stepResponse(so.tf, tEnd: tEnd);
    final poles = so.poles;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Second-order step response')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Text('G(s) = ωn² / (s² + 2ζωn s + ωn²)', style: Theme.of(context).textTheme.titleMedium),
        Text(so.kind, style: TextStyle(color: scheme.primary)),
        const SizedBox(height: 8),
        LinePlot(
          series: [
            PlotSeries([for (var i = 0; i < r.t.length; i++) Offset(r.t[i], r.y[i])], scheme.primary),
          ],
          hLines: const [1, 1.02, 0.98],
          vLines: [if (so.settlingTime2 != null && so.settlingTime2! < tEnd) so.settlingTime2!],
          xLabel: 't (s)',
          yLabel: 'c(t)',
          xMin: 0,
          xMax: tEnd,
          yMin: 0,
          yMax: math.max(1.25, r.y.reduce(math.max) * 1.1).clamp(1.25, 2.1).toDouble(),
          height: 250,
        ),
        _SliderRow('ζ', _zeta, 0, 2, (v) => setState(() => _zeta = (v * 100).round() / 100)),
        _SliderRow('ωn', _wn, 0.5, 10, (v) => setState(() => _wn = (v * 10).round() / 10), decimals: 1),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _Metric('Peak overshoot Mp', '${so.overshootPct.toStringAsFixed(1)} %'),
          _Metric('Peak time tp = π/ωd', f3(so.peakTime, ' s')),
          _Metric('Settling time 4/(ζωn)', f3(so.settlingTime2, ' s')),
          _Metric('Rise time (0–100%)', f3(so.riseTime0to100, ' s')),
          _Metric('Damped freq. ωd', f3(so.wd, ' rad/s')),
          _Metric('Rise time 10–90% (sim)', f3(r.metrics.riseTime, ' s')),
        ]),
        const SizedBox(height: 12),
        Text('Pole locations (s-plane)', style: Theme.of(context).textTheme.titleSmall),
        Text(poles.map((p) => p.toString()).join('   ,   ')),
        LinePlot(
          series: const [],
          markers: [for (final p in poles) PlotMarker(Offset(p.re, p.im), MarkerShape.cross, Colors.red)],
          xMin: -math.max(2 * _wn * math.max(_zeta, 1.0), 1.0),
          xMax: math.max(_wn * 0.3, 0.5),
          yMin: -_wn * 1.2,
          yMax: _wn * 1.2,
          xLabel: 'σ',
          yLabel: 'jω',
          height: 200,
          equalAspect: true,
        ),
        const Text(
          'Try: ζ = 0 (undamped), ζ = 0.707 (≈4% overshoot), ζ = 1 (critically damped), ζ = 1.5 (overdamped). '
          'Overshoot depends only on ζ; increasing ωn makes the response faster.',
          style: TextStyle(color: Colors.grey),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- Bode

class BodeSimScreen extends StatefulWidget {
  const BodeSimScreen({super.key});
  @override
  State<BodeSimScreen> createState() => _BodeSimScreenState();
}

class _BodeSimScreenState extends State<BodeSimScreen> {
  Poly? _num = Poly([10]);
  Poly? _den = Poly([1, 3, 2, 0]);
  double _k = 1;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ok = _num != null && _den != null && _num!.degree <= _den!.degree;
    final g = ok ? TF(_num!.scale(_k), _den!) : null;
    final b = g == null ? null : bode(g);
    final stable = g == null ? null : rhpRoots(g.feedback().den) == 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Bode plot')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        PolyField(label: 'Numerator N(s)', initial: '10', onChanged: (p) => setState(() => _num = p)),
        PolyField(label: 'Denominator D(s)', initial: '1 3 2 0', onChanged: (p) => setState(() => _den = p)),
        _SliderRow('Gain ×', _k, 0.1, 10, (v) => setState(() => _k = (v * 10).round() / 10), decimals: 1),
        if (!ok)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Enter a proper transfer function (numerator degree ≤ denominator degree).'),
          )
        else ...[
          Text('G(s) = ${g!.num.pretty()}  /  ${g.den.pretty()}', style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text('Magnitude (dB)', style: Theme.of(context).textTheme.titleSmall),
          LinePlot(
            series: [PlotSeries([for (final p in b!.pts) Offset(p.w, p.magDb)], scheme.primary)],
            logX: true,
            hLines: const [0],
            vLines: [if (b.gainCrossover != null) b.gainCrossover!],
            xLabel: 'ω (rad/s)',
            height: 200,
          ),
          Text('Phase (degrees)', style: Theme.of(context).textTheme.titleSmall),
          LinePlot(
            series: [PlotSeries([for (final p in b.pts) Offset(p.w, p.phaseDeg)], Colors.deepOrange)],
            logX: true,
            hLines: const [-180],
            vLines: [if (b.phaseCrossover != null) b.phaseCrossover!],
            xLabel: 'ω (rad/s)',
            height: 200,
          ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _Metric('Gain crossover ωgc', f3(b.gainCrossover, ' rad/s')),
            _Metric('Phase margin', b.phaseMarginDeg == null ? '∞' : '${b.phaseMarginDeg!.toStringAsFixed(1)}°'),
            _Metric('Phase crossover ωpc', f3(b.phaseCrossover, ' rad/s')),
            _Metric('Gain margin', b.gainMarginDb == null ? '∞' : '${b.gainMarginDb!.toStringAsFixed(1)} dB'),
            _Metric('Closed loop (unity fb)', stable! ? 'Stable' : 'Unstable'),
          ]),
          const SizedBox(height: 8),
          const Text(
            'Red dashed lines: 0 dB / −180° and the crossover frequencies. '
            'Positive gain and phase margins mean the closed loop is stable (for minimum-phase systems).',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ]),
    );
  }
}

// ---------------------------------------------------------------- root locus

class RootLocusSimScreen extends StatefulWidget {
  const RootLocusSimScreen({super.key});
  @override
  State<RootLocusSimScreen> createState() => _RootLocusSimScreenState();
}

class _RootLocusSimScreenState extends State<RootLocusSimScreen> {
  Poly? _num = Poly([1]);
  Poly? _den = Poly([1, 3, 2, 0]);
  double _kPos = 0.3; // 0..1 along the gain range

  @override
  Widget build(BuildContext context) {
    final ok = _num != null && _den != null && _num!.degree <= _den!.degree && _den!.degree >= 1;
    RootLocus? rl;
    if (ok) rl = rootLocus(TF(_num!, _den!));
    const colors = [Colors.blue, Colors.green, Colors.purple, Colors.orange, Colors.teal, Colors.brown, Colors.pink];
    final kMax = rl == null ? 1.0 : rl.gains.last;
    final k = kMax * math.pow(_kPos, 3);
    final cl = ok ? (_den! + _num!.scale(k)).roots() : <Cx>[];
    final stable = cl.every((p) => p.re < -1e-9);
    return Scaffold(
      appBar: AppBar(title: const Text('Root locus')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        const Text('Open loop: K·N(s)/D(s), unity negative feedback'),
        PolyField(label: 'Numerator N(s)', initial: '1', onChanged: (p) => setState(() => _num = p)),
        PolyField(label: 'Denominator D(s)', initial: '1 3 2 0', onChanged: (p) => setState(() => _den = p)),
        if (!ok)
          const Padding(padding: EdgeInsets.all(16), child: Text('Enter a proper transfer function.'))
        else ...[
          const SizedBox(height: 8),
          LinePlot(
            series: [
              for (var i = 0; i < rl!.branches.length; i++)
                PlotSeries([for (final z in rl.branches[i]) Offset(z.re, z.im)], colors[i % colors.length]),
            ],
            markers: [
              for (final p in rl.openPoles) PlotMarker(Offset(p.re, p.im), MarkerShape.cross, Colors.red),
              for (final z in rl.openZeros) PlotMarker(Offset(z.re, z.im), MarkerShape.circle, Colors.red),
              for (final p in cl) PlotMarker(Offset(p.re, p.im), MarkerShape.dot, Colors.black, size: 4),
            ],
            xLabel: 'σ',
            yLabel: 'jω',
            height: 320,
            equalAspect: true,
          ),
          _SliderRow('K', _kPos, 0, 1, (v) => setState(() => _kPos = v), decimals: 2),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _Metric('Gain K', k.toStringAsFixed(3)),
            _Metric('Closed loop', stable ? 'Stable' : 'Unstable'),
            _Metric('Marginal gain Kc', f3(rl.criticalK)),
            _Metric('jω crossing', rl.crossingW == null ? '—' : '±j${rl.crossingW!.toStringAsFixed(3)}'),
          ]),
          const SizedBox(height: 8),
          Text('Closed-loop poles at this K: ${cl.map((p) => p.toString()).join(',  ')}'),
          const SizedBox(height: 8),
          const Text(
            '× open-loop poles (K = 0), ○ zeros, ● closed-loop poles for the chosen K. '
            'Branches start at poles and end at zeros or go to infinity along the asymptotes. '
            'Kc is found where a branch crosses into the right half plane.',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ]),
    );
  }
}

// ---------------------------------------------------------------- PID

class PidSimScreen extends StatefulWidget {
  const PidSimScreen({super.key});
  @override
  State<PidSimScreen> createState() => _PidSimScreenState();
}

class _PidSimScreenState extends State<PidSimScreen> {
  static const presets = <(String, String, String)>[
    ('1 / (s+1)³', '1', '1 3 3 1'),
    ('1 / (s(s+1))', '1', '1 1 0'),
    ('1 / (10s+1)', '1', '10 1'),
    ('2 / (s² + 2s + 5)', '2', '1 2 5'),
  ];
  int _preset = 0;
  Poly? _num = Poly([1]);
  Poly? _den = Poly([1, 3, 3, 1]);
  double _kp = 1, _ki = 0.3, _kd = 0.5;
  bool _showOpen = true;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ok = _num != null && _den != null && _num!.degree < _den!.degree;
    StepResult? closed, plantOnly;
    if (ok) {
      final g = TF(_num!, _den!);
      final c = pidController(_kp, _ki, _kd);
      final t = (c * g).feedback();
      closed = stepResponse(t);
      if (_showOpen) {
        final plantStable = g.poles.every((p) => p.re < -1e-9);
        if (plantStable) plantOnly = stepResponse(g, tEnd: closed.t.last);
      }
    }
    final m = closed?.metrics;
    return Scaffold(
      appBar: AppBar(title: const Text('PID tuner')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        const Text('C(s) = Kp + Ki/s + Kd·s   →   plant G(s), unity feedback, unit step'),
        const SizedBox(height: 6),
        Wrap(spacing: 6, children: [
          for (var i = 0; i < presets.length; i++)
            ChoiceChip(
              label: Text(presets[i].$1),
              selected: _preset == i,
              onSelected: (_) => setState(() {
                _preset = i;
                _num = Poly.parse(presets[i].$2);
                _den = Poly.parse(presets[i].$3);
              }),
            ),
        ]),
        if (ok) Text('G(s) = ${_num!.pretty()} / ${_den!.pretty()}', style: const TextStyle(fontWeight: FontWeight.w600)),
        if (!ok) const Text('Plant must be strictly proper.'),
        if (closed != null)
          LinePlot(
            series: [
              if (plantOnly != null)
                PlotSeries([for (var i = 0; i < plantOnly.t.length; i++) Offset(plantOnly.t[i], plantOnly.y[i])],
                    Colors.grey, dashed: true, width: 1.5),
              PlotSeries([for (var i = 0; i < closed.t.length; i++) Offset(closed.t[i], closed.y[i])], scheme.primary),
            ],
            hLines: const [1],
            xLabel: 't (s)',
            yLabel: 'y(t)',
            xMin: 0,
            yMin: math.min(0.0, closed.y.reduce(math.min)).clamp(-1.0, 0.0).toDouble(),
            yMax: math.max(1.3, closed.y.reduce(math.max) * 1.08).clamp(1.3, 3.0).toDouble(),
            height: 250,
          ),
        _SliderRow('Kp', _kp, 0, 20, (v) => setState(() => _kp = (v * 10).round() / 10), decimals: 1),
        _SliderRow('Ki', _ki, 0, 10, (v) => setState(() => _ki = (v * 20).round() / 20)),
        _SliderRow('Kd', _kd, 0, 10, (v) => setState(() => _kd = (v * 20).round() / 20)),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Show plant alone (no controller) for comparison'),
          value: _showOpen,
          onChanged: (v) => setState(() => _showOpen = v),
        ),
        if (m != null)
          Wrap(spacing: 8, runSpacing: 8, children: [
            _Metric('Closed loop', m.stable ? 'Stable' : 'Unstable'),
            _Metric('Overshoot', m.stable ? '${m.overshootPct.toStringAsFixed(1)} %' : '—'),
            _Metric('Rise time 10–90%', f3(m.riseTime, ' s')),
            _Metric('Settling time 2%', f3(m.settlingTime, ' s')),
            _Metric('Steady-state error', m.stable ? (1 - m.finalValue).abs().toStringAsFixed(3) : '—'),
          ]),
        const SizedBox(height: 8),
        const Text(
          'Kp: faster response, more overshoot. Ki: removes steady-state error, can add overshoot. '
          'Kd: adds damping, reduces overshoot. Try Ki = 0 and see the steady-state error appear.',
          style: TextStyle(color: Colors.grey),
        ),
      ]),
    );
  }
}
