FROM golang:1.25-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client socat
ADD get.sh /
# The tests are compiled here, as there is no network later. Those without a database fail.
RUN bash /get.sh pgx https://github.com/jackc/pgx f983d5bc589a32568a647b1360d92a338dfceb82 && cd /pgx && go mod download && go test -run NONE ./...
RUN bash /get.sh pq https://github.com/lib/pq dacfa4e7fd9a87430002d8409e7ba160d3daaa38 && cd /pq && go mod download && { go test -run NONE ./... || true; }
RUN bash /get.sh gorm https://github.com/go-gorm/gorm 1d6ce99528060be18a42be09aca8d39efcb47f28 && cd /gorm/tests && go mod tidy && go test -run NONE -c -o /gorm/tests/gorm.test .
