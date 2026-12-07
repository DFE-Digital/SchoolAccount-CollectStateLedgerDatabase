# Flyway and the Java it runs on are copied from the official image, pinned so local and CI builds
# match. Flyway is copied whole, as it fails to start without its other drivers.
#
# SQL Server only comes for linux/amd64, so both stages are pinned to it. Otherwise a build on an
# arm64 machine copies arm64 Java into the amd64 image, and Flyway can't start.
ARG FLYWAY_VERSION=13.13.0

FROM --platform=linux/amd64 flyway/flyway:${FLYWAY_VERSION} AS flyway

FROM --platform=linux/amd64 mcr.microsoft.com/mssql/server:2022-latest

USER root

COPY --from=flyway /opt/java/openjdk /opt/java/openjdk
COPY --from=flyway /flyway /opt/flyway

COPY flyway/ /flyway/
COPY scripts/ /schema/scripts/

RUN chmod +x /schema/scripts/*.sh && chown -R mssql:root /schema /flyway

USER mssql

# MSSQL_SA_PASSWORD is deliberately not defaulted here: the image is public and the
# entrypoint fails with a clear message when it is missing.
ENV ACCEPT_EULA=Y \
    MSSQL_PID=Developer \
    JAVA_HOME=/opt/java/openjdk

EXPOSE 1433

HEALTHCHECK --interval=10s --timeout=5s --start-period=20s --retries=30 \
    CMD /bin/bash -c '[ -f /tmp/schema-applied ] && /opt/mssql-tools18/bin/sqlcmd -C -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -d CollectStateLedger -Q "SELECT 1" > /dev/null'

ENTRYPOINT ["/schema/scripts/entrypoint.sh"]
