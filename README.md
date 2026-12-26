# pgrattle

Research experiment. Not a product, and not a complete port of PostgreSQL.

> [!WARNING]
> pgrattle is not security audited, and no person has reviewed its code or its cryptography. Do not use it in production, for data that you can't lose, or on a network that you don't trust.

A server that speaks PostgreSQL 18's protocol and SQL, written in native [Rattle](https://github.com/anthropics/rattle), Anthropic's language: 139,530 lines in 149 `.rt` files. `psql`, `pg_dump`, `pgbench`, Django, SQLAlchemy, asyncpg, Sequelize, Knex and TypeORM work with it.

What to know first:

- Claude, an AI model, wrote it in three days, from 24 to 26 December 2026. No person has reviewed the code.
- It isn't a complete port. 94.6% of the statements in PostgreSQL's own regression tests give the expected output. [What it lacks](#what-it-lacks) has the rest.
- Nothing is proved, though Rattle is made for proofs. It is built with `--unproved`.
- Its files are its own: PostgreSQL can't read them, nor the other way round. Use `pg_dump` to move data.
- It isn't a project of PostgreSQL's, Anthropic's or pgrust's, and none of them endorse it.

## What we claim, and how to check it

| Claim | Check it with | What we got |
|---|---|---|
| The published binary is this source | `dev/build.sh` | the same file, bit for bit: [pgrattle.sha256](results/pgrattle.sha256) |
| 94.6% of PostgreSQL 18.6's regression tests | `tests/regress.sh run/pgrattle` | 50,999 of 53,936 statements, but only 77 of 231 tests as a whole: [each test](results/regress.txt) |
| 92.2% of its tests for the extensions below | `tests/contrib.sh run/pgrattle` | 7,604 of 8,246 statements, 85 of 149 tests as a whole: [each test](results/contrib.txt) |
| 83.9% of its tests of sessions that work at the same time | `tests/isolation.sh run/pgrattle` | 1,382 of 1,648 orders of steps, 87 of 122 tests as a whole: [each test](results/isolation.txt) |
| Commits survive `kill -9`, sessions are isolated, and more | `tests/run.sh run/pgrattle` | [all 21 suites pass](results/suites.txt) |
| Usual clients work | `tests/clients.sh run/pgrattle` | [the same steps work as with PostgreSQL](results/clients.txt) |
| Faster than PostgreSQL 18.7 and pgrust 0.4 on one benchmark | `bench/all.sh run/pgrattle` | [the table below](#benchmark) |
| But not on everything | `bench/wide.sh run/pgrattle` | [15 of 163 statements are slower than on PostgreSQL, by up to 2.3 times](results/wide.txt) |
| Nor on all joins | `bench/wide.sh run/pgrattle tpch.sql` | [2 of 22 queries like TPC-H's are slower, by up to 2.0 times](results/tpch.txt). They run on data of our own, so these are no TPC-H results. |

[VERIFY.md](VERIFY.md) goes through it step by step, and says what each check doesn't show. [GitHub's machines](../../actions/workflows/verify.yml) also run all but the benchmarks for each pull request, which has to pass.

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
| Logical replication | in both directions between pgrattle and PostgreSQL 18: `CREATE PUBLICATION` with row filters and column lists, `CREATE SUBSCRIPTION`, slots, `pgoutput` and `test_decoding` |
| Standby servers | hot standbys that answer queries, also of other standbys, `pg_promote()`, synchronous commits |
| Backups | PostgreSQL's own `pg_basebackup` and `pg_receivewal`, archiving of the log, recovery to a time, a name, a transaction or a place in the log |
| Data elsewhere | `postgres_fdw`, `file_fdw` and `dblink`, also with partitions that are on another server |
| Databases | several in one server, each with its own catalog and its own order of texts |
| Languages | collations by Unicode's rules with ICU's options, also nondeterministic ones, and clients in any of PostgreSQL's encodings but `MULE_INTERNAL` |
| Settings | `postgresql.conf`, `ALTER SYSTEM`, `pg_reload_conf()`, `-c name=value` |
| Access | Unix sockets, roles, privileges down to columns, `pg_hba.conf` and `pg_ident.conf`, SCRAM passwords, TLS 1.3 with client certificates and revocation lists |
| Catalogs | `pg_catalog` and `information_schema`, so that `\d` and database tools work |
| Extensions | `amcheck`, `autoinc`, `bloom`, `btree_gin`, `btree_gist`, `citext`, `cube`, `dblink`, `dict_int`, `dict_xsyn`, `earthdistance`, `file_fdw`, `fuzzystrmatch`, `hstore`, `insert_username`, `intagg`, `intarray`, `isn`, `lo`, `ltree`, `moddatetime`, `pg_buffercache`, `pg_freespacemap`, `pg_prewarm`, `pg_stat_statements`, `pg_trgm`, `pg_visibility`, `pgcrypto`, `pgrowlocks`, `pgstattuple`, `postgres_fdw`, `refint`, `seg`, `sslinfo`, `tablefunc`, `tcn`, `tsm_system_rows`, `tsm_system_time`, `unaccent`, `uuid-ossp`, `xml2`, most of each. Also the modules `auto_explain`, `auth_delay` and `passwordcheck` |

## Running it

- **Restarts:** a bug that Rattle would otherwise make undefined behaviour stops the whole server, and nothing starts it again by itself. Use a supervisor, such as systemd with `Restart=on-abnormal`. Commits are kept.
- **Access:** the first start writes `pg_hba.conf`, which trusts everyone on the same machine. Change that and give `postgres` a password before listening anywhere else.
- **Settings:** `postgresql.conf` in the data folder is read at the start and by `select pg_reload_conf()`. Most settings about memory, workers and costs are accepted without effect. `-m` limits the memory for tables.
- **Logical replication:** start the publisher with `-c wal_level=logical`, and then use `CREATE PUBLICATION` and `CREATE SUBSCRIPTION` as in PostgreSQL.
- **Standby:** `pg_basebackup -h … -D copy -R` makes one of a running pgrattle, with a password in the connection string if it needs one. Start it with `run/pgrattle -D copy`. Both have to be the same version of pgrattle, as the log is our own.
- **Backups:** `pg_basebackup` alone is enough for one. To recover to a point after it, set `archive_mode = on` and `archive_command = 'cp %p /archive/%f'` before, and then `restore_command` and an empty `recovery.signal`, as with PostgreSQL. Rattle's library can't start programs, so only the commands of PostgreSQL's manual work, which use `cp`, `test` and `pg_archivecleanup`. Others are refused.
- **TLS:** put `server.crt` and `server.key` in the data folder. `select pg_reload_conf()` reads new ones.
- **The cryptography is our own, and nobody has reviewed it.** There is no guarantee against timing attacks. We also found and fixed several ways around privileges while making this, so expect more. Put a proven TLS proxy or VPN in front of it on any network that you don't trust.

## What it lacks

- **Features:** incremental backups, `pg_rewind`, `pg_backup_start()`, parallel plans as PostgreSQL shows them, PL/Python and others, extensions written in C, and so `pgvector` and PostGIS.
- **Languages:** a new server's own databases sort texts by bytes. `CREATE DATABASE … TEMPLATE template0 LOCALE_PROVIDER libc LOCALE 'en_US.UTF-8'`, or an ICU locale, gives one with another order. The orders come from Unicode's CLDR 46. For `en_US.UTF-8`, random texts of letters, digits and common signs sorted as with glibc 2.41, but currency signs next to other signs may not. Range types compare texts by bytes. Databases are always in UTF-8.
- **Logical replication** has no two-phase or streamed transactions, keeps each transaction in memory until its commit, and can't start from a standby.
- **Replication of all kinds, backups and foreign tables** were tested only with small tables on one machine, never over a slow or broken network.
- **`postgres_fdw`** sends conditions to the other server, but joins, groups, sorts and limits are done here. Each row that is changed takes two questions.
- **Definitions only:** tablespaces keep nothing apart.
- **Read committed:** when a row that `SELECT … FOR UPDATE` wants has changed meanwhile, the whole statement runs again on what is there now. PostgreSQL looks again at that row only, so it may show older rows of the other tables.
- **Rules** with several actions: a subquery in one of these may see what that action has changed so far.
- **Accepted but without effect:** compression, most storage parameters, `UNLOGGED`. Virtual generated columns are stored.
- **Indexes:** GiST, SP-GiST, BRIN and hash indexes are accepted. Conditions that only GiST or SP-GiST can answer read the whole table.
- **Memory:** sorts, joins and grouping spill to disk. Not so a window function's partition, results of `WITH`, `array_agg` and the like, and about 280 bytes for each 8 KB page.
- **Checkpoints** write each changed table's file as a whole.
- **Own types** need input and output functions of a built-in type, since C can't be loaded. Index methods that users make are only remembered.
- **XML:** the default attributes of a document's own DTD aren't filled in.
- **Upgrades:** 0.6 can read the data folder of 0.5, which can't read it afterwards. B-tree indexes on `jsonb` columns then need a `REINDEX`. From older ones, move the data with `pg_dump`.
- **100 prepared transactions** at most. No `peer`, `ident`, LDAP or other outside ways to log in.
- **`EXPLAIN`** has PostgreSQL's form and estimates rows like it, but its costs are rough.
- **Slower than PostgreSQL**, by up to 2.3 times: some `IN (SELECT …)`, `INTERSECT`, counts of a short index range, `jsonb_to_record`, sorts of whole tables, and large `UPDATE`s and `DELETE`s.

**Nothing is proved.** Native Rattle checks no index or overflow at run time and expects proofs instead. Here `src/safe.rt` checks each index at run time. `dev/checked.sh` builds a version that reports each overflow and lossy cast, and runs the tests on that.

## Benchmark

`bench/all.sh` runs PostgreSQL 18.7, [pgrust](https://github.com/malisper/pgrust) 0.4-beta and this in the same container image with the same client, one after the other. `results/` has each measurement.

| | PostgreSQL 18.7 | pgrust 0.4 | pgrattle |
|---|---|---|---|
| Read one row, 1 client | 22,095/s | 29,324/s | 40,491/s |
| Read one row, 8 clients | 69,477/s | 87,894/s | 115,573/s |
| Bank transfer, 1 client | 3,028/s | 3,297/s | 5,577/s |
| Bank transfer, 8 clients | 10,245/s | 11,251/s | 16,098/s |
| Bank transfer on disk, 1 client | 130/s | 126/s | 177/s |
| Bank transfer on disk, 8 clients | 315/s | 312/s | 548/s |
| Load 2 million rows | 2.15 s | 1.87 s | 1.67 s |
| Count 2 million rows | 61.6 ms | 18.0 ms | 1.6 ms |
| Filter and sum | 76.9 ms | 24.4 ms | 9.1 ms |
| Group into 20 | 142.6 ms | 21.7 ms | 11.2 ms |
| Group into 100,000 | 476.9 ms | 44.9 ms | 26.2 ms |
| Join and group | 192.1 ms | 22.8 ms | 12.4 ms |
| Sort, keep top 10 | 138.9 ms | 24.8 ms | 8.2 ms |
| Search in text | 159.1 ms | 152.2 ms | 7.8 ms |
| Index range, 50,000 rows | 14.7 ms | 6.0 ms | 2.1 ms |

Medians on a 4-core i5-6500T with 15 GB, with the data in memory unless it says disk. Results on the disk vary: pgrattle's slowest run with one client gave 95/s and PostgreSQL's fastest 159/s. PostgreSQL and pgrust use their default of two parallel workers for each query, pgrattle all four cores. Both other servers have 2 GB of `shared_buffers`.

What to keep in mind: we chose the benchmark, and tuned pgrattle for it but not the others. It does less than PostgreSQL, which helps it. pgrust has columnar tables, which are made for such queries and which we didn't measure. It is one machine, with few cores.

## What is where

| | |
|---|---|
| `src/` | The server, in Rattle. GitHub doesn't know the language, so its language bar leaves these files out. `catalog/` has PostgreSQL's system catalogs as data, and `ext/` the extensions. |
| `tests/` | The tests, and what PostgreSQL 18.7 gives for them |
| `bench/`, `results/` | The benchmark, and all that we measured |
| `dev/` | Downloads, builds, and tools that make some of the files in `src/catalog` and `tests/`. `rustcheck.sh` checks the source with rustc through `shim.rs`, only because its messages are quick. No Rust is in the server. |

## Licence

The [PostgreSQL License](LICENSE). [NOTICE](NOTICE) has the licences of what comes from PostgreSQL, Snowball, Unicode and Rattle.
