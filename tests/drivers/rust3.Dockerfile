FROM rust:1-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client libpq-dev
ADD get.sh /
ENV CARGO_PROFILE_DEV_DEBUG=0 CARGO_INCREMENTAL=0
RUN bash /get.sh sea-orm https://github.com/SeaQL/sea-orm 4d5bc59ac380d590fd36becd3c8a38cf5afb05e6 && cd /sea-orm && cargo test --no-run --test '*' --features tests-features,sqlx-postgres,runtime-tokio-native-tls && cargo test --no-run --manifest-path sea-orm-migration/Cargo.toml --test '*' --features sqlx-postgres,runtime-tokio-native-tls
