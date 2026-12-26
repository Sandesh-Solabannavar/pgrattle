CREATE FUNCTION system_time(internal)
RETURNS tsm_handler
AS 'tsm_system_time_handler'
LANGUAGE C STRICT;
