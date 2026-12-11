# Demo Bank App — Portfolio Banking & Fintech Showcase

[![Flutter](https://img.shields.io/badge/Flutter-3.47+-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Supabase](https://img.shields.io/badge/Backend-Supabase-3ECF8E?logo=supabase&logoColor=white)](https://supabase.com)
[![License](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A production-grade, portfolio-ready Flutter mobile banking application with a Supabase PostgreSQL backend, bilingual Khmer (`km`) and English (`en`) localization, atomic multi-currency money transfers (USD & KHR), internal EMVCo-compliant KHQR generation and scanner, web portal QR login via Supabase Realtime, and interactive spending charts (`fl_chart`).

> ⚠️ **Educational & Portfolio Disclaimer:**
> All money, accounts, and transactions in this application are simulated inside a dedicated Supabase PostgreSQL database. KHQR generation and parsing follow the EMVCo QR TLV standard for internal demonstration; it is **not** connected to the National Bank of Cambodia's Bakong network.

---

## Highlights & Capabilities

- 🔐 **Hardened Authentication & Security:**
  - Email/password authentication via Supabase Auth with custom fallback dev bypass (`allowAnyLogin`).
  - Bilingual welcome and simplified name/email/phone/password registration with a fixed demo SMS OTP; no SMS is sent and the phone number is not verified by a provider.
  - Demo password-reset flow is UI-only and does not change a real account password.
  - Salted bcrypt/pgcrypto 6-digit PIN verification inside Postgres `SECURITY DEFINER` functions.
  - Automatic lock screen after 30 seconds of inactivity or app switching with Biometric (Fingerprint / Face ID) unlock.
  - Balances and transaction history are strictly read-only for clients via PostgreSQL Row Level Security (RLS).
- 💳 **Modern Fintech UI:**
  - Stacked pastel debit card with glowing sheen artwork and card switcher.
  - Dark circular quick actions (Transfer, Scan QR, Receive KHQR, More).
  - Floating capsule bottom navigation bar (Home, Spending Analytics, Transfer, Settings).
  - Tap-to-hide balance with privacy persistence.
- 💸 **Atomic Multi-Currency Transfers:**
  - `transfer_funds` PostgreSQL function with row-level locks (`SELECT ... FOR UPDATE`), zero floating-point drift, and automatic audit receipts.
  - Live account number lookup (`lookup_account`) with instant recipient preview.
  - Saved contacts management (add, delete, quick select).
  - Shareable transfer receipt with unique reference IDs.
- 📱 **Internal EMVCo / KHQR System:**
  - Static KHQR (open amount) & Dynamic KHQR (pre-filled amount with CRC-16 CCITT verification).
  - Camera scanner (`mobile_scanner`) with flash toggle and paste fallback for emulators.
  - One-tap QR pay confirmation screen with PIN authorization.
- 💻 **Web Portal Instant QR Sign-In:**
  - Zero-build standalone web portal (`web_portal/`) rendering live login QR codes.
  - Mobile scanner detects `demobank://qr-login?token=...` and prompts for one-tap authorization.
  - Instant desktop portal login via Supabase Realtime (`postgres_changes`) updates.
- 📊 **Spending Analytics & Transaction History:**
  - Interactive bar charts powered by `fl_chart` with day/month expenditure grouping.
  - KPI summary cards: Total Spent, Total Received, Net Change.
  - Infinite scroll transaction history with search debouncing and flexible filters (Date presets, Type, Currency).
  - Detailed transaction receipt drawer with copyable references.
- 🔔 **In-App Realtime Notifications:**
  - Listens to incoming payments over Supabase Realtime WebSocket.
  - Animated unread badge on dashboard notification bell and slide-up notification center.
- 📱 **Mobile Phone Top-Up & Utility Bill Payments (Simulated):**
  - **Phone Top-Up:** Instant top-up for leading Cambodian mobile operators (Smart, Cellcard, Metfone) with operator presets ($1, $2, $5, $10, $20, $50) and quick phone validation.
  - **Utility Bill Payments:** Settle electricity, water, and internet bills (EDC, PPWSA, EZECOM, SINET) with custom invoice / meter reference numbers.
  - **Payment Hub:** Centralized service grid launched directly from the "More" button on the dashboard quick actions.
  - **Atomic Database Operations:** Powered by `pay_bill_or_topup` PostgreSQL RPC with PIN verification, wallet deduction, and ledger insertion in a single ACID transaction.
  - **Digital Payment Receipt:** Branded payment receipts with transaction reference IDs, biller details, and timestamps.
- 🌐 **100% Bilingual Localization:**
  - First-class English (`en`) and Khmer (`km`) translations with zero hardcoded UI strings.

---

## Architecture & Project Structure

The project follows a clean, feature-first architecture separated into domain, data, and presentation layers:

```
lib/
├── core/
│   ├── config/              # App configuration & fallback credentials
│   ├── constants/           # Global constants & Supabase initialization states
│   ├── demo/                # Local demo sandbox repository fallback
│   ├── router/              # go_router configuration & route guards
│   ├── security/            # Secure storage & biometric authentication services
│   ├── theme/               # Dark & light Material 3 design system
│   └── utils/               # Precision Money value object (integer minor units)
├── features/
│   ├── analytics/           # Spending charts (fl_chart) & financial metrics
│   ├── auth/                # Welcome, Supabase auth, demo SMS OTP registration, PIN, lock & biometric screen
│   ├── dashboard/           # Home screen, balance card, and recent transactions
│   ├── history/             # Transaction history, search, filters & receipt details
│   ├── khqr/                # EMVCo TLV codec, CRC-16, Receive QR, & Scanner
│   ├── notifications/       # Realtime notifications notifier & bottom sheet
│   ├── payments/            # Phone top-up, utility bill pay, payment hub & receipt
│   ├── qr_login/            # Web portal QR login parser, repository & approval UI
│   ├── settings/            # Language switcher (KM/EN), theme toggle & PIN change
│   └── transfer/            # Recipient lookup, atomic transfer & contacts
├── l10n/                    # ARB localization files (app_en.arb, app_km.arb)
└── main.dart                # Application bootstrap & lifecycle observer
```

---

## Supabase PostgreSQL Migrations

Database schema and `SECURITY DEFINER` stored procedures reside in `supabase/migrations/`:

| Migration | Description |
|---|---|
| `00001_initial_schema.sql` | `profiles`, `accounts`, `transactions`, `contacts`, `qr_sessions` tables & Realtime setup |
| `00002_rls_policies.sql` | Row Level Security policies: read-only ledger, private profiles, protected PIN hashes |
| `00003_triggers_and_rpc_stubs.sql` | Automatic user signup trigger (creates default USD + KHR wallets) & PIN hashing RPCs |
| `00004_transfer_funds_rpc.sql` | Atomic `transfer_funds` RPC with row locking, currency matching & balance verification |
| `00005_qr_login_rpc.sql` | `approve_qr_session` & `get_qr_session_result` RPCs for desktop QR login |
| `00006_bill_payments.sql` | `pay_bill_or_topup` atomic RPC, ledger constraint expansion for top-up & bill payments |

---

## Getting Started

### 1. Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.24+ recommended, null-safe)
- Python 3 (for serving the standalone web portal)
- Android Studio / VS Code with Flutter extension

### 2. Run the Mobile App
```bash
cd D:\Project\demo_bank_app
flutter pub get
flutter gen-l10n
flutter run
```
*Note: The project includes built-in fallback configuration to the live demo Supabase project, so no additional `--dart-define` parameters are required to run out of the box.*

### 3. Run the Web Portal
In a separate terminal window:
```bash
cd D:\Project\demo_bank_app\web_portal
python -m http.server 8080
```
Open [http://localhost:8080](http://localhost:8080) in your browser.

---

## Testing & Quality Assurance

The codebase includes comprehensive unit and widget tests covering precision money arithmetic, auth flows, PIN verification, transfers, KHQR encoding/decoding, QR login approval, and spending analytics:

```bash
# Run static analysis
flutter analyze

# Run the automated test suite
flutter test

# Build debug APK
flutter build apk --debug
```
admin12@gmail.com 
admin123