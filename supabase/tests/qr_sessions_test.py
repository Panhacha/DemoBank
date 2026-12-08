"""Integration tests for approve_qr_session and get_qr_session_result RPCs.

Run with:
  python supabase/tests/qr_sessions_test.py "<postgres_dsn>"
"""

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


def main() -> None:
    if len(sys.argv) < 2:
        print("Usage: python qr_sessions_test.py <postgres_dsn>")
        sys.exit(1)

    dsn = sys.argv[1]
    u1 = str(uuid.uuid4())
    valid_token = f"tok-{uuid.uuid4().hex}"
    expired_token = f"exp-{uuid.uuid4().hex}"

    with psycopg.connect(dsn, autocommit=True, prepare_threshold=None) as conn:
        with conn.cursor() as cur:
            # Create isolated user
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
                  '{"full_name":"QR Tester"}'::jsonb, now(), now()
                )
                """,
                (u1, f"qr-{u1[:8]}@example.com"),
            )

            try:
                # 1. Insert pending + expired sessions
                cur.execute(
                    "INSERT INTO public.qr_sessions (token, status) VALUES (%s, 'pending')",
                    (valid_token,),
                )
                cur.execute(
                    """
                    INSERT INTO public.qr_sessions (token, status, expires_at)
                    VALUES (%s, 'pending', now() - interval '10 seconds')
                    """,
                    (expired_token,),
                )

                # Pending result hides approved_by_name
                clear_auth(cur)
                cur.execute(
                    "SELECT token, status, approved_by_name FROM public.get_qr_session_result(%s)",
                    (valid_token,),
                )
                row = cur.fetchone()
                assert row == (valid_token, "pending", None), f"Unexpected pending row: {row}"

                # 2. Unauthenticated approve fails with UNAUTHORIZED
                try:
                    cur.execute("SELECT public.approve_qr_session(%s)", (valid_token,))
                    raise AssertionError("Expected UNAUTHORIZED")
                except psycopg.Error as exc:
                    assert "UNAUTHORIZED" in str(exc), f"Unexpected error: {exc}"

                # 3. Unknown token fails
                with conn.transaction():
                    set_auth_uid(cur, u1)
                    try:
                        cur.execute("SELECT public.approve_qr_session('nonexistent-token')")
                        raise AssertionError("Expected QR_SESSION_NOT_FOUND")
                    except psycopg.Error as exc:
                        assert "QR_SESSION_NOT_FOUND" in str(exc), f"Unexpected error: {exc}"

                # 4. Expired session fails and marks status = expired
                with conn.transaction():
                    set_auth_uid(cur, u1)
                    try:
                        cur.execute("SELECT public.approve_qr_session(%s)", (expired_token,))
                        raise AssertionError("Expected QR_SESSION_EXPIRED")
                    except psycopg.Error as exc:
                        assert "QR_SESSION_EXPIRED" in str(exc), f"Unexpected error: {exc}"

                # Expired status check (use separate RPC result or re-run when expired)
                cur.execute(
                    "SELECT status FROM public.get_qr_session_result(%s)",
                    (expired_token,),
                )
                assert cur.fetchone()[0] == "expired"

                # 5. Valid approval succeeds and exposes approved_by_name
                with conn.transaction():
                    set_auth_uid(cur, u1)
                    cur.execute("SELECT public.approve_qr_session(%s)", (valid_token,))
                cur.execute(
                    "SELECT token, status, approved_by_name FROM public.get_qr_session_result(%s)",
                    (valid_token,),
                )
                approved_row = cur.fetchone()
                assert approved_row == (valid_token, "approved", "QR Tester"), (
                    f"Unexpected approved row: {approved_row}"
                )

                # 6. Double-approval rejected
                with conn.transaction():
                    set_auth_uid(cur, u1)
                    try:
                        cur.execute("SELECT public.approve_qr_session(%s)", (valid_token,))
                        raise AssertionError("Expected QR_SESSION_ALREADY_APPROVED")
                    except psycopg.Error as exc:
                        assert "QR_SESSION_ALREADY_APPROVED" in str(exc), f"Unexpected error: {exc}"

                print("ALL QR SESSION TESTS PASSED!")
            finally:
                cur.execute("DELETE FROM public.qr_sessions WHERE token IN (%s, %s)", (valid_token, expired_token))
                cur.execute("DELETE FROM auth.users WHERE id = %s", (u1,))


if __name__ == "__main__":
    main()
