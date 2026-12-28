#!/bin/bash
# tls.sh PGRATTLE: subscriptions and standbys that reach their server with TLS, and what they refuse.
bin=$(realpath "$1"); d=$(mktemp -d); a=5551; b=5552; failed=0
trap 'kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; rm -rf "$d"' EXIT
start() { # start NAME PORT
    "$bin" -D "$d/$1" -p $2 -h 127.0.0.1 > /dev/null 2> "$d/$1.log" & eval "pid_$1=$!"
    for _ in $(seq 100); do grep -q ready "$d/$1.log" && return; sleep 0.05; done
    echo "$1 did not start: $(cat "$d/$1.log")"
}
stop() { local p=pid_$1; kill ${!p}; wait ${!p} 2>/dev/null; }
q() { PGCONNECT_TIMEOUT=5 psql -X -w "host=127.0.0.1 port=$1 user=postgres dbname=postgres sslmode=disable" -Atc "$2" 2>&1 | tr '\n' ' '; }
is() { # is NAME WANTED GOT
    [[ $3 == $2 ]] || { echo "$1: wanted $2"; echo "  got ${3:0:400}"; failed=1; }
}
soon() { # soon NAME WANTED PORT QUERY: waits for the answer
    for _ in $(seq 100); do got=$(q $3 "$4"); [[ $got == $2 ]] && return; sleep 0.1; done
    is "$1" "$2" "$got"
}

# Certificates: a root, one in between, and servers of them.
cd "$d" || exit 1
printf '[req]\ndistinguished_name = name\n[name]\n' > openssl.cnf; export OPENSSL_CONF=$d/openssl.cnf
rsa="-newkey rsa:2048"; ec="-newkey ec -pkeyopt ec_paramgen_curve:prime256v1"
make() { # make NAME SIGNER KEY HASH EXTENSION...
    local name=$1 signer=$2 key=$3 hash=$4 more=(); shift 4
    for e in "$@"; do more+=(-addext "$e"); done
    [[ $signer ]] && more+=(-CA $signer.crt -CAkey $signer.key)
    openssl req -new -x509 -days ${days:-30} -nodes -subj "/CN=$name" $key -$hash -keyout $name.key -out $name.crt "${more[@]}" 2>> openssl.log || { echo "no certificate $name"; tail -3 openssl.log; }
}
ca="basicConstraints=critical,CA:TRUE"; no="basicConstraints=CA:FALSE"; here="subjectAltName=DNS:localhost,IP:127.0.0.1"
make root "" "$rsa" sha256 "$ca"; make ecroot "" "$ec" sha256 "$ca"; make other "" "$rsa" sha256 "$ca"
make short "" "$rsa" sha256 "$ca,pathlen:0"; make middle root "$rsa" sha384 "$ca" "keyUsage=critical,keyCertSign"; make below short "$ec" sha256 "$ca"
make plain root "$rsa" sha512 "$no" "$here"
make chained middle "$ec" sha256 "$no" "$here"; cat middle.crt >> chained.crt
make curved ecroot "$ec" sha256 "$no" "$here"
make mixed ecroot "-newkey rsa:3072" sha256 "$no" "$here"
make elsewhere root "$ec" sha256 "$no" "subjectAltName=DNS:*.example.com"
make localhost root "$ec" sha256
make star root "$ec" sha256 "$no" "subjectAltName=DNS:LocalHost"
make deep below "$ec" sha256 "$no" "$here"; cat below.crt >> deep.crt
make fake curved "$ec" sha256 "$no" "$here"; cat curved.crt >> fake.crt
make mail root "$ec" sha256 "$no" "$here" "extendedKeyUsage=clientAuth"
make limited root "$ec" sha256 "$no" "$here" "1.2.3.4=critical,ASN1:NULL"
make self "" "$rsa" sha256 "$here"

cp plain.crt first.crt; mkdir -m 700 a b
start a $a; stop a
serve() { # serve NAME: the first server takes a certificate
    cp $d/$1.crt $d/a/server.crt; cp $d/$1.key $d/a/server.key; chmod 600 $d/a/server.key
    q $a "select pg_reload_conf()" > /dev/null; sleep 0.2
}
cp plain.crt a/server.crt; cp plain.key a/server.key; chmod 600 a/server.key
echo "wal_level = logical" >> a/postgresql.conf; start a $a; start b $b
is "a table" "* CREATE PUBLICATION *" "$(q $a "create role mover login replication superuser password 'pass ü'; create table t (a int primary key, b text); insert into t select g, repeat('x', g) from generate_series(1, 5000) g; create publication p for table t")"
q $b "create table t (a int primary key, b text)" > /dev/null
rules() { printf '%s\n' "host all postgres all trust" "$@" > "$d/a/pg_hba.conf"; q $a "select pg_reload_conf()" > /dev/null; sleep 0.1; }
rules "hostssl all,replication mover all scram-sha-256" "hostnossl all all all reject"
try() { # try OPTIONS: whether a subscription can be made
    q $b "create subscription s connection 'port=$a dbname=postgres user=mover password=''pass ü'' $1' publication p with (create_slot = false, enabled = false, connect = true, slot_name = none)"
    q $b "drop subscription if exists s" > /dev/null
}
yes="*CREATE SUBSCRIPTION *"
# Clients take an end without TLS's own last word for an attack, also after a request to cancel.
hangs_up() { printf '\0\0\0\20\4\322\26\56\0\0\0\1\0\0\0\1' | timeout 5 openssl s_client -starttls postgres -connect 127.0.0.1:$a -quiet 2>&1 | grep -c 'unexpected eof'; }
is "a cancel's end" 0 "$(hangs_up)"
h="host=localhost"; ip="host=127.0.0.1"; r="sslrootcert=$d/root.crt"
is "prefer" "$yes" "$(try "$h")"
is "require" "$yes" "$(try "$h sslmode=require")"
is "allow starts without it" "$yes" "$(try "$h sslmode=allow")"
is "disable" "*pg_hba.conf rejects connection*no encryption*" "$(try "$h sslmode=disable")"
is "bound" "$yes" "$(try "$h sslmode=require channel_binding=require")"
is "bound without TLS" "*channel binding required, but SSL not in use*" "$(try "$h sslmode=disable channel_binding=require")"
is "unbound" "$yes" "$(try "$h sslmode=require channel_binding=disable")"
is "wrong password" "*password authentication failed*" "$(try "$h sslmode=require password=no")"
is "TLS at once" "$yes" "$(try "$h sslmode=require sslnegotiation=direct")"
is "TLS at once, perhaps" "*weak sslmode \"prefer\"*" "$(try "$h sslnegotiation=direct")"
is "no such mode" "*invalid sslmode value: \"maybe\"*" "$(try "$h sslmode=maybe")"
is "no root" "*Either set sslrootcert*" "$(try "$h sslmode=verify-full")"
is "a missing root" "*could not read root certificate file*" "$(try "$h sslmode=verify-ca sslrootcert=nowhere")"
is "a root without a certificate" "*has no certificate*" "$(try "$h sslmode=verify-ca sslrootcert=postgresql.conf")"
is "RSA with SHA-512, by name" "$yes" "$(try "$h sslmode=verify-full $r")"
is "by address" "$yes" "$(try "$ip sslmode=verify-full $r")"
is "another root" "*certificate verify failed*" "$(try "$h sslmode=verify-ca sslrootcert=$d/other.crt")"
is "another root, required" "*certificate verify failed*" "$(try "$h sslmode=require sslrootcert=$d/other.crt")"
is "another root, but nobody asked" "$yes" "$(try "$h sslmode=prefer sslrootcert=$d/other.crt")"
while read -r name root wanted text; do
    serve $name
    is "$name" "${wanted/yes/$yes}${text:+ $text*}" "$(try "$h sslmode=verify-full channel_binding=require sslrootcert=$d/$root.crt")"
done <<'X'
chained root yes
curved ecroot yes
mixed ecroot yes
localhost root yes
star root yes
self self yes
elsewhere root *server certificate for "*.example.com" does not match host name "localhost"*
deep short *certificate verify failed*
fake ecroot *certificate verify failed*
mail root *unsuitable certificate purpose*
limited root *certificate verify failed*
X
serve elsewhere
is "another name is fine for verify-ca" "$yes" "$(try "$h sslmode=verify-ca $r")"
# A certificate that is signed by the root's name, but not by its key.
cp root.crt true.crt; cp root.key true.key; make root "" "$rsa" sha256 "$ca"; make forged root "$ec" sha256 "$no" "$here"; cp true.crt root.crt
serve forged
is "forged" "*certificate verify failed*" "$(try "$h sslmode=verify-ca $r")"
# One that was good until yesterday: nothing here can set a clock, so openssl makes it.
openssl req -new -nodes -subj /CN=old $ec -keyout old.key -out old.csr 2>> openssl.log
if openssl x509 -req -in old.csr -CA true.crt -CAkey true.key -not_before 20200101000000Z -not_after 20200201000000Z -out old.crt 2>> openssl.log; then
    serve old
    is "expired" "*certificate has expired*" "$(try "$h sslmode=verify-ca $r")"
fi

# A real subscription and a standby, with much data.
serve chained
c="$h port=$a user=mover password=''pass ü'' sslmode=verify-full channel_binding=require $r"
is "a subscription" "*CREATE SUBSCRIPTION *" "$(q $b "create subscription s connection 'dbname=postgres $c' publication p")"
soon "copied" "5000|12502500 " $b "select count(*), sum(length(b)) from t"
q $a "insert into t select g, repeat(md5(g::text), 100) from generate_series(5001, 9000) g" > /dev/null
soon "followed" "9000 " $b "select count(*) from t"
is "the same" "$(q $a "select md5(string_agg(b, ',' order by a)) from t")" "$(q $b "select md5(string_agg(b, ',' order by a)) from t")"
is "seen by the publisher" "t|TLSv1.3 " "$(q $a "select ssl, version from pg_stat_ssl join pg_stat_replication using (pid)")"
PGPASSWORD="pass ü" pg_basebackup -h localhost -p $a -U mover -D "$d/c" -X stream -c fast 2> "$d/backup.log" || cat "$d/backup.log"
touch "$d/c/standby.signal"; echo "primary_conninfo = '$c'" >> "$d/c/postgresql.conf"
start c 5553
q $a "insert into t select g, 'later' from generate_series(9001, 9100) g" > /dev/null
soon "a standby" "9100 " 5553 "select count(*) from t"
is "both" "2|t " "$(q $a "select count(*), bool_and(ssl) from pg_stat_ssl join pg_stat_replication using (pid)")"
# A server without TLS.
rm -f "$d/a/server.crt" "$d/a/server.key"; stop a; start a $a; rules "host all all all scram-sha-256"
for x in "alter subscription s disable" "alter subscription s set (slot_name = none)" "drop subscription s"; do q $b "$x" > /dev/null; done
is "no TLS, required" "*server does not support SSL, but SSL was required*" "$(try "$h sslmode=require")"
is "no TLS, preferred" "$yes" "$(try "$h")"
[[ $failed == 0 ]] && echo "tls: passed" || { echo "tls: FAILED"; exit 1; }
