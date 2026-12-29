import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/app_theme.dart';
import '../models/food_stall.dart';

void showSnack(BuildContext context, String message, {bool error = false}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(message),
    backgroundColor: error ? AppColors.logoutRed : null,
    behavior: SnackBarBehavior.floating,
  ));
}

String timeAgo(DateTime? t) {
  if (t == null) return 'Just now';
  final diff = DateTime.now().difference(t);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return DateFormat('d MMM').format(t);
}

/// Remote image with the green placeholder used across the app.
class StallImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final BorderRadius? radius;
  const StallImage({super.key, required this.url, this.width, this.height, this.radius});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: width,
      height: height,
      color: const Color(0xFFE8F5E9),
      child: const Icon(Icons.restaurant, color: AppColors.primaryLight, size: 32),
    );
    final child = url.isEmpty
        ? placeholder
        : CachedNetworkImage(
            imageUrl: url,
            width: width,
            height: height,
            fit: BoxFit.cover,
            placeholder: (_, _) => placeholder,
            errorWidget: (_, _, _) => placeholder,
          );
    return radius == null ? child : ClipRRect(borderRadius: radius!, child: child);
  }
}

class CrowdBadge extends StatelessWidget {
  final String crowd;
  final bool compact;
  const CrowdBadge({super.key, required this.crowd, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: 4),
      decoration: BoxDecoration(
        color: Crowd.background(crowd),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text('● ${Crowd.label(crowd)}',
          style: TextStyle(
              fontSize: 11, color: Crowd.color(crowd), fontWeight: FontWeight.w600)),
    );
  }
}

class OpenStatusChip extends StatelessWidget {
  final bool open;
  final bool known;
  const OpenStatusChip({super.key, required this.open, this.known = true});

  @override
  Widget build(BuildContext context) {
    final c = !known
        ? AppColors.textSecondary
        : open
            ? const Color(0xFF16A34A)
            : AppColors.logoutRed;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(!known ? 'Hours unknown' : (open ? 'Open now' : 'Closed'),
          style: TextStyle(fontSize: 10, color: c, fontWeight: FontWeight.w600)),
    );
  }
}

class StarRow extends StatelessWidget {
  final int rating;
  final double size;
  const StarRow({super.key, required this.rating, this.size = 14});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          5,
          (i) => Icon(i < rating ? Icons.star_rounded : Icons.star_outline_rounded,
              size: size, color: AppColors.star),
        ),
      );
}

String ratingText(FoodStall s) =>
    s.rating > 0 ? '★ ${s.rating.toStringAsFixed(1)}' : 'No reviews';

Color tagColor(String tag) {
  switch (tag.toLowerCase()) {
    case 'must try':
    case 'popular':
    case 'favorite':
      return AppColors.tagRed;
    case 'affordable':
    case 'good value':
    case 'budget':
      return AppColors.tagGreen;
    case 'halal':
      return AppColors.tagTeal;
    case 'friendly staff':
    case 'service':
      return AppColors.tagBlue;
    case 'sedap!':
    case 'tasty':
      return AppColors.tagGold;
    case 'premium':
      return AppColors.tagPurple;
    default:
      return AppColors.primary;
  }
}

class TagPill extends StatelessWidget {
  final String tag;
  const TagPill(this.tag, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = tagColor(tag);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(tag, style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.w600)),
    );
  }
}

/// Selectable chip used for filters / tags.
class FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? selectedColor;
  const FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.selectedColor,
  });

  @override
  Widget build(BuildContext context) {
    final bg = selectedColor ?? AppColors.primary;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? bg : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? bg : AppColors.gray300),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: selected ? Colors.white : AppColors.textSecondary)),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final String emoji;
  final String message;
  const EmptyState({super.key, required this.emoji, required this.message});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(emoji, style: const TextStyle(fontSize: 48)),
            const SizedBox(height: 12),
            Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 15)),
          ]),
        ),
      );
}

/// Section label in the forms ("EMAIL", "PASSWORD"...).
class FieldLabel extends StatelessWidget {
  final String text;
  const FieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Text(text,
            style: const TextStyle(
                fontSize: 12,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary)),
      );
}
