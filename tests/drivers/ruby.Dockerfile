FROM ruby:3.4-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client libpq-dev libvips-dev libsqlite3-dev default-libmysqlclient-dev git
ADD get.sh /
RUN bash /get.sh rails https://github.com/rails/rails 52d07571159571db4db095c050bf851d276dbed6 && cd /rails && bundle install -j4
