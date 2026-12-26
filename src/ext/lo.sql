CREATE DOMAIN lo AS pg_catalog.oid;
CREATE FUNCTION lo_manage()
RETURNS pg_catalog.trigger
AS 'lo_manage'
LANGUAGE C;
CREATE FUNCTION lo_oid(lo) RETURNS pg_catalog.oid
LANGUAGE SQL STRICT IMMUTABLE PARALLEL SAFE
RETURN (SELECT $1::pg_catalog.oid);
