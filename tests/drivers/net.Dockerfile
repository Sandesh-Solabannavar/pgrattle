FROM mcr.microsoft.com/dotnet/sdk:11.0
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client git
ADD get.sh /
RUN bash /get.sh npgsql https://github.com/npgsql/npgsql 4d174200ed48e3e3ab16419dbf84dd655da59de6 && cd /npgsql && dotnet build -c Release -p:NuGetAudit=false test/Npgsql.Tests
RUN bash /get.sh efcore https://github.com/npgsql/efcore.pg fd3674f72e848a597fe2c0273cfffb925572190c && cd /efcore && rm global.json && dotnet build -c Release -p:NuGetAudit=false test/EFCore.PG.FunctionalTests
