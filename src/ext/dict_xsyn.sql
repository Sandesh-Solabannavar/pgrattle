CREATE FUNCTION dxsyn_init(internal)
        RETURNS internal
        AS 'dxsyn_init'
        LANGUAGE C STRICT;
CREATE FUNCTION dxsyn_lexize(internal, internal, internal, internal)
        RETURNS internal
        AS 'dxsyn_lexize'
        LANGUAGE C STRICT;
CREATE TEXT SEARCH TEMPLATE xsyn_template (
        LEXIZE = dxsyn_lexize,
	INIT   = dxsyn_init
);
CREATE TEXT SEARCH DICTIONARY xsyn (
	TEMPLATE = xsyn_template
);
COMMENT ON TEXT SEARCH DICTIONARY xsyn IS 'eXtended synonym dictionary';
