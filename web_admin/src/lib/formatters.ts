export function getErrorMessage(err: unknown, fallback = 'Unexpected error'): string {
  if (err instanceof Error && err.message) return err.message;
  if (err && typeof err === 'object' && 'message' in err) {
    const msg = (err as { message?: unknown }).message;
    if (typeof msg === 'string' && msg.trim()) return msg;
  }
  return fallback;
}

export function formatMoney(amount: number, currency: 'USD' | 'KHR' | string): string {
  const curr = (currency || 'USD').toUpperCase();
  if (curr === 'KHR') {
    return `${Math.round(amount).toLocaleString('en-US')} ៛`;
  }
  return `$${amount.toLocaleString('en-US', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })}`;
}

export function formatAmountFromMinor(amountMinor: number, currency: string): string {
  const curr = (currency || 'USD').toUpperCase();
  if (curr === 'KHR') {
    return formatMoney(amountMinor, 'KHR');
  }
  return formatMoney(amountMinor / 100, 'USD');
}

export function formatDateTime(iso: string | null | undefined): string {
  if (!iso) return '-';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '-';
  return d.toLocaleString('en-GB', {
    year: 'numeric',
    month: 'short',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
  });
}

