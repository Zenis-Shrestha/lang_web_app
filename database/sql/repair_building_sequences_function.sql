CREATE OR REPLACE FUNCTION building_info.repair_building_sequences()
RETURNS TABLE (
    target text, sequence_name text, old_next numeric,
    max_id numeric, new_next numeric, status text
)
LANGUAGE plpgsql SECURITY INVOKER
SET search_path = pg_catalog, pg_temp
SET row_security = off
SET lock_timeout = '3s'
AS $$
DECLARE
    tbl text;
    r record;
BEGIN
    FOREACH tbl IN ARRAY ARRAY[
        'building_info.buildings', 'building_info.owners',
        'building_info.build_contains', 'fsm.containments'
    ] LOOP
        EXECUTE format('LOCK TABLE ONLY %s IN SHARE ROW EXCLUSIVE MODE NOWAIT', tbl);
        FOR r IN
            SELECT a.attname, s.oid::regclass AS seq, q.seqincrement,
                   q.seqcycle, q.seqcache, q.seqmax
            FROM pg_attribute a
            JOIN pg_class s ON s.oid = pg_get_serial_sequence(tbl, a.attname)::regclass
            JOIN pg_sequence q ON q.seqrelid = s.oid
            LEFT JOIN pg_attrdef ad ON ad.adrelid = a.attrelid AND ad.adnum = a.attnum
            WHERE a.attrelid = tbl::regclass AND a.attnum > 0 AND NOT a.attisdropped
              AND a.atttypid IN ('int2'::regtype, 'int4'::regtype, 'int8'::regtype)
              AND (a.attidentity <> '' OR pg_get_expr(ad.adbin, ad.adrelid)
                   = format('nextval(%L::regclass)', s.oid::regclass::text))
              AND NOT EXISTS (
                  SELECT FROM pg_depend d
                  WHERE d.refclassid = 'pg_class'::regclass AND d.refobjid = s.oid
                    AND d.classid = 'pg_attrdef'::regclass AND d.objid IS DISTINCT FROM ad.oid
              )
            ORDER BY a.attnum
        LOOP
            IF r.seqincrement <> 1 OR r.seqcycle OR r.seqcache <> 1 THEN
                RAISE EXCEPTION 'Review nonstandard sequence % before repair', r.seq;
            END IF;
            target := tbl || '.' || quote_ident(r.attname);
            sequence_name := r.seq::text;
            EXECUTE format('SELECT max(%I) FROM %s', r.attname, tbl) INTO max_id;
            EXECUTE format('SELECT last_value::numeric + is_called::int FROM %s', r.seq)
                INTO old_next;
            new_next := greatest(old_next, max_id + 1);
            IF new_next > r.seqmax THEN
                RAISE EXCEPTION 'Sequence % exhausted', r.seq;
            ELSIF new_next > old_next THEN
                -- RESTART rolls back with the statement if another table fails.
                EXECUTE format('ALTER SEQUENCE %s RESTART WITH %s', r.seq, new_next);
                status := 'RESET';
            ELSE
                status := CASE WHEN max_id IS NULL THEN 'EMPTY' ELSE 'OK' END;
            END IF;
            RETURN NEXT;
        END LOOP;
        IF NOT FOUND THEN
            RETURN QUERY SELECT tbl, NULL::text, NULL::numeric, NULL::numeric,
                                NULL::numeric, 'NO ELIGIBLE SEQUENCE'::text;
        END IF;
    END LOOP;
END;
$$;
