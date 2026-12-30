import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/food_stall.dart';
import 'common.dart';

/// Home / Search list item: photo, name, place · distance, rating + crowd, price.
class StallCard extends StatelessWidget {
  final FoodStall stall;
  final VoidCallback onTap;
  const StallCard({super.key, required this.stall, required this.onTap});

  /// "RM 3-8" / "RM 10 - RM 30" -> "RM 3" / "RM 10" (lowest price); others unchanged.
  static String fromPrice(FoodStall s) {
    final m = s.minPrice;
    if (m == double.maxFinite) return s.price;
    return 'RM ${m == m.roundToDouble() ? m.toInt() : m.toStringAsFixed(1)}';
  }

  /// "RM 1-20" or "Est. RM 5-10" -> the whole range; null for a single price.
  static String? priceRange(FoodStall s) {
    final m = RegExp(r'(\d+)\s*-\s*(?:RM\s*)?(\d+)').firstMatch(s.price);
    return m == null ? null : 'RM ${m[1]}-${m[2]}';
  }

  @override
  Widget build(BuildContext context) {
    final rated = stall.rating > 0;
    final priced = stall.minPrice != double.maxFinite;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              StallImage(
                  url: stall.imageUrl,
                  width: 82,
                  height: 82,
                  radius: BorderRadius.circular(18)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(stall.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary)),
                  const SizedBox(height: 3),
                  // The address shortens first so the distance is always visible.
                  Row(children: [
                    Flexible(
                      child: Text(stall.location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.tabInactive)),
                    ),
                    Text(' · ${stall.distance}',
                        style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.tabInactive)),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Text(rated ? '★ ${stall.rating.toStringAsFixed(1)}' : '★ New',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: rated ? AppColors.textPrimary : AppColors.tabInactive)),
                    const SizedBox(width: 8),
                    Flexible(
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: CrowdBadge(crowd: stall.crowd))),
                  ]),
                  const SizedBox(height: 6),
                  OpenStatusChip(open: stall.isOpen, known: stall.hasKnownHours),
                ]),
              ),
              const SizedBox(width: 8),
              Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(priceRange(stall) ?? fromPrice(stall),
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.orangeGold)),
                if (priced)
                  Text(
                      stall.price.startsWith('Est.')
                          ? (priceRange(stall) == null ? 'est. from' : 'estimate')
                          : (priceRange(stall) == null ? 'from' : 'per person'),
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.tabInactive)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
