-- Each table is only created if it's missing, so this also runs against a database whose tables
-- were made by the sql/tables.sql script this replaced, and records it as migrated.

IF OBJECT_ID('dbo.CollectReturnStatus', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CollectReturnStatus
    (
        [Id]               [int] IDENTITY (1,1) PRIMARY KEY,
        [SchoolName]       [nvarchar](250) NOT NULL,
        [LAEStab]          [nvarchar](50)  NOT NULL,
        [ReturnStatusCode] [int]           NOT NULL,
        [Errors]           [int]           NULL,
        [Queries]          [int]           NULL,
        [OkdErrorsQueries] [int]           NULL,
        [Hash]             [nvarchar](36)  NOT NULL,
        [UpdatedAt]        [datetime]      NOT NULL,
        [DCID]             [int]           NOT NULL,
        [Collection]       [nvarchar](128) NOT NULL,
        [DataReturnID]     [int]           NOT NULL
    );
END;

IF OBJECT_ID('dbo.RegisteredUsers', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.RegisteredUsers
    (
        [Id]      [int] IDENTITY (1,1) PRIMARY KEY,
        [LAEStab] [nvarchar](50)  NOT NULL,
        [Email]   [nvarchar](250) NOT NULL
    );
END;

IF OBJECT_ID('dbo.JobStatus', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.JobStatus
    (
        [Id]      [int] IDENTITY (1,1) PRIMARY KEY,
        [Name]    [nvarchar](50) NOT NULL,
        [LastRun] [datetime]     NULL
    );
END;
