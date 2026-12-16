import 'db.dart';

/// Starter question bank (teacher can add any of these to a quiz, then edit).
/// CO1: system representation, CO2: time response, CO3: frequency response,
/// CO4: stability, CO5: state variables.
final List<(Question, AnswerKey)> sampleQuestions = [
  // ---- CO1
  (
    const Question(
        q: 'A transfer function is defined assuming',
        options: ['Zero initial conditions', 'Non-zero initial conditions', 'Unit step input only', 'Zero input'],
        co: 'CO1'),
    const AnswerKey(answer: 0)
  ),
  (
    const Question(q: 'Two blocks G1(s) and G2(s) in cascade have an equivalent transfer function', options: [
      'G1 + G2',
      'G1 · G2',
      'G1 / G2',
      'G1 − G2',
    ], co: 'CO1'),
    const AnswerKey(answer: 1)
  ),
  (
    const Question(q: 'The closed-loop transfer function of a negative feedback system with forward path G and feedback H is', options: [
      'G / (1 − GH)',
      'G / (1 + GH)',
      'GH / (1 + G)',
      '1 / (1 + GH)',
    ], co: 'CO1'),
    const AnswerKey(answer: 1)
  ),
  (
    const Question(
        q: 'Mason\'s gain formula is used to find',
        options: ['The overall gain of a signal flow graph', 'The poles of a system', 'Steady-state error', 'The gain margin'],
        co: 'CO1'),
    const AnswerKey(answer: 0)
  ),
  // ---- CO2
  (
    const Question(
        q: 'The type of a control system is given by the number of',
        options: ['Zeros at the origin', 'Poles at the origin of the open-loop transfer function', 'Closed-loop poles', 'Feedback paths'],
        co: 'CO2'),
    const AnswerKey(answer: 1)
  ),
  (
    const Question(
        q: 'For a standard second-order system with damping ratio ζ = 0, the step response is',
        options: ['Overdamped', 'Critically damped', 'Undamped (sustained oscillations)', 'Exponential'],
        co: 'CO2'),
    const AnswerKey(answer: 2)
  ),
  (
    const Question(
        q: 'The steady-state error of a type-1 system for a unit step input is',
        options: ['Zero', 'Infinite', '1/(1+Kp)', '1/Kv'],
        co: 'CO2'),
    const AnswerKey(answer: 0)
  ),
  (
    const Question(
        q: 'The peak overshoot of a second-order system depends only on',
        options: ['Natural frequency ωn', 'Damping ratio ζ', 'Input magnitude', 'Settling time'],
        co: 'CO2'),
    const AnswerKey(answer: 1)
  ),
  (
    const Question(
        q: 'For ζ = 0.5 and ωn = 4 rad/s, the settling time (2% criterion, ts = 4/ζωn) in seconds is',
        type: 'num',
        marks: 2,
        co: 'CO2'),
    const AnswerKey(numAnswer: 2, tolerancePct: 2)
  ),
  (
    const Question(q: 'The time constant of the system 1/(s + 2) in seconds is', type: 'num', co: 'CO2'),
    const AnswerKey(numAnswer: 0.5, tolerancePct: 2)
  ),
  // ---- CO3
  (
    const Question(
        q: 'In a Bode magnitude plot, a simple pole contributes a slope of',
        options: ['+20 dB/decade', '−20 dB/decade', '−40 dB/decade', '0 dB/decade'],
        co: 'CO3'),
    const AnswerKey(answer: 1)
  ),
  (
    const Question(
        q: 'Phase margin is measured at the',
        options: ['Phase crossover frequency', 'Gain crossover frequency', 'Resonant frequency', 'Corner frequency'],
        co: 'CO3'),
    const AnswerKey(answer: 1)
  ),
  (
    const Question(
        q: 'A lead compensator is mainly used to',
        options: ['Add positive phase and improve transient response', 'Reduce bandwidth', 'Increase steady-state error', 'Add a pole at the origin'],
        co: 'CO3'),
    const AnswerKey(answer: 0)
  ),
  (
    const Question(q: 'A gain of 0.1 expressed in decibels is (dB)', type: 'num', co: 'CO3'),
    const AnswerKey(numAnswer: -20, tolerancePct: 1)
  ),
  // ---- CO4
  (
    const Question(
        q: 'In the Routh array, the number of sign changes in the first column equals the number of',
        options: ['Roots on the jω axis', 'Roots in the right half of the s-plane', 'Roots in the left half plane', 'Zeros of the system'],
        co: 'CO4'),
    const AnswerKey(answer: 1)
  ),
  (
    const Question(
        q: 'Root locus branches start (K = 0) at the',
        options: ['Open-loop zeros', 'Open-loop poles', 'Origin', 'Breakaway points'],
        co: 'CO4'),
    const AnswerKey(answer: 1)
  ),
  (
    const Question(
        q: 'The root locus is always symmetrical about the',
        options: ['Imaginary axis', 'Real axis', 'Line σ = −1', 'Unit circle'],
        co: 'CO4'),
    const AnswerKey(answer: 1)
  ),
  (
    const Question(
        q: 'The number of root-locus asymptotes for G(s) = K / [s(s+2)(s+4)] is',
        type: 'num',
        co: 'CO4'),
    const AnswerKey(numAnswer: 3, tolerancePct: 0)
  ),
  (
    const Question(
        q: 'The Nyquist stability criterion counts encirclements of the point',
        options: ['0 + j0', '−1 + j0', '+1 + j0', '0 − j1'],
        co: 'CO4'),
    const AnswerKey(answer: 1)
  ),
  // ---- CO5
  (
    const Question(
        q: 'The state transition matrix Φ(t) of ẋ = Ax is',
        options: ['e^(At)', 'A⁻¹', '(sI − A)', 'Aᵀ'],
        co: 'CO5'),
    const AnswerKey(answer: 0)
  ),
  (
    const Question(
        q: 'Kalman\'s controllability test uses the rank of',
        options: ['[B  AB  A²B … Aⁿ⁻¹B]', '[C  CA  CA² …]ᵀ', 'sI − A', 'A + B'],
        co: 'CO5'),
    const AnswerKey(answer: 0)
  ),
  (
    const Question(
        q: 'The eigenvalues of the system matrix A are the',
        options: ['Zeros of the system', 'Poles of the system', 'State variables', 'Outputs'],
        co: 'CO5'),
    const AnswerKey(answer: 1)
  ),
];
