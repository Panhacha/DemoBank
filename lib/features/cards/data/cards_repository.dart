import 'dart:math';

import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/demo/demo_sandbox.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class BankCardModel {
  const BankCardModel({
    required this.id,
    required this.holderName,
    required this.cardLabel,
    required this.cardBrand,
    required this.cardType,
    required this.cardLast4,
    required this.expiryMonth,
    required this.expiryYear,
    required this.spendingLimitUsd,
    required this.onlinePaymentsEnabled,
    required this.internationalEnabled,
    required this.status,
    required this.lockedByAdmin,
    this.accountId,
    this.accountNo,
    this.frozenReason,
  });

  final String id;
  final String? accountId;
  final String? accountNo;
  final String holderName;
  final String cardLabel;
  final String cardBrand;
  final String cardType;
  final String cardLast4;
  final int expiryMonth;
  final int expiryYear;
  final double spendingLimitUsd;
  final bool onlinePaymentsEnabled;
  final bool internationalEnabled;
  final String status;
  final bool lockedByAdmin;
  final String? frozenReason;

  bool get isFrozen => status == 'frozen';
  bool get isBlocked => status == 'blocked';
  bool get isRestrictedByAdmin => isBlocked || lockedByAdmin;

  factory BankCardModel.fromJson(Map<String, dynamic> json) {
    return BankCardModel(
      id: (json['id'] ?? '').toString(),
      accountId: json['account_id']?.toString(),
      accountNo: json['account_no']?.toString(),
      holderName: (json['holder_name'] ?? 'DEMO USER').toString(),
      cardLabel: (json['card_label'] ?? 'Demo Virtual Card').toString(),
      cardBrand: (json['card_brand'] ?? 'MASTERCARD').toString().toUpperCase(),
      cardType: (json['card_type'] ?? 'virtual').toString().toLowerCase(),
      cardLast4: (json['card_last4'] ?? '8824').toString(),
      expiryMonth: (json['expiry_month'] as num?)?.toInt() ?? 12,
      expiryYear: (json['expiry_year'] as num?)?.toInt() ?? 2029,
      spendingLimitUsd: (json['spending_limit_usd'] as num?)?.toDouble() ?? 2500.0,
      onlinePaymentsEnabled: (json['online_payments_enabled'] as bool?) ?? true,
      internationalEnabled: (json['international_enabled'] as bool?) ?? true,
      status: (json['status'] ?? 'active').toString().toLowerCase(),
      lockedByAdmin: (json['locked_by_admin'] as bool?) ?? false,
      frozenReason: json['frozen_reason']?.toString(),
    );
  }

  BankCardModel copyWith({
    double? spendingLimitUsd,
    bool? onlinePaymentsEnabled,
    bool? internationalEnabled,
    String? status,
    String? frozenReason,
  }) {
    return BankCardModel(
      id: id,
      accountId: accountId,
      accountNo: accountNo,
      holderName: holderName,
      cardLabel: cardLabel,
      cardBrand: cardBrand,
      cardType: cardType,
      cardLast4: cardLast4,
      expiryMonth: expiryMonth,
      expiryYear: expiryYear,
      spendingLimitUsd: spendingLimitUsd ?? this.spendingLimitUsd,
      onlinePaymentsEnabled: onlinePaymentsEnabled ?? this.onlinePaymentsEnabled,
      internationalEnabled: internationalEnabled ?? this.internationalEnabled,
      status: status ?? this.status,
      lockedByAdmin: lockedByAdmin,
      frozenReason: frozenReason ?? this.frozenReason,
    );
  }
}

class CardsRepository {
  CardsRepository(this._client, {this.isDemoMode = false});

  final SupabaseClient? _client;
  final bool isDemoMode;

  final List<BankCardModel> _demoCards = [
    const BankCardModel(
      id: 'demo-local-card',
      holderName: 'DEMO USER',
      cardLabel: 'Demo Virtual Mastercard',
      cardBrand: 'MASTERCARD',
      cardType: 'virtual',
      cardLast4: '8824',
      expiryMonth: 12,
      expiryYear: 2029,
      spendingLimitUsd: 2500,
      onlinePaymentsEnabled: true,
      internationalEnabled: true,
      status: 'active',
      lockedByAdmin: false,
    ),
  ];

  bool get _useDemoStore =>
      isDemoMode || _client == null || _client.auth.currentUser == null;

  Future<List<BankCardModel>> fetchMyCards() async {
    if (_useDemoStore) {
      return List.unmodifiable(_demoCards);
    }

    final raw = await _client!.rpc('customer_list_cards');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((row) => BankCardModel.fromJson(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  Future<BankCardModel?> issueCard({
    required String cardBrand,
    required String cardLabel,
    required String cardType,
    String? last4,
    double spendingLimitUsd = 2500.0,
  }) async {
    final cleanLast4 = (last4 != null && RegExp(r'^\d{4}$').hasMatch(last4))
        ? last4
        : (1000 + Random().nextInt(9000)).toString();

    if (_useDemoStore) {
      final created = BankCardModel(
        id: 'demo-card-${DateTime.now().millisecondsSinceEpoch}',
        holderName: 'DEMO USER',
        cardLabel: cardLabel.trim().isEmpty ? 'Virtual $cardBrand' : cardLabel.trim(),
        cardBrand: cardBrand.toUpperCase(),
        cardType: cardType.toLowerCase(),
        cardLast4: cleanLast4,
        expiryMonth: DateTime.now().month,
        expiryYear: DateTime.now().year + 4,
        spendingLimitUsd: spendingLimitUsd,
        onlinePaymentsEnabled: true,
        internationalEnabled: true,
        status: 'active',
        lockedByAdmin: false,
      );
      _demoCards.insert(0, created);
      return created;
    }

    final raw = await _client!.rpc(
      'customer_issue_card',
      params: {
        'p_card_brand': cardBrand.toUpperCase(),
        'p_card_label': cardLabel.trim(),
        'p_card_type': cardType.toLowerCase(),
        'p_card_last4': cleanLast4,
        'p_spending_limit_usd': spendingLimitUsd,
      },
    );
    if (raw is Map) {
      return BankCardModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  Future<BankCardModel?> updatePreferences({
    required String cardId,
    bool? freeze,
    bool? onlineEnabled,
    bool? internationalEnabled,
    double? spendingLimitUsd,
  }) async {
    if (_useDemoStore || cardId.startsWith('demo-')) {
      final idx = _demoCards.indexWhere((c) => c.id == cardId);
      if (idx == -1) return null;
      final existing = _demoCards[idx];
      final updated = existing.copyWith(
        status: freeze == null ? existing.status : (freeze ? 'frozen' : 'active'),
        onlinePaymentsEnabled: onlineEnabled ?? existing.onlinePaymentsEnabled,
        internationalEnabled:
            internationalEnabled ?? existing.internationalEnabled,
        spendingLimitUsd: spendingLimitUsd ?? existing.spendingLimitUsd,
      );
      _demoCards[idx] = updated;
      return updated;
    }

    final raw = await _client!.rpc(
      'customer_update_card_preferences',
      params: {
        'p_card_id': cardId,
        'p_freeze': ?freeze,
        'p_online_enabled': ?onlineEnabled,
        'p_intl_enabled': ?internationalEnabled,
        'p_spending_limit_usd': ?spendingLimitUsd,
      },
    );

    if (raw is Map) {
      return BankCardModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }
}

final cardsRepositoryProvider = Provider<CardsRepository>((ref) {
  if (ref.watch(demoSandboxActiveProvider)) {
    return CardsRepository(null, isDemoMode: true);
  }
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return CardsRepository(Supabase.instance.client);
  }
  return CardsRepository(null, isDemoMode: true);
});
