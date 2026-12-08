import 'dart:async';
import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class PromotionsBannerCard extends StatefulWidget {
  const PromotionsBannerCard({
    super.key,
    this.autoSlide = false,
  });

  final bool autoSlide;

  @override
  State<PromotionsBannerCard> createState() => _PromotionsBannerCardState();
}

class _PromotionsBannerCardState extends State<PromotionsBannerCard> {
  late final PageController _pageController;
  int _currentPage = 0;
  Timer? _autoSlideTimer;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    if (widget.autoSlide) {
      _startAutoSlide();
    }
  }

  void _startAutoSlide() {
    _autoSlideTimer?.cancel();
    _autoSlideTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      if (_pageController.hasClients) {
        final nextPage = (_currentPage + 1) % 3;
        _pageController.animateToPage(
          nextPage,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _autoSlideTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    final banners = [
      _BannerItemData(
        tag: l10n.promoFixedDepositTag,
        tagColor: Colors.white,
        title: l10n.promoFixedDepositTitle,
        subtitle: l10n.promoFixedDepositSubtitle,
        actionLabel: l10n.promoFixedDepositAction,
        icon: Icons.savings_rounded,
        gradientColors: [
          const Color(0xFF232630).withValues(alpha: 0.35),
          const Color(0xFF141721).withValues(alpha: 0.85),
        ],
        onTap: () => context.push(AppRoutes.openAccount),
      ),
      _BannerItemData(
        tag: l10n.promoVirtualCardTag,
        tagColor: Colors.white,
        title: l10n.promoVirtualCardTitle,
        subtitle: l10n.promoVirtualCardSubtitle,
        actionLabel: l10n.promoVirtualCardAction,
        icon: Icons.credit_card_rounded,
        gradientColors: [
          const Color(0xFF232630).withValues(alpha: 0.35),
          const Color(0xFF141721).withValues(alpha: 0.85),
        ],
        onTap: () => context.push(AppRoutes.cards),
      ),
      _BannerItemData(
        tag: l10n.promoKhqrTag,
        tagColor: Colors.white,
        title: l10n.promoKhqrTitle,
        subtitle: l10n.promoKhqrSubtitle,
        actionLabel: l10n.promoKhqrAction,
        icon: Icons.qr_code_scanner_rounded,
        gradientColors: [
          const Color(0xFF232630).withValues(alpha: 0.35),
          const Color(0xFF141721).withValues(alpha: 0.85),
        ],
        onTap: () => context.push(AppRoutes.scanQr),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header Section Title
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                l10n.promotionsTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Page Indicator dots
            Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(banners.length, (index) {
                final isSelected = index == _currentPage;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 2.5),
                  height: 4,
                  width: isSelected ? 18 : 6,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(2),
                  ),
                );
              }),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Carousel Slider
        SizedBox(
          height: 168,
          child: PageView.builder(
            controller: _pageController,
            itemCount: banners.length,
            onPageChanged: (page) => setState(() => _currentPage = page),
            itemBuilder: (context, index) {
              final banner = banners[index];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: GlassContainer(
                  borderRadius: 24,
                  hasSheen: true,
                  padding: const EdgeInsets.all(18),
                  child: Stack(
                    children: [
                      // Background ambient gradient
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: banner.gradientColors,
                            ),
                          ),
                        ),
                      ),

                      // Decorative background icon
                      Positioned(
                        right: -10,
                        bottom: -15,
                        child: Icon(
                          banner.icon,
                          size: 110,
                          color: banner.tagColor.withValues(alpha: 0.12),
                        ),
                      ),

                      // Foreground content
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Tag chip
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: banner.tagColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: banner.tagColor.withValues(alpha: 0.35),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  banner.icon,
                                  size: 12,
                                  color: banner.tagColor,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  banner.tag,
                                  style: TextStyle(
                                    color: banner.tagColor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Title
                          Text(
                            banner.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),

                          // Subtitle
                          Expanded(
                            child: Text(
                              banner.subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.65),
                                fontSize: 12,
                                height: 1.3,
                              ),
                            ),
                          ),

                          // White Stadium Pill action button
                          Align(
                            alignment: Alignment.bottomLeft,
                            child: FilledButton(
                              onPressed: banner.onTap,
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: Colors.black,
                                shape: const StadiumBorder(),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                minimumSize: const Size(0, 32),
                                elevation: 0,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    banner.actionLabel,
                                    style: const TextStyle(
                                      color: Colors.black,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 13,
                                    color: Colors.black,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BannerItemData {
  const _BannerItemData({
    required this.tag,
    required this.tagColor,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.icon,
    required this.gradientColors,
    required this.onTap,
  });

  final String tag;
  final Color tagColor;
  final String title;
  final String subtitle;
  final String actionLabel;
  final IconData icon;
  final List<Color> gradientColors;
  final VoidCallback onTap;
}
