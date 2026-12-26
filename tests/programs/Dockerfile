# PostgreSQL's programs with what its tests in Perl need, for ../programs.sh. It needs the network only while it is built.
FROM postgres:18.7
RUN apt-get update && apt-get install -y --no-install-recommends libipc-run-perl libpq-dev libio-pty-perl lz4 zstd && rm -rf /var/lib/apt/lists/*
