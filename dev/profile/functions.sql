-- Functions and triggers for the profile.
create function tax(a numeric) returns numeric language sql immutable as 'select round(a * 0.19, 2)';
create function steps(n int) returns bigint language plpgsql as $$ declare s bigint := 0; r record; begin for i in 1..n loop if i % 3 = 0 then s := s + i; else s := s - 1; end if; end loop; for r in select id, kind from places where kind < 5 loop s := s + r.id * r.kind; end loop; return s; end $$;
create function noted() returns trigger language plpgsql as $$ begin new.body := coalesce(new.body, '') || '!'; insert into events values (now(), new.kind, tg_op); return new; end $$;
create table watched (id serial primary key, kind int check (kind > 0), body text); create trigger t before insert or update on watched for each row execute function noted();
select steps(300000); select sum(tax(spent)) from visits where id < 200000; select sum(steps(50)) from generate_series(1, 300);
insert into watched (kind, body) select g % 50 + 1, 'b' from generate_series(1, 20000) g; update watched set kind = kind + 1 where id % 3 = 0;
do $$ declare a int[] := '{}'; begin for i in 1..20000 loop a[i % 100 + 1] := i; perform id from places where id = i % 600; end loop; end $$;
