CREATE FUNCTION system_rows(internal)
RETURNS tsm_handler
AS 'tsm_system_rows_handler'
LANGUAGE C STRICT;
