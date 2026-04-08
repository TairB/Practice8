#!/usr/bin/env python3
"""
phonebook_v2.py
===============
Practice 8 — PhoneBook extended with PostgreSQL Functions & Stored Procedures.

New features (on top of Practice 7):
  1. Pattern search        → calls SQL FUNCTION  search_contacts_by_pattern()
  2. Upsert via procedure  → calls SQL PROCEDURE upsert_contact()
  3. Bulk insert           → calls SQL PROCEDURE bulk_insert_contacts()
  4. Paginated browse      → calls SQL FUNCTION  get_contacts_paginated()
  5. Delete via procedure  → calls SQL PROCEDURE delete_contact()
"""

import sys
import psycopg2
import psycopg2.extras

from connect import get_connection   # same connect.py as Practice 7

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def _print_rows(rows):
    """Pretty-print contact rows (list of dicts or RealDictRow)."""
    if not rows:
        print("  (no results)")
        return
    header = f"  {'ID':>4}  {'First Name':<20} {'Last Name':<20} {'Phone':<20}"
    print(header)
    print("  " + "-" * (len(header) - 2))
    for r in rows:
        print(
            f"  {r['id']:>4}  "
            f"{str(r['first_name'] or ''):<20} "
            f"{str(r['last_name']  or ''):<20} "
            f"{str(r['phone']      or ''):<20}"
        )


def _load_sql_files(conn):
    """
    Create the DB objects defined in functions.sql and procedures.sql.
    Call this once at startup so Python never has to worry about missing functions.
    """
    import os
    base = os.path.dirname(os.path.abspath(__file__))
    for fname in ("functions.sql", "procedures.sql"):
        fpath = os.path.join(base, fname)
        if not os.path.exists(fpath):
            print(f"[WARN] {fname} not found — skipping.")
            continue
        with open(fpath, encoding="utf-8") as f:
            sql = f.read()
        with conn.cursor() as cur:
            cur.execute(sql)
        conn.commit()
        print(f"[OK] Loaded {fname}")


# ---------------------------------------------------------------------------
# 1. Pattern search  (uses FUNCTION search_contacts_by_pattern)
# ---------------------------------------------------------------------------

def search_by_pattern(conn):
    pattern = input("\n  Search pattern (name / surname / phone fragment): ").strip()
    if not pattern:
        print("[ERROR] Pattern cannot be empty.")
        return

    with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
        cur.execute("SELECT * FROM search_contacts_by_pattern(%s)", (pattern,))
        rows = cur.fetchall()

    print(f"\n  Found {len(rows)} record(s):")
    _print_rows(rows)


# ---------------------------------------------------------------------------
# 2. Upsert one contact  (uses PROCEDURE upsert_contact)
# ---------------------------------------------------------------------------

def upsert_one(conn):
    print("\n-- Upsert contact (insert or update) --")
    first_name = input("  First name : ").strip()
    last_name  = input("  Last name  : ").strip()
    phone      = input("  Phone      : ").strip()

    if not first_name or not phone:
        print("[ERROR] First name and phone are required.")
        return

    with conn.cursor() as cur:
        cur.execute(
            "CALL upsert_contact(%s, %s, %s)",
            (first_name, last_name or None, phone),
        )
    conn.commit()
    print("[OK] Done (see NOTICE above for details).")


# ---------------------------------------------------------------------------
# 3. Bulk insert  (uses PROCEDURE bulk_insert_contacts)
# ---------------------------------------------------------------------------

def bulk_insert(conn):
    print("\n-- Bulk insert contacts --")
    print("  Enter contacts one per line as:  FirstName,+PhoneNumber")
    print("  Leave a blank line when done.\n")

    names  = []
    phones = []

    while True:
        line = input("  > ").strip()
        if not line:
            break
        parts = line.split(",", 1)
        if len(parts) != 2:
            print(f"  [SKIP] Bad format: '{line}' — expected 'Name,+Phone'")
            continue
        names.append(parts[0].strip())
        phones.append(parts[1].strip())

    if not names:
        print("[INFO] No contacts entered.")
        return

    with conn.cursor() as cur:
        cur.execute(
            "CALL bulk_insert_contacts(%s::varchar[], %s::varchar[])",
            (names, phones),
        )

        # Fetch rejected rows from the temp table created by the procedure
        try:
            cur.execute("SELECT name, phone, reason FROM bulk_insert_rejected")
            rejected = cur.fetchall()
        except psycopg2.Error:
            rejected = []

    conn.commit()

    if rejected:
        print(f"\n  ⚠️  {len(rejected)} row(s) were REJECTED (invalid):")
        print(f"  {'Name':<20} {'Phone':<20} {'Reason'}")
        print("  " + "-" * 55)
        for r in rejected:
            print(f"  {str(r[0]):<20} {str(r[1]):<20} {r[2]}")
    else:
        print("[OK] All contacts inserted / updated successfully.")


# ---------------------------------------------------------------------------
# 4. Paginated browse  (uses FUNCTION get_contacts_paginated)
# ---------------------------------------------------------------------------

def browse_paginated(conn):
    print("\n-- Browse contacts (paginated) --")
    try:
        page_size = int(input("  Contacts per page [5]: ").strip() or "5")
    except ValueError:
        page_size = 5

    page = 1
    while True:
        with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
            cur.execute(
                "SELECT * FROM get_contacts_paginated(%s, %s)",
                (page, page_size),
            )
            rows = cur.fetchall()

        if not rows and page == 1:
            print("  (phonebook is empty)")
            return

        print(f"\n  Page {page}:")
        _print_rows(rows)

        if len(rows) < page_size:
            print("  -- end of list --")
            return

        nav = input("\n  [N]ext / [P]rev / [Q]uit: ").strip().lower()
        if nav == "n":
            page += 1
        elif nav == "p" and page > 1:
            page -= 1
        else:
            return


# ---------------------------------------------------------------------------
# 5. Delete via procedure  (uses PROCEDURE delete_contact)
# ---------------------------------------------------------------------------

def delete_via_procedure(conn):
    print("\n-- Delete contact (via stored procedure) --")
    print("  1) By first name")
    print("  2) By phone")
    choice = input("  Choice [1/2]: ").strip()

    if choice == "1":
        value = input("  First name: ").strip()
        by    = "name"
    elif choice == "2":
        value = input("  Phone: ").strip()
        by    = "phone"
    else:
        print("[ERROR] Invalid choice.")
        return

    confirm = input(f"  Delete contact where {by} = '{value}'? [y/N]: ").strip().lower()
    if confirm != "y":
        print("[INFO] Cancelled.")
        return

    with conn.cursor() as cur:
        cur.execute("CALL delete_contact(%s, %s)", (by, value))
    conn.commit()
    print("[OK] Done (see NOTICE above for details).")


# ---------------------------------------------------------------------------
# Main menu
# ---------------------------------------------------------------------------

MENU = """
╔══════════════════════════════════════════╗
║     📒  PhoneBook v2 — Practice 8        ║
╠══════════════════════════════════════════╣
║  1. Search by pattern (name/phone)       ║
║  2. Upsert one contact (proc)            ║
║  3. Bulk insert contacts (proc)          ║
║  4. Browse all contacts (paginated)      ║
║  5. Delete contact (proc)                ║
║  0. Exit                                 ║
╚══════════════════════════════════════════╝
"""


def main():
    print("Connecting to PostgreSQL …")
    try:
        conn = get_connection()
    except Exception:
        sys.exit(1)

    # Auto-load SQL functions & procedures on startup
    _load_sql_files(conn)

    while True:
        print(MENU)
        choice = input("  Your choice: ").strip()

        if choice == "1":
            search_by_pattern(conn)
        elif choice == "2":
            upsert_one(conn)
        elif choice == "3":
            bulk_insert(conn)
        elif choice == "4":
            browse_paginated(conn)
        elif choice == "5":
            delete_via_procedure(conn)
        elif choice == "0":
            print("Goodbye!")
            break
        else:
            print("[ERROR] Unknown option.")

    conn.close()


if __name__ == "__main__":
    main()
