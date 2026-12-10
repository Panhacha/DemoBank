import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/widgets/async_state_view.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/profile/domain/customer_profile.dart';
import 'package:demo_bank_app/features/profile/presentation/profile_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';

class ProfileHomeScreen extends ConsumerWidget {
  const ProfileHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isKhmer = ref.watch(localeProvider).languageCode == 'km';
    final profileAsync = ref.watch(customerProfileProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? Colors.transparent : const Color(0xFF090D16),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          isKhmer ? 'មជ្ឈមណ្ឌលគណនី និងប្រវត្តិរូប' : 'Profile & Account Hub',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history, color: Colors.white70),
            tooltip: isKhmer ? 'ប្រវត្តិផ្លាស់ប្តូរ' : 'Change History',
            onPressed: () => context.push('/profile/history'),
          ),
        ],
      ),
      body: AsyncStateView<CustomerProfile>(
        isLoading: profileAsync.isLoading,
        error: profileAsync.error,
        data: profileAsync.asData?.value,
        onRetry: () => ref.read(customerProfileProvider.notifier).refresh(),
        builder: (context, profile) => RefreshIndicator(
          onRefresh: () => ref.read(customerProfileProvider.notifier).refresh(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Profile Header Hero Card
                _buildProfileHeroCard(context, profile, isKhmer),

                const SizedBox(height: 16),

                // 2. Profile Completeness Ring Card
                _buildCompletenessCard(context, profile, isKhmer),

                const SizedBox(height: 20),

                // 3. Section: Account & Identity Management
                _buildSectionTitle(
                  isKhmer ? 'ការគ្រប់គ្រងគណនី និងអត្តសញ្ញាណ' : 'Account & Identity',
                ),
                _buildHubItem(
                  context,
                  icon: Icons.person_outline,
                  iconColor: const Color(0xFF38BDF8),
                  title: isKhmer ? 'ព័ត៌មានផ្ទាល់ខ្លួន' : 'Personal Information',
                  subtitle: profile.fullAddressString,
                  trailingBadge: profile.identityLocked
                      ? _buildBadge(
                          label: isKhmer ? 'អត្តសញ្ញាណចាក់សោ' : 'KYC Locked',
                          color: const Color(0xFF3B82F6),
                        )
                      : null,
                  onTap: () => context.push('/profile/personal-info'),
                ),
                _buildHubItem(
                  context,
                  icon: Icons.assignment_outlined,
                  iconColor: const Color(0xFFA78BFA),
                  title: isKhmer ? 'សំណើកែប្រែទិន្នន័យ' : 'Change Requests',
                  subtitle: isKhmer ? 'តាមដានស្ថានភាពសំណើ' : 'Track pending reviews',
                  onTap: () => context.push('/profile/change-requests'),
                ),
                _buildHubItem(
                  context,
                  icon: Icons.verified_user_outlined,
                  iconColor: const Color(0xFF34D399),
                  title: isKhmer ? 'ផ្ទៀងផ្ទាត់អត្តសញ្ញាណ (KYC)' : 'Identity Verification (KYC)',
                  subtitle: profile.kycStatus == 'verified'
                      ? (isKhmer ? 'កម្រិត ${profile.kycLevel} ផ្ទៀងផ្ទាត់រួចរាល់' : 'Level ${profile.kycLevel} Verified')
                      : (isKhmer ? 'មិនទាន់ផ្ទៀងផ្ទាត់' : 'Unverified'),
                  onTap: () => context.push(AppRoutes.securityKyc),
                ),
                _buildHubItem(
                  context,
                  icon: Icons.account_balance_outlined,
                  iconColor: const Color(0xFF38BDF8),
                  title: isKhmer ? 'ព័ត៌មានគណនី និងកម្រិតកំណត់' : 'Account Details & Limits',
                  subtitle: isKhmer ? 'កម្រិតប្រតិបត្តិការ លិខិតបញ្ជាក់ និងការចែករំលែក' : 'Limits, Bank Certificate, Share & Closure',
                  onTap: () => context.push('/profile/account-info'),
                ),

                const SizedBox(height: 16),

                // 4. Section: Security & System Settings
                _buildSectionTitle(
                  isKhmer ? 'សុវត្ថិភាព និងការកំណត់' : 'Security & Settings',
                ),
                _buildHubItem(
                  context,
                  icon: Icons.shield_outlined,
                  iconColor: const Color(0xFF10B981),
                  title: isKhmer ? 'មជ្ឈមណ្ឌលសុវត្ថិភាព' : 'Security Center',
                  subtitle: isKhmer ? 'PIN, Biometrics, 2FA, ឧបករណ៍' : 'PIN, Biometrics, 2FA, Devices',
                  onTap: () => context.push(AppRoutes.security),
                ),
                _buildHubItem(
                  context,
                  icon: Icons.language,
                  iconColor: const Color(0xFF60A5FA),
                  title: isKhmer ? 'ភាសា និងរូបរាងកម្មវិធី' : 'Language & Appearance',
                  subtitle: isKhmer ? 'ខ្មែរ / English, Dark Mode' : 'Khmer / English, Dark Mode',
                  onTap: () => context.push(AppRoutes.settings),
                ),
                _buildHubItem(
                  context,
                  icon: Icons.notifications_none_outlined,
                  iconColor: const Color(0xFFF472B6),
                  title: isKhmer ? 'ការជូនដំណឹង' : 'Notification Settings',
                  subtitle: isKhmer ? 'សារជូនដំណឹង និងការដាស់តឿន' : 'Push alerts & rules',
                  onTap: () => context.push(AppRoutes.notifications),
                ),
                _buildHubItem(
                  context,
                  icon: Icons.account_balance_wallet_outlined,
                  iconColor: const Color(0xFFFBBF24),
                  title: isKhmer ? 'គណនី និងប័ណ្ណធនាគារ' : 'Accounts & Cards',
                  subtitle: isKhmer ? 'គ្រប់គ្រងគណនី និងកាតរបស់អ្នក' : 'Manage accounts & cards',
                  onTap: () => context.push(AppRoutes.accounts),
                ),

                const SizedBox(height: 16),

                // 5. Section: Support & Legal
                _buildSectionTitle(
                  isKhmer ? 'ជំនួយ និងឯកជនភាព' : 'Help & Privacy',
                ),
                _buildHubItem(
                  context,
                  icon: Icons.help_outline,
                  iconColor: const Color(0xFF94A3B8),
                  title: isKhmer ? 'ជំនួយ និងសេវាបម្រើអតិថិជន' : 'Help & Customer Support',
                  subtitle: isKhmer ? 'សំបុត្រជំនួយ ទំនាក់ទំនង Admin ២៤/៧' : 'Support tickets, hotline, chat',
                  onTap: () => context.push(AppRoutes.support),
                ),
                _buildHubItem(
                  context,
                  icon: Icons.privacy_tip_outlined,
                  iconColor: const Color(0xFF38BDF8),
                  title: isKhmer ? 'គោលការណ៍ឯកជនភាព' : 'Privacy & Data Rights',
                  subtitle: isKhmer ? 'សិទ្ធិទិន្នន័យ និងលក្ខខណ្ឌប្រើប្រាស់' : 'PDPA, Data Export & Terms',
                  onTap: () => _showPrivacySheet(context, isKhmer),
                ),

                const SizedBox(height: 28),

                // 6. Sign Out Button
                OutlinedButton.icon(
                  onPressed: () => _confirmSignOut(context, ref, isKhmer),
                  icon: const Icon(Icons.logout, color: Color(0xFFF87171)),
                  label: Text(
                    isKhmer ? 'ចាកចេញពីគណនី' : 'Sign Out',
                    style: const TextStyle(
                      color: Color(0xFFF87171),
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: const Color(0xFFEF4444).withOpacity(0.4)),
                    backgroundColor: const Color(0xFFEF4444).withOpacity(0.08),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),

                const SizedBox(height: 36),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfileHeroCard(BuildContext context, CustomerProfile profile, bool isKhmer) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF131D31),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.4),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Avatar
              Stack(
                children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: const Color(0xFF1E293B),
                    backgroundImage: profile.avatarUrl != null
                        ? NetworkImage(profile.avatarUrl!)
                        : null,
                    child: profile.avatarUrl == null
                        ? Text(
                            profile.primaryName.isNotEmpty
                                ? profile.primaryName[0].toUpperCase()
                                : 'U',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF60A5FA),
                            ),
                          )
                        : null,
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: GestureDetector(
                      onTap: () => context.push('/profile/personal-info'),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB),
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF131D31), width: 2),
                        ),
                        child: const Icon(Icons.edit, size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              // Name and Email
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.primaryName,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      profile.maskedEmail,
                      style: const TextStyle(color: Colors.white60, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    // KYC status badge
                    _buildKycStatusBadge(profile, isKhmer),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),
          const Divider(color: Colors.white12, height: 1),
          const SizedBox(height: 12),

          // Customer ID copy chip
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.badge_outlined, size: 16, color: Colors.white54),
                  const SizedBox(width: 6),
                  Text(
                    isKhmer ? 'អត្តលេខអតិថិជន:' : 'Customer ID:',
                    style: const TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    profile.customerId,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: profile.customerId));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isKhmer
                            ? 'បានចម្លងអត្តលេខអតិថិជន: ${profile.customerId}'
                            : 'Copied Customer ID: ${profile.customerId}',
                      ),
                      duration: const Duration(seconds: 2),
                      backgroundColor: const Color(0xFF10B981),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.copy, size: 14, color: Color(0xFF60A5FA)),
                      const SizedBox(width: 4),
                      Text(
                        isKhmer ? 'ចម្លង' : 'Copy',
                        style: const TextStyle(
                          color: Color(0xFF60A5FA),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKycStatusBadge(CustomerProfile profile, bool isKhmer) {
    final isVerified = profile.kycStatus == 'verified';
    final color = isVerified ? const Color(0xFF10B981) : const Color(0xFF38BDF8);
    final text = isVerified
        ? (isKhmer ? 'KYC បានផ្ទៀងផ្ទាត់ (Level ${profile.kycLevel})' : 'KYC Verified (Level ${profile.kycLevel})')
        : (isKhmer ? 'KYC មិនទាន់ផ្ទៀងផ្ទាត់' : 'KYC Unverified');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isVerified ? Icons.check_circle : Icons.info_outline,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompletenessCard(BuildContext context, CustomerProfile profile, bool isKhmer) {
    final pct = profile.completenessPercent;
    final checklist = profile.completenessChecklist;
    final missingCount = checklist.where((c) => !c.isCompleted).length;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Radial Progress Indicator
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 52,
                    height: 52,
                    child: CircularProgressIndicator(
                      value: pct / 100,
                      strokeWidth: 5,
                      backgroundColor: Colors.white12,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        pct >= 80
                            ? const Color(0xFF10B981)
                            : pct >= 50
                                ? const Color(0xFF3B82F6)
                                : const Color(0xFFF59E0B),
                      ),
                    ),
                  ),
                  Text(
                    '$pct%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isKhmer ? 'ភាពពេញលេញនៃប្រវត្តិរូប' : 'Profile Completeness',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      missingCount == 0
                          ? (isKhmer ? 'ប្រវត្តិរូបពេញលេញ ១០០%' : 'Profile is 100% complete!')
                          : (isKhmer
                              ? 'នៅសល់ $missingCount ចំណុចទៀតដើម្បីបំពេញបន្ថែម'
                              : '$missingCount items remaining to complete'),
                      style: TextStyle(
                        color: missingCount == 0 ? const Color(0xFF34D399) : Colors.white60,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.white54),
                onPressed: () => _showChecklistSheet(context, checklist, isKhmer),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showChecklistSheet(
    BuildContext context,
    List<CompletenessItem> checklist,
    bool isKhmer,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              isKhmer ? 'បញ្ជីផ្ទៀងផ្ទាត់ភាពពេញលេញ' : 'Profile Checklist',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            ...checklist.map((item) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      item.isCompleted ? Icons.check_circle : Icons.radio_button_unchecked,
                      color: item.isCompleted ? const Color(0xFF10B981) : Colors.white38,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        item.title(isKhmer),
                        style: TextStyle(
                          color: item.isCompleted ? Colors.white : Colors.white70,
                          fontSize: 14,
                          decoration: item.isCompleted ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ),
                    Text(
                      '+${item.weight}%',
                      style: TextStyle(
                        color: item.isCompleted ? const Color(0xFF34D399) : Colors.white38,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          color: Colors.white54,
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildHubItem(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    Widget? trailingBadge,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF131D31),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.04)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
        subtitle: Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (trailingBadge != null) ...[
              trailingBadge,
              const SizedBox(width: 8),
            ],
            const Icon(Icons.chevron_right, color: Colors.white30, size: 20),
          ],
        ),
        onTap: onTap,
      ),
    );
  }

  Widget _buildBadge({required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }

  void _showPrivacySheet(BuildContext context, bool isKhmer) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              isKhmer ? 'គោលការណ៍ឯកជនភាព និងសិទ្ធិទិន្នន័យ (PDPA)' : 'Privacy & Data Protection Rights',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              isKhmer
                  ? 'Demo Bank ការពារទិន្នន័យផ្ទាល់ខ្លួនរបស់អ្នកស្របតាមបទប្បញ្ញត្តិស្ដីពីកិច្ចការពារទិន្នន័យបុគ្គល។ ទិន្នន័យទាំងអស់ត្រូវបានអ៊ិនគ្រីប (End-to-End Encryption) និងរក្សាទុកដោយសុវត្ថិភាព។'
                  : 'Demo Bank safeguards your personal data under global PDPA principles. All data is encrypted at rest and in transit.',
              style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void _confirmSignOut(BuildContext context, WidgetRef ref, bool isKhmer) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isKhmer ? 'ចាកចេញពីគណនី?' : 'Sign Out?',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Text(
          isKhmer
              ? 'តើអ្នកប្រាកដជាចង់ចាកចេញពីគណនីរបស់អ្នកមែនទេ?'
              : 'Are you sure you want to sign out of your account?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              isKhmer ? 'បោះបង់' : 'Cancel',
              style: const TextStyle(color: Colors.white54),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(authControllerProvider.notifier).signOut();
              if (context.mounted) {
                context.go(AppRoutes.login);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: Text(isKhmer ? 'ចាកចេញ' : 'Sign Out'),
          ),
        ],
      ),
    );
  }
}
