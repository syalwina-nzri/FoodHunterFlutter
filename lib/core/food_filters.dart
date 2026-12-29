import '../models/food_stall.dart';

/// Food type and price range filters. Types are guessed from name and tags.
const foodTypes = <String, String>{
  'Rice': r'nasi|rice|briyani|gepuk|penyet',
  'Noodles': r'mee|noodle|kuey ?teow|laksa|ramen|pasta',
  'Western': r'western|steak|pizza|chicken chop|burger|grill',
  'Fast Food': r"fast food|mcdonald|kfc|burger king|marrybrown|subway|domino|taco bell",
  'Drinks & Cafe': r'caf[eé]|coffee|kopi|tea|boba|mixue|zus|starbucks|juice|air balang',
  'Seafood & Tomyam': r'seafood|tom ?yam|ikan|ketam',
};

bool matchesFoodType(FoodStall s, String type) {
  final pattern = foodTypes[type];
  if (pattern == null) return true; // "Any Food"
  return RegExp('\\b($pattern)', caseSensitive: false)
      .hasMatch('${s.name} ${s.tags.join(' ')}');
}

const priceRanges = ['Any Price', 'Up to RM 5', 'RM 5-10', 'Above RM 10'];

/// Based on the stall's lowest price; stalls without a number only match "Any Price".
bool matchesPrice(FoodStall s, String range) {
  final p = s.minPrice;
  return switch (range) {
    'Up to RM 5' => p <= 5,
    'RM 5-10' => p > 5 && p <= 10,
    'Above RM 10' => p > 10 && p != double.maxFinite,
    _ => true,
  };
}
