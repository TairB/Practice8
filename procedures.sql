-- =============================================================================
-- procedures.sql
-- Practice 8 — PhoneBook: PostgreSQL Stored Procedures
-- =============================================================================
-- Run this file in psql:
--   \i procedures.sql
-- Or from terminal:
--   psql -U postgres -d phonebook_db -f procedures.sql
-- =============================================================================


-- -----------------------------------------------------------------------------
-- PROCEDURE 1: upsert_contact
-- Insert a contact by first_name + phone.
-- If a row with that first_name already exists → update its phone.
-- Usage:  CALL upsert_contact('Aisha', 'Seitkali', '+77011234567');
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE upsert_contact(
    p_first_name VARCHAR,
    p_last_name  VARCHAR DEFAULT NULL,
    p_phone      VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM phonebook WHERE first_name = p_first_name) THEN
        -- Contact exists → update phone (and last_name if provided)
        UPDATE phonebook
        SET phone     = COALESCE(p_phone, phone),
            last_name = COALESCE(p_last_name, last_name)
        WHERE first_name = p_first_name;

        RAISE NOTICE 'Updated contact: %', p_first_name;
    ELSE
        -- Contact does not exist → insert
        INSERT INTO phonebook (first_name, last_name, phone)
        VALUES (p_first_name, p_last_name, p_phone);

        RAISE NOTICE 'Inserted new contact: %', p_first_name;
    END IF;
END;
$$;


-- -----------------------------------------------------------------------------
-- PROCEDURE 2: bulk_insert_contacts
-- Insert many contacts from parallel arrays (names + phones).
-- Validates each phone: must start with + and contain 10-15 digits after it.
-- Invalid rows are NOT inserted; they are returned via a temp table.
--
-- Usage:
--   CALL bulk_insert_contacts(
--       ARRAY['Ali','Beka','BadGuy'],
--       ARRAY['+77011112233', '+77022223344', 'not-a-phone']
--   );
--   SELECT * FROM bulk_insert_rejected;   -- see what was rejected
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE bulk_insert_contacts(
    p_names  VARCHAR[],
    p_phones VARCHAR[]
)
LANGUAGE plpgsql AS $$
DECLARE
    i         INT;
    v_name    VARCHAR;
    v_phone   VARCHAR;
    v_count   INT := array_length(p_names, 1);
BEGIN
    -- Create (or recreate) a temp table to collect rejected rows
    DROP TABLE IF EXISTS bulk_insert_rejected;
    CREATE TEMP TABLE bulk_insert_rejected (
        name    VARCHAR,
        phone   VARCHAR,
        reason  TEXT
    );

    IF v_count IS NULL OR v_count = 0 THEN
        RAISE NOTICE 'No contacts to insert.';
        RETURN;
    END IF;

    IF array_length(p_phones, 1) <> v_count THEN
        RAISE EXCEPTION 'names and phones arrays must have the same length.';
    END IF;

    FOR i IN 1 .. v_count LOOP
        v_name  := TRIM(p_names[i]);
        v_phone := TRIM(p_phones[i]);

        -- ── Validation ────────────────────────────────────────────────────
        -- Rule: phone must match pattern +<10-15 digits>
        IF v_name = '' THEN
            INSERT INTO bulk_insert_rejected VALUES (v_name, v_phone, 'Empty name');
            CONTINUE;
        END IF;

        IF v_phone !~ '^\+[0-9]{10,15}$' THEN
            INSERT INTO bulk_insert_rejected VALUES (v_name, v_phone, 'Invalid phone format');
            CONTINUE;
        END IF;

        -- ── Upsert valid row ───────────────────────────────────────────────
        IF EXISTS (SELECT 1 FROM phonebook WHERE first_name = v_name) THEN
            UPDATE phonebook SET phone = v_phone WHERE first_name = v_name;
            RAISE NOTICE 'Updated: %  →  %', v_name, v_phone;
        ELSE
            INSERT INTO phonebook (first_name, phone) VALUES (v_name, v_phone);
            RAISE NOTICE 'Inserted: %  →  %', v_name, v_phone;
        END IF;

    END LOOP;

    RAISE NOTICE 'Bulk insert complete. Check bulk_insert_rejected for any invalid rows.';
END;
$$;


-- -----------------------------------------------------------------------------
-- PROCEDURE 3: delete_contact
-- Delete a contact by first_name OR by phone.
-- p_by must be 'name' or 'phone'.
-- Usage:  CALL delete_contact('name',  'Aisha');
--         CALL delete_contact('phone', '+77011234567');
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE delete_contact(
    p_by    VARCHAR,   -- 'name' or 'phone'
    p_value VARCHAR
)
LANGUAGE plpgsql AS $$
DECLARE
    v_deleted INT;
BEGIN
    IF p_by NOT IN ('name', 'phone') THEN
        RAISE EXCEPTION 'p_by must be ''name'' or ''phone'', got: %', p_by;
    END IF;

    IF p_by = 'name' THEN
        DELETE FROM phonebook WHERE first_name ILIKE p_value;
    ELSE
        DELETE FROM phonebook WHERE phone = p_value;
    END IF;

    GET DIAGNOSTICS v_deleted = ROW_COUNT;

    IF v_deleted = 0 THEN
        RAISE NOTICE 'No contact found with % = %', p_by, p_value;
    ELSE
        RAISE NOTICE 'Deleted % record(s) where % = %', v_deleted, p_by, p_value;
    END IF;
END;
$$;
