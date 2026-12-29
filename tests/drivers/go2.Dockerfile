FROM golang:1.25-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client
ADD get.sh /
ENV GOTOOLCHAIN=auto
RUN bash /get.sh bun https://github.com/uptrace/bun 7e1360cb24b924cb47fda97746fd7db6b8102505 && cd /bun/internal/dbtest && go test -c -o dbtest.test .
