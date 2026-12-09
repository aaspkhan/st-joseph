import 'package:flutter/material.dart';
import '../models/od_models.dart';

class StatusBadge extends StatelessWidget {
  final OdStatus status;
  final bool isCompact;
  final bool isExpired;

  const StatusBadge({
    super.key,
    required this.status,
    this.isCompact = false,
    this.isExpired = false,
  });

  @override
  Widget build(BuildContext context) {
    final bool showExpired = status == OdStatus.approved && isExpired;
    final color = showExpired ? const Color(0xFF64748B) : status.color;
    final icon = showExpired ? Icons.timer_off_rounded : status.icon;
    final label = showExpired
        ? (isCompact ? 'Expired' : 'OD Pass (Expired)')
        : (isCompact ? status.shortLabel : status.label);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 8 : 12,
        vertical: isCompact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: color.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: isCompact ? 13 : 16,
            color: color,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: isCompact ? 11 : 12.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CategoryBadge extends StatelessWidget {
  final OdCategory category;
  final String? customLabel;
  final bool isCompact;

  const CategoryBadge({
    super.key,
    required this.category,
    this.customLabel,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    final label = (customLabel != null && customLabel!.trim().isNotEmpty)
        ? customLabel!.trim()
        : (isCompact ? category.shortLabel : category.label);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 8 : 10,
        vertical: isCompact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: category.color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: category.color.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            category.icon,
            size: isCompact ? 13 : 15,
            color: category.color,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: isCompact ? 11 : 12,
                fontWeight: FontWeight.w600,
                color: category.color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

