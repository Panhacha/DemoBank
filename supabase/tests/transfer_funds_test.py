"""Integration & concurrency test for lookup_account and transfer_funds RPCs.

Run with:
  python supabase/tests/transfer_funds_test.py "<postgres_dsn>"
"""

import concurrent.futures
import sys
import uuid
import psycopg


def set_auth_uid(cur: psycopg.Cursor, user_id: str) -> None:
    cur.execute("SELECT set_config('request.jwt.claim.sub', %s, true)", (user_id,))
    cur.execute(
        "SELECT set_config('request.jwt.claims', %s, true)",
        (f'{{"sub":"{user_id}","role":"authenticated"}}',),
    )


def main() -> None:
    if len(sys.argv) < 2:
        print("Usage: python transfer_funds_test.py <postgres_dsn>")
        sys.exit(1)

    dsn = sys.argv[1]
    u1 = str(uuid.uuid4())
    u2 = str(uuid.uuid4())

    with psycopg.connect(dsn, autocommit=True, prepare_threshold=None) as conn:
        with conn.cursor() as cur:
            # 1. Create two isolated demo users via auth.users (triggers handle_new_user)
            for uid, label in [(u1, "Alice"), (u2, "Bob")]:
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
                      %s::jsonb, now(), now()
                    )
                    """,
                    (uid, f"{uid}@test.local", f'{{"full_name":"{label} Test"}}'),
                )

            # Fetch generated USD & KHR accounts
            cur.execute(
                "SELECT id, account_no, currency, balance FROM public.accounts WHERE user_id = %s",
                (u1,),
            )
            u1_accounts = {row[2]: (str(row[0]), row[1], row[3]) for row in cur.fetchall()}

            cur.execute(
                "SELECT id, account_no, currency, balance FROM public.accounts WHERE user_id = %s",
                (u2,),
            )
            u2_accounts = {row[2]: (str(row[0]), row[1], row[3]) for row in cur.fetchall()}

            u1_usd_id, u1_usd_no, _ = u1_accounts["USD"]
            u2_usd_id, u2_usd_no, _ = u2_accounts["USD"]
            _, u2_khr_no, _ = u2_accounts["KHR"]

            # Set PIN for Alice inside a transaction
            with conn.transaction():
                set_auth_uid(cur, u1)
                cur.execute("SELECT public.set_pin('123456')")

            # 2. Verify lookup_account hides balance and returns owner_name
            with conn.transaction():
                set_auth_uid(cur, u1)
                cur.execute("SELECT * FROM public.lookup_account(%s)", (u2_usd_no,))
                row = cur.fetchone()
                assert row == (u2_usd_no, "Bob Test", "USD"), f"Unexpected lookup: {row}"

            # 3. Verify error cases roll back cleanly without modifying balances
            error_cases = [
                ("INVALID_PIN", u1_usd_id, u2_usd_no, "10.00", "999999"),
                ("ACCOUNT_NOT_FOUND", u1_usd_id, "000000000", "10.00", "123456"),
                ("CURRENCY_MISMATCH", u1_usd_id, u2_khr_no, "10.00", "123456"),
                ("SAME_ACCOUNT", u1_usd_id, u1_usd_no, "10.00", "123456"),
                ("INSUFFICIENT_FUNDS", u1_usd_id, u2_usd_no, "5000.00", "123456"),
            ]
            for expected_err, from_id, to_no, amt, pin in error_cases:
                try:
                    with conn.transaction():
                        set_auth_uid(cur, u1)
                        cur.execute(
                            "SELECT public.transfer_funds(%s::uuid, %s, %s::numeric, 'test', %s, 'transfer')",
                            (from_id, to_no, amt, pin),
                        )
                    raise AssertionError(f"Expected {expected_err}, but transfer succeeded")
                except psycopg.Error as exc:
                    assert expected_err in str(exc), f"Expected {expected_err}, got: {exc}"

            cur.execute("SELECT balance FROM public.accounts WHERE id = %s::uuid", (u1_usd_id,))
            assert str(cur.fetchone()[0]) == "1000.00", "Failed transfer modified sender balance!"

            # 4. Concurrent double-spend test: two parallel $700 transfers from $1000 balance
            def attempt_transfer(idx: int) -> str:
                with psycopg.connect(dsn, autocommit=False, prepare_threshold=None) as tconn:
                    with tconn.cursor() as tcur:
                        set_auth_uid(tcur, u1)
                        try:
                            tcur.execute(
                                "SELECT public.transfer_funds(%s::uuid, %s, 700.00, %s, '123456', 'transfer')",
                                (u1_usd_id, u2_usd_no, f"Concurrent {idx}"),
                            )
                            tconn.commit()
                            return "OK"
                        except psycopg.Error as exc:
                            tconn.rollback()
                            return str(exc)

            with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
                results = list(pool.map(attempt_transfer, [1, 2]))

            ok_count = sum(1 for r in results if r == "OK")
            insufficient_count = sum(1 for r in results if "INSUFFICIENT_FUNDS" in r)
            assert ok_count == 1 and insufficient_count == 1, f"Unexpected concurrent results: {results}"

            cur.execute("SELECT balance FROM public.accounts WHERE id = %s::uuid", (u1_usd_id,))
            sender_bal = str(cur.fetchone()[0])
            cur.execute("SELECT balance FROM public.accounts WHERE id = %s::uuid", (u2_usd_id,))
            recv_bal = str(cur.fetchone()[0])
            assert sender_bal == "300.00", f"Unexpected sender balance: {sender_bal}"
            assert recv_bal == "1700.00", f"Unexpected recipient balance: {recv_bal}"
            print("ALL SQL TESTS PASSED: lookup_account, error cases, and concurrent double-spend lock verified!")

            # 5. Cleanup test transactions & users
            cur.execute("DELETE FROM public.transactions WHERE from_account = %s::uuid OR to_account = %s::uuid", (u1_usd_id, u2_usd_id))
            cur.execute("DELETE FROM auth.users WHERE id IN (%s::uuid, %s::uuid)", (u1, u2))


if __name__ == "__main__":
    main()

