CREATE FUNCTION check_primary_key()
RETURNS trigger
AS 'check_primary_key'
LANGUAGE C;
CREATE FUNCTION check_foreign_key()
RETURNS trigger
AS 'check_foreign_key'
LANGUAGE C;
