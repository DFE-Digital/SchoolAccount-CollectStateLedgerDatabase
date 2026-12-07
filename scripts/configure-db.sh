#!/bin/bash
# Waits for SQL Server to accept connections, then creates CollectStateLedger if it's missing.
# Flyway can't create the database it connects to, so this runs before it.
set -euo pipefail

readonly SERVER="${MSSQL_SERVER:-host.docker.internal}"
readonly USERNAME="${MSSQL_USER:-sa}"
readonly WAIT_SECONDS="${MSSQL_WAIT_SECONDS:-60}"

if [[ -z "${MSSQL_PASSWORD:-}" ]]; then
    echo "MSSQL_PASSWORD is not set" >&2
    exit 1
fi

SQLCMD=
for candidate in /opt/mssql-tools18/bin/sqlcmd /opt/mssql-tools/bin/sqlcmd; do
    if [[ -x "$candidate" ]]; then
        SQLCMD="$candidate"
        break
    fi
done

if [[ -z "$SQLCMD" ]]; then
    echo "No sqlcmd found" >&2
    exit 1
fi

echo "Waiting for SQL Server on ${SERVER}..."
ready=false
for (( second = 0; second < WAIT_SECONDS; second++ )); do
    if "$SQLCMD" -C -t 1 -S "$SERVER" -U "$USERNAME" -P "$MSSQL_PASSWORD" -Q "SELECT 1" > /dev/null 2>&1; then
        ready=true
        break
    fi
    sleep 1
done

if [[ "$ready" != true ]]; then
    echo "SQL Server on ${SERVER} did not become available within ${WAIT_SECONDS}s" >&2
    exit 1
fi

# Latin1_General_CI_AS, as in iStore, so joins to COLLECTPortal use the same collation.
echo "Creating CollectStateLedger if it's missing"
"$SQLCMD" -C -b -S "$SERVER" -U "$USERNAME" -P "$MSSQL_PASSWORD" -d master -Q "
IF DB_ID(N'CollectStateLedger') IS NULL
    CREATE DATABASE [CollectStateLedger] COLLATE Latin1_General_CI_AS;"
