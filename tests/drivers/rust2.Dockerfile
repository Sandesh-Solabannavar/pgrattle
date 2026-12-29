FROM rust:1-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client libpq-dev
ADD get.sh /
RUN bash /get.sh diesel https://github.com/diesel-rs/diesel 7002bf31addd707e7ce82d40f3ac4c93aa5ef608
RUN cd /diesel/diesel_tests && cargo test --no-run --no-default-features --features "postgres"
RUN bash /get.sh sqlx https://github.com/launchbadge/sqlx b6cd9bcb7ec40076b9910ec3f99a458332491d57
RUN cd /sqlx && cargo test --no-run --no-default-features --features any,postgres,macros,migrate,_unstable-all-types,runtime-tokio --test postgres --test postgres-types && cargo fetch
