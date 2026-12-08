import 'package:flutter_test/flutter_test.dart';
import 'package:demo_bank_app/features/profile/domain/cambodia_address.dart';
import 'package:demo_bank_app/features/profile/domain/customer_profile.dart';
import 'package:demo_bank_app/features/profile/domain/profile_formatters.dart';

void main() {
  group('ProfileFormatters Tests', () {
    test('normalizeKhmer normalizes NFC correctly', () {
      const raw = 'សុខ បញ្ញា';
      final normalized = ProfileFormatters.normalizeKhmer(raw);
      expect(normalized, equals('សុខ បញ្ញា'));
    });

    test('maskEmail masks email properly', () {
      expect(ProfileFormatters.maskEmail('panha@gmail.com'), equals('p***@gmail.com'));
      expect(ProfileFormatters.maskEmail('john.doe@bank.com.kh'), equals('j***@bank.com.kh'));
      expect(ProfileFormatters.maskEmail('a@b.com'), equals('***@b.com'));
    });

    test('maskPhone masks phone properly', () {
      expect(ProfileFormatters.maskPhone('+85598765432'), equals('098 *** 432'));
      expect(ProfileFormatters.maskPhone('098765432'), equals('098 *** 432'));
    });

    test('isAdult validates 18+ requirement', () {
      final now = DateTime.now();
      final adultDob = DateTime(now.year - 20, now.month, now.day);
      final minorDob = DateTime(now.year - 16, now.month, now.day);

      expect(ProfileFormatters.isAdult(adultDob), isTrue);
      expect(ProfileFormatters.isAdult(minorDob), isFalse);
    });

    test('isValidPhone and isValidEmail', () {
      expect(ProfileFormatters.isValidPhone('098765432'), isTrue);
      expect(ProfileFormatters.isValidPhone('+85598765432'), isTrue);
      expect(ProfileFormatters.isValidPhone('123'), isFalse);

      expect(ProfileFormatters.isValidEmail('panha@gmail.com'), isTrue);
      expect(ProfileFormatters.isValidEmail('invalid-email'), isFalse);
    });
  });

  group('CambodiaAddressData Tests', () {
    test('Provinces and cascading districts/communes are seeded', () {
      expect(CambodiaAddressData.provinces, isNotEmpty);
      final phnomPenh = CambodiaAddressData.provinces.firstWhere((p) => p.code == 'PP');
      expect(phnomPenh.nameKm, contains('ភ្នំពេញ'));
      expect(phnomPenh.districts, isNotEmpty);

      final dounPenh = phnomPenh.districts.firstWhere((d) => d.nameEn.contains('Doun Penh'));
      expect(dounPenh.nameKm, contains('ដូនពេញ'));
      expect(dounPenh.communes, isNotEmpty);
      expect(dounPenh.communes.first.postalCode, isNotEmpty);
    });
  });

  group('CustomerProfile Completeness & Logic', () {
    test('calculates completeness percentage and checklist correctly', () {
      final profile = CustomerProfile(
        userId: 'u1',
        customerId: 'CUST-84920184',
        displayName: 'Sok Panha',
        email: 'panha@gmail.com',
        emailVerifiedAt: DateTime.now(),
        phoneE164: '+85598765432',
        phoneVerifiedAt: DateTime.now(),
        dateOfBirth: DateTime(1996, 5, 12),
        province: 'Phnom Penh',
        avatarPath: 'avatars/u1.jpg',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      expect(profile.completenessPercent, greaterThanOrEqualTo(80));
      expect(profile.primaryName, equals('Sok Panha'));
      expect(profile.maskedEmail, equals('p***@gmail.com'));
      expect(profile.maskedPhone, equals('098 *** 432'));
      expect(profile.completenessChecklist, isNotEmpty);
    });
  });
}
