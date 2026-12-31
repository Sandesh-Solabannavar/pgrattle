-- What a function takes and gives has no length or precision, whatever its definition says.
create function a1(v varchar(3)) returns varchar(3) language sql as 'select v';
select a1('abcdef'), a1('abcdef'::text), a1('ab'::char(2));
create function a2(x numeric(5,2)) returns numeric(5,1) language sql as 'select x';
select a2(1.23456), a2('1.23456'), a2(123456789.5);
create function a3(x numeric(5,2)) returns numeric(5,1) language plpgsql as 'declare y numeric(5,2) := x; begin raise notice ''% %'', x, y; return x; end';
select a3(1.23456);
create function a4(x char(3)) returns text language plpgsql as 'begin return x||''|''; end';
select a4('abcdef'), a4('a');
create function a5(x varchar(3), out y varchar(2), out z numeric(4,1)) language plpgsql as 'begin y := x; z := 1.26; end';
select * from a5('abcdef');
create function a6(i interval(0), b bit(2)) returns table(a varchar(2), n numeric(3,1), t time(0)) language sql as 'select ''abcd'', 12.345, ''10:11:12.7''::time';
select * from a6('1.7 s', '101');
create function a7(x varchar(3)[]) returns varchar(2)[] language sql as 'select x';
select a7('{abcdef}'), a7(array['abcdef']);
create function a8(x varchar(3) default 'abcdef') returns text language sql as 'select x';
select a8();
create procedure a9(x varchar(3), inout y numeric(3,1)) language plpgsql as 'begin raise notice ''%'', x; y := y + 0.123; end';
call a9('abcdef', 1.456);
create function a11(x varchar(3)) returns varchar(2) language sql return x || 'q';
select a11('abcdef');
create aggregate asum(numeric(3,1)) (sfunc = numeric_add, stype = numeric(3,1));
select asum(x) from (values (1.26), (1000.27)) v(x);
create table tt as select a1('abcdef') q, a2(1.234) r, a7('{abcdef}') s, * from a5('abcdef');
\d tt
-- Nor have a prepared statement's parameters and the bounds of ranges.
prepare p1(varchar(3), numeric(4,1)) as select $1, $2, pg_typeof($2);
execute p1('abcdef', 1.267);
create type rr as range(subtype = numeric(5,2));
select rr(1.234, 2.345), '[1.234,2.345]'::rr;
-- Columns do, also when a client sends the value.
create type ct as (a varchar(3), n numeric(4,1));
create table tc of ct;
insert into tc values ($1, $2) returning * \bind abc 1.267 \g
insert into tc values ($1, $2) returning * \bind abcdef 1.267 \g
