create schema priv; create function priv.pf() returns int language sql as 'select 8';
create table dd(x int default priv.pf(), y int check (y > priv.pf()), z int generated always as (x+1) stored);
\d dd
insert into dd(y) values (9);
create function priv.im(int) returns int immutable language sql as 'select $1'; create index di on dd(priv.im(x)) where priv.im(x)>1;
\d dd
create function abs(int) returns int immutable language sql as 'select 77'; alter table dd add w int default public.abs(-1); insert into dd(y) values (10); select * from dd;
alter table dd rename y to yy;
\d dd
drop function priv.im(int); drop function priv.pf() cascade; 
\d dd
create role joe; grant create on schema public to joe; set role joe;
create table jt(x int); insert into jt values (1),(2);
create function who(int) returns int immutable language plpgsql as $$ begin raise notice 'as %', current_user; return $1; end $$;
create function esc(int) returns int immutable language plpgsql as $$ begin reset role; return 1; end $$;
create function esc2(int) returns int immutable language plpgsql as $$ begin set role postgres; return 1; end $$;
create function def() returns text security definer language plpgsql as $$ begin reset role; return current_user; end $$;
reset role;
create index on jt(who(x)); select def();
set role joe; reset all; select current_user; discard all; select current_user;
drop owned by joe; drop role joe;
