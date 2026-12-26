CREATE FUNCTION xml_valid(text) RETURNS bool
AS 'xml_is_well_formed'
LANGUAGE INTERNAL STRICT STABLE PARALLEL SAFE;
CREATE FUNCTION xml_encode_special_chars(text) RETURNS text
AS 'xml_encode_special_chars'
LANGUAGE C STRICT IMMUTABLE PARALLEL SAFE;
CREATE FUNCTION xpath_string(text,text) RETURNS text
AS 'xpath_string'
LANGUAGE C STRICT IMMUTABLE PARALLEL SAFE;
CREATE FUNCTION xpath_nodeset(text,text,text,text) RETURNS text
AS 'xpath_nodeset'
LANGUAGE C STRICT IMMUTABLE PARALLEL SAFE;
CREATE FUNCTION xpath_number(text,text) RETURNS float4
AS 'xpath_number'
LANGUAGE C STRICT IMMUTABLE PARALLEL SAFE;
CREATE FUNCTION xpath_bool(text,text) RETURNS boolean
AS 'xpath_bool'
LANGUAGE C STRICT IMMUTABLE PARALLEL SAFE;
CREATE FUNCTION xpath_list(text,text,text) RETURNS text
AS 'xpath_list'
LANGUAGE C STRICT IMMUTABLE PARALLEL SAFE;
CREATE FUNCTION xpath_table(text,text,text,text,text)
RETURNS setof record
AS 'xpath_table'
LANGUAGE C STRICT STABLE PARALLEL SAFE;
CREATE FUNCTION xslt_process(text,text,text)
RETURNS text
AS 'xslt_process'
LANGUAGE C STRICT VOLATILE PARALLEL SAFE;
CREATE FUNCTION xslt_process(text,text)
RETURNS text
AS 'xslt_process'
LANGUAGE C STRICT IMMUTABLE PARALLEL SAFE;
CREATE FUNCTION xpath_list(text,text) RETURNS text
LANGUAGE SQL STRICT IMMUTABLE PARALLEL SAFE
RETURN xpath_list($1, $2, ','::text);
CREATE FUNCTION xpath_nodeset(text,text)
RETURNS text
LANGUAGE SQL STRICT IMMUTABLE PARALLEL SAFE
RETURN xpath_nodeset($1, $2, ''::text, ''::text);
CREATE FUNCTION xpath_nodeset(text,text,text)
RETURNS text
LANGUAGE SQL STRICT IMMUTABLE PARALLEL SAFE
RETURN xpath_nodeset($1, $2, ''::text, $3);
