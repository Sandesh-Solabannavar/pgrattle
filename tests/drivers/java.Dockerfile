FROM eclipse-temurin:21-jdk
RUN apt-get update && apt-get install -y git postgresql-client
ADD get.sh /
# Two tests that need no database, so that all that they need is here later.
RUN bash /get.sh pgjdbc https://github.com/pgjdbc/pgjdbc 9a5492d99ce43507e318ce4bb56030f74b773d48 && cd /pgjdbc && ./gradlew --no-daemon :postgresql:testClasses && ./gradlew --no-daemon :postgresql:test --tests '*OidToStringTest*' --tests '*PGobjectTest*'
