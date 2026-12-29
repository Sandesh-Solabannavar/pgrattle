FROM eclipse-temurin:25-jdk
RUN apt-get update && apt-get install -y git postgresql-client
ADD get.sh /
RUN bash /get.sh hibernate https://github.com/hibernate/hibernate-orm 6fcc531bff7a89f0f15e56e28ee01d3c183b710f
RUN cd /hibernate && ./gradlew --no-daemon :hibernate-core:testClasses -x javadoc
# Those of one class are run without a server, which fails, so that all that the tests need is here later.
RUN cd /hibernate && ./gradlew --no-daemon -Pdb=pgsql :hibernate-core:test --tests '*StringHelperTest*' || true
