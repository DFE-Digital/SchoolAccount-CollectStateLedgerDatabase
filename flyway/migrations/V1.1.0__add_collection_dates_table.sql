-- Only created if it's missing, so this also runs against a database whose CollectionDates table
-- was made by the sql/tables.sql script that Flyway replaced, and records it as migrated.

IF OBJECT_ID('dbo.CollectionDates', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CollectionDates
    (
        [Id]         [int] IDENTITY (1,1) PRIMARY KEY,
        [Collection] [nvarchar](128)     NOT NULL,
        [DCID]       [int]               NOT NULL,
        [OpenDate]   [datetimeoffset](3) NOT NULL,
        [DueDate]    [datetimeoffset](3) NOT NULL,
        [CloseDate]  [datetimeoffset](3) NOT NULL
    );

    CREATE UNIQUE INDEX UX_CollectionDates_DCID
        ON dbo.CollectionDates (DCID);

    CREATE UNIQUE INDEX UX_CollectionDates_Collection
        ON dbo.CollectionDates (Collection);
END;
