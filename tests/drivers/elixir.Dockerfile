FROM elixir:1.19-otp-28
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client git
ADD get.sh /
ENV MIX_ENV=test
RUN mix local.hex --force && mix local.rebar --force
RUN bash /get.sh postgrex https://github.com/elixir-ecto/postgrex d72b1514bf332e9bd0c2f236b26b6e1e72e53100 && cd /postgrex && mix deps.get && mix compile
RUN bash /get.sh ecto_sql https://github.com/elixir-ecto/ecto_sql e131b2c3de02a0438fca54b249304e4b175e5fa8 && cd /ecto_sql && mix deps.get && ECTO_ADAPTER=pg mix compile
