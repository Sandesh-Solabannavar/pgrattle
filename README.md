# pgrattle

Research experiment. Not a product, and not a complete port of PostgreSQL.

> [!WARNING]
> pgrattle is not security audited, and no person has reviewed its code or its cryptography. Do not use it in production, for data that you can't lose, or on a network that you don't trust.

A server that speaks PostgreSQL 18's protocol and SQL, written in native [Rattle](https://github.com/anthropics/rattle), Anthropic's language: 187,994 lines in 194 `.rt` files. `psql`, `pg_dump`, `pgbench`, Django, SQLAlchemy, asyncpg, Sequelize, Knex and TypeORM work with it. 28 applications installed themselves on it and answered, such as Nextcloud, Odoo, Keycloak and Metabase.

What to know first:

- Claude, an AI model, wrote it in ten days, from 24 December 2026 to 2 January 2027. No person has reviewed the code.
- It isn't a complete port. 96.1% of the statements in PostgreSQL's own regression tests give the expected output. [What it lacks](#what-it-lacks) has the rest.
- Nothing is proved, though Rattle is made for proofs. It is built with `--unproved`.
- Its files are its own: PostgreSQL can't read them, nor the other way round. Use `pg_dump` to move data.
- It isn't a project of PostgreSQL's, Anthropic's or pgrust's, and none of them endorse it.

## What we claim, and how to check it

| Claim | Check it with | What we got |
|---|---|---|
| The published binary is this source | `dev/build.sh` | the same file, bit for bit: [pgrattle.sha256](results/pgrattle.sha256) |
| 96.1% of PostgreSQL 18.7's regression tests | `tests/regress.sh run/pgrattle` | 54,063 of 56,273 statements, but only 107 of 235 tests as a whole: [each test](results/regress.txt) |
| 95.3% of its tests for the extensions below | `tests/contrib.sh run/pgrattle` | 8,129 of 8,526 statements, 101 of 151 tests as a whole: [each test](results/contrib.txt) |
| 90.3% of its tests of sessions that work at the same time | `tests/isolation.sh run/pgrattle` | 1,528 of 1,692 orders of steps, 105 of 130 tests as a whole: [each test](results/isolation.txt) |
| Many of its tests in Perl of its programs, standbys, subscriptions and logins | `tests/programs.sh run/pgrattle` | 20,221 of the 20,317 checks that ran, 148 of 212 files as a whole: [each file](results/programs.txt). Four fifths of the checks are `pg_dump`'s. Files that need PostgreSQL's own file formats or modules in C can't pass. |
| Commits survive `kill -9`, sessions are isolated, and more | `tests/run.sh run/pgrattle` | [all 32 suites pass](results/suites.txt) |
| `pg_dump` and `pg_restore` move a database | `tests/dumps.sh run/pgrattle` | [What PostgreSQL's regression tests leave behind, 1,529 tables, views and more, is restored without an error](results/dumps.txt), and dumping the copy gives the same file |
| Extensions that others wrote in SQL and PL/pgSQL work | `tests/extras.sh run/pgrattle` | [All 65 files of pg_partman's own tests print the same as with PostgreSQL, all 37 of pgTAP's and 7 of pgmq's 8](results/extras.txt) |
| Usual clients work | `tests/clients.sh run/pgrattle` | [the same steps work as with PostgreSQL](results/clients.txt) |
| Drivers' and frameworks' own tests run nearly as with PostgreSQL | `tests/drivers.sh run/pgrattle` | [35 of them ran about 222,000 tests. 3,051 fail with PostgreSQL too in this setup, and 18 fail only with pgrattle](results/drivers.txt). |
| So do whole applications | `tests/apps.sh run/pgrattle` | [all 28 install themselves and answer](results/apps.txt). We tested little beyond that. |
| Faster than PostgreSQL 18.7 and pgrust 0.4 on one benchmark | `bench/all.sh run/pgrattle` | [the table below](#benchmark) |
| But not on everything | `bench/wide.sh run/pgrattle` | [5 of 180 statements are slower than on PostgreSQL, by up to 1.2 times](results/wide.txt) |
| Faster on queries like TPC-H's | `bench/wide.sh run/pgrattle tpch.sql` | [none of 22 queries like TPC-H's is slower than on PostgreSQL](results/tpch.txt). They run on data of our own, so these are no TPC-H results. |
| Works with 100 million rows and 4 GB of memory | `bench/scale.sh run/pgrattle` | [All sums agree, also after a crash. It loads them in 82 s and PostgreSQL in 366 s, and takes 7.4 GB on disk and not 15.6](results/scale.txt). `VACUUM ANALYZE` takes 3 times as long as with PostgreSQL, a normal stop and start 8 s and not 6, and reading single rows with 8 clients gave 4,431/s and not 6,040. All this was run once, and the disk makes such numbers vary: PostgreSQL's stop and start took 1 s the time before, and [four more runs of those reads](results/scale-again.txt) with 0.15.0 gave 4,232 to 5,680/s. |
| Finds the nearest vectors about as well as pgvector | `bench/vectors.sh run/pgrattle` | [Indexes of 100,000 vectors are made in less than 3 seconds, with pgvector in 19 to 92. For about the same share of right answers, some searches are faster than pgvector's and others take up to 2.5 times as long](results/vectors.txt). |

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
| Indexes | B-tree, unique, partial, on expressions, inverted (GIN) for arrays, `jsonb`, text search and trigrams, the nearest vectors |
| Transactions | read committed, repeatable read, serializable as PostgreSQL does it, savepoints, row locks, PostgreSQL's eight table locks, deadlock detection, advisory locks, two-phase commit |
| Storage | write-ahead log with group commit, checkpoints in the background, tables larger than memory, automatic vacuum, large objects |
| Planning | joins in the order that costs least by the statistics of `ANALYZE`, which also runs by itself; simple SQL functions become part of the statement |
| Logical replication | in both directions between pgrattle and PostgreSQL 18: `CREATE PUBLICATION` with row filters and column lists, `CREATE SUBSCRIPTION`, two-phase commits, long transactions sent before they end and applied in parallel, slots, also on standbys and kept over a failover, `pgoutput` and `test_decoding` |
| Standby servers | hot standbys that answer queries, also of other standbys, `pg_promote()`, synchronous commits, `recovery_min_apply_delay`, `pg_createsubscriber` |
| Backups | PostgreSQL's own `pg_basebackup`, also compressed, with the server writing the files, or with only what changed since an earlier one, `pg_combinebackup`, `pg_receivewal`, `pg_backup_start()`, archiving of the log, recovery to a time, a name, a transaction or a place in the log |
| Data elsewhere | `postgres_fdw`, `file_fdw` and `dblink`, also with partitions that are on another server |
| Databases | several in one server, each with its own catalog and its own order of texts |
| Languages | collations by Unicode's rules with ICU's options, also nondeterministic ones, and clients in any of PostgreSQL's encodings but `MULE_INTERNAL` |
| Settings | `postgresql.conf`, `ALTER SYSTEM`, `pg_reload_conf()`, `-c name=value`, a log in PostgreSQL's formats |
| Access | Unix sockets, roles, privileges down to columns, `pg_hba.conf` and `pg_ident.conf`, SCRAM passwords, `peer`, `ident`, LDAP, RADIUS and Kerberos (GSSAPI, also to encrypt), password files, TLS 1.2 and 1.3 with client certificates and revocation lists |
| Catalogs | `pg_catalog` and `information_schema`, so that `\d` and database tools work |
| Extensions | `amcheck`, `autoinc`, `bloom`, `btree_gin`, `btree_gist`, `citext`, `cube`, `dblink`, `dict_int`, `dict_xsyn`, `earthdistance`, `file_fdw`, `fuzzystrmatch`, `hstore`, `insert_username`, `intagg`, `intarray`, `isn`, `lo`, `ltree`, `moddatetime`, `pg_buffercache`, `pg_freespacemap`, `pg_prewarm`, `pg_stat_statements`, `pg_trgm`, `pg_visibility`, `pgcrypto`, `pgrowlocks`, `pgstattuple`, `postgres_fdw`, `refint`, `seg`, `sslinfo`, `tablefunc`, `tcn`, `tsm_system_rows`, `tsm_system_time`, `unaccent`, `uuid-ossp`, `vector` (pgvector 1.0.0), `xml2`, most of each. Others that are only SQL and PL/pgSQL, such as pg_partman, pgTAP and pgmq, install from their files. Also the modules `auto_explain`, `auth_delay` and `passwordcheck` |

## Running it

- **A new data folder** is made by the first start, or by `pgrattle init` with the options of PostgreSQL's `initdb`, for another locale, superuser or password.
- **Control:** `run/pgrattle -D data stop`, `reload`, `promote` and `status` do what `pg_ctl` does. PostgreSQL's `pg_ctl` works too if you tell it which program to use: `pg_ctl -p run/pgrattle -D data start`. The signals mean the same as with PostgreSQL. So `SIGTERM` waits until all clients have left, which can take forever. Have a supervisor or container send `SIGINT` instead, as with `KillSignal=SIGINT` or `docker run --stop-signal SIGINT`. `run/pgrattle --single -D data postgres` takes statements from the terminal, without a network. A data folder that all users can read, or the group can write to, is refused, as with PostgreSQL: `chmod 700` it.
- **Restarts:** a bug that Rattle would otherwise make undefined behaviour stops the whole server, and nothing starts it again by itself. Use a supervisor, such as systemd with `Restart=on-abnormal`. Commits are kept.
- **Access:** the first start writes `pg_hba.conf`, which trusts everyone on the same machine. Change that and give `postgres` a password before listening anywhere else.
- **Settings:** `postgresql.conf` in the data folder is read at the start and by `select pg_reload_conf()`. Most settings about workers, costs, the background writer and `VACUUM`'s pace are accepted without effect. `work_mem` counts if you set it. Otherwise each sort or hash table takes up to a sixteenth of `shared_buffers`. `enable_nestloop`, `enable_partition_pruning`, `max_parallel_workers_per_gather` and a few more like them count. `-m` limits the memory for tables.
- **Extensions from files:** put the `.control` and `.sql` files into the folder `extension` within the data folder, where PostgreSQL has them (`/usr/share/postgresql/18/extension`), or where `extension_control_path` says. Then `CREATE EXTENSION` and `ALTER EXTENSION … UPDATE` run their scripts as PostgreSQL does. What they have in C can't be loaded.
- **Logical replication:** start the publisher with `-c wal_level=logical`, and then use `CREATE PUBLICATION` and `CREATE SUBSCRIPTION` as in PostgreSQL.
- **Standby:** `pg_basebackup -h … -D copy -R` makes one of a running pgrattle, with a password in the connection string if it needs one. Start it with `run/pgrattle -D copy`. Both have to be the same version of pgrattle, as the log is our own. When a standby was promoted, `run/pgrattle -D data rewind --source-server='host=…' -R` makes the old primary its standby, as `pg_rewind` does. That needs no other copy, but only works if the old primary made no checkpoint after the two parted, so don't start or stop it normally before.
- **Backups:** `pg_basebackup` alone is enough for one. With `summarize_wal = on`, `--incremental` leaves out what an earlier one has, and `pg_combinebackup` makes a whole one of them. Of the file with all tables it takes the blocks of 8 KB that were written since, and of tablespaces their files whole. To recover to a point after it, set `archive_mode = on` and `archive_command = 'cp %p /archive/%f'` before, and then `restore_command` and an empty `recovery.signal`, as with PostgreSQL. Rattle's library can't start programs, so only the commands of PostgreSQL's manual work, which use `cp`, `test` and `pg_archivecleanup`. Others are refused.
- **TLS:** put `server.crt` and `server.key` in the data folder. `select pg_reload_conf()` reads new ones.
- **The cryptography is our own, and nobody has reviewed it.** There is no guarantee against timing attacks. We also found and fixed several ways around privileges while making this, so expect more. Put a proven TLS proxy or VPN in front of it on any network that you don't trust.

## What it lacks

- **Features:** `pg_upgrade`, parallel plans as PostgreSQL shows them, PL/Python and others, and extensions written in C, such as PostGIS. Those listed above by name are written anew in Rattle.
- **Languages:** a new server's own databases sort texts by bytes. `CREATE DATABASE … TEMPLATE template0 LOCALE_PROVIDER libc LOCALE 'en_US.UTF-8'`, or an ICU locale, gives one with another order. The orders come from Unicode's CLDR 46. For `en_US.UTF-8`, random texts of letters, digits and common signs sorted as with glibc 2.41, but currency signs next to other signs may not. `lc_time`, `lc_monetary` and `lc_numeric` take the locales that the operating system has, for names of months and days in `to_char` and `to_date`, for numbers and for money. Messages are always in English.
- **Encodings:** `CREATE DATABASE … ENCODING 'LATIN1' TEMPLATE template0 LOCALE 'C'` and `pgrattle init -E` take all of PostgreSQL's encodings for servers but `MULE_INTERNAL`. Within, all text is kept as UTF-8, so the collation `C` sorts by the characters' numbers, which differs from PostgreSQL in encodings with another order, such as `KOI8R`.
- **Disk space** of dropped tables goes to other tables at once, but back to the system only over the next checkpoints, at most 512 MB or a sixteenth of the file with each. All tables are in one file, and those of each tablespace in one more.
- **Tools that read PostgreSQL's own files** can't be used: `pg_waldump`, `pg_walsummary`, `pg_rewind` and `pg_checksums`. `pg_controldata` works, and `pg_verifybackup` for a plain backup needs `-n`.
- **Never tried on more than one machine or with more than about 15 GB.** `bench/scale.sh` has 100 million rows. `tests/large.sh` has a server with 25 million rows, a standby, a subscriber and incremental backups. Foreign tables were tested only with small ones. The suite `network` puts a program between the servers that delays, cuts and silences their connections. We never tried a real network.
- **`postgres_fdw`** has the other server do whole joins, groups, sorts, limits and changes if all of their tables are there. For a partitioned table each partition is asked by itself, and where a change can't be sent as a whole, each row takes two questions.
- **Tablespaces:** a table or index that is moved to another one gets there with the next checkpoint. There can be 63.
- **Read committed:** when a row that `SELECT … FOR UPDATE` wants has changed meanwhile, that row alone is looked at again, as in PostgreSQL. But if it comes out of a subquery or a foreign table, the whole statement runs again.
- **Cursors and PL/pgSQL loops** call volatile functions in the output of their query when a row is asked for, as PostgreSQL does. Those in `WHERE`, below `UNION ALL`, groups or sorts, or with `FOR UPDATE` run when the cursor is opened, and going back doesn't call any again.
- **Rules** with several actions: a subquery in one of these may see what that action has changed so far.
- **Accepted but without effect:** most storage parameters, levels of compression.
- **Indexes:** GiST, SP-GiST, BRIN and hash indexes are accepted. All but btrees and hash indexes are kept as btrees of plain keys. They serve points, boxes, polygons, circles, ranges, networks, `cube`, `seg`, `tsvector`, trigrams, `hstore`, `ltree`, `intarray` and the nearest points, shapes or cubes (`ORDER BY p <-> point`), and exclusion constraints. Those on ranges over text with another collation than `C` read the whole table.
- **Vectors:** the types, functions, operators and distances are pgvector's, but the indexes aren't. Both `hnsw` and `ivfflat` make groups of near vectors with one bit for each dimension, and then look at the rows themselves. So `m` and `ef_construction` change nothing, `ivfflat.probes` finds a little less than with pgvector, and a `LIMIT` is always filled, as with pgvector's iterative scans. We tried up to 100,000 vectors.
- **Memory:** sorts, joins, grouping, window functions, results of `WITH` and `DISTINCT` in aggregates spill to disk. Not so `array_agg` and the like, the rows that a recursive `UNION` compares and 16 bytes for each row of a window's partition. Lists of where the pages of each table are take about 24 bytes for each page of 8 KB. They are on disk, and at most 64 MB of them, or a sixteenth of `shared_buffers`, stay in memory besides what is in use. When almost no memory is left, the statement that takes the most of it ends with `out of memory`, and the others go on. An array takes about 32 bytes for each item, several times what PostgreSQL needs. With `shared_buffers = 128MB`, the servers of `tests/large.sh` took up to 1.3 GB.
- **Own types** need input and output functions of a built-in type, since C can't be loaded. Index methods that users make are only remembered.
- **Own orders:** `ORDER BY`, `DISTINCT`, `GROUP BY` and window functions sort by a user's operator class for btrees, also one written in SQL or PL/pgSQL. Unique indexes and partition keys that would need one are refused, and so are arrays and rows with such values and aggregates over `DISTINCT` ones, but for `count`. An index of that kind doesn't make sorting faster. Before 0.13.0 the type's own order was used without a word.
- **XML:** the default attributes of a document's own DTD aren't filled in.
- **Wrong in 0.14.0:** a cursor, or a PL/pgSQL `FOR` loop over a query, that joins two tables and is ordered by an indexed column **could give no rows at all, without an error**, if the other table doesn't fit in a sixteenth of `shared_buffers`, which is 8 MB by default. So look again at what such loops did. The versions before it, at least from 0.8 on, had this only with `enable_sort = off`. It is fixed since 0.15.0.
- **Upgrades:** 0.16.0 can read the data folders of 0.6 to 0.15.0, which can't read them afterwards. If the folder is of a version before 0.13.0, the first start makes indexes on arrays anew: **versions before 0.13.0 took arrays with the same items for equal whatever their shape**, such as `{1,2}` and `{{1},{2}}`, also in unique indexes, `DISTINCT` and `GROUP BY`. From older ones, move the data with `pg_dump`. **Every version before 0.10.4 could lose rows of a table that is written anew while a checkpoint runs**, as by `ALTER TABLE … ADD COLUMN` or `VACUUM FULL`, if the server crashed soon after, and in copies that `pg_basebackup` began meanwhile. Nothing tells you of it, so compare such tables with a backup. **Standbys and copies restored to a point in time by a version before 0.10.4 can have rows that were deleted, or updated rows twice.** So make standbys anew. **Dumps that an older version made while `VACUUM FULL` or `CLUSTER` ran can lack that table's rows**, and tables that a subscription copied while others wrote can lack changes. **Every version before 0.10.3 could write over pages of other tables once a table had rows that take more than 1 MB on disk.** So make a dump while the old server still runs, and a copy of its folder. The first start of 0.10.3 or later with such a folder checks every page. It builds damaged indexes again. If pages of tables are damaged, it doesn't start, changes nothing and names them. With `-c zero_damaged_pages=on` it gives up the rows on those pages and keeps all others. Did an older one have columns that are arrays of an enum, a domain or another type of your own? Then it has forgotten their types if it was restarted. The log names these columns at the start, and `ALTER TABLE … ALTER COLUMN … TYPE` gives each its type back. Do this before anything reads them. A wrong type stops the server when the column is read. Views with `JSON_ARRAY(SELECT …)` that a version before 0.10.4 made have lost their query: make them again.
- **Logins:** no PAM, BSD, SSPI or OAuth. LDAP takes no servers from DNS. Kerberos takes only AES keys, no SPNEGO, and as a client only tickets that were handed on or are in a file. `peer` knows only the users in `/etc/passwd`.
- **`EXPLAIN`** has PostgreSQL's form and estimates rows like it, but its costs are rough.
- **Slower than PostgreSQL**, by up to 1.2 times: inserts into a table with triggers, and some small PL/pgSQL functions that are called for each row or that loop a lot. By 2 to 3 times: a join of whole tables in the order of its key, if two indexes alone have all its columns.
- **With thousands of partitions,** dropping them takes 1 to 2 seconds for each 2,000. Counting all of `pg_class`, `pg_attribute` or `pg_stats` right after such changes is slower than with PostgreSQL. Reading or changing a row by its key isn't.
- **Several times slower than PostgreSQL** can be queries with a `LIMIT` that find far more or fewer rows than the statistics let one expect, such as by a property of a `jsonb` value.

**Nothing is proved.** Native Rattle checks no index or overflow at run time and expects proofs instead. Here `src/safe.rt` checks each index at run time. `dev/checked.sh` builds a version that reports each overflow and lossy cast, and runs the tests on that.

## Benchmark

`bench/all.sh` runs PostgreSQL 18.7, [pgrust](https://github.com/malisper/pgrust) 0.4-beta and this in the same container image with the same client, one after the other. `results/` has each measurement. pgrattle is compiled with a [profile](dev/profile) of which code runs often, made without the benchmark's queries, and that alone gives about 13% on small transactions. The other two are the builds that their projects publish.

| | PostgreSQL 18.7 | pgrust 0.4 | pgrattle |
|---|---|---|---|
| Read one row, 1 client | 21,643/s | 29,528/s | 40,200/s |
| Read one row, 8 clients | 68,658/s | 86,886/s | 115,139/s |
| Bank transfer, 1 client | 3,016/s | 3,262/s | 5,542/s |
| Bank transfer, 8 clients | 10,164/s | 11,166/s | 16,106/s |
| Bank transfer on disk, 1 client | 114/s | 113/s | 172/s |
| Bank transfer on disk, 8 clients | 307/s | 312/s | 940/s |
| Load 2 million rows | 2.15 s | 1.92 s | 1.67 s |
| Count 2 million rows | 186.9 ms | 18.1 ms | 3.1 ms |
| Filter and sum | 77.4 ms | 24.7 ms | 9.6 ms |
| Group into 20 | 142.2 ms | 21.8 ms | 11.4 ms |
| Group into 100,000 | 811.3 ms | 45.1 ms | 27.1 ms |
| Join and group | 191.7 ms | 22.9 ms | 12.8 ms |
| Sort, keep top 10 | 139.1 ms | 24.9 ms | 8.9 ms |
| Search in text | 159.8 ms | 152.6 ms | 8.9 ms |
| Index range, 50,000 rows | 14.4 ms | 5.9 ms | 2.3 ms |

Medians on a 4-core i5-6500T with 15 GB, with the data in memory unless it says disk. Results on the disk vary: with one client PostgreSQL's runs gave 97 to 147/s and pgrattle's 170 to 174/s. PostgreSQL counts and makes 100,000 groups at one of two speeds, and which one it is seems to be chance. Most runs had the slower one. The faster one took 62 and 474 ms. PostgreSQL and pgrust use their default of two parallel workers for each query, pgrattle all four cores. All have 2 GB of `shared_buffers`.

What to keep in mind: we chose the benchmark, and tuned pgrattle for it but not the others. "Search in text" flatters it: `pgbench` fills that column with blanks only, which pgrattle doesn't store, so there is hardly any text to read. Counting reads only pages where something changed, as the server remembers how many rows each other page has. Two searches in other texts, in `bench/wide.sh`, take about a fifth of PostgreSQL's time. It does less than PostgreSQL, which helps it. pgrust has columnar tables, which are made for such queries and which we didn't measure. It is one machine, with few cores.

## What is where

| | |
|---|---|
| `src/` | The server, in Rattle. GitHub doesn't know the language, so its language bar leaves these files out. `catalog/` has PostgreSQL's system catalogs as data, and `ext/` the extensions. |
| `tests/` | The tests, and what PostgreSQL 18.7 gives for them |
| `bench/`, `results/` | The benchmark, and all that we measured |
| `dev/` | Downloads, builds, and tools that make some of the files in `src/catalog` and `tests/`. `rustcheck.sh` checks the source with rustc through `shim.rs`, only because its messages are quick. No Rust is in the server. |

## Licence

The [PostgreSQL License](LICENSE). [NOTICE](NOTICE) has the licences of what comes from PostgreSQL, Snowball, Unicode and Rattle.
