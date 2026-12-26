CREATE FUNCTION bt_index_check(index regclass)
RETURNS VOID
AS 'bt_index_check'
LANGUAGE C STRICT PARALLEL RESTRICTED;
CREATE FUNCTION bt_index_parent_check(index regclass)
RETURNS VOID
AS 'bt_index_parent_check'
LANGUAGE C STRICT PARALLEL RESTRICTED;
REVOKE ALL ON FUNCTION bt_index_check(regclass) FROM PUBLIC;
REVOKE ALL ON FUNCTION bt_index_parent_check(regclass) FROM PUBLIC;
CREATE FUNCTION bt_index_check(index regclass,
    heapallindexed boolean)
RETURNS VOID
AS 'bt_index_check'
LANGUAGE C STRICT PARALLEL RESTRICTED;
CREATE FUNCTION bt_index_parent_check(index regclass,
    heapallindexed boolean)
RETURNS VOID
AS 'bt_index_parent_check'
LANGUAGE C STRICT PARALLEL RESTRICTED;
REVOKE ALL ON FUNCTION bt_index_check(regclass, boolean) FROM PUBLIC;
REVOKE ALL ON FUNCTION bt_index_parent_check(regclass, boolean) FROM PUBLIC;
CREATE FUNCTION bt_index_parent_check(index regclass,
    heapallindexed boolean, rootdescend boolean)
RETURNS VOID
AS 'bt_index_parent_check'
LANGUAGE C STRICT PARALLEL RESTRICTED;
REVOKE ALL ON FUNCTION bt_index_parent_check(regclass, boolean, boolean) FROM PUBLIC;
CREATE FUNCTION verify_heapam(relation regclass,
							  on_error_stop boolean default false,
							  check_toast boolean default false,
							  skip text default 'none',
							  startblock bigint default null,
							  endblock bigint default null,
							  blkno OUT bigint,
							  offnum OUT integer,
							  attnum OUT integer,
							  msg OUT text)
RETURNS SETOF record
AS 'verify_heapam'
LANGUAGE C;
REVOKE ALL ON FUNCTION verify_heapam(regclass,
									 boolean,
									 boolean,
									 text,
									 bigint,
									 bigint)
FROM PUBLIC;
CREATE FUNCTION bt_index_parent_check(index regclass,
    heapallindexed boolean, rootdescend boolean, checkunique boolean)
RETURNS VOID
AS 'bt_index_parent_check'
LANGUAGE C STRICT PARALLEL RESTRICTED;
CREATE FUNCTION bt_index_check(index regclass,
    heapallindexed boolean, checkunique boolean)
RETURNS VOID
AS 'bt_index_check'
LANGUAGE C STRICT PARALLEL RESTRICTED;
REVOKE ALL ON FUNCTION bt_index_parent_check(regclass, boolean, boolean, boolean) FROM PUBLIC;
REVOKE ALL ON FUNCTION bt_index_check(regclass, boolean, boolean) FROM PUBLIC;
CREATE FUNCTION gin_index_check(index regclass)
RETURNS VOID
AS 'gin_index_check'
LANGUAGE C STRICT;
REVOKE ALL ON FUNCTION gin_index_check(regclass) FROM PUBLIC;
