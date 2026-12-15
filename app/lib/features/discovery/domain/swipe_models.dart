import 'package:flutter/foundation.dart';

import 'affinity_tag.dart';

/// Dirección del swipe, alineada con el CHECK de `public.swipes.direction`.
enum SwipeDirection {
  pass('pass'),
  like('like'),
  superLike('super');

  const SwipeDirection(this.dbValue);

  final String dbValue;

  /// `true` si expresa interés y por tanto puede generar un match.
  bool get isPositive => this != SwipeDirection.pass;
}

/// Resultado de registrar un swipe, listo para el modal de «¡Match!».
@immutable
class SwipeOutcome {
  const SwipeOutcome({
    required this.candidate,
    required this.direction,
    required this.isMatch,
    this.matchId,
    this.sharedHighlights = const [],
    this.suggestedIcebreakers = const [],
  });

  /// Construye el resultado a partir de [matchId] (`null` = sin match).
  factory SwipeOutcome.resolve({
    required CandidateProfile candidate,
    required SwipeDirection direction,
    required String? matchId,
  }) {
    return SwipeOutcome(
      candidate: candidate,
      direction: direction,
      isMatch: matchId != null,
      matchId: matchId,
      sharedHighlights: candidate.highlights,
      suggestedIcebreakers: candidate.icebreakers,
    );
  }

  final CandidateProfile candidate;
  final SwipeDirection direction;
  final bool isMatch;
  final String? matchId;
  final List<AffinityTag> sharedHighlights;
  final List<String> suggestedIcebreakers;
}

/// Ordena la pareja como exige `CHECK (user_a < user_b)` en `public.matches`.
/// Normaliza a minúsculas al comparar para coincidir con el orden binario de
/// `uuid` en PostgreSQL aunque algún UUID llegue en mayúsculas.
({String userA, String userB}) canonicalMatchPair(String a, String b) =>
    a.toLowerCase().compareTo(b.toLowerCase()) < 0
    ? (userA: a, userB: b)
    : (userA: b, userB: a);

/// Id determinista de match en modo local, independiente del orden.
String canonicalMatchId(String a, String b) {
  final pair = canonicalMatchPair(a, b);
  return 'match-${pair.userA}--${pair.userB}';
}
