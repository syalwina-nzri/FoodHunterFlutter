import 'package:flutter_test/flutter_test.dart';
import 'package:foodhunteruitm/core/crowd_vote.dart';

void main() {
  final now = DateTime(2026, 1, 1, 12);
  CrowdVote v(String user, String level, [int minutesAgo = 1]) =>
      (user: user, level: level, at: now.subtract(Duration(minutes: minutesAgo)));
  String? decide(List<CrowdVote> r) => decideCrowd(tallyCrowd(r, now));

  test('needs three different people', () {
    expect(decide([v('a', 'high'), v('b', 'high')]), isNull);
    expect(decide([v('a', 'high'), v('a', 'high'), v('a', 'high')]), isNull);
    expect(decide([v('a', 'high'), v('b', 'high'), v('c', 'high')]), 'high');
  });

  test('only the latest, recent report of each person counts', () {
    expect(decide([v('a', 'high'), v('b', 'high'), v('c', 'high', 200)]), isNull);
    expect(decide([v('a', 'high', 30), v('a', 'low'), v('b', 'high'), v('c', 'high')]), isNull);
  });

  test('a tie keeps the current status', () {
    expect(
        decide([
          for (final u in ['a', 'b', 'c']) v(u, 'high'),
          for (final u in ['d', 'e', 'f']) v(u, 'low'),
        ]),
        isNull);
  });
}
