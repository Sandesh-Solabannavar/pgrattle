# PostgreSQL's programs with what its tests in Perl need, for ../programs.sh. It needs the network only while it is built.
FROM postgres:18.7
RUN export DEBIAN_FRONTEND=noninteractive; apt-get update && apt-get install -y --no-install-recommends libipc-run-perl libpq-dev libio-pty-perl lz4 zstd slapd ldap-utils krb5-admin-server krb5-kdc krb5-user krb5-multidev && ln -sf krb5-config.mit /usr/bin/krb5-config && rm -rf /var/lib/apt/lists/*
