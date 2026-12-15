IF NOT EXISTS (SELECT 1 FROM dbo.JobStatus WHERE Name = N'collect-notifications-local')
    INSERT INTO dbo.JobStatus (Name, LastRun)
    VALUES (N'collect-notifications-local', DATEADD(DAY, -1, GETUTCDATE()));
