import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/widgets/async_state_view.dart';
import 'package:demo_bank_app/features/accounts/presentation/widgets/account_action_pin_sheet.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/profile/domain/account_detailed_info.dart';
import 'package:demo_bank_app/features/profile/presentation/profile_providers.dart';
import 'package:demo_bank_app/features/profile/utils/bank_certificate_pdf_generator.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/step_up_auth_sheet.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';

class AccountInfoScreen extends ConsumerStatefulWidget {
  final String? initialAccountId;

  const AccountInfoScreen({super.key, this.initialAccountId});

  @override
  ConsumerState<AccountInfoScreen> createState() => _AccountInfoScreenState();
}

class _AccountInfoScreenState extends ConsumerState<AccountInfoScreen> {
  String? _selectedAccountId;
  String? _revealedAccountNumber;
  bool _isRevealed = false;
  bool _isGeneratingPdf = false;

  @override
  void initState() {
    super.initState();
    _selectedAccountId = widget.initialAccountId;
  }

  Future<void> _handleReveal(AccountDetailedInfo info, bool isKhmer) async {
    if (_isRevealed) {
      setState(() => _isRevealed = false);
      return;
    }

    final token = await StepUpAuthSheet.requireStepUp(
      context,
      ref,
      actionScope: 'reveal_account_number',
      subtitleKm: 'ផ្ទៀងផ្ទាត់ PIN ដើម្បីបង្ហាញលេខគណនីពេញ',
      subtitleEn: 'Verify PIN to reveal full account number',
    );

    if (token == null) return;

    try {
      final repo = ref.read(profileRepositoryProvider);
      final raw = await repo.revealAccountNumber(
        info.accountId,
        stepUpToken: token.token,
      );

      if (mounted) {
        setState(() {
          _revealedAccountNumber = raw;
          _isRevealed = true;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isKhmer
                  ? 'បានបង្ហាញលេខគណនីពេញលេញ'
                  : 'Full account number revealed',
            ),
            duration: const Duration(seconds: 2),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error revealing account: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  Future<void> _handleGenerateAndPrintCertificate(
    AccountDetailedInfo info,
    bool isKhmer,
  ) async {
    setState(() => _isGeneratingPdf = true);

    try {
      final repo = ref.read(profileRepositoryProvider);
      final cert = await repo.generateCertificate(
        info.accountId,
        purpose: 'Proof of Account / Visa Application',
      );

      final pdfBytes = await BankCertificatePdfGenerator.generateCertificatePdf(
        accountInfo: info,
        certificate: cert,
        locale: isKhmer ? 'km' : 'en',
      );

      await Printing.layoutPdf(
        name: 'Bank-Certificate-${cert.certNumber}.pdf',
        onLayout: (_) => pdfBytes,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to generate certificate: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isGeneratingPdf = false);
      }
    }
  }

  void _handleShareDetails(AccountDetailedInfo info, bool isKhmer) {
    final accNo = _isRevealed && _revealedAccountNumber != null
        ? _revealedAccountNumber!
        : info.accountNumberMasked;

    final text = '''
====================================
DEMO COMMERCIAL BANK PLC.
ACCOUNT CONFIRMATION DETAILS
====================================
Account Holder: ${info.primaryOwnerName}
Customer ID: ${info.customerId}
Account Number: $accNo
Currency: ${info.currency}
Account Type: ${info.accountType.toUpperCase()}
Branch: ${info.branchName}
SWIFT / BIC Code: ${info.swiftCode}
====================================
Issued via Demo Bank App
''';

    Share.share(
      text,
      subject: 'Bank Account Details - ${info.primaryOwnerName}',
    );
  }

  void _showCloseAccountSheet(
    BuildContext context,
    AccountDetailedInfo info,
    bool isKhmer,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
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
                width: 44,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.warning_amber_rounded, color: Color(0xFFF87171), size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    isKhmer ? 'ស្នើសុំបិទគណនីធនាគារ' : 'Close Bank Account',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withOpacity(0.06)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isKhmer ? 'លក្ខខណ្ឌតម្រូវក្នុងការបិទគណនី៖' : 'Account Closure Requirements:',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildRequirementRow(
                    isKhmer ? 'សមតុល្យត្រូវតែស្មើ \$0.00 (ឬ ០ រៀល)' : 'Balance must be exactly 0.00',
                    info.balance == 0,
                  ),
                  const SizedBox(height: 6),
                  _buildRequirementRow(
                    isKhmer ? 'គ្មានប្រតិបត្តិការកំពុងរង់ចាំ' : 'No pending transactions or holds',
                    true,
                  ),
                  const SizedBox(height: 6),
                  _buildRequirementRow(
                    isKhmer ? 'ការរក្សាទុកទិន្នន័យស្របច្បាប់ (៥-១០ ឆ្នាំ តាមច្បាប់ធនាគារជាតិ)' : 'Statutory record retention (5-10 years under NBC law)',
                    true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (info.balance > 0) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isKhmer
                      ? 'គណនីរបស់អ្នកនៅមានសមតុល្យ ${info.formatCurrency(info.balance)}។ សូមផ្ទេរប្រាក់ចេញឱ្យអស់ជាមុនសិន។'
                      : 'Your account has a balance of ${info.formatCurrency(info.balance)}. Please withdraw or transfer all funds first.',
                  style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 13),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  context.push(AppRoutes.transfer);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(isKhmer ? 'ផ្ទេរប្រាក់ចេញ' : 'Transfer Funds Out'),
              ),
            ] else ...[
              Text(
                isKhmer
                    ? 'បន្ទាប់ពីបិទ គណនីនេះនឹងមិនអាចទទួល ឬផ្ទេរប្រាក់បានទៀតទេ។'
                    : 'Once closed, this account cannot send or receive payments.',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final nav = Navigator.of(context);
                  nav.pop();
                  final confirmed = await AccountActionPinSheet.show(
                    context,
                    title: isKhmer ? 'បញ្ជាក់ការបិទគណនី' : 'Confirm Account Closure',
                    message: isKhmer
                        ? 'សូមបញ្ចូលលេខកូដ PIN ៦ ខ្ទង់របស់អ្នកដើម្បីបញ្ជាក់ការបិទគណនី'
                        : 'Enter your 6-digit PIN to confirm closing this account',
                    onConfirmPin: (pin) async {
                      final repo = ref.read(profileRepositoryProvider);
                      await repo.closeAccount(
                        info.accountId,
                        reason: 'User requested closure via Profile Hub',
                        pin: pin,
                      );
                    },
                  );

                  if (confirmed == true && mounted) {
                    ref.invalidate(accountsProvider);
                    ref.invalidate(accountDetailedInfoProvider(info.accountId));
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          isKhmer
                              ? 'គណនីត្រូវបានបិទដោយជោគជ័យ'
                              : 'Account closed successfully',
                        ),
                        backgroundColor: const Color(0xFF10B981),
                      ),
                    );
                    nav.pop();
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(isKhmer ? 'បញ្ជាក់បិទគណនី' : 'Proceed to Close Account'),
              ),
            ],
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _buildRequirementRow(String text, bool isMet) {
    return Row(
      children: [
        Icon(
          isMet ? Icons.check_circle : Icons.cancel,
          size: 16,
          color: isMet ? const Color(0xFF10B981) : const Color(0xFFEF4444),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: isMet ? Colors.white70 : const Color(0xFFFCA5A5),
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isKhmer = ref.watch(localeProvider).languageCode == 'km';
    final accountsAsync = ref.watch(accountsProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? Colors.transparent : const Color(0xFF090D16),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          isKhmer ? 'ព័ត៌មានគណនី និងកម្រិតកំណត់' : 'Account Info & Limits',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: AsyncStateView<List<BankAccount>>(
        isLoading: accountsAsync.isLoading,
        error: accountsAsync.error,
        data: accountsAsync.asData?.value,
        onRetry: () => ref.invalidate(accountsProvider),
        builder: (context, accounts) {
          if (accounts.isEmpty) {
            return Center(
              child: Text(
                isKhmer ? 'រកមិនឃើញគណនីទេ' : 'No accounts found',
                style: const TextStyle(color: Colors.white54),
              ),
            );
          }

          final activeAccountId = _selectedAccountId ?? accounts.first.id;
          final detailedInfoAsync = ref.watch(accountDetailedInfoProvider(activeAccountId));

          return AsyncStateView<AccountDetailedInfo>(
            isLoading: detailedInfoAsync.isLoading,
            error: detailedInfoAsync.error,
            data: detailedInfoAsync.asData?.value,
            onRetry: () => ref.invalidate(accountDetailedInfoProvider(activeAccountId)),
            builder: (context, info) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Account Selector Chips if multiple accounts
                    if (accounts.length > 1) ...[
                      SizedBox(
                        height: 38,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: accounts.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (ctx, idx) {
                            final acc = accounts[idx];
                            final isSel = acc.id == activeAccountId;
                            return ChoiceChip(
                              label: Text(
                                '${acc.nickname ?? acc.type.name.toUpperCase()} (${acc.currency.name.toUpperCase()})',
                                style: TextStyle(
                                  color: isSel ? Colors.white : Colors.white60,
                                  fontSize: 12,
                                  fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                                ),
                              ),
                              selected: isSel,
                              selectedColor: const Color(0xFF2563EB),
                              backgroundColor: const Color(0xFF131D31),
                              onSelected: (_) {
                                setState(() {
                                  _selectedAccountId = acc.id;
                                  _isRevealed = false;
                                  _revealedAccountNumber = null;
                                });
                              },
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // 2. Primary Account Card
                    _buildAccountCard(context, info, isKhmer),

                    const SizedBox(height: 20),

                    // 3. Limits Tracker
                    _buildLimitsTracker(context, info, isKhmer),

                    const SizedBox(height: 20),

                    // 4. Official Bank Certificate Card
                    _buildCertificateCard(context, info, isKhmer),

                    const SizedBox(height: 20),

                    // 5. Account Details Grid
                    _buildDetailsSection(context, info, isKhmer),

                    const SizedBox(height: 24),

                    // 6. Action Buttons: Share & Close Account
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _handleShareDetails(info, isKhmer),
                            icon: const Icon(Icons.share, size: 18, color: Color(0xFF60A5FA)),
                            label: Text(
                              isKhmer ? 'ចែករំលែក' : 'Share Details',
                              style: const TextStyle(
                                color: Color(0xFF60A5FA),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFF3B82F6)),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _showCloseAccountSheet(context, info, isKhmer),
                            icon: const Icon(Icons.block, size: 18, color: Color(0xFFF87171)),
                            label: Text(
                              isKhmer ? 'បិទគណនី' : 'Close Account',
                              style: const TextStyle(
                                color: Color(0xFFF87171),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: const Color(0xFFEF4444).withOpacity(0.5)),
                              backgroundColor: const Color(0xFFEF4444).withOpacity(0.08),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 36),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildAccountCard(
    BuildContext context,
    AccountDetailedInfo info,
    bool isKhmer,
  ) {
    final displayAccNo = _isRevealed && _revealedAccountNumber != null
        ? _revealedAccountNumber!
        : info.accountNumberMasked;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF131D31),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Nickname / Type + Primary badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                info.nickname ?? '${info.accountType.toUpperCase()} (${info.currency})',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              if (info.isPrimary)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFF10B981).withOpacity(0.4)),
                  ),
                  child: Text(
                    isKhmer ? 'គណនីចម្បង' : 'Primary',
                    style: const TextStyle(
                      color: Color(0xFF34D399),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 16),

          // Balance
          Text(
            isKhmer ? 'សមតុល្យបច្ចុប្បន្ន' : 'Current Balance',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            info.formatCurrency(info.balance),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 16),
          const Divider(color: Colors.white12, height: 1),
          const SizedBox(height: 12),

          // Account Number row with Reveal & Copy
          Row(
            children: [
              const Icon(Icons.account_balance, size: 16, color: Colors.white54),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  displayAccNo,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              // Reveal Button
              IconButton(
                icon: Icon(
                  _isRevealed ? Icons.visibility_off : Icons.visibility,
                  color: const Color(0xFF60A5FA),
                  size: 20,
                ),
                tooltip: _isRevealed ? 'Hide' : 'Reveal (Requires PIN)',
                onPressed: () => _handleReveal(info, isKhmer),
              ),
              // Copy Button
              IconButton(
                icon: const Icon(Icons.copy, color: Colors.white60, size: 18),
                tooltip: 'Copy',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: displayAccNo.replaceAll(' ', '')));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isKhmer
                            ? 'បានចម្លងលេខគណនី: $displayAccNo'
                            : 'Copied account number: $displayAccNo',
                      ),
                      duration: const Duration(seconds: 2),
                      backgroundColor: const Color(0xFF10B981),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLimitsTracker(
    BuildContext context,
    AccountDetailedInfo info,
    bool isKhmer,
  ) {
    final ratio = info.limitUsageRatio;
    final pct = info.limitUsagePercent;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF131D31),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isKhmer ? 'កម្រិតផ្ទេរប្រាក់ប្រចាំថ្ងៃ' : 'Daily Transfer Limit',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              TextButton(
                onPressed: () => context.push(AppRoutes.securityKyc),
                child: Text(
                  isKhmer ? 'ដំឡើងកម្រិត' : 'Upgrade Limit',
                  style: const TextStyle(
                    color: Color(0xFF60A5FA),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: Colors.white12,
              valueColor: AlwaysStoppedAnimation<Color>(
                ratio >= 0.9
                    ? const Color(0xFFEF4444)
                    : ratio >= 0.7
                        ? const Color(0xFFF59E0B)
                        : const Color(0xFF10B981),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Usage Stats Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isKhmer ? 'បានផ្ទេរថ្ងៃនេះ' : 'Used Today',
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${info.formatCurrency(info.usedToday)} ($pct%)',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    isKhmer ? 'នៅសល់ថ្ងៃនេះ' : 'Remaining Today',
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    info.formatCurrency(info.remainingLimitToday),
                    style: const TextStyle(color: Color(0xFF34D399), fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 10),
          const Divider(color: Colors.white12, height: 1),
          const SizedBox(height: 10),

          // Single Transfer Limit
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isKhmer ? 'អតិបរមាក្នុងមួយលើក:' : 'Max per transaction:',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              Text(
                info.formatCurrency(info.singleTransferLimit),
                style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCertificateCard(
    BuildContext context,
    AccountDetailedInfo info,
    bool isKhmer,
  ) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF131D31),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF3B82F6).withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.picture_as_pdf, color: Color(0xFF60A5FA), size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isKhmer ? 'លិខិតបញ្ជាក់គណនីធនាគារផ្លូវការ' : 'Bank Confirmation Certificate',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isKhmer
                          ? 'ចេញលិខិត PDF ផ្លូវការជាមួយ QR Code ផ្ទៀងផ្ទាត់'
                          : 'Official PDF certificate with QR code for visa/employment',
                      style: const TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _isGeneratingPdf
                ? null
                : () => _handleGenerateAndPrintCertificate(info, isKhmer),
            icon: _isGeneratingPdf
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.download, size: 18),
            label: Text(
              _isGeneratingPdf
                  ? (isKhmer ? 'កំពុងបង្កើតឯកសារ...' : 'Generating PDF...')
                  : (isKhmer ? 'ទាញយក / បោះពុម្ព PDF' : 'Download / Print PDF'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsSection(
    BuildContext context,
    AccountDetailedInfo info,
    bool isKhmer,
  ) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF131D31),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isKhmer ? 'ព័ត៌មានលម្អិតនៃគណនី' : 'Account Specifications',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 14),
          _buildInfoRow(isKhmer ? 'ឈ្មោះម្ចាស់គណនី' : 'Account Holder', info.primaryOwnerName),
          _buildInfoRow(isKhmer ? 'អត្តលេខអតិថិជន' : 'Customer ID', info.customerId),
          _buildInfoRow(isKhmer ? 'ប្រភេទគណនី' : 'Account Type', info.accountType.toUpperCase()),
          _buildInfoRow(isKhmer ? 'រូបិយប័ណ្ណ' : 'Currency', info.currency),
          _buildInfoRow(
            isKhmer ? 'កាលបរិច្ឆេទបើក' : 'Opening Date',
            '${info.openingDate.year}-${info.openingDate.month.toString().padLeft(2, '0')}-${info.openingDate.day.toString().padLeft(2, '0')}',
          ),
          _buildInfoRow(isKhmer ? 'សាខាធនាគារ' : 'Branch Office', info.branchName),
          _buildInfoRow(isKhmer ? 'SWIFT / BIC Code' : 'SWIFT / BIC', info.swiftCode, isLast: true),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, {bool isLast = false}) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 13)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
