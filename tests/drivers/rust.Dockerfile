FROM rust:1-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client socat
ADD get.sh /
RUN bash /get.sh rust-postgres https://github.com/rust-postgres/rust-postgres fba8a4ba40e3bda6cdee5b821c7ebc4e4e5e5d33 && cd /rust-postgres && cargo test --no-run --all
