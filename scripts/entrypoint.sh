#!/bin/bash
# Container entrypoint. Starts SQL Server, creates the database, runs Flyway, then stays in the
# foreground. The health check only passes once the marker file exists, so anything waiting on the
# container gets a database with the tables already in it.
set -euo pipefail

readonly READY_FILE=/tmp/schema-applied

# A restarted container keeps its /tmp, so clear the marker until Flyway has run again.
rm -f "$READY_FILE"

if [[ -z "${MSSQL_SA_PASSWORD:-}" ]]; then
    echo "MSSQL_SA_PASSWORD is not set" >&2
    exit 1
fi

/opt/mssql/bin/sqlservr &
readonly SQLSERVR_PID=$!

trap 'kill -TERM "$SQLSERVR_PID" 2>/dev/null || true' TERM INT

MSSQL_SERVER=localhost \
MSSQL_USER=sa \
MSSQL_PASSWORD="$MSSQL_SA_PASSWORD" \
MSSQL_WAIT_SECONDS="${SCHEMA_WAIT_SECONDS:-180}" \
    /schema/scripts/configure-db.sh

# SEED_TEST_DATA=true also runs the test data in /flyway/seed after the migrations. It's off by
# default, so consumers get empty tables.
flyway_args=(-configFiles=/flyway/conf/flyway.toml)
if [[ "${SEED_TEST_DATA:-false}" == true ]]; then
    flyway_args+=(-callbackLocations=filesystem:/flyway/seed)
fi

FLYWAY_URL="jdbc:sqlserver://localhost:1433;databaseName=CollectStateLedger;encrypt=true;trustServerCertificate=true" \
FLYWAY_USER=sa \
FLYWAY_PASSWORD="$MSSQL_SA_PASSWORD" \
    /opt/flyway/flyway "${flyway_args[@]}" migrate

touch "$READY_FILE"

wait "$SQLSERVR_PID"
