-- The tables that the profile's own queries use.
create table people (id int primary key, name text not null, town text, born date, score numeric(10,2), note varchar(80), tags text[], info jsonb);
insert into people select g, 'person ' || g, 'town ' || g % 997, date '1950-01-01' + g % 20000, (g::bigint * 7907 % 100000) / 100.0, repeat(chr(97 + g % 26), g % 60), array['t' || g % 7, 't' || g % 11], jsonb_build_object('age', g % 90, 'pets', jsonb_build_array('cat', g % 5), 'home', jsonb_build_object('street', g % 311)) from generate_series(1, 200000) g;
create index on people (town); create index on people (born, id); create index on people using gin (tags);
create table visits (id bigint primary key, person int not null, place int, at timestamptz, spent numeric(12,2), seconds int, way char(4), rate float8);
insert into visits select g, (g::bigint * 48271 % 200000)::int + 1, g % 613, timestamptz '2023-01-01 00:00+00' + g * interval '41 s', (g::bigint * 69621 % 500000) / 100.0, g % 3600, (array['foot','bike','car','bus'])[g % 4 + 1], sqrt(g) from generate_series(1, 1500000) g;
create index on visits (person); create index on visits (at);
create table places (id int primary key, title text, kind int, area float8);
insert into places select g, 'place no ' || g, g % 12, g * 1.7 from generate_series(0, 612) g;
create table stock (id int primary key, amount int not null, changed timestamptz, filler text);
insert into stock select g, 1000, now(), repeat('x', 70) from generate_series(1, 300000) g;
create table till (id int primary key, total bigint not null); insert into till select g, 0 from generate_series(1, 40) g;
create table sales (id bigserial primary key, item int references stock, till int, amount int, sold timestamptz default now());
create table events (at timestamptz default now(), kind int, body text); create index on events (kind);
vacuum analyze;
