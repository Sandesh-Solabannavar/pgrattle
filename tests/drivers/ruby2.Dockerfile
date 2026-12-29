FROM ruby:3.4-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client libpq-dev
ADD get.sh /
RUN bash /get.sh sequel https://github.com/jeremyevans/sequel d9fad0e052797812c363679886ebb59eae64ba8c && gem install pg sequel_pg minitest minitest-hooks minitest-global_expectations tzinfo bigdecimal
