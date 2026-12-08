import sys
import psycopg

def main():
    if len(sys.argv) < 2:
        print("Usage: python apply_00006.py <dsn>")
        sys.exit(1)
    dsn = sys.argv[1]
    with open("supabase/migrations/00006_bill_payments.sql", "r", encoding="utf-8") as f:
        sql = f.read()
    with psycopg.connect(dsn, autocommit=True, prepare_threshold=None) as conn:
        with conn.cursor() as cur:
            cur.execute(sql)
            print("MIGRATION 00006 APPLIED SUCCESSFULLY!")

if __name__ == "__main__":
    main()

