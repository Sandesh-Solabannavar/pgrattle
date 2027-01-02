#!/bin/bash
# access.sh PGRATTLE: files that include others, pg_ident.conf, and clients that show certificates.
bin=$(realpath "$1"); d=$(mktemp -d); port=${PORT:-5571}; failed=0
trap 'kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; rm -rf "$d"' EXIT
start() {
    "$bin" -D "$d/data" -p $port -h 127.0.0.1 "$@" 2> "$d/log" & server=$!
    for _ in $(seq 100); do grep -q ready "$d/log" && return; kill -0 $server 2>/dev/null || break; sleep 0.05; done
}
stop() { kill $server; wait $server 2>/dev/null; }
q() { PGCONNECT_TIMEOUT=5 psql -X -w "host=127.0.0.1 port=$port dbname=postgres $1" -Atc "${2:-select current_user}" 2>&1 | tr '\n' ' '; }
is() { # is NAME WANTED GOT
    [[ $3 == $2 ]] || { echo "$1: wanted $2"; echo "  got ${3:0:600}"; failed=1; }
}
rules() { printf '%s\n' "$@" > "$d/data/pg_hba.conf"; }
unset PGSSLMODE; export PGSSLCERT=/none PGSSLKEY=/none SSL_CERT_FILE=$d/data/root.crt

# postgresql.conf.
start; stop
mkdir -p "$d/data/conf.d/none.conf"; c=$d/data/postgresql.conf; cp "$c" "$d/before"
printf "work_mem = 1MB\ninclude = 'conf.d/first'\ninclude_if_exists 'nowhere.conf'\nINCLUDE_DIR 'conf.d'\n" >> "$c"
printf "work_mem = 2MB\ninclude 'second'\n" > "$d/data/conf.d/first"; echo "a.b = second" > "$d/data/conf.d/second"
echo "a.c = x" > "$d/data/conf.d/20.conf"; echo "a.c = y" > "$d/data/conf.d/10.conf"; echo "a.c = hidden" > "$d/data/conf.d/.30.conf"
start
is "included" "2MB second x " "$(q user=postgres "show work_mem")$(q user=postgres "show a.b")$(q user=postgres "show a.c")"
is "the files" "postgresql.conf|work_mem|f first|work_mem|t second|a.b|t 10.conf|a.c|f 20.conf|a.c|t " "$(q user=postgres "select regexp_replace(sourcefile, '.*/', ''), name, applied from pg_file_settings order by seqno")"
is "skipped" 1 "$(grep -c 'skipping missing configuration file ".*/nowhere.conf"' "$d/log")"
echo "include 'gone'" >> "$d/data/conf.d/20.conf"; echo "work_mem = 3MB" >> "$c"
is "a missing one changes nothing" "t 2MB " "$(q user=postgres "select pg_reload_conf()")$(q user=postgres "show work_mem")"
is "and is told" 1 "$(grep -c 'could not open configuration file ".*/conf.d/gone": No such file or directory' "$d/log")"
stop; start; is "it stops a start" '*could not open configuration file "*/conf.d/gone": No such file or directory' "$(cat "$d/log")"
echo "include '20.conf'" > "$d/data/conf.d/20.conf"; start; is "a circle" '*maximum nesting depth exceeded' "$(cat "$d/log")"
cp "$d/before" "$c"

# pg_hba.conf and pg_ident.conf.
start
q user=postgres "create role ann login password 'x'; create role bob login; create role staff; grant staff to ann" > /dev/null
q user=postgres "create database shop owner bob" > /dev/null; q user=postgres "create database workshop" > /dev/null
mkdir -p "$d/data/hba"
printf 'host @dbs ann samehost trust\n' > "$d/data/hba/10.conf"; printf 'shop, # one\n"workshop"\n' > "$d/data/hba/dbs"
rules "host all postgres all trust" "include_if_exists hba/none" "include_dir hba" 'host "/shop$" /^b.b samenet trust' "host all bob localhost \\" " reject"
is "in a file with names" "ann " "$(q "user=ann dbname=workshop")"
is "but no others" "*no pg_hba.conf entry*" "$(q "user=ann")"
is "patterns" "bob " "$(q "user=bob dbname=shop")"
is "a host by name" "*pg_hba.conf rejects*" "$(q "user=bob")"
is "as rows" "1|pg_hba.conf|1|{all}|{postgres}|all||trust 2|10.conf|1|{shop,workshop}|{ann}|samehost||trust 3|pg_hba.conf|4|{/shop\$}|{/^b.b}|samenet||trust 4|pg_hba.conf|5|{all}|{bob}|localhost||reject " \
    "$(q user=postgres "select rule_number, regexp_replace(file_name, '.*/', ''), line_number, database, user_name, address, netmask, auth_method from pg_hba_file_rules")"
rules "host all postgres 127.0.0.1/32 trust" "host all all 1.2.3.4/33 trust" "host all all all peer" "local all all trust map=x" "hosts all all" "include gone" "host @gone all all trust"
is "what is wrong" "invalid CIDR mask in address \"1.2.3.4/33\"|peer authentication is only supported on local sockets|*map*is only valid for*|invalid connection type \"hosts\"|could not open file \"*/gone\": No such file or directory|could not open file*" \
    "$(rules "host all all 1.2.3.4/33 trust" "host all all all peer" "local all all trust map=x" "hosts all all" "include gone" "host @gone all all trust" > /dev/null; cp "$d/data/pg_hba.conf" "$d/bad"; rules "host all all all trust"
       q user=postgres "select 1" > /dev/null; (sleep 0.6; cp "$d/bad" "$d/data/pg_hba.conf") & q user=postgres "select string_agg(error, '|') from pg_sleep(1), lateral (select error, pg_sleep(0) from pg_hba_file_rules) x")"
is "nobody comes in with those" "*could not load pg_hba.conf*" "$(q user=postgres)"
printf 'm "a b" ann\nm /^(.*)@x$ \\1\nshort line\n' > "$d/data/pg_ident.conf"; rules "host all all all trust"
is "names" "1|m|a b|ann| 2|m|/^(.\*)@x\$|\\\\1| ||||missing entry at end of line " "$(q user=postgres "select map_number, map_name, sys_name, pg_username, error from pg_ident_file_mappings")"
# Who another program says that someone is.
me=$(id -un); cp "$d/data/pg_ident.conf" "$d/ident"; stop; start -k "$d"; l() { q "host=$d $1" "select current_user, system_user"; }
rules "local all bob peer map=m" "local all all peer" "host all postgres all trust" "host all all all ident map=n"
printf 'm %s bob\nn /^x(.*) \\1\n' "$me" > "$d/data/pg_ident.conf"
is "a peer by its map" "bob|peer:$me " "$(l user=bob)"
is "a peer with another name" '*Peer authentication failed for user "ann"*' "$(l user=ann)"
is "why" 1 "$(grep -c "provided user name (ann) and authenticated user name ($me) do not match" "$d/log")"
q user=postgres "create role \"$me\" login" > /dev/null; is "a peer with its name" "$me|peer:$me " "$(l "user=$me")"
is "nobody to ask" '*Ident authentication failed for user "ann"*' "$(q user=ann)"
if perl -MIO::Socket::INET -e 1 2> /dev/null && [[ $me == root ]]; then
    perl -MIO::Socket::INET -e '$l = IO::Socket::INET->new(LocalPort => 113, Listen => 1, ReuseAddr => 1); while ($c = $l->accept) { $q = <$c>; $q =~ s/\s*$//; print $c "$q : USERID : UNIX : xann\r\n"; close $c }' & sleep 0.5
    is "one who asks says so" "ann|ident:xann " "$(q user=ann "select current_user, system_user")"
    is "and for nobody else" '*Ident authentication failed for user "bob"*' "$(q user=bob)"
fi
cp "$d/ident" "$d/data/pg_ident.conf"
stop

# Certificates.
cd "$d" || exit 1
printf '[req]\ndistinguished_name = name\n[name]\n[ca]\ndefault_ca = own\n[own]\ndatabase = index\ncrlnumber = number\ndefault_md = sha256\n' > openssl.cnf; export OPENSSL_CONF=$d/openssl.cnf
rsa="-newkey rsa:2048"; ec="-newkey ec -pkeyopt ec_paramgen_curve:prime256v1"; touch index; echo 01 > number
make() { # make FILE SUBJECT SIGNER KEY EXTENSION...
    local name=$1 subject=$2 signer=$3 key=$4 more=(); shift 4
    for e in "$@"; do more+=(-addext "$e"); done
    [[ $signer ]] && more+=(-CA $signer.crt -CAkey $signer.key)
    openssl req -new -x509 -utf8 -days 30 -nodes -subj "$subject" $key -sha256 -keyout $name.key -out $name.crt "${more[@]}" 2>> openssl.log || { echo "no certificate $name"; tail -3 openssl.log; }
}
ca="basicConstraints=critical,CA:TRUE"; no="basicConstraints=CA:FALSE"
make root "/O=Shop, Inc./CN=Root" "" "$rsa" "$ca"; make other "/CN=Other" "" "$ec" "$ca"; make middle "/CN=Middle" root "$ec" "$ca"
make server "/CN=localhost" root "$ec" "$no" "subjectAltName=DNS:localhost,IP:127.0.0.1"
make ann "/C=DE/O=Shop, Inc./OU=Müller+OU=Two/CN=ann" root "$rsa" "$no" "extendedKeyUsage=clientAuth"
make bob "/CN=bob" middle "$ec" "$no"; cat middle.crt >> bob.crt
make away "/CN=ann@x/emailAddress=ann@x" root "$ec" "$no"; make wrong "/CN=ann" root "$ec" "$no" "extendedKeyUsage=serverAuth"; make alien "/CN=ann" other "$ec" "$no"; make nobody "/O=x" root "$ec" "$no"
cp server.crt server.key data/; cp root.crt data/root.crt; chmod 600 data/server.key
show() { echo "user=${2:-ann} sslmode=require sslcert=$d/$1.crt sslkey=$d/$1.key"; }
rules "hostssl all postgres all trust" "hostssl all all all cert"
start
is "without roots" "*client certificates can only be checked if a root certificate store is available*" "$(q "$(show ann)")"
stop; start -c ssl_ca_file=root.crt
is "RSA" "ann " "$(q "$(show ann)")"
is "P-256 with one in between" "bob " "$(q "$(show bob bob)")"
is "nothing to show" "*connection requires a valid client certificate*" "$(q "user=ann sslmode=require")"
is "someone else" '*certificate authentication failed for user "bob"*' "$(q "$(show ann bob)")"
is "no name" '*certificate authentication failed for user "ann"*' "$(q "$(show nobody)")"
is "for servers only" "*alert*" "$(q "$(show wrong)")"
is "an unknown issuer" "*alert unknown ca*" "$(q "$(show alien)")"
is "an unknown issuer also where nobody asks" "*alert unknown ca*" "$(q "$(show alien postgres)")"
is "who it is" "cert:CN=ann,OU=Müller+OU=Two,O=Shop?, Inc.,C=DE " "$(q "$(show ann)" "select system_user")"
serial=$(openssl x509 -in ann.crt -noout -serial | cut -d= -f2)
is "in the view" "/C=DE/O=Shop?, Inc./OU=Two/OU=Müller/CN=ann|/O=Shop?, Inc./CN=Root|$(q "user=postgres sslmode=require" "select '0x$serial'::numeric")" "$(q "$(show ann)" "select client_dn, issuer_dn, client_serial from pg_stat_ssl where pid = pg_backend_pid()")"
q "user=postgres sslmode=require" "create extension sslinfo" > /dev/null
is "others' work" "f|<insufficient privilege>||f " "$( (q "user=postgres sslmode=require" "select 'secret', pg_sleep(1)" > /dev/null) & sleep 0.4; q "$(show ann)" "select client_port is not null, query, state, query like '%secret%' from pg_stat_activity where usename = 'postgres'")"
is "sslinfo" "t|t|ann|Root||TLSv1.3 " "$(q "$(show ann)" "select ssl_is_used(), ssl_client_cert_present(), ssl_client_dn_field('commonName'), ssl_issuer_field('CN'), ssl_client_dn_field('ST'), ssl_version()")"
is "sslinfo without one" "t|f|| " "$(q "user=postgres sslmode=require" "select ssl_is_used(), ssl_client_cert_present(), ssl_client_dn(), ssl_client_serial()")"
rules "hostssl all all all cert map=m"
is "a broken map" '*certificate authentication failed*' "$(q "$(show away)")"
sed -i '$d' data/pg_ident.conf
is "by a map" "ann " "$(q "$(show away)")"
is "not in the map" '*certificate authentication failed*' "$(q "$(show ann)")"
rules "hostssl all all all cert map=m clientname=DN"; echo 'm "CN=bob" bob' >> data/pg_ident.conf
is "by the whole name" "bob " "$(q "$(show bob bob)")"
rules "hostssl all all all scram-sha-256 clientcert=verify-full"
is "both" "ann " "$(q "$(show ann) password=x")"
is "only the password" "*connection requires a valid client certificate*" "$(q "user=ann sslmode=require password=x")"
is "only the certificate" "*password*" "$(q "$(show ann) password=y")"
is "another's certificate" "*password authentication failed*" "$(q "$(show bob) password=x")"
rules "hostssl all all all scram-sha-256 clientcert=verify-ca"
is "any certificate" "ann " "$(q "$(show bob) password=x")"
rules "hostssl all all all trust"
# This server as the client.
kill -0 $server; q "user=postgres sslmode=require" "create extension dblink" > /dev/null
rules "hostssl all postgres all trust" "hostssl all all all cert"; cp ann.crt ann.key data/; chmod 600 data/ann.key
link() { q "user=postgres sslmode=require" "select * from dblink('host=127.0.0.1 port=$port dbname=postgres user=ann sslmode=verify-full sslrootcert=root.crt $1', 'select system_user') as t (a text)"; }
is "dblink" "cert:CN=ann,* " "$(link "sslcert=ann.crt sslkey=ann.key")"
is "dblink with the system's certificates" "cert:CN=ann,* " "$(link "sslcert=ann.crt sslkey=ann.key sslrootcert=system")"
is "dblink without a check of them" "*weak sslmode \"require\" may not be used with sslrootcert=system (use \"verify-full\")*" "$(link "sslrootcert=system sslmode=require")"
is "dblink without one" "*connection requires a valid client certificate*" "$(link)"
is "dblink without a key" "*certificate present, but not private key file*" "$(link "sslcert=ann.crt")"
stop
# Lists of revoked certificates.
revoke() { openssl ca -gencrl -crldays 30 -keyfile $1.key -cert $1.crt -out $1.crl 2>> openssl.log || tail -3 openssl.log; }
revoke root; cp root.crl data/; start -c ssl_ca_file=root.crt -c ssl_crl_file=root.crl
is "not revoked" "ann " "$(q "$(show ann)")"
is "no list of the one in between" "*alert unknown ca*" "$(q "$(show bob bob)" | sed 's/bad certificate/unknown ca/')"
openssl ca -revoke ann.crt -keyfile root.key -cert root.crt 2>> openssl.log; revoke root; cp root.crl data/
is "dblink with a list" "cert:CN=ann,* " "$(link "sslcert=ann.crt sslkey=ann.key sslcrl=root.crl")"
q "user=postgres sslmode=require" "select pg_reload_conf()" > /dev/null; sleep 0.2
is "revoked" "*alert certificate revoked*" "$(q "$(show ann)")"
openssl ca -revoke server.crt -keyfile root.key -cert root.crt 2>> openssl.log; revoke root; cp root.crl data/later.crl
is "dblink sees revoked servers" "*certificate revoked*" "$(link "sslcrl=later.crl")"
stop; cp server.crt data/root.crl; start -c ssl_ca_file=root.crt -c ssl_crl_file=root.crl
is "a list that is none" "*could not load SSL certificate revocation list file*" "$(cat log)"
rm data/server.crt; start -c ssl=on; is "TLS that has to be there" '*could not load certificate file "*server.crt": No such file or directory*' "$(cat log)"
[[ $failed == 0 ]] && echo "access: passed" || { echo "access: FAILED"; exit 1; }
