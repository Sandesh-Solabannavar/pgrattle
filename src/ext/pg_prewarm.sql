CREATE FUNCTION pg_prewarm(regclass,
						   mode text default 'buffer',
						   fork text default 'main',
						   first_block int8 default null,
						   last_block int8 default null)
RETURNS int8
AS 'pg_prewarm'
LANGUAGE C PARALLEL SAFE;
CREATE FUNCTION autoprewarm_start_worker()
RETURNS VOID STRICT
AS 'autoprewarm_start_worker'
LANGUAGE C;
CREATE FUNCTION autoprewarm_dump_now()
RETURNS pg_catalog.int8 STRICT
AS 'autoprewarm_dump_now'
LANGUAGE C;
