USE
    [CollectStateLedger];
GO

CREATE OR ALTER PROCEDURE AddChangedCollectReturnStatus @DCBladeSQLDatabase NVARCHAR(128)
AS
BEGIN
    SET
        NOCOUNT ON;

    DECLARE
        @DCID INT

    SELECT @DCID = DCID
    FROM COLLECTPortal.dbo.DataCollection
    WHERE DCBladeSQLDatabase = @DCBladeSQLDatabase
    IF @DCID IS NULL
        BEGIN
            PRINT
                'No DataCollection record found for census: ' + ISNULL(@DCBladeSQLDatabase, 'NULL')
            RETURN
        END

-- Only insert rows where the hash is different from the last updated row or where no existing row exists
    INSERT INTO CollectStateLedger.dbo.CollectReturnStatus
    (SchoolName,
     LAEStab,
     ReturnStatusCode,
     Errors,
     Queries,
     OkdErrorsQueries,
     Hash,
     UpdatedAt,
     Collection,
     DCID,
     DataReturnID)
    SELECT src.SchoolName,
           src.LAEStab,
           src.ReturnStatusCode,
           src.Errors,
           src.Queries,
           src.OkdErrorsQueries,
           src.Hash,
           src.UpdatedAt,
           @DCBladeSQLDatabase as Collection,
           src.DCID,
           src.DataReturnID
    FROM (
             -- Calculate the current values
             SELECT o.OrganisationName          AS SchoolName,
                    o.OrganisationNativeID      AS LAEStab,
                    dr.DRStatus                 AS ReturnStatusCode,
                    dr.HighErrors               AS Errors,
                    dr.LowErrors                AS Queries,
                    dr.OKErrors                 AS OkdErrorsQueries,
                    CONVERT(VARCHAR(32), HASHBYTES('MD5',
                                                   CONCAT(CAST(dr.DRStatus AS VARCHAR), '|',
                                                          CAST(dr.HighErrors AS VARCHAR), '|',
                                                          CAST(dr.LowErrors AS VARCHAR), '|',
                                                          CAST(dr.OKErrors AS VARCHAR))), 2) AS Hash,
                    GETDATE()                   AS UpdatedAt,
                    @DCID                       AS DCID,
                    dr.DataReturnID
             FROM COLLECTPortal.dbo.Organisation o
                      INNER JOIN COLLECTPortal.dbo.OrganisationRole orol
                                 ON orol.OrganisationID = o.OrganisationID
                      INNER JOIN COLLECTPortal.dbo.DataReturn dr
                                 ON dr.SourceOrganisationRoleID = orol.OrganisationRoleID
                      INNER JOIN COLLECTPortal.dbo.OrganisationRole orol2
                                 ON dr.AgentOrganisationRoleID = orol2.OrganisationRoleID
                      INNER JOIN COLLECTPortal.dbo.Organisation o2
                                 ON orol2.OrganisationID = o2.OrganisationID
             WHERE dr.DCID = @DCID) AS src
             LEFT JOIN
         (
             -- Get ONLY the latest row's hash for each LAEStab and DCID
             SELECT LAEStab,
                    DCID,
                    Hash,
                    UpdatedAt,
                    ROW_NUMBER() OVER (
                        PARTITION BY LAEStab, DCID
                        ORDER BY UpdatedAt DESC, ID DESC
                        ) AS rn
             FROM CollectStateLedger.dbo.CollectReturnStatus
             WHERE DCID = @DCID) AS tgt
         ON tgt.LAEStab = src.LAEStab
             AND tgt.DCID = src.DCID
             AND tgt.rn = 1 -- Only the most recent row
    WHERE tgt.LAEStab IS NULL -- No existing row exists
       OR tgt.Hash <> src.Hash -- Hash differs from the latest row
END
GO

CREATE OR ALTER PROCEDURE dbo.AddCollectionDates @DCBladeSQLDatabase NVARCHAR(128)
AS
BEGIN
    SET
        NOCOUNT ON;
    SET
        XACT_ABORT ON;

    DECLARE
        @DCID INT,
        @OpenDate DATETIMEOFFSET(3),
        @DueDate DATETIMEOFFSET(3),
        @CloseDate DATETIMEOFFSET(3),
        @ScheduledOpenDate DATETIMEOFFSET(3);

    -- Source dates are stored as UK local time; attach the London offset (GMT/BST).
    SELECT @DCID = DCID,
           @OpenDate = DCOpenDate AT TIME ZONE 'GMT Standard Time',
           @DueDate = DCDueDate AT TIME ZONE 'GMT Standard Time',
           @CloseDate = DCCloseDate AT TIME ZONE 'GMT Standard Time'
    FROM COLLECTPortal.dbo.DataCollection
    WHERE DCBladeSQLDatabase = @DCBladeSQLDatabase;

    IF
        @DCID IS NULL
        BEGIN
            PRINT
                'No DataCollection record found for census: ' + ISNULL(@DCBladeSQLDatabase, 'NULL');
            RETURN;
        END

    -- Prefer the open date from DCScheduledToOpen when that table exists.
    -- Where the table doesn't exist, SQL Server's deferred name resolution
    -- lets the procedure be created anyway, and the SELECT below is only compiled if this
    -- branch runs, so it falls back to the DataCollection open date without an error.
    -- If the table exists but has no row for this DCID, the DataCollection date is kept.
    IF
        OBJECT_ID(N'COLLECTPortal.dbo.DCScheduledToOpen', N'U') IS NOT NULL
        BEGIN
            SELECT TOP (1) @ScheduledOpenDate = s.DateToOpen AT TIME ZONE 'GMT Standard Time'
            FROM COLLECTPortal.dbo.DCScheduledToOpen AS s
            WHERE s.DCID = @DCID
            ORDER BY s.DateToOpen DESC;

            IF
                @ScheduledOpenDate IS NOT NULL
                SET @OpenDate = @ScheduledOpenDate;
        END

    IF
        @OpenDate IS NULL OR @DueDate IS NULL OR @CloseDate IS NULL
        BEGIN
            PRINT
                'Skipped collection ' + @DCBladeSQLDatabase
                    + ' as one or more of OpenDate/DueDate/CloseDate is NULL';
            RETURN;
        END

    -- Insert this collection if it isn't in CollectionDates yet (matched on DCID);
    -- update it only when the name or any date has changed.
    MERGE CollectStateLedger.dbo.CollectionDates WITH (HOLDLOCK) AS t
    USING (SELECT @DCID               AS DCID,
                  @DCBladeSQLDatabase AS Collection,
                  @OpenDate           AS OpenDate,
                  @DueDate            AS DueDate,
                  @CloseDate          AS CloseDate) AS src
    ON t.DCID = src.DCID
    WHEN MATCHED AND EXISTS (SELECT src.Collection, src.OpenDate, src.DueDate, src.CloseDate
                             EXCEPT
                             SELECT t.Collection, t.OpenDate, t.DueDate, t.CloseDate)
        THEN
        UPDATE
        SET OpenDate   = src.OpenDate,
            DueDate    = src.DueDate,
            CloseDate  = src.CloseDate
    WHEN NOT MATCHED BY TARGET
        THEN
        INSERT (Collection, DCID, OpenDate, DueDate, CloseDate)
        VALUES (src.Collection, src.DCID, src.OpenDate, src.DueDate, src.CloseDate);
END;
GO