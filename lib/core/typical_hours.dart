/// Usual hours for a kind of food business, guessed from its name. Only an
/// estimate for places with no listed hours: never use it to say open/closed.
/// Returns null when the name says nothing useful.
String? typicalHours(String stallName) {
  final name = stallName.toLowerCase();
  for (final (pattern, hours) in _rules) {
    if (RegExp(pattern).hasMatch(name)) return hours.isEmpty ? null : hours;
  }
  return null;
}

/// First match wins: chains first, then dishes, then kinds of business.
const _rules = <(String, String)>[
  (r'^(7e|e mart|ali mart|igb)\b', ''), // shops / buildings
  (r'mcdonald|kfc|burger king|marrybrown|richeese|pop meals', '08:00 - 23:00'),
  (r'starbucks|coffee bean|zus|luckin|kenangan|richiamo|bask bear|coffee jiwa|mf coffee',
      '08:00 - 22:00'),
  (r'mixue|bingxue|wedrink|tealive|boba|chaxin|momoyo|susbuddy|baskin|llaollao',
      '10:00 - 22:00'),
  (r"pizza|domino|subway|taco bell|nando|secret recipe|sushi king|miscusi", '10:00 - 22:00'),
  (r'nasi lemak', '07:00 - 14:00'),
  (r'roti|kopitiam|copitiam|kopi\b', '07:00 - 22:00'),
  (r'nasi kandar|mamak|bistro|khulafa', '07:00 - 23:59'),
  (r'nasi kukus|nasi campur|nasi berlauk|nasi ayam|chicken rice|kantin|kafeteria',
      '08:00 - 17:00'),
  (r'goreng pisang|apam|kuih', '14:00 - 19:00'),
  (r'burger|satay|sate|yakiniku|steamboat|hot pot|bufet', '17:00 - 23:59'),
  (r'tom ?yam|seafood|鱼|ketam|thai|siam', '12:00 - 23:00'),
  (r'gepuk|penyet|ayam bakar|bebek|steak|arab|shawarma|shwarma', '11:00 - 22:00'),
  (r'gerai|warung|warong|kedai|medan selera|food avenue', '08:00 - 22:00'),
  (r'cafe|café|kafe|coffee', '10:00 - 22:00'),
  (r'restoran|restaurant', '10:00 - 22:00'),
];
