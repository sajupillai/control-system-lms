import 'dart:math' as math;

import 'package:control_systems/control_math.dart';
import 'package:control_systems/db.dart';
import 'package:control_systems/sample_questions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('polynomial roots', () {
    final r = Poly([1, 3, 2]).roots().map((z) => z.re).toList()..sort();
    expect(r[0], closeTo(-2, 1e-9));
    expect(r[1], closeTo(-1, 1e-9));
    final c = Poly([1, 6, 11, 6]).roots().map((z) => z.re).toList()..sort();
    expect(c[0], closeTo(-3, 1e-6));
    expect(c[1], closeTo(-2, 1e-6));
    expect(c[2], closeTo(-1, 1e-6));
    final im = Poly([1, 0, 4]).roots();
    expect(im.map((z) => z.im.abs()).every((v) => (v - 2).abs() < 1e-9), isTrue);
  });

  test('polynomial parse and print', () {
    expect(Poly.parse('1 3 2')!.pretty(), 's² + 3s + 2');
    expect(Poly.parse('1, 0, -4')!.pretty(), 's² - 4');
    expect(Poly.parse('abc'), isNull);
  });

  test('second-order formulas', () {
    const so = SecondOrder(0.5, 4);
    expect(so.overshootPct, closeTo(16.303, 0.01));
    expect(so.settlingTime2, closeTo(2.0, 1e-9));
    expect(so.peakTime, closeTo(math.pi / (4 * math.sqrt(0.75)), 1e-9));
  });

  test('simulated step response matches the formulas', () {
    const so = SecondOrder(0.5, 4);
    final r = stepResponse(so.tf, tEnd: 6, points: 1200);
    expect(r.metrics.stable, isTrue);
    expect(r.metrics.overshootPct, closeTo(16.3, 0.3));
    expect(r.metrics.peakTime!, closeTo(so.peakTime!, 0.02));
    expect(r.y.last, closeTo(1.0, 0.01));
    // first-order: 1/(s+2) has final value 0.5
    final f = stepResponse(TF(Poly([1]), Poly([1, 2])));
    expect(f.y.last, closeTo(0.5, 0.01));
  });

  test('Bode margins of 10/(s(s+1)(s+2))', () {
    final g = TF(Poly([10]), Poly([1, 3, 2, 0]));
    final b = bode(g);
    expect(b.phaseCrossover!, closeTo(math.sqrt(2), 0.02));
    expect(b.gainMarginDb!, closeTo(-4.437, 0.1)); // K = 10 > 6: unstable
    expect(b.phaseMarginDeg!, lessThan(0));
    final ok = bode(TF(Poly([2]), Poly([1, 3, 2, 0])));
    expect(ok.gainMarginDb!, closeTo(9.54, 0.1)); // 20 log(6/2)
    expect(ok.phaseMarginDeg!, greaterThan(0));
  });

  test('root locus marginal gain of K/(s(s+1)(s+2)) is 6 at ±j√2', () {
    final rl = rootLocus(TF(Poly([1]), Poly([1, 3, 2, 0])));
    expect(rl.criticalK!, closeTo(6, 0.15));
    expect(rl.crossingW!, closeTo(math.sqrt(2), 0.05));
    expect(rl.branches.length, 3);
  });

  test('PID closed loop removes steady-state error', () {
    final g = TF(Poly([1]), Poly([1, 3, 3, 1]));
    final pOnly = stepResponse((pidController(1, 0, 0) * g).feedback());
    expect(pOnly.metrics.finalValue, closeTo(0.5, 0.02)); // Kp = 1: 1/(1+1)
    final pi = stepResponse((pidController(1, 0.3, 0.5) * g).feedback(), tEnd: 60);
    expect(pi.metrics.stable, isTrue);
    expect(pi.y.last, closeTo(1.0, 0.02));
  });

  test('quiz scoring with numerical tolerance and COs', () {
    final picks = sampleQuestions.where((e) => e.$1.co == 'CO2').toList();
    final quiz = Quiz(
      title: 't',
      opens: DateTime(2026),
      closes: DateTime(2027),
      questions: [for (final p in picks) p.$1],
    );
    final key = [for (final p in picks) p.$2];
    final right = [for (var i = 0; i < picks.length; i++) picks[i].$1.type == 'num' ? '${picks[i].$2.numAnswer}' : '${picks[i].$2.answer}'];
    final r = scoreAttempt(quiz, key, right);
    expect(r.$1, quiz.maxScore);
    expect(r.$2['CO2']![0], quiz.maxScore);
    final blank = scoreAttempt(quiz, key, List.filled(picks.length, ''));
    expect(blank.$1, 0);
    // 2.03 is within 2% of 2
    const k = AnswerKey(numAnswer: 2, tolerancePct: 2);
    const q = Question(q: 'x', type: 'num');
    expect(k.accepts(q, '2.03'), isTrue);
    expect(k.accepts(q, '2.1'), isFalse);
  });

  test('class QR text round trip', () {
    final t = classQrText('abc', 'XYZ123');
    expect(parseClassQr(t), ('abc', 'XYZ123'));
    expect(parseClassQr('hello'), isNull);
  });
}
