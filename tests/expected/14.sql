select count(*) from pg_available_extensions where name in ('citext','hstore','pg_trgm','pgcrypto','tablefunc','unaccent','uuid-ossp','plpgsql','fuzzystrmatch');
select * from pg_available_extensions where name in ('citext','hstore','pg_trgm') order by 1;
select name, version, installed, superuser, trusted, relocatable, schema, requires from pg_available_extension_versions where name in ('pgcrypto','plpgsql') and version in ('1.4','1.0') order by 1,2;
create extension nope;
create extension pg_trgm version '9.9';
create extension if not exists pg_trgm; create extension if not exists pg_trgm; create extension pg_trgm;
create schema ex;
create extension "uuid-ossp" with schema ex;
create extension pgcrypto schema ex;
create extension tablefunc cascade;
create extension unaccent; create extension btree_gist; create extension btree_gin; create extension fuzzystrmatch; create extension citext schema ex; create extension hstore;
\dx
\df similarity
\df+ similarity
select similarity('word','two words'), show_trgm('word'), word_similarity('word','two words'), 'word' % 'two words', 'word' <% 'two words', 'a' <-> 'b';
show pg_trgm.similarity_threshold; select show_limit(), set_limit(0.2), show_limit(); show pg_trgm.similarity_threshold;
set pg_trgm.similarity_threshold = 2; reset pg_trgm.similarity_threshold; show pg_trgm.similarity_threshold;
select ex.uuid_nil(), ex.uuid_generate_v5(ex.uuid_ns_dns(),'x.org'), ex.uuid_generate_v3(ex.uuid_ns_url(),'x'), length(ex.uuid_generate_v4()::text);
select ex.digest('a','sha256'), ex.hmac('a','k','sha1'), ex.crypt('pw', '$2a$06$abcdefghijklmnopqrstuu');
select ex.crypt('pw', ex.gen_salt('bf')) = 'x', length(ex.gen_salt('md5')), length(ex.gen_random_bytes(5));
create table docs(id serial primary key, body text, tags hstore, email ex.citext unique);
create index docs_trgm on docs using gin (body gin_trgm_ops);
create index docs_trgm2 on docs using gist (body gist_trgm_ops(siglen=32));
create index docs_tags on docs using gin (tags);
\d docs
insert into docs(body,tags,email) values ('hello world','a=>1','A@b.c'),('Hôtel','b=>2','x@y.z');
insert into docs(body,email) values ('dup','a@B.C');
select id, body from docs where body like '%ello%'; select id, body from docs where body % 'helo world'; select id from docs where unaccent(body) = 'Hotel';
create table room(id int, during tsrange, exclude using gist (id with =, during with &&));
insert into room values (1,'[2020-01-01,2020-01-02)'),(2,'[2020-01-01,2020-01-02)'); insert into room values (1,'[2020-01-01 12:00,2020-01-03)');
\d room
drop function similarity(text,text); drop operator %(text,text); drop type hstore;
alter function similarity(text,text) rename to sim;
drop extension btree_gist; drop extension hstore; drop extension pg_trgm;
drop extension pg_trgm cascade; drop extension btree_gist cascade;
\d docs
alter extension unaccent set schema ex; select ex.unaccent('é');
alter extension unaccent update; alter extension unaccent update to '9';
comment on extension unaccent is 'hey'; \dx unaccent
create role joe; create schema jo authorization joe; set role joe; create extension pg_trgm; create extension citext; drop extension citext; reset role;
grant create on database postgres to joe; 
set role joe; create extension unaccent schema jo; \dx unaccent
drop extension unaccent; drop extension hstore; reset role;
create or replace function ct(text, out a text, out b text, out c text) returns setof record as '$libdir/tablefunc','crosstab' language c stable strict;
select * from ct('values (''x'',1,''p''),(''x'',2,''q''),(''y'',1,''r'')');
\sf ct
select prosrc, probin from pg_proc where proname in ('ct','soundex') order by 1;
set role joe; create function ct2(text) returns text as '$libdir/tablefunc','crosstab' language c; reset role;
select * from crosstab('values (1,1,2),(1,2,3),(2,1,9)') as t(a int, b int, c int);
select * from crosstab('values (1,1,2),(1,2,3),(2,1,9)');
select * from crosstab('values (1,1,2),(1,2,3),(2,2,9)','values (1),(2)') as t(a int, b int, c int);
select count(*) from normal_rand(100,5,3);
select extname, extversion, extrelocatable, extconfig, extcondition, extnamespace::regnamespace from pg_extension order by 1;
drop schema ex; drop schema ex cascade;
\dx
