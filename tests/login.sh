#!/bin/bash
# login.sh PGRATTLE: passwords, access rules and TLS, with psql and openssl as clients.
bin=$(realpath "$1"); d=$(mktemp -d); port=${PORT:-5561}; failed=0
trap 'kill $server 2>/dev/null; wait 2>/dev/null; rm -rf "$d"' EXIT
start() {
    "$bin" -D "$d/data" -p $port -h "${1:-127.0.0.1}" 2> "$d/log" & server=$!
    for _ in $(seq 100); do grep -q ready "$d/log" && return; sleep 0.05; done
    echo "did not start: $(cat "$d/log")"
}
stop() { kill $server; wait $server 2>/dev/null; }
q() { PGCONNECT_TIMEOUT=5 psql -X -w "host=127.0.0.1 port=$port dbname=postgres $1" -Atc "${2:-select current_user}" 2>&1 | tr '\n' ' '; }
is() { # is NAME WANTED GOT
    [[ $3 == $2 ]] || { echo "$1: wanted $2"; echo "  got ${3:0:400}"; failed=1; }
}
rules() { printf '%s\n' "$@" > "$d/data/pg_hba.conf"; }

printf '[req]\ndistinguished_name = name\n[name]\n' > "$d/openssl.cnf"

# A folder that is made before the server runs in it.
make() { "$bin" init -D "$d/data" "$@" 2>&1; }
echo "se cret" > "$d/password"
is "init" "*initialized with locale*Success*" "$(make -U boss -A scram-sha-256 --pwfile "$d/password" --locale en_US.utf8 -c work_mem=5MB -T german)"
is "init again" "*exists but is not empty*" "$(make)"
is "its mode" "700 600" "$(stat -c %a "$d/data" "$d/data/pg_hba.conf" | xargs)"
is "nobody runs there" "*no server running" "$("$bin" -D "$d/data" status 2>&1)"
start
is "a chosen role" "boss 10 5MB german c en_US.utf8 " "$(q "user=boss password='se cret'" "select concat_ws(' ', current_user, (select oid from pg_roles where rolname = current_user), current_setting('work_mem'), split_part(current_setting('default_text_search_config'), '.', 2), datlocprovider, datcollate) from pg_database where datname = current_database()")"
is "its password" "*password authentication failed*" "$(q "user=boss password=no")"
is "a chosen order" "a B " "$(q "user=boss password='se cret'" "select string_agg(x, ' ' order by x) from (values ('B'), ('a')) v(x)")"
is "no other role" "*authentication failed*" "$(q "user=postgres password=x")"
stop; rm -r "$d/data"
is "icu" "*default collation: sv*Success*" "$(make --locale-provider icu --icu-locale sv --auth trust)"
start
is "icu's order" "a z ö " "$(q user=postgres "select string_agg(x, ' ' order by x) from (values ('z'), ('ö'), ('a')) v(x)")"
is "a new database" "CREATE DATABASE i sv " "$(q user=postgres "create database other")$(q user=postgres "select concat_ws(' ', datlocprovider, datlocale) from pg_database where datname = 'other'")"
stop; rm -r "$d/data"
while IFS='|' read -r args want; do
    is "init $args" "*$want*" "$(make $args)"
    [[ -e $d/data ]] && { echo "init $args: left the folder"; failed=1; rm -r "$d/data"; }
done <<'E'
--locale xx_YY|invalid locale name "xx_YY"
--locale-provider icu|locale must be specified if provider is icu
-E SJIS|"SJIS" is not a valid server encoding name
-E LATIN1 --locale C --locale-provider builtin --builtin-locale C.UTF-8|requires encoding "UTF-8"
-A scram-sha-256|must specify a password
--auth-host peer|invalid authentication method "peer" for "host" connections
-U pg_me|role names cannot begin with "pg_"
-c foo=bar|foo
-c work_mem=x|invalid value for parameter "work_mem"
--wal-segsize 3|must be a power of two
--nonsense|unrecognized option
E

start
is "a new folder trusts this machine" "postgres " "$(q user=postgres)"
is "its mode" 700 "$(stat -c %a "$d/data")"
is "a second server" "*in use by another server*" "$(timeout 5 "$bin" -D "$d/data" -p 5999 2>&1)"
is "roles" "*MD5 password support is deprecated*CREATE ROLE*" "$(q user=postgres "create role ann login password 'pass ü'; set password_encryption = md5; create role old login password 'old'; reset password_encryption;
    create role nologin password 'x'; create role late login password 'x' valid until '2020-01-01'; create role ever login password 'x' valid until 'infinity';
    create role one login password 'x' connection limit 1; create role empty login; create role staff; grant staff to ann")"
is "a database" "CREATE DATABASE " "$(q user=postgres "create database shop")"
is "hidden passwords" "*permission denied*" "$(q user=ann "select rolpassword from pg_authid")"
is "hidden passwords" "*permission denied*" "$(q user=ann "select passwd from pg_shadow")"
is "hidden passwords" "\*\*\*\*\*\*\*\* " "$(q user=ann "select distinct rolpassword from pg_roles")"

rules "host all postgres all trust" "host all all all scram-sha-256"
is "right password" "ann " "$(q "user=ann password='pass ü'")"
is "wrong password" '*password authentication failed for user "ann"*' "$(q "user=ann password=no")"
is "no password" '*no password supplied*' "$(q "user=ann")"
is "no such role" '*password authentication failed for user "nobody"*' "$(q "user=nobody password=x")"
is "role without a password" '*password authentication failed*' "$(q "user=empty password=x")"
is "MD5 is not enough" '*password authentication failed*' "$(q "user=old password=old")"
is "expired" '*password authentication failed*' "$(q "user=late password=x")"
is "never expires" 'ever ' "$(q "user=ever password=x")"
is "no login" '*role "nologin" is not permitted to log in*' "$(q "user=nologin password=x")"
rules "host all all all md5"
is "MD5" "old " "$(q "user=old password=old")"
is "wrong MD5" '*password authentication failed*' "$(q "user=old password=new")"
is "SCRAM where MD5 is asked" "ann " "$(q "user=ann password='pass ü'")"
rules "host all all all password"
is "plain" "old ann " "$(q "user=old password=old")$(q "user=ann password='pass ü'")"
is "wrong plain" '*password authentication failed*' "$(q "user=old password=new")"
rules "host shop +staff all trust" "host all all 127.0.0.0/8 reject"
is "member of a group" "ann " "$(q "user=ann dbname=shop")"
is "rejected" '*pg_hba.conf rejects connection for host "127.0.0.1", user "ann", database "other", no encryption*' "$(q "user=ann dbname=other")"
rules "host all all 10.0.0.0/8 trust"
is "no rule" '*no pg_hba.conf entry for host "127.0.0.1", user "postgres"*' "$(q user=postgres)"
rules "host all all all nonsense"
is "broken rules" '*could not load pg_hba.conf*' "$(q user=postgres)"
rules "host all all all trust"
is "no such database" '*database "none" does not exist*' "$(q "user=postgres dbname=none")"
is "connection limit" '*too many connections for role "one"*' "$( (q user=one "select pg_sleep(1)" > /dev/null) & sleep 0.4; q user=one)"
is "no TLS" '*server does not support SSL*' "$(q "user=postgres sslmode=require")"
stop

certificate() { # certificate OPTION...: a new key and certificate
    OPENSSL_CONF=$d/openssl.cnf openssl req -new -x509 -days 30 -nodes -subj /CN=localhost -addext "subjectAltName=DNS:localhost,IP:127.0.0.1" -keyout "$d/data/server.key" -out "$d/data/server.crt" "$@" 2>/dev/null
}
rules "hostssl all all all scram-sha-256" "hostnossl all all all reject"
for kind in "rsa:2048 -sha256" "rsa:3072 -sha384" "ec -pkeyopt ec_paramgen_curve:prime256v1 -sha256" "ec -pkeyopt ec_paramgen_curve:prime256v1 -sha512"; do
    certificate -newkey $kind
    start
    c="user=ann password='pass ü' sslrootcert=$d/data/server.crt"
    is "$kind: checked certificate" "ann " "$(q "$c sslmode=verify-full")"
    is "$kind: bound to the certificate" "ann " "$(q "$c sslmode=require channel_binding=require")"
    is "$kind: TLS at once" "ann " "$(q "$c sslmode=require sslnegotiation=direct")"
    is "$kind: P-256" "*prime256v1, 256 bits*Verify return code: 0*" "$(echo | timeout 5 openssl s_client -starttls postgres -groups P-256 -connect 127.0.0.1:$port -CAfile "$d/data/server.crt" 2>&1 | tr '\n' ' ')"
    # Each version, cipher and group, with the hello asked for again if it has no key for ours.
    for how in "-tls1_3 -ciphersuites TLS_AES_128_GCM_SHA256" "-tls1_3 -ciphersuites TLS_AES_256_GCM_SHA384" "-tls1_3 -ciphersuites TLS_CHACHA20_POLY1305_SHA256" \
        "-tls1_3 -groups *P-384:P-256" "-tls1_2 -cipher AES128:!SHA1:!SHA256 -groups X25519" "-tls1_2 -cipher AES256:!SHA1:!SHA384 -groups P-256" "-tls1_2 -cipher ECDHE+AES128" "-tls1_2 -cipher ECDHE+AES256" "-tls1_2 -cipher CHACHA20 -groups P-256" \
        "-tls1_2 -cipher ECDHE+AESGCM -no_ems" "-tls1_2 -sigalgs RSA+SHA256:ECDSA+SHA256"; do
        is "$kind: $how" "*Verify return code: 0*" "$(echo | timeout 5 openssl s_client -starttls postgres $how -verify_return_error -connect 127.0.0.1:$port -CAfile "$d/data/server.crt" 2>&1 | tr '\n' ' ')"
    done
    is "$kind: TLS 1.2" "TLSv1.2|256 " "$(q "$c sslmode=verify-full channel_binding=require ssl_max_protocol_version=TLSv1.2" "select version, bits from pg_stat_ssl where pid = pg_backend_pid()")"
    is "$kind: wrong password" "*password authentication failed*" "$(q "user=ann password=no sslmode=require")"
    is "$kind: without TLS" '*pg_hba.conf rejects connection*no encryption*' "$(q "user=ann sslmode=disable")"
    stop
done
is "a key that others may read" "*group or world access*" "$(chmod 644 "$d/data/server.key"; timeout 5 "$bin" -D "$d/data" -p $port 2>&1)"
chmod 600 "$d/data/server.key"
cp "$d/data/server.key" "$d/old.key"; certificate -newkey rsa:2048; cp "$d/old.key" "$d/data/server.key"
is "another certificate's key" "*doesn't belong*" "$(timeout 5 "$bin" -D "$d/data" -p $port 2>&1)"

certificate -newkey rsa:2048
rules "host all all all trust"
start
c="user=postgres sslmode=require"
is "what the server says of it" "on" "$(q "$c" "show ssl" | tr -d ' ')"
is "what a session sees" "t|TLSv1.3|TLS_CHACHA20_POLY1305_SHA256|256 " "$(q "$c" "select ssl, version, cipher, bits from pg_stat_ssl where pid = pg_backend_pid()")"
# Large data both ways, in records of every size.
q "$c" "create table big as select g, repeat(md5(g::text), 1 + g % 300) as t from generate_series(1, 20000) g" > /dev/null
PGOPTIONS= psql -X "host=127.0.0.1 port=$port $c" -c "copy big to stdout" > "$d/big"
is "large COPY in" "COPY 20000 " "$(q "$c" "create table back (g int, t text)" > /dev/null; q "$c" "\\copy back from $d/big")"
is "the same data" "0 " "$(q "$c" "select count(*) from (select * from big except select * from back) x")"
is "a notification" "*Asynchronous notification \"n\" with payload \"hello\"*" "$( (echo "listen n;"; sleep 1; echo "select 1;") | psql -X "host=127.0.0.1 port=$port $c" 2>&1 & sleep 0.5; q "$c" "notify n, 'hello'" > /dev/null; wait $!)"
# Keys are renewed when the client asks: K makes openssl do that.
is "new keys" "*KEYUPDATE*" "$( (sleep 0.5; echo K; sleep 0.5; echo k; sleep 0.5; echo Q) | timeout 5 openssl s_client -connect 127.0.0.1:$port -alpn postgresql -CAfile "$d/data/server.crt" 2>&1 | tr '\n' ' ')"
is "another protocol" "*alert*" "$(echo | timeout 5 openssl s_client -connect 127.0.0.1:$port -alpn http/1.1 2>&1 | tr '\n' ' ')"
is "a version that is too old" "*alert protocol version*" "$(echo | timeout 5 openssl s_client -starttls postgres -tls1_1 -cipher ALL:@SECLEVEL=0 -connect 127.0.0.1:$port 2>&1 | tr '\n' ' ')"
for how in ssl_max_protocol_version=TLSv1.2 "ssl_min_protocol_version=TLSv1.3"; do
    PGOPTIONS= psql -X "host=127.0.0.1 port=$port $c $how" -c "copy big to stdout" | cmp - "$d/big" || failed=1
done
printf 'x%.0s' {1..70000} > "$d/x"
is "a client's data in TLS 1.2" "70001 " "$(q "$c ssl_max_protocol_version=TLSv1.2" "select length('$(cat "$d/x")x')")"
# Noise must not end the server.
for i in $(seq 40); do
    head -c $((RANDOM % 300 + 1)) /dev/urandom | timeout 0.2 bash -c "cat > /dev/tcp/127.0.0.1/$port" 2>/dev/null
    { printf '\x16\x03\x01\x00\xc8\x01\x00\x00\xc4\x03\x03'; head -c 194 /dev/urandom; } | timeout 0.2 bash -c "cat > /dev/tcp/127.0.0.1/$port" 2>/dev/null
done
is "after noise" "postgres " "$(q "$c")"
# What the settings allow.
allow() { q "$c" "alter system set $1 = '$2'" > /dev/null; q "$c" "select pg_reload_conf()" > /dev/null; }
allow ssl_tls13_ciphers TLS_AES_256_GCM_SHA384:TLS_AES_128_GCM_SHA256
is "chosen suites" "TLS_AES_256_GCM_SHA384 " "$(q "$c" "select cipher from pg_stat_ssl where pid = pg_backend_pid()")"
allow ssl_max_protocol_version TLSv1.2
allow ssl_ciphers 'AES128:!ECDSA'
is "chosen ciphers" "TLSv1.2|ECDHE-RSA-AES128-GCM-SHA256|128 " "$(q "$c" "select version, cipher, bits from pg_stat_ssl where pid = pg_backend_pid()")"
is "a version that isn't allowed" "*alert protocol version*" "$(q "$c ssl_min_protocol_version=TLSv1.3")"
allow ssl_ciphers nonsense
is "no cipher left, so nothing changes" "TLSv1.2 " "$(q "$c" "select version from pg_stat_ssl where pid = pg_backend_pid()")"
q "$c" "alter system reset all" > /dev/null
stop
# A RADIUS server that knows one password. Its second door has another secret, and nobody is at a third.
cat > "$d/radius.pl" <<'E'
use Digest::MD5 'md5'; use IO::Select; use IO::Socket::INET; $| = 1;
my ($all, %secret) = IO::Select->new;
for ([15812, 'se,cret'], [15813, 'other']) {
    my $door = IO::Socket::INET->new(LocalAddr => '127.0.0.1', LocalPort => $$_[0], Proto => 'udp') or die $!;
    $all->add($door); $secret{$door} = $$_[1];
}
print "ready\n";
while (my @ready = $all->can_read) {
    for my $door (@ready) {
        my $who = $door->recv(my $q, 4096); my ($secret, $seed, %fields) = ($secret{$door}, substr $q, 4, 16);
        for (my $at = 20; $at < length $q; $at += ord substr $q, $at + 1, 1) { $fields{ord substr $q, $at, 1} = substr $q, $at + 2, ord(substr $q, $at + 1, 1) - 2 }
        my ($word, $before) = ('', $seed);
        for my $piece (unpack '(a16)*', $fields{2}) { $word .= $piece ^ md5($secret . $before); $before = $piece }
        $word =~ s/\0+$//;
        my $ok = $fields{1} eq 'ann' && $word eq 'a password of more than 16 ü' && $fields{32} eq 'here';
        my $lies = $fields{1} eq 'liar';
        my $head = pack 'CCn', $ok || $lies ? 2 : 3, ord(substr $q, 1, 1), 20;
        $door->send($head . md5($head . $seed . ($lies ? '' : $secret)), 0, $who);
    }
}
E
perl "$d/radius.pl" > "$d/radius.log" 2>&1 & radius=$!
for _ in $(seq 100); do grep -q ready "$d/radius.log" && break; sleep 0.05; done
start
all="host all postgres all trust"; ask='radiussecrets="""se,cret""" radiusidentifiers=here'
long="user=ann password='a password of more than 16 ü'"
q user=postgres "create role liar login" > /dev/null
rules "$all" "host all all all radius radiusservers=127.0.0.1 radiusports=15812 $ask"
is "RADIUS" "ann " "$(q "$long")"
is "RADIUS, a wrong password" '*RADIUS authentication failed for user "ann"*' "$(q "user=ann password=no")"
is "RADIUS, a forged answer" '*RADIUS authentication failed for user "liar"*' "$(q "user=liar password=x")"
is "RADIUS, why" "*incorrect MD5 signature*" "$(cat "$d/log")"
rules "$all" "host all all all radius radiusservers=\"127.0.0.1,127.0.0.1\" radiusports=\"15814,15812\" $ask"
is "RADIUS, the second server" "ann " "$(q "$long")"
rules "$all" "host all all all radius radiusservers=127.0.0.1 radiusports=15813 $ask"
is "RADIUS, another secret" '*RADIUS authentication failed*' "$(q "$long")"
rules "$all" "host all all all ldap ldapserver=127.0.0.1 ldapport=15814 ldapprefix=uid="
is "LDAP, nobody there" '*LDAP authentication failed for user "ann"*' "$(q "$long")"
rules "$all" "host all all all ldap ldapserver=127.0.0.1 ldapprefix=uid= ldapbasedn=dc=net"
is "LDAP, options that don't go together" "*could not load pg_hba.conf*" "$(q "$long")"
is "Kerberos, options" "{include_realm=true,krb_realm=NET}*" "$(rules "$all" "host all all all gss krb_realm=NET"; q user=postgres "select options from pg_hba_file_rules where auth_method = 'gss'")"
rules "local all all gss" "$all"
is "Kerberos, not through a socket" "*could not load pg_hba.conf*" "$(q "user=ann")"
# A password for another server comes from a file, which nobody else may read.
rules "$all" "host all all all scram-sha-256"
q user=postgres "alter role ann password 'a:b'; create extension if not exists dblink" > /dev/null
printf '# none\n*:1:*:*:x\n127.0.0.1:%s:postgres:ann:a\\:b\n' $port > "$d/pass"; chmod 600 "$d/pass"
far="select * from dblink('host=127.0.0.1 port=$port dbname=postgres user=ann passfile=$d/pass', 'select current_user') as t(n text)"
is "a password file" "ann " "$(q user=postgres "$far")"
chmod 644 "$d/pass"
is "a password file that others can read" "*no password supplied*" "$(q user=postgres "$far")"
rules "host all all all trust"
kill $radius; stop
# A key with a password.
openssl pkcs8 -topk8 -v2 aes-256-cbc -passout pass:'one two' -in "$d/data/server.key" -out "$d/locked.key"
cp "$d/data/server.key" "$d/open.key"; cp "$d/locked.key" "$d/data/server.key"
is "a key with a password" "*needs a password*" "$(timeout 5 "$bin" -D "$d/data" -p $port 2>&1)"
is "a wrong password" "*bad decrypt*" "$(timeout 5 "$bin" -D "$d/data" -p $port -c ssl_passphrase_command='echo one' 2>&1)"
echo 'one two' > "$d/data/word"; cp "$d/data/postgresql.conf" "$d/conf"
echo "ssl_passphrase_command = 'cat word'" >> "$d/data/postgresql.conf"
start
is "the right password" "postgres " "$(q "$c")"
stop
cp "$d/conf" "$d/data/postgresql.conf"; cp "$d/open.key" "$d/data/server.key"
start
certificate -newkey ec -pkeyopt ec_paramgen_curve:prime256v1
is "a new certificate without a restart" "t postgres " "$(q "$c" "select pg_reload_conf()")$(q "$c sslmode=verify-full sslrootcert=$d/data/server.crt")"
stop
[[ $failed == 0 ]] && echo "login: passed" || { echo "login: FAILED"; exit 1; }
