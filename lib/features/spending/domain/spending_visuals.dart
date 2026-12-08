import 'package:flutter/material.dart';

class CategoryIconChoice {
  const CategoryIconChoice({required this.key, required this.icon});
  final String key;
  final IconData icon;
}

abstract final class SpendingVisuals {
  static const List<CategoryIconChoice> iconChoices = [
    CategoryIconChoice(key: 'restaurant', icon: Icons.restaurant_outlined),
    CategoryIconChoice(key: 'coffee', icon: Icons.local_cafe_outlined),
    CategoryIconChoice(key: 'directions_car', icon: Icons.directions_car_outlined),
    CategoryIconChoice(key: 'shopping_bag', icon: Icons.shopping_bag_outlined),
    CategoryIconChoice(key: 'receipt_long', icon: Icons.receipt_long_outlined),
    CategoryIconChoice(key: 'medical_services', icon: Icons.medical_services_outlined),
    CategoryIconChoice(key: 'school', icon: Icons.school_outlined),
    CategoryIconChoice(key: 'movie', icon: Icons.movie_outlined),
    CategoryIconChoice(key: 'payments', icon: Icons.payments_outlined),
    CategoryIconChoice(key: 'swap_horiz', icon: Icons.swap_horiz_rounded),
    CategoryIconChoice(key: 'home', icon: Icons.home_outlined),
    CategoryIconChoice(key: 'flight', icon: Icons.flight_takeoff_rounded),
    CategoryIconChoice(key: 'fitness', icon: Icons.fitness_center_outlined),
    CategoryIconChoice(key: 'gift', icon: Icons.card_giftcard_rounded),
    CategoryIconChoice(key: 'pets', icon: Icons.pets_outlined),
    CategoryIconChoice(key: 'category', icon: Icons.category_outlined),
  ];

  static const List<String> colorChoices = [
    '#0EA5E9',
    '#3B82F6',
    '#EC4899',
    '#8B5CF6',
    '#EF4444',
    '#06B6D4',
    '#14B8A6',
    '#10B981',
    '#64748B',
    '#94A3B8',
  ];

  static IconData iconForKey(String? key) {
    for (final c in iconChoices) {
      if (c.key == key) return c.icon;
    }
    return Icons.category_outlined;
  }

  static Color colorFromHex(String? hex) {
    final cleaned = (hex ?? '').replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final value = int.tryParse('FF$cleaned', radix: 16);
      if (value != null) return Color(value);
    }
    return const Color(0xFF94A3B8);
  }
}

