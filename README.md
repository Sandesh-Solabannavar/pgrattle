# pgrattle

Research experiment. Not a product, and not a complete port of PostgreSQL.

> [!WARNING]
> pgrattle is not security audited, and no person has reviewed its code or its cryptography. Do not use it in production, for data that you can't lose, or on a network that you don't trust.

A server that speaks PostgreSQL 18's protocol and SQL, written in native [Rattle](https://github.com/anthropics/rattle), Anthropic's language: 115,807 lines in 114 `.rt` files. `psql`, `pg_dump`, `pgbench`, Django, SQLAlchemy, asyncpg, Sequelize, Knex and TypeORM work with it.

What to know first:

- Claude, an AI model, wrote it in three days, from 24 to 26 December 2026. No person has reviewed the code.
- It isn't a complete port. 93% of the statements in PostgreSQL's own regression tests give the expected output. [What it lacks](#what-it-lacks) has the rest.
- Nothing is proved, though Rattle is made for proofs. It is built with `--unproved`.
- Its files are its own: PostgreSQL can't read them, nor the other way round. Use `pg_dump` to move data.
- It isn't a project of PostgreSQL's, Anthropic's or pgrust's, and none of them endorse it.

## What we claim, and how to check it

| Claim | Check it with | What we got |
|---|---|---|
| The published binary is this source | `dev/build.sh` | the same file, bit for bit: [pgrattle.sha256](results/pgrattle.sha256) |
| 93.2% of PostgreSQL 18.6's regression tests | `tests/regress.sh run/pgrattle` | 50,278 of 53,936 statements, but only 67 of 231 tests as a whole: [each test](results/regress.txt) |
| 92.0% of its tests for the extensions below | `tests/contrib.sh run/pgrattle` | 2,452 of 2,666 statements, 54 of 102 tests as a whole: [each test](results/contrib.txt) |
| Commits survive `kill -9`, sessions are isolated, and more | `tests/run.sh run/pgrattle` | [all 12 suites pass](results/suites.txt) |
| Usual clients work | `tests/clients.sh run/pgrattle` | [the same steps work as with PostgreSQL](results/clients.txt) |
| Faster than PostgreSQL 18.7 and pgrust 0.4 on one benchmark | `bench/all.sh run/pgrattle` | [the table below](#benchmark) |
| But not on everything | `bench/wide.sh run/pgrattle` | [19 of 163 statements are slower than on PostgreSQL, by up to 3 times](results/wide.txt) |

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
| Transactions | read committed, repeatable read, serializable, savepoints, row locks, deadlock detection, advisory locks, two-phase commit |
| Storage | write-ahead log with group commit, checkpoints in the background, tables larger than memory, automatic vacuum, large objects |
| Databases | several in one server, each with its own catalog and its own order of texts |
| Languages | collations by Unicode's rules with ICU's options, also nondeterministic ones, and clients in any of PostgreSQL's encodings but `MULE_INTERNAL` |
| Access | roles, privileges down to columns, `pg_hba.conf`, SCRAM passwords, TLS 1.3 |
| Catalogs | `pg_catalog` and `information_schema`, so that `\d` and database tools work |
| Extensions | `autoinc`, `btree_gin`, `btree_gist`, `citext`, `fuzzystrmatch`, `hstore`, `insert_username`, `moddatetime`, `pg_trgm`, `pgcrypto`, `tablefunc`, `unaccent`, `uuid-ossp`, most of each |

## Running it

- **Restarts:** a bug that Rattle would otherwise make undefined behaviour stops the whole server, and nothing starts it again by itself. Use a supervisor, such as systemd with `Restart=on-abnormal`. Commits are kept.
- **Access:** the first start writes `pg_hba.conf`, which trusts everyone on the same machine. Change that and give `postgres` a password before listening anywhere else.
- **TLS:** put `server.crt` and `server.key` in the data folder. `select pg_reload_conf()` reads new ones.
- **The cryptography is our own, and nobody has reviewed it.** There is no guarantee against timing attacks. We also found and fixed several ways around privileges while making this, so expect more. Put a proven TLS proxy or VPN in front of it on any network that you don't trust.

## What it lacks

- **Features:** replication, backups with `pg_basebackup`, parallel plans as PostgreSQL shows them, PL/Python and others, extensions written in C, and so `pgvector`, PostGIS and `pg_stat_statements`.
- **Languages:** a new server's own databases sort texts by bytes. `CREATE DATABASE … TEMPLATE template0 LOCALE_PROVIDER libc LOCALE 'en_US.UTF-8'`, or an ICU locale, gives one with another order. The orders come from Unicode's CLDR 46. For `en_US.UTF-8`, random texts of letters, digits and common signs sorted as with glibc 2.41, but currency signs next to other signs may not. Range types compare texts by bytes. Databases are always in UTF-8.
- **Definitions only:** foreign tables and subscriptions can be made and dumped, but give no rows. Tablespaces keep nothing apart.
- **Accepted but without effect:** compression, most storage parameters, `UNLOGGED`. Virtual generated columns are stored.
- **Indexes:** GiST, SP-GiST, BRIN and hash indexes are accepted. Conditions that only GiST or SP-GiST can answer read the whole table.
- **Memory:** sorts, joins and grouping spill to disk. Not so a window function's partition, results of `WITH` and cursors, `array_agg` and the like, and about 280 bytes for each 8 KB page.
- **Checkpoints** write each changed table's file as a whole.
- **Own types** need input and output functions of a built-in type, since C can't be loaded. Own index methods can't be made.
- **XML:** the default attributes of a document's own DTD aren't filled in.
- **Upgrades:** no version can read the data folder of an older one. Move the data with `pg_dump`.
- **100 connections** at most, 100 prepared transactions, and no Unix sockets or client certificates.
- **`EXPLAIN`** has PostgreSQL's form and estimates rows like it, but its costs are rough. `ANALYZE` runs only when someone asks for it, and joins are still ordered without its statistics.
- **Slower than PostgreSQL**, by up to 3 times: `NOT EXISTS` between large tables, `percentile_cont` in groups, counts of a short index range, `INTERSECT`, `jsonb_to_record`, some `IN (SELECT …)` and `LIKE 'ab%'`, sorts of whole tables, and large `UPDATE`s and `DELETE`s.

**Nothing is proved.** Native Rattle checks no index or overflow at run time and expects proofs instead. Here `src/safe.rt` checks each index at run time. `dev/checked.sh` builds a version that reports each overflow and lossy cast, and runs the tests on that.

## Benchmark

`bench/all.sh` runs PostgreSQL 18.7, [pgrust](https://github.com/malisper/pgrust) 0.4-beta and this in the same container image with the same client, one after the other. `results/` has each measurement.

| | PostgreSQL 18.7 | pgrust 0.4 | pgrattle |
|---|---|---|---|
| Read one row, 1 client | 21,939/s | 29,198/s | 40,821/s |
| Read one row, 8 clients | 69,659/s | 87,524/s | 119,205/s |
| Bank transfer, 1 client | 3,120/s | 3,536/s | 5,697/s |
| Bank transfer, 8 clients | 10,815/s | 11,462/s | 16,943/s |
| Bank transfer on disk, 1 client | 126/s | 123/s | 171/s |
| Bank transfer on disk, 8 clients | 314/s | 316/s | 637/s |
| Load 2 million rows | 2.19 s | 1.96 s | 1.76 s |
| Count 2 million rows | 64.0 ms | 18.7 ms | 1.8 ms |
| Filter and sum | 78.9 ms | 26.8 ms | 9.4 ms |
| Group into 20 | 146.6 ms | 23.3 ms | 11.6 ms |
| Group into 100,000 | 492.1 ms | 46.5 ms | 28.9 ms |
| Join and group | 194.3 ms | 24.6 ms | 11.9 ms |
| Sort, keep top 10 | 141.2 ms | 27.0 ms | 8.9 ms |
| Search in text | 161.5 ms | 154.5 ms | 8.2 ms |
| Index range, 50,000 rows | 15.0 ms | 5.0 ms | 3.0 ms |

Medians on a 4-core i5-6500T with 15 GB, with the data in memory unless it says disk. Results on the disk vary: pgrattle's slowest run with one client gave 89/s and PostgreSQL's fastest 167/s. PostgreSQL and pgrust use their default of two parallel workers for each query, pgrattle all four cores. Both other servers have 2 GB of `shared_buffers`.

What to keep in mind: we chose the benchmark, and tuned pgrattle for it but not the others. It does less than PostgreSQL, such as no replication, which helps it. pgrust has columnar tables, which are made for such queries and which we didn't measure. It is one machine, with few cores.

## What is where

| | |
|---|---|
| `src/` | The server, in Rattle. GitHub doesn't know the language, so its language bar leaves these files out. `catalog/` has PostgreSQL's system catalogs as data, and `ext/` the extensions. |
| `tests/` | The tests, and what PostgreSQL 18.7 gives for them |
| `bench/`, `results/` | The benchmark, and all that we measured |
| `dev/` | Downloads, builds, and tools that make some of the files in `src/catalog` and `tests/`. `rustcheck.sh` checks the source with rustc through `shim.rs`, only because its messages are quick. No Rust is in the server. |

## Licence

The [PostgreSQL License](LICENSE). [NOTICE](NOTICE) has the licences of what comes from PostgreSQL, Snowball, Unicode and Rattle.
