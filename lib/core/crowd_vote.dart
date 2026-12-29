/// How a stall's crowd status is decided from people's reports:
/// each person counts once (their latest report), only recent reports count,
/// and a level needs [crowdVotesNeeded] people, more than any other level.
const crowdVotesNeeded = 3;
const crowdReportWindow = Duration(hours: 2);

typedef CrowdVote = ({String user, String level, DateTime at});

/// Number of people currently reporting each level.
Map<String, int> tallyCrowd(Iterable<CrowdVote> reports, DateTime now) {
  final latest = <String, CrowdVote>{};
  for (final r in reports) {
    if (now.difference(r.at) > crowdReportWindow) continue;
    final seen = latest[r.user];
    if (seen == null || r.at.isAfter(seen.at)) latest[r.user] = r;
  }
  final tally = <String, int>{};
  for (final r in latest.values) {
    tally[r.level] = (tally[r.level] ?? 0) + 1;
  }
  return tally;
}

/// The new status, or null when the current one should stay.
String? decideCrowd(Map<String, int> tally) {
  if (tally.isEmpty) return null;
  final ranked = tally.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  if (ranked.first.value < crowdVotesNeeded) return null;
  if (ranked.length > 1 && ranked[1].value == ranked.first.value) return null; // tie
  return ranked.first.key;
}
