# pgrattle

Research experiment. Not a product, and not a complete port of PostgreSQL.

> [!WARNING]
> pgrattle is not security audited, and no person has reviewed its code or its cryptography. Do not use it in production, for data that you can't lose, or on a network that you don't trust.

A server that speaks PostgreSQL 18's protocol and SQL, written in native [Rattle](https://github.com/anthropics/rattle), Anthropic's language: 170,530 lines in 179 `.rt` files. `psql`, `pg_dump`, `pgbench`, Django, SQLAlchemy, asyncpg, Sequelize, Knex and TypeORM work with it. 28 applications installed themselves on it and answered, such as Nextcloud, Odoo, Keycloak and Metabase.

What to know first:

- Claude, an AI model, wrote it in seven days, from 24 to 30 December 2026. No person has reviewed the code.
- It isn't a complete port. 96.2% of the statements in PostgreSQL's own regression tests give the expected output. [What it lacks](#what-it-lacks) has the rest.
- Nothing is proved, though Rattle is made for proofs. It is built with `--unproved`.
- Its files are its own: PostgreSQL can't read them, nor the other way round. Use `pg_dump` to move data.
- It isn't a project of PostgreSQL's, Anthropic's or pgrust's, and none of them endorse it.

## What we claim, and how to check it

| Claim | Check it with | What we got |
|---|---|---|
| The published binary is this source | `dev/build.sh` | the same file, bit for bit: [pgrattle.sha256](results/pgrattle.sha256) |
| 96.2% of PostgreSQL 18.6's regression tests | `tests/regress.sh run/pgrattle` | 51,884 of 53,936 statements, but only 106 of 231 tests as a whole: [each test](results/regress.txt) |
| 95.1% of its tests for the extensions below | `tests/contrib.sh run/pgrattle` | 7,843 of 8,246 statements, 99 of 149 tests as a whole: [each test](results/contrib.txt) |
| 90.8% of its tests of sessions that work at the same time | `tests/isolation.sh run/pgrattle` | 1,497 of 1,648 orders of steps, 101 of 122 tests as a whole: [each test](results/isolation.txt) |
| Many of its tests in Perl of its programs, standbys, subscriptions and logins | `tests/programs.sh run/pgrattle` | 19,076 of the 19,153 checks that ran, 131 of 183 files as a whole: [each file](results/programs.txt). Four fifths of the checks are `pg_dump`'s. Files that need PostgreSQL's own file formats or modules in C can't pass. |
| Commits survive `kill -9`, sessions are isolated, and more | `tests/run.sh run/pgrattle` | [all 25 suites pass](results/suites.txt) |
| Usual clients work | `tests/clients.sh run/pgrattle` | [the same steps work as with PostgreSQL](results/clients.txt) |
| Drivers' and frameworks' own tests run nearly as with PostgreSQL | `tests/drivers.sh run/pgrattle` | [35 of them ran about 222,000 tests. 3,051 fail with PostgreSQL too in this setup, and 18 fail only with pgrattle](results/drivers.txt) |
| So do whole applications | `tests/apps.sh run/pgrattle` | [all 28 install themselves and answer](results/apps.txt). We tested little beyond that. |
| Faster than PostgreSQL 18.7 and pgrust 0.4 on one benchmark | `bench/all.sh run/pgrattle` | [the table below](#benchmark) |
| But not on everything | `bench/wide.sh run/pgrattle` | [1 of 163 statements is slower than on PostgreSQL, by up to 1.1 times](results/wide.txt) |
| Faster on queries like TPC-H's | `bench/wide.sh run/pgrattle tpch.sql` | [none of 22 queries like TPC-H's is slower than on PostgreSQL](results/tpch.txt). They run on data of our own, so these are no TPC-H results. |

[VERIFY.md](VERIFY.md) goes through it step by step, and says what each check doesn't show. [GitHub's machines](../../actions/workflows/verify.yml) also run the suites and the regression, extension, isolation and client tests for each pull request, which has to pass. They don't run the Perl tests, the drivers', the applications or the benchmarks.

## Start

Get the [released binary](../../releases), for Linux on x86-64, or build it:

```sh
dev/fetch.sh rattle compiler && dev/build.sh   # needs Docker, and gh with a login
run/pgrattle -D data -p 5432                   # -h '*' listens everywhere, -m MEGABYTES limits the memory for tables
psql -h 127.0.0.1 -p 5432 -U postgres
```

The compiler that this downloads is **someone else's build** of Rattle's source, as Anthropic publishes none. So it runs in a container without a network. [VERIFY.md](VERIFY.md#1-the-binary-is-this-source) has how to use your own instead.

## What it has

| | |
|---|---|
| Queries | joins, grouping sets, window functions, `WITH` (recursive, `SEARCH`, `CYCLE`), `LATERAL`, `MERGE`, `TABLESAMPLE`, SQL/JSON and `JSON_TABLE`, XML with XPath and `XMLTABLE`, full-text search |
| Schema | views, materialized views, foreign keys, exclusion constraints, triggers, rules, partitions, inheritance, domains, enums, ranges, composite types, generated columns, row-level security |
| Code | functions and procedures in SQL (as text or as a body) and PL/pgSQL, own aggregates, operators, casts and types, event triggers |
| Indexes | B-tree, unique, partial, on expressions, inverted (GIN) for arrays, `jsonb`, text search and trigrams |
| Transactions | read committed, repeatable read, serializable as PostgreSQL does it, savepoints, row locks, PostgreSQL's eight table locks, deadlock detection, advisory locks, two-phase commit |
| Storage | write-ahead log with group commit, checkpoints in the background, tables larger than memory, automatic vacuum, large objects |
| Planning | joins in the order that costs least by the statistics of `ANALYZE`, which also runs by itself; simple SQL functions become part of the statement |
| Logical replication | in both directions between pgrattle and PostgreSQL 18: `CREATE PUBLICATION` with row filters and column lists, `CREATE SUBSCRIPTION`, two-phase commits, long transactions sent before they end and applied in parallel, slots, also on standbys and kept over a failover, `pgoutput` and `test_decoding` |
| Standby servers | hot standbys that answer queries, also of other standbys, `pg_promote()`, synchronous commits, `recovery_min_apply_delay`, `pg_createsubscriber` |
| Backups | PostgreSQL's own `pg_basebackup`, also compressed or with the server writing the files, `pg_receivewal`, `pg_backup_start()`, archiving of the log, recovery to a time, a name, a transaction or a place in the log |
| Data elsewhere | `postgres_fdw`, `file_fdw` and `dblink`, also with partitions that are on another server |
| Databases | several in one server, each with its own catalog and its own order of texts |
| Languages | collations by Unicode's rules with ICU's options, also nondeterministic ones, and clients in any of PostgreSQL's encodings but `MULE_INTERNAL` |
| Settings | `postgresql.conf`, `ALTER SYSTEM`, `pg_reload_conf()`, `-c name=value`, a log in PostgreSQL's formats |
| Access | Unix sockets, roles, privileges down to columns, `pg_hba.conf` and `pg_ident.conf`, SCRAM passwords, `peer` and `ident`, TLS 1.2 and 1.3 with client certificates and revocation lists |
| Catalogs | `pg_catalog` and `information_schema`, so that `\d` and database tools work |
| Extensions | `amcheck`, `autoinc`, `bloom`, `btree_gin`, `btree_gist`, `citext`, `cube`, `dblink`, `dict_int`, `dict_xsyn`, `earthdistance`, `file_fdw`, `fuzzystrmatch`, `hstore`, `insert_username`, `intagg`, `intarray`, `isn`, `lo`, `ltree`, `moddatetime`, `pg_buffercache`, `pg_freespacemap`, `pg_prewarm`, `pg_stat_statements`, `pg_trgm`, `pg_visibility`, `pgcrypto`, `pgrowlocks`, `pgstattuple`, `postgres_fdw`, `refint`, `seg`, `sslinfo`, `tablefunc`, `tcn`, `tsm_system_rows`, `tsm_system_time`, `unaccent`, `uuid-ossp`, `xml2`, most of each. Also the modules `auto_explain`, `auth_delay` and `passwordcheck` |

## Running it

- **A new data folder** is made by the first start, or by `pgrattle init` with the options of PostgreSQL's `initdb`, for another locale, superuser or password.
- **Control:** `run/pgrattle -D data stop`, `reload`, `promote` and `status` do what `pg_ctl` does. PostgreSQL's `pg_ctl` works too if you tell it which program to use: `pg_ctl -p run/pgrattle -D data start`. The signals mean the same as with PostgreSQL. So `SIGTERM` waits until all clients have left, which can take forever. Have a supervisor or container send `SIGINT` instead, as with `KillSignal=SIGINT` or `docker run --stop-signal SIGINT`. `run/pgrattle --single -D data postgres` takes statements from the terminal, without a network. A data folder that all users can read, or the group can write to, is refused, as with PostgreSQL: `chmod 700` it.
- **Restarts:** a bug that Rattle would otherwise make undefined behaviour stops the whole server, and nothing starts it again by itself. Use a supervisor, such as systemd with `Restart=on-abnormal`. Commits are kept.
- **Access:** the first start writes `pg_hba.conf`, which trusts everyone on the same machine. Change that and give `postgres` a password before listening anywhere else.
- **Settings:** `postgresql.conf` in the data folder is read at the start and by `select pg_reload_conf()`. Most settings about memory, workers and costs are accepted without effect, but `enable_nestloop`, `enable_partition_pruning`, `max_parallel_workers_per_gather` and a few more like them count. `-m` limits the memory for tables.
- **Logical replication:** start the publisher with `-c wal_level=logical`, and then use `CREATE PUBLICATION` and `CREATE SUBSCRIPTION` as in PostgreSQL.
- **Standby:** `pg_basebackup -h … -D copy -R` makes one of a running pgrattle, with a password in the connection string if it needs one. Start it with `run/pgrattle -D copy`. Both have to be the same version of pgrattle, as the log is our own.
- **Backups:** `pg_basebackup` alone is enough for one. To recover to a point after it, set `archive_mode = on` and `archive_command = 'cp %p /archive/%f'` before, and then `restore_command` and an empty `recovery.signal`, as with PostgreSQL. Rattle's library can't start programs, so only the commands of PostgreSQL's manual work, which use `cp`, `test` and `pg_archivecleanup`. Others are refused.
- **TLS:** put `server.crt` and `server.key` in the data folder. `select pg_reload_conf()` reads new ones.
- **The cryptography is our own, and nobody has reviewed it.** There is no guarantee against timing attacks. We also found and fixed several ways around privileges while making this, so expect more. Put a proven TLS proxy or VPN in front of it on any network that you don't trust.

## What it lacks

- **Features:** incremental backups, `pg_rewind`, `pg_upgrade`, parallel plans as PostgreSQL shows them, PL/Python and others, extensions written in C, and so `pgvector` and PostGIS.
- **Languages:** a new server's own databases sort texts by bytes. `CREATE DATABASE … TEMPLATE template0 LOCALE_PROVIDER libc LOCALE 'en_US.UTF-8'`, or an ICU locale, gives one with another order. The orders come from Unicode's CLDR 46. For `en_US.UTF-8`, random texts of letters, digits and common signs sorted as with glibc 2.41, but currency signs next to other signs may not.
- **Encodings:** `CREATE DATABASE … ENCODING 'LATIN1' TEMPLATE template0 LOCALE 'C'` and `pgrattle init -E` take all of PostgreSQL's encodings for servers but `MULE_INTERNAL`. Within, all text is kept as UTF-8, so the collation `C` sorts by the characters' numbers, which differs from PostgreSQL in encodings with another order, such as `KOI8R`.
- **Tools that read PostgreSQL's own files** can't be used: `pg_waldump`, `pg_rewind`, `pg_combinebackup` and `pg_checksums`. `pg_controldata` works, and `pg_verifybackup` for a plain backup needs `-n`.
- **Replication of all kinds, backups and foreign tables** were tested only with small tables on one machine. The suite `network` puts a program between the servers that delays, cuts and silences their connections. We never tried a real network.
- **`postgres_fdw`** has the other server do whole joins, groups, sorts, limits and changes if all of their tables are there. For a partitioned table each partition is asked by itself, and where a change can't be sent as a whole, each row takes two questions.
- **Definitions only:** tablespaces keep nothing apart.
- **Read committed:** when a row that `SELECT … FOR UPDATE` wants has changed meanwhile, that row alone is looked at again, as in PostgreSQL. But if it comes out of a subquery or a foreign table, the whole statement runs again.
- **Rules** with several actions: a subquery in one of these may see what that action has changed so far.
- **Accepted but without effect:** most storage parameters, levels of compression.
- **Indexes:** GiST, SP-GiST, BRIN and hash indexes are accepted. All but btrees and hash indexes are kept as btrees of plain keys. They serve points, boxes, polygons, circles, ranges, networks, `tsvector`, trigrams, `hstore`, `ltree`, `intarray` and the nearest points or shapes (`ORDER BY p <-> point`). Conditions on `cube`, `seg` and ranges over text read the whole table.
- **Memory:** sorts, joins, grouping, window functions, results of `WITH` and `DISTINCT` in aggregates spill to disk. Not so `array_agg` and the like, the rows that a recursive `UNION` compares, 16 bytes for each row of a window's partition, and about 280 bytes for each 8 KB page of tables. When almost no memory is left, the statement that takes the most of it ends with `out of memory`, and the others go on. An array takes about 32 bytes for each item, several times what PostgreSQL needs.
- **Own types** need input and output functions of a built-in type, since C can't be loaded. Index methods that users make are only remembered.
- **XML:** the default attributes of a document's own DTD aren't filled in.
- **Upgrades:** 0.11.0 can read the data folders of 0.6 to 0.10.4, which can't read them afterwards. From older ones, move the data with `pg_dump`. **Every version before 0.10.4 could lose rows of a table that is written anew while a checkpoint runs**, as by `ALTER TABLE … ADD COLUMN` or `VACUUM FULL`, if the server crashed soon after, and in copies that `pg_basebackup` began meanwhile. Nothing tells you of it, so compare such tables with a backup. **Standbys and copies restored to a point in time by a version before 0.10.4 can have rows that were deleted, or updated rows twice.** So make standbys anew. **Dumps that an older version made while `VACUUM FULL` or `CLUSTER` ran can lack that table's rows**, and tables that a subscription copied while others wrote can lack changes. **Every version before 0.10.3 could write over pages of other tables once a table had rows that take more than 1 MB on disk.** So make a dump while the old server still runs, and a copy of its folder. The first start of 0.10.3 or later with such a folder checks every page. It builds damaged indexes again. If pages of tables are damaged, it doesn't start, changes nothing and names them. With `-c zero_damaged_pages=on` it gives up the rows on those pages and keeps all others. Did an older one have columns that are arrays of an enum, a domain or another type of your own? Then it has forgotten their types if it was restarted. The log names these columns at the start, and `ALTER TABLE … ALTER COLUMN … TYPE` gives each its type back. Do this before anything reads them. A wrong type stops the server when the column is read. Views with `JSON_ARRAY(SELECT …)` that a version before 0.10.4 made have lost their query: make them again.
- **100 prepared transactions** at most. No LDAP, Kerberos, RADIUS or other outside ways to log in. `peer` knows only the users in `/etc/passwd`.
- **`EXPLAIN`** has PostgreSQL's form and estimates rows like it, but its costs are rough.
- **Slower than PostgreSQL**, by up to 1.1 times: counting by a condition like `jb @@ '$.a > 5000'`.
- **With thousands of partitions,** dropping them takes 1 to 2 seconds for each 2,000. Counting all of `pg_class`, `pg_attribute` or `pg_stats` right after such changes is slower than with PostgreSQL. Reading or changing a row by its key isn't.
- **Several times slower than PostgreSQL** can be queries with a `LIMIT` that find far more or fewer rows than the statistics let one expect, such as by a property of a `jsonb` value.

**Nothing is proved.** Native Rattle checks no index or overflow at run time and expects proofs instead. Here `src/safe.rt` checks each index at run time. `dev/checked.sh` builds a version that reports each overflow and lossy cast, and runs the tests on that.

## Benchmark

`bench/all.sh` runs PostgreSQL 18.7, [pgrust](https://github.com/malisper/pgrust) 0.4-beta and this in the same container image with the same client, one after the other. `results/` has each measurement. pgrattle is compiled with a [profile](dev/profile) of which code runs often, made without the benchmark's queries, and that alone gives about 13% on small transactions. The other two are the builds that their projects publish.

| | PostgreSQL 18.7 | pgrust 0.4 | pgrattle |
|---|---|---|---|
| Read one row, 1 client | 21,096/s | 29,053/s | 39,489/s |
| Read one row, 8 clients | 69,712/s | 90,925/s | 109,653/s |
| Bank transfer, 1 client | 2,968/s | 3,231/s | 5,352/s |
| Bank transfer, 8 clients | 9,976/s | 10,791/s | 15,787/s |
| Bank transfer on disk, 1 client | 101/s | 86/s | 169/s |
| Bank transfer on disk, 8 clients | 313/s | 312/s | 947/s |
| Load 2 million rows | 2.18 s | 1.92 s | 1.72 s |
| Count 2 million rows | 189.1 ms | 18.1 ms | 1.7 ms |
| Filter and sum | 77.3 ms | 24.6 ms | 9.3 ms |
| Group into 20 | 143.4 ms | 21.9 ms | 12.0 ms |
| Group into 100,000 | 843.8 ms | 46.1 ms | 27.8 ms |
| Join and group | 193.7 ms | 23.0 ms | 12.5 ms |
| Sort, keep top 10 | 140.4 ms | 25.0 ms | 8.4 ms |
| Search in text | 160.6 ms | 153.8 ms | 9.0 ms |
| Index range, 50,000 rows | 14.8 ms | 4.6 ms | 2.2 ms |

Medians on a 4-core i5-6500T with 15 GB, with the data in memory unless it says disk. Results on the disk vary: pgrattle's slowest run with one client gave 160/s and PostgreSQL's fastest 150/s, while its median is 101/s. PostgreSQL counts and makes 100,000 groups at one of two speeds, and which one it is seems to be chance. This time it was the slower one in all five rounds. With 0.10.3 two of five had the faster one, which takes 62 and 460 ms. PostgreSQL and pgrust use their default of two parallel workers for each query, pgrattle all four cores. Both other servers have 2 GB of `shared_buffers`.

What to keep in mind: we chose the benchmark, and tuned pgrattle for it but not the others. "Search in text" flatters it: `pgbench` fills that column with blanks only, which pgrattle doesn't store, so there is hardly any text to read. Two searches in other texts, in `bench/wide.sh`, take about a fifth of PostgreSQL's time. It does less than PostgreSQL, which helps it. pgrust has columnar tables, which are made for such queries and which we didn't measure. It is one machine, with few cores.

## What is where

| | |
|---|---|
| `src/` | The server, in Rattle. GitHub doesn't know the language, so its language bar leaves these files out. `catalog/` has PostgreSQL's system catalogs as data, and `ext/` the extensions. |
| `tests/` | The tests, and what PostgreSQL 18.7 gives for them |
| `bench/`, `results/` | The benchmark, and all that we measured |
| `dev/` | Downloads, builds, and tools that make some of the files in `src/catalog` and `tests/`. `rustcheck.sh` checks the source with rustc through `shim.rs`, only because its messages are quick. No Rust is in the server. |

## Licence

The [PostgreSQL License](LICENSE). [NOTICE](NOTICE) has the licences of what comes from PostgreSQL, Snowball, Unicode and Rattle.
