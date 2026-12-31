#!/bin/bash
# In the box: runs the files of the list, some at a time.
# Some programs start others from their own folder, so that ours have to be there.
mkdir -p /tmp/programs; cp /usr/lib/postgresql/18/bin/* /tmp/programs/ && cp -f /pgrattle/tests/programs/bin/* /tmp/programs/ || exit 1
export PATH=/tmp/programs:$PATH PERL5LIB=/postgres/src/test/perl:/postgres/src/test/ssl/t:/postgres/src/test/recovery/t
mkdir -p /tmp/ports /tmp/run; export PG_TEST_PORT_DIR=/tmp/ports top_builddir=/tmp PG_REGRESS=/tmp/programs/pg_regress PG_TEST_TIMEOUT_DEFAULT=${WAIT:-20} LC_ALL=C share_contrib_dir=/usr/share/postgresql/18/extension
export with_ssl=openssl OPENSSL=openssl with_icu=yes with_gssapi=yes with_krb_srvnam=postgres CC="echo x86_64-linux-gnu" with_ldap=yes with_readline=yes HAVE_LIBZ=1 GZIP_PROGRAM=gzip LZ4=lz4 ZSTD=zstd TAR=tar enable_injection_points=no PG_TEST_EXTRA="ssl ldap kerberos libpq_encryption regress_dump_restore"
one() {
    out=/out/programs/${1//\//-}.txt; name=$(basename "$1" .pl); d=/tmp/run/${1//\//-}; mkdir -p "$d/log" "$d/data"
    cd "/postgres/${1%/t/*}" || exit; export TESTDATADIR=$d/data TESTLOGDIR=$d/log
    timeout -k 5 "${MOST:-180}" perl -I "/postgres/${1%/t/*}" -I "/postgres/${1%/t/*}/t" "t/$name.pl" > "$out" 2>&1 < /dev/null; echo "exit: $?" >> "$out"
    mkdir -p "/out/programs/${1//\//-}.log"; for f in "$d"/log/*; do tail -c 200000 "$f" > "/out/programs/${1//\//-}.log/$(basename "$f")" 2> /dev/null; done
    pkill -9 -f "$d/" 2> /dev/null; rm -rf "$d"
}
export -f one
xargs -P "$1" -I {} bash -c 'one {}' < /out/programs/list
