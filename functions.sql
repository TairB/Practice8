-- =============================================================================
-- functions.sql
-- Practice 8 — PhoneBook: PostgreSQL Functions
-- =============================================================================
-- Run this file in psql:
--   \i functions.sql
-- Or from terminal:
--   psql -U postgres -d phonebook_db -f functions.sql
-- =============================================================================


-- -----------------------------------------------------------------------------
-- FUNCTION 1: search_contacts_by_pattern
-- Returns all rows where first_name, last_name, OR phone matches a pattern.
-- Usage:  SELECT * FROM search_contacts_by_pattern('Ali');
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION search_contacts_by_pattern(p_pattern TEXT)
RETURNS TABLE(
    id         INT,
    first_name VARCHAR,
    last_name  VARCHAR,
    phone      VARCHAR
)
LANGUAGE plpgsql AS $$
BEGIN
    RETURN QUERY
        SELECT
            pb.id,
            pb.first_name,
            pb.last_name,
            pb.phone
        FROM phonebook pb
        WHERE pb.first_name ILIKE '%' || p_pattern || '%'
           OR pb.last_name  ILIKE '%' || p_pattern || '%'
           OR pb.phone      ILIKE '%' || p_pattern || '%'
        ORDER BY pb.first_name;
END;
$$;


-- -----------------------------------------------------------------------------
-- FUNCTION 2: get_contacts_paginated
-- Returns contacts page by page using LIMIT / OFFSET.
-- Usage:  SELECT * FROM get_contacts_paginated(1, 5);   -- page 1, 5 per page
--         SELECT * FROM get_contacts_paginated(2, 5);   -- page 2, 5 per page
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION get_contacts_paginated(
    p_page      INT DEFAULT 1,
    p_page_size INT DEFAULT 5
)
RETURNS TABLE(
    id         INT,
    first_name VARCHAR,
    last_name  VARCHAR,
    phone      VARCHAR
)
LANGUAGE plpgsql AS $$
DECLARE
    v_offset INT;
BEGIN
    -- Validate inputs
    IF p_page < 1 THEN
        RAISE EXCEPTION 'p_page must be >= 1, got %', p_page;
    END IF;
    IF p_page_size < 1 OR p_page_size > 100 THEN
        RAISE EXCEPTION 'p_page_size must be between 1 and 100, got %', p_page_size;
    END IF;

    v_offset := (p_page - 1) * p_page_size;

    RETURN QUERY
        SELECT
            pb.id,
            pb.first_name,
            pb.last_name,
            pb.phone
        FROM phonebook pb
        ORDER BY pb.id
        LIMIT  p_page_size
        OFFSET v_offset;
END;
$$;
