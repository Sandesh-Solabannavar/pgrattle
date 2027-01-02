# How to check our claims

Each step stands by itself after the first. The numbers are from a 4-core i5-6500T with 15 GB, and times are from there too.

**You need** Linux on x86-64, Docker, git, python3, curl and [gh](https://cli.github.com) with a login. No server or client in this has a network. The scripts write only to `run/` here, and to containers and images of Docker's. All downloads are pinned to a hash in [dev/fetch.sh](dev/fetch.sh), and PostgreSQL's image to version 18.7. Ours was `sha256:5bf055c7e002b432aea71501b03b09c53097f68e4456a87529efb48637fae579`, which you can ask for with `PG_IMAGE=postgres@sha256:...`.

```sh
git clone https://github.com/Sandesh-Solabannavar/pgrattle && cd pgrattle
dev/fetch.sh        # Rattle, a compiler, PostgreSQL 18.7's source and pgrust, 1 minute
```

## 1. The binary is this source

```sh
dev/build.sh && sha256sum -c results/pgrattle.sha256      # 25 seconds
```

Builds are deterministic, so you get the file of our release, bit for bit. It is what our benchmark ran. You can also use the release for the other steps: unpack it and give its path instead of `run/pgrattle`.

**The compiler is the weak spot.** Anthropic publishes Rattle's source but no binary, and building it takes hours. We used [another person's build](https://github.com/psiloceyeben/rattle-compiler/actions/runs/51012593138) of commit `3237c14`, made by GitHub's machines, with the hash `f33002fb…`. We didn't check that it is that source, and a bad compiler could put anything into our binary. GitHub keeps it until 2027-03-22. To leave it out, [build your own](https://github.com/anthropics/rattle/blob/main/rattle/README.md#building-from-source) and run `COMPILER=/path/to/rattle dev/build.sh`. We haven't done that, so we can't say whether you will get the same file.

That it is Rattle and not Rust: `src/` has only `.rt` files and data, and `build.sh` is one call of Rattle's compiler. The profile that it takes from `dev/profile` only changes how fast the server is, and there `counting.patch` of Rattle and two small Rattle programs count what runs.

## 2. PostgreSQL's regression tests

```sh
tests/regress.sh run/pgrattle            # 30 seconds. Add -v to see each difference, or the names of some tests.
tests/contrib.sh run/pgrattle            # 45 seconds. For pgvector's own: dev/fetch.sh pgvector && tests/contrib.sh run/pgrattle vector
tests/isolation.sh run/pgrattle          # 4 minutes
tests/programs.sh run/pgrattle           # 5 minutes, and some for an image with Perl the first time
```

At the end: `54051 of 56273 statements (96.1%), 105 of 235 tests whole` and `8129 of 8526 statements (95.3%), 101 of 151 tests whole`. [regress.txt](results/regress.txt) and [contrib.txt](results/contrib.txt) have each test.

- **Sessions that work at the same time.** PostgreSQL has specifications that say which session does what and when, and lists all orders of those steps with what each prints. [isolation.sh](tests/isolation.sh) runs them with PostgreSQL's own program, and counts an order if all of it is the same: `1528 of 1692 orders (90.3%), 105 of 130 tests whole`. [isolation.txt](results/isolation.txt) has each test.
- **Programs, standbys and logins.** PostgreSQL has more tests in Perl, which start servers and use its programs with them. [programs.sh](tests/programs.sh) runs those for `pg_dump`, `psql`, `pg_basebackup`, `pgbench`, recovery, subscriptions, passwords, TLS, some extensions and a few more, with small scripts that call our server in the place of `initdb` and `pg_ctl`: `20221 of 20317 checks, 148 of 212 files whole`. A file that stops early leaves out the checks after that, and some need Windows or a special build of PostgreSQL and are skipped, so read [programs.txt](results/programs.txt) and not only the sum.
- **Extensions made of SQL.** `dev/fetch.sh pgtap pg_partman pgmq && tests/extras.sh run/pgrattle` takes 2 minutes. It runs the tests that pgTAP, pg_partman and pgmq have of their own with PostgreSQL 18.7 and with pgrattle, and compares all that is printed but times of day: [extras.txt](results/extras.txt). `tests/contrib.sh` includes PostgreSQL's own tests of installing from files.
- **Dumps.** [dumps.sh](tests/dumps.sh) takes what those regression tests leave behind, dumps it with PostgreSQL's `pg_dump`, restores that in an empty database, and dumps it again: [dumps.txt](results/dumps.txt). It takes a minute.
- **How we count.** PostgreSQL itself counts whole tests, by which we pass 105 of 235. We count statements, as one difference fails a whole test. A statement counts if all that is printed after it is the same, apart from an error's `LINE 1: …` and `^`, which show its position. [regress.py](tests/regress.py) does this.
- PostgreSQL has other expected files for servers that lack something, and we take the one that fits best. So `collate.windows.win1252`, which is for Windows, counts as a whole: like PostgreSQL on Linux, we skip it.
- Many statements print nothing, and count if they give no error.
- A test stops after 9 seconds. Only `stats` does with us. With `T=60` it goes on, and the sum is 54,051. A slow machine may need that too.

## 3. Our own tests

```sh
tests/run.sh run/pgrattle                # 15 minutes, or name some suites
```

| Suite | What it checks |
|---|---|
| `expected`, `compat` | 119 files and one long script print the same, byte for byte, as with PostgreSQL 18.7 |
| `fuzz` | 906 statements made at random. None gives other rows than PostgreSQL. It refuses 10 that PostgreSQL runs, for a division by zero or a number out of range, and runs 1 or 2 that PostgreSQL refuses. |
| `changes-1` and others | For the seed in the name, all made at random: 400 statements that change rows, with subqueries, `WITH`, `MERGE`, foreign keys and triggers. 250 tables whose columns, types, keys and views change or go away. 150 partitioned tables whose partitions come and go, in transactions and savepoints. 150 tables with many nulls and all kinds of btree indexes. 150 tables of ranges, shapes, networks, cubes and segments with GiST and SP-GiST indexes or exclusion constraints. All have the same rows and definitions afterwards as with PostgreSQL, and refuse the same statements. They are also the same after a restart and after a kill. |
| `concurrency` | Isolation levels, locks, deadlocks, and vacuums while rows change. Clients that stop reading or go away don't hold on to their locks. |
| `crash`, `crash-16mb` | The server is killed with `kill -9` during transfers, three times each. No commit that a client was told of is lost, and the sums are right. |
| `again` | All kinds of objects are the same after a restart from the log and from a base file. Rows of 1 to 70 MB between small tables stay whole. `ALTER TABLE` without writing the rows anew, unlogged tables after a stop and after a crash. A damaged page is found, and only its rows are given up if that is asked for. |
| `prepared` | Two-phase commit, across restarts and kills too, is the same as with PostgreSQL |
| `inverted` | Inverted indexes find what a full read finds, also after kills |
| `spill` | Sorts, joins, groups, windows, `WITH` and distinct aggregates with 16 MB for tables give the same as with 4 GB |
| `login` | Passwords, `pg_hba.conf` and TLS, against psql and OpenSSL |
| `settings` | `postgresql.conf`, `ALTER SYSTEM`, arguments, Unix sockets, `ANALYZE` by itself, signals, PostgreSQL's `pg_ctl`, and months, numbers and money in another language |
| `replication` | Logical replication from pgrattle to PostgreSQL, the other way round and between two of ours, with a kill on the way, slots that are made while others write or that a crash interrupts, and `test_decoding`'s lines against PostgreSQL's |
| `backup` | PostgreSQL's `pg_basebackup` and `pg_verifybackup`, while rows change, and starts from what they made |
| `incremental` | Chains of `pg_basebackup --incremental`, while rows and tables change and the server is killed, which `pg_combinebackup` puts together. Each result is started and compared, also from a standby |
| `rewind` | A standby is promoted while its primary goes on alone, and `pgrattle rewind` makes that one a standby again, eight times in turn |
| `spaces` | What is in a tablespace is in its folder and nowhere else, after moves, a kill, in whole and incremental backups and on a standby |
| `extensions` | An extension that comes as files: installed by a user who isn't a superuser, updated, after a kill, in a dump and restored from that |
| `vectors` | What the indexes of `vector` find, for each type and distance, against an exact search, while rows come and go, on a standby too, and after kills |
| `standby` | Standbys of a server and of another standby, with queries, kills, a promotion and synchronous commits. Queries with an old snapshot see the same all along, also while the primary's vacuums arrive, and a transaction that was open during the backup counts whole. |
| `failover` | Slots and subscriptions that go on with a promoted standby, a standby's own slots, compressed backups and such that the server writes, `max_wal_senders`, statistics after a restart, and servers that are frozen in the middle of it |
| `network` | A standby and a subscriber get everything over connections that are slow, are cut at any place, or go silent without a word |
| `archive` | Archiving, `pg_receivewal`, and recovery to a time, a name, a transaction and a place |
| `tls` | Connections to other servers with `sslmode` up to `verify-full`, with good and bad certificates |
| `access` | Files that include others, `pg_ident.conf`, clients that show certificates, `peer` and `ident` |
| `foreign` | `postgres_fdw`, `file_fdw` and `dblink` between two servers, with triggers, partitions, lost connections and a server that never answers |
| `limits` | Extreme values, broken messages and noise don't stop the server |
| `heavy` | Neither do statements that are very deep, whose values are very large, or that want more than the 3 GB of memory that the container has. Another statement at the same time ends as it should. |

- `dev/expected.sh && git diff` makes the expected output again with PostgreSQL 18.7, in a minute. It shows that we didn't change it in our favour.
- `ROUNDS=20 tests/run.sh run/pgrattle crash` kills it more often. **A kill isn't a power cut.** The suite `power` simulates those: it notes each write and sync of a server that works, and starts another on what a disk could have after some of them, where writes that weren't synced may be lost, or only their first part is there. A real disk can do worse.
- `dev/rustcheck.sh test` runs 157 unit tests, and `dev/checked.sh` runs the tests on a build that reports overflows and lossy casts. It reported only two casts in `squeeze.rt`, which drop the higher bits on purpose. Both need Rust, ours was 1.100.1 with clippy, and test the same source as rustc compiles it, not the server.

```sh
BOX_MEMORY=4g tests/box.sh run/pgrattle bash /pgrattle/tests/large.sh /server       # 15 minutes and 40 GB of disk
```

This one isn't in `run.sh`. A server, a standby and a subscriber, each with 128 MB for tables that take several GB, run `pgbench` and a few statements that change millions of rows, and each is killed on the way. At the end all have the same rows, and so has a chain of incremental backups. We also ran it with `25` after `/server`, for 25 million accounts, which took 96 minutes on a machine that did other things too.

## 4. Clients

```sh
tests/clients.sh run/pgrattle            # 3 minutes the first time, for an image with the clients
```

Django with its admin, SQLAlchemy with Alembic, asyncpg, Sequelize, Knex, TypeORM, `pg_dump` and psql's `\d` commands do the same with PostgreSQL 18.7 and with pgrattle. The versions are in [requirements.txt](tests/clients/requirements.txt) and [package.json](tests/clients/package.json). Three steps of Sequelize and one of TypeORM fail with both. `run/out/clients` has all that each step gave.

```sh
tests/drivers.sh run/pgrattle            # 4 hours, and 45 GB for the images, which it builds with a network. The tests have none.
```

This runs the tests that Django, SQLAlchemy, psycopg, asyncpg, pgx, lib/pq, node-postgres, postgres.js, Knex, rust-postgres, Rails' ActiveRecord, pgjdbc, Npgsql, Postgrex, Ecto, Laravel, Entity Framework Core, GORM, Doctrine DBAL and ORM, Sequel, TypeORM, MikroORM, Diesel, SQLx, Peewee, Hibernate, Kysely, Sequelize, Drizzle, PostGraphile, Bun, Tortoise, Piccolo and SeaORM have of their own, each with PostgreSQL 18.7 and then with pgrattle, and prints the names of those that fail only with pgrattle. Some fail with both, mostly because they want TLS with certain keys, several servers, a network or a server that asks everyone for a password. One test depends on timing and doesn't fail in each run: "Connection destroyed" of postgres.js. `tests/drivers.sh run/pgrattle pgx` takes only one of them.

```sh
tests/apps.sh run/pgrattle               # 20 minutes. This one needs a network, and 37 GB for the images.
```

This starts 28 applications one after the other, each with an empty database: Miniflux, Gitea, Grafana, n8n, PostgREST, Directus, Mattermost, Hasura, Metabase, Keycloak, Odoo, Nextcloud, Umami, Listmonk, Vikunja, Wiki.js, Kong, Synapse, Temporal, SonarQube, authentik, NocoDB, Zitadel, Langfuse, Prefect, Airflow, Mastodon and Paperless-ngx. An application passes if it has made its tables and then answers a request. `tests/apps.sh postgres` does the same with PostgreSQL, and `tests/apps.sh run/pgrattle odoo` takes only one of them. The script names each image by its hash, so you get the versions that we had.

## 5. Speed

```sh
bench/all.sh run/pgrattle                # 60 minutes, on a machine that does nothing else. The results go to run/results.
bench/wide.sh run/pgrattle               # 1 minute
bench/wide.sh run/pgrattle tpch.sql      # 15 seconds
bench/vectors.sh run/pgrattle            # 15 minutes, against pgvector 1.0.0
bench/scale.sh run/pgrattle              # 40 minutes, on disk, with 100 million rows and 4 GB of memory for the server
```

For a quick look at part of it: `SCALE=5 SECONDS_EACH=3 ROUNDS=1 DATA=/dev/shm bench/bench.sh run/short.tsv run/deps/pgrust run/pgrattle`, in 2 minutes.

- [bench.sh](bench/bench.sh) has each setting. All three servers sync each commit. All get 2 GB of `shared_buffers` and 4 GB of `max_wal_size`, and otherwise their defaults. With those, PostgreSQL and pgrust use two parallel workers for each query, and pgrattle uses all cores.
- **pgrattle's build uses a profile and the others' may not.** Rattle's compiler puts the server together by [profile.txt](dev/profile/profile.txt), which says which code runs often. [make.sh](dev/profile/make.sh) makes it from [queries of its own](dev/profile), our tests and PostgreSQL's regression tests, and from none of the benchmark's. In our measurements that alone gave about 13% more transactions a second. PostgreSQL is Debian's usual build from Docker's image, and pgrust its published one. PostgreSQL would likely gain from a profile too, but we didn't try that.
- The transactions are `pgbench`'s own, and the queries are in [analytic.sql](bench/analytic.sql). [memory.tsv](results/memory.tsv) has each of five rounds, with the servers in another order each time, and a hash of each query's answer. The hashes are the same for all three, apart from `filter_sum`, which adds up balances that the transactions before it changed at random.
- "On disk" is the median of six runs of 15 seconds, one for each order of the servers: [disk-1.tsv](results/disk-1.tsv) to `disk-6.tsv`. A disk's speed varies a lot, so take that as rough.
- `wide.sh` runs 180 statements of many kinds once each on PostgreSQL and pgrattle, and lists them from our worst to our best. We used these to find slow spots, so they aren't neutral either. PostgreSQL's time for some is less than a millisecond, which is mostly noise.
- `tpch.sql` has the 22 queries of TPC-H at about its scale 0.1, over tables that the file itself makes. Its rows aren't those of TPC-H's generator, and nothing about it follows TPC's rules, so don't call these TPC-H results. We used it to find slow joins.
- `vectors.sh` makes 100,000 vectors of three kinds with [vectors.py](bench/vectors.py) and finds the 10 nearest, with the same settings on both servers. The same `hnsw.ef_search` doesn't find equally much on both, so compare rows of about the same share of right ones. The vectors are made up. Those of a real model may be easier or harder. Our results are in [vectors.txt](results/vectors.txt).
- `scale.sh` runs each step once, so take its times as rough. Ours are in [scale.txt](results/scale.txt).

## What nobody has checked

- The code, by a person. The cryptography, by an expert.
- Real power cuts, broken disks and full disks.
- More than one machine, more than four cores, more than 100 connections, and days of running.
- Whether the compiler does what Rattle's documents say. No proof covers any of this.

Found something that is wrong? Please open an issue.
