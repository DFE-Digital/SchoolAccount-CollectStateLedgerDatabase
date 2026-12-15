# SchoolAccount-CollectStateLedgerDatabase

This repository contains the [Flyway](https://documentation.red-gate.com/fd) migrations and
stored procedure that track COLLECT data return status changes in the `CollectStateLedger`
database.

# Database and Schema

The database `CollectStateLedger` should be available alongside the `COLLECTPortal` database in
iStore.

Flyway can't create the database it connects to, so
[scripts/configure-db.sh](./scripts/configure-db.sh) creates it first if it's missing. It sets the
collation to `Latin1_General_CI_AS` so cross database joins use the same character set.

Everything else is in [flyway/](./flyway):

| Folder                            | Contents                                                       |
|-----------------------------------|----------------------------------------------------------------|
| [migrations](./flyway/migrations) | The tables, each run once in version order                     |
| [repeatable](./flyway/repeatable) | `AddChangedCollectReturnStatus`, re-run whenever it changes    |
| [seed](./flyway/seed)             | Test data, only run when asked for (see below)                 |
| [conf](./flyway/conf)             | Flyway's settings                                              |

### CollectReturnStatus

The table `CollectReturnStatus` follows the existing COLLECT database conventions and contains only
information that can be obtained directly from the iStore `COLLECTPortal` database:

| Column Name      | Type          | Description                   |
|------------------|---------------|-------------------------------|
| Id               | int           | Auto-incrementing primary key |
| SchoolName       | nvarchar(250) | Name of school                |
| LAEStab          | nvarchar(50)  | LAEStab of the organisation   |
| ReturnStatus     | int           | Status of the data return     |
| Errors           | int           | Number of errors on return    |
| Queries          | int           | Number of queries on return   |
| OkdErrorsQueries | int           | Number of resolved issues     |
| Hash             | nvarchar(36)  | Hash of status and counts     |
| UpdatedAt        | datetime      | Time and date row was written |
| DCID             | int           | DataCollection ID             |
| Collection       | nvarchar(128) | DataCollection database name  |
| DataReturnId     | int           | ID of DataReturn row          |

The organisation is identified by the `LAEStab`, as the `UKPRN` is not available within the COLLECT
Portal.

The `Hash` is used to compare current and previous state in the stored procedure.

The Portal convention of using an identity primary key is used in preference to a
[SEQUENCE](https://learn.microsoft.com/en-us/sql/t-sql/statements/create-sequence-transact-sql?view=sql-server-ver17).

Although only the `LAEStab`, `ReturnStatus`, `DCID`, `Errors`, `Queries`, `OKdErrorsQueries`,
`Hash`, and `UpdatedAt` are essential for tracking state, other columns are provided to simplify use
by the consuming service.

At present there are no additional indexes on the table to improve performance.

The following SQL demonstrates running the stored procedure `AddChangedCollectReturnStatus` against
the `SchoolCensus2025_Spring` collection:
```sql
DECLARE @RC int 
EXECUTE @RC = [dbo].[AddChangedCollectReturnStatus] 'SchoolCensus2025_Spring'
```
When running locally this updates 22,000 rows in 0.35 seconds.

### CollectionDates

The table `CollectionDates` adapts data obtained from the `DataCollection` table within the iStore `CollectPortal` database:

| Column Name      | Type               | Description                                               |
|------------------|---------------     |-----------------------------------------------------------|
| Id               | int                | Auto-incrementing primary key                             |
| Collection       | nvarchar(128)      | DataCollection database name                              |
| DCID             | int                | DataCollection ID                                         |
| OpenDate         | datetimeoffset(3)  | Date and time when the collection opens at UK local time  |
| DueDate          | datetimeoffset(3)  | Date and time when the collection is due at UK local time |
| CloseDate        | datetimeoffset(3)  | Date and time when the collection closes at UK local time |

The `OpenDate`, `DueDate` and `CloseDate` columns are set to Europe/London time in the `CollectionDates` table to 
account for British Summer Time.

The Portal convention of using an identity primary key is used in preference to a
[SEQUENCE](https://learn.microsoft.com/en-us/sql/t-sql/statements/create-sequence-transact-sql?view=sql-server-ver17).

The following SQL demonstrates running the stored procedure `AddCollectionDates` against
the `SchoolCensus2025_Spring` collection:
```sql
DECLARE @RC int 
EXECUTE @RC = [dbo].[AddCollectionDates] 'SchoolCensus2025_Spring'
```
When running locally it will try to find that specific collection from within the `CollectPortal.DataCollection`
table and if found check the `OpenDate`, `DueDate` and `CloseDate` columns for nulls. Once found it will either insert a
new row into the `CollectStateLedger.CollectionDates` table with the found collection's data or update the dates of an
existing row if that collection exists.

## Changing the schema

Add a new versioned migration to `flyway/migrations`, for example
`V1.2.0__add_example_table.sql`. Don't edit one that has already run, as Flyway checks
them against what it applied. To change a stored procedure, edit its file in `flyway/repeatable`
and Flyway re-runs it.

A database whose tables were made by the old `sql/` scripts has no Flyway history. The first run
against it starts the history at version 0, then runs `V1.0.0` and `V1.1.0`, which skip tables that
already exist.

# Local development

## Running the ledger on its own

[docker-compose.yml](./docker-compose.yml) builds an image of SQL Server that runs the migrations
when it starts, and brings it up:
```
docker compose up --build --wait
```

It publishes on port `14330` rather than `1433`, so it does not collide with the SQL Server that
[SchoolAccount-LocalDevTools](https://github.com/DFE-Digital/SchoolAccount-LocalDevTools) runs.
Override it with `LEDGER_DATABASE_PORT`.

The image contains no `COLLECTPortal`, so the stored procedures are created but have nothing to read.
This is for consumers that only read the ledger, and it is what the build workflow publishes to
GHCR. It reports healthy once the migrations have run.

### Test data

The tables start empty. Set `SEED_TEST_DATA=true` to fill them with test data as well:
```
SEED_TEST_DATA=true docker compose up --build --wait
```

The data is taken from real ledger rows (school names and LAEStabs are public data), with
`UpdatedAt` set relative to when it runs:

- **SchoolCensus2026_Autumn**: about 200 schools at their final status, plus 13 with a full status
  history. These are real Spring 2025 rows moved to this census under a made-up DCID (1205).
- **SchoolCensus2027_Spring**: 74 schools at earlier stages. Its DCID (1206) and DataReturnIDs are
  made up.
- **DfE Sign-in test schools**: the 15 establishments developers' accounts are linked to in the DfE
  Sign-in test environment, each at a different Spring 2027 status.
- **RegisteredUsers** for the schools with a history, with made-up `example.com` addresses, and a
  `JobStatus` row for `collect-notifications-local` from a day ago.

A school that already has rows for a census is skipped, so restarting adds nothing. To start again
from clean data, run `docker compose down --volumes`.

## Applying the migrations to a server you already have

[docker-compose.apply.yml](./docker-compose.apply.yml) creates the database if it's missing, then
runs the migrations with Flyway, against a server that
is already running on the standard SQL server port of `1433`. That is the one to use alongside
`COLLECTPortal`, since it is the only setup where the stored procedure can actually run.

The default SQL user and password are set to the standard School Account development SQL
credentials. These may be overridden by adding a `.env` file to the project root with the following
contents, substituting `db-user` and `my-db-password` with the required values:
```
MSSQL_USER=my-db-user
MSSQL_PASSWORD=my-db-password
```

Executing the following command from the project root will run the migrations. Run it again after
pulling new ones. It doesn't add the test data.
```
docker compose -f docker-compose.apply.yml up
```

# Further Information

A [SchoolAccount-LocalDevTools](https://github.com/DFE-Digital/SchoolAccount-LocalDevTools) project
is available that allows a developer to run a local copy of the `COLLECTPortal` database from a
backup.

The stored procedure has been thoroughly tested using the above by simulating updates in a local
copy of the database and verifying changes are detected.

The following SQL may be used to manually update a row in the Portal Database for testing purposes.

This example updates the status and counts for LAEstab `8162009` and collection
`SchoolCensus2025_Spring`.

```sql
DECLARE @LAEStab [nvarchar] (50) = '8612009'
DECLARE @CensusName [nvarchar] (128) = 'SchoolCensus2025_Spring'
DECLARE @Status [int] = 7
DECLARE @HighErrors [int] = 4
DECLARE @LowErrors [int] = 5
DECLARE @OKErrors [int] = 6
    
UPDATE dr
SET 
  DRStatus = @Status, 
  HighErrors = @HighErrors,
  LowErrors = @LowErrors,
  OKErrors = @OKErrors
FROM COLLECTPortal.dbo.DataReturn dr
INNER JOIN COLLECTPortal.dbo.OrganisationRole orol
    ON dr.SourceOrganisationRoleID = orol.OrganisationRoleID
INNER JOIN COLLECTPortal.dbo.Organisation o
    ON orol.OrganisationID = o.OrganisationID
INNER JOIN CollectPortal.dbo.OrganisationRole orol2
    ON dr.AgentOrganisationRoleID = orol2.OrganisationRoleID
INNER JOIN COLLECTPortal.dbo.Organisation o2
    ON orol2.OrganisationID = o2.OrganisationID
INNER JOIN COLLECTPortal.dbo.DataCollection dc
    ON dc.DCID = dr.DCID
WHERE o.OrganisationNativeID = @Laestab
AND dc.DCBladeSQLDatabase = @CensusName
```

The following query will return the ledger records, including current and previous status for a
particular LAEStab and Collection:
```sql
DECLARE @LAEStab [nvarchar] (50) = '8612009'
DECLARE @CensusName [nvarchar] (128) = 'SchoolCensus2025_Spring'
    
SELECT [SchoolName]
      ,[LAEStab]
      ,[ReturnStatusCode]
      ,LAG([ReturnStatusCode]) OVER (ORDER BY [UpdatedAt] ASC) AS [PreviousReturnStatusCode]
      ,[Errors]
      ,[Queries]
      ,[OkdErrorsQueries]
      ,[Hash]
      ,[UpdatedAt]
      ,[Collection]
      ,[DCID]
FROM [CollectStateLedger].[dbo].[CollectReturnStatus]
WHERE LAEStab = @LAEStab AND [Collection] = @CensusName
ORDER BY UpdatedAt DESC
```