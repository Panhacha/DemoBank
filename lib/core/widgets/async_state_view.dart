import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// Shared state wrapper ensuring screens consistently render loading, empty,
/// and error states.
class AsyncStateView<T> extends StatelessWidget {
  const AsyncStateView({
    super.key,
    required this.isLoading,
    required this.data,
    required this.builder,
    this.error,
    this.isEmpty,
    this.emptyMessage,
    this.onRetry,
  });

  final bool isLoading;
  final Object? error;
  final T? data;
  final bool Function(T data)? isEmpty;
  final String? emptyMessage;
  final VoidCallback? onRetry;
  final Widget Function(BuildContext context, T data) builder;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    if (isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(l10n.loadingLabel),
          ],
        ),
      );
    }

    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: 40,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.errorStateDefault,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: onRetry,
                  child: Text(l10n.retryButton),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final current = data;
    final emptyCheck = current == null || (isEmpty?.call(current) ?? false);
    if (emptyCheck) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            emptyMessage ?? l10n.emptyStateDefault,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      );
    }

    return builder(context, current);
  }
}

