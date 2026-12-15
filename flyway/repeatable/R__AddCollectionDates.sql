-- Reads COLLECTPortal by its three-part name, so it's created on a server without COLLECTPortal
-- but only has something to read on one that has both databases.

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
        @CloseDate DATETIMEOFFSET(3);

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
