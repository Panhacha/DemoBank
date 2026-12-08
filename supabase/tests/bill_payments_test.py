import sys
import uuid
import psycopg

def set_auth_uid(cur: psycopg.Cursor, user_id: str) -> None:
    cur.execute("SELECT set_config('request.jwt.claim.sub', %s, true)", (user_id,))
    cur.execute(
        "SELECT set_config('request.jwt.claims', %s, true)",
        (f'{{"sub":"{user_id}","role":"authenticated"}}',),
    )

def clear_auth(cur: psycopg.Cursor) -> None:
    cur.execute("SELECT set_config('request.jwt.claim.sub', '', true)")
    cur.execute("SELECT set_config('request.jwt.claims', '{}', true)")

def main():
    if len(sys.argv) < 2:
        print("Usage: python bill_payments_test.py <postgres_dsn>")
        sys.exit(1)

    dsn = sys.argv[1]
    u1 = str(uuid.uuid4())

    with psycopg.connect(dsn, autocommit=True, prepare_threshold=None) as conn:
        with conn.cursor() as cur:
            # Create user
            cur.execute(
                """
                INSERT INTO auth.users (
                  id, instance_id, aud, role, email, encrypted_password,
                  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
                  created_at, updated_at
                ) VALUES (
                  %s, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
                  %s, 'test-hash', now(),
                  '{"provider":"email","providers":["email"]}'::jsonb,
                  '{"full_name":"Payments Tester"}'::jsonb, now(), now()
                )
                """,
                (u1, f"tester-{u1[:8]}@example.com"),
            )

            # Set PIN '123456'
            with conn.transaction():
                set_auth_uid(cur, u1)
                cur.execute("SELECT public.set_pin('123456')")

            # Fetch account
            cur.execute("SELECT id, currency, balance FROM public.accounts WHERE user_id = %s AND currency = 'USD'", (u1,))
            acc_usd = cur.fetchone()
            assert acc_usd is not None, "USD account not found"
            acc_id, currency, balance = acc_usd
            assert balance == 1000.00

            # 1. Test wrong PIN
            try:
                with conn.transaction():
                    set_auth_uid(cur, u1)
                    cur.execute("SELECT public.pay_bill_or_topup(%s, 5.00, 'top_up', 'Smart', '012345678', '999999')", (acc_id,))
                raise AssertionError("Expected INVALID_PIN")
            except psycopg.Error as e:
                assert "INVALID_PIN" in str(e), f"Expected INVALID_PIN, got {e}"

            # 2. Test successful Top Up
            with conn.transaction():
                set_auth_uid(cur, u1)
                cur.execute("SELECT public.pay_bill_or_topup(%s, 5.00, 'top_up', 'Smart Axiata', '010123456', '123456')", (acc_id,))
                res = cur.fetchone()[0]
                assert res['success'] is True
                assert res['new_balance'] == 995.00
                assert res['type'] == 'top_up'
                assert res['biller'] == 'Smart Axiata'

            # 3. Test successful Bill Payment
            with conn.transaction():
                set_auth_uid(cur, u1)
                cur.execute("SELECT public.pay_bill_or_topup(%s, 45.00, 'bill_payment', 'EDC Electricity', 'MTR-88990', '123456')", (acc_id,))
                res2 = cur.fetchone()[0]
                assert res2['success'] is True
                assert res2['new_balance'] == 950.00
                assert res2['type'] == 'bill_payment'

            # Verify ledger
            cur.execute("SELECT COUNT(*) FROM public.transactions WHERE from_account = %s", (acc_id,))
            cnt = cur.fetchone()[0]
            assert cnt == 2, f"Expected 2 transactions, got {cnt}"

            print("ALL BILL PAYMENTS & TOP UP BACKEND TESTS PASSED!")

if __name__ == "__main__":
    main()
