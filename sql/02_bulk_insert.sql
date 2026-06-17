/* ============================================================================
   02 - Carga eficiente dos CSVs via BULK INSERT, com controle de erros.
============================================================================ */

USE IntradayDW;
GO

CREATE OR ALTER PROCEDURE etl.usp_BulkLoad_File
    @Tabela    SYSNAME,        -- ex.: stg.HSPLIT
    @Caminho   NVARCHAR(400),  -- caminho completo do .csv
    @Truncate  BIT = 1         -- 1 = limpa a tabela antes de carregar
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @LogId INT, @sql NVARCHAR(MAX), @linhas INT = NULL;

    INSERT INTO etl.ImportLog (Tabela, Arquivo, Status)
    VALUES (@Tabela, @Caminho, 'INICIO');
    SET @LogId = SCOPE_IDENTITY();

    BEGIN TRY
        IF @Truncate = 1
            EXEC('TRUNCATE TABLE ' + @Tabela);

        SET @sql = N'
            BULK INSERT ' + @Tabela + N'
            FROM ''' + @Caminho + N'''
            WITH (
                FORMAT          = ''CSV'',
                FIRSTROW        = 2,
                CODEPAGE        = ''65001'',
                FIELDTERMINATOR = '';'',
                ROWTERMINATOR   = ''0x0a'',
                TABLOCK,
                MAXERRORS       = 0
            );';
        EXEC sp_executesql @sql;

        SET @sql = N'SELECT @c = COUNT(*) FROM ' + @Tabela;
        EXEC sp_executesql @sql, N'@c INT OUTPUT', @c = @linhas OUTPUT;

        UPDATE etl.ImportLog
        SET Status = 'SUCESSO', LinhasCarreg = @linhas, FimEm = SYSDATETIME()
        WHERE LogId = @LogId;
    END TRY
    BEGIN CATCH
        UPDATE etl.ImportLog
        SET Status = 'ERRO', Mensagem = ERROR_MESSAGE(), FimEm = SYSDATETIME()
        WHERE LogId = @LogId;
        -- Nao re-lanca: permite que o lote continue carregando os demais arquivos
        PRINT 'ERRO ao carregar ' + @Caminho + ': ' + ERROR_MESSAGE();
    END CATCH
END
GO


CREATE OR ALTER PROCEDURE etl.usp_LoadAll
    @PastaCsv  NVARCHAR(400),              -- ex.: C:\...\Prova_Paulo_Junior\data\csv\
    @DataIni   DATE,
    @DataFim   DATE
AS
BEGIN
    SET NOCOUNT ON;

    IF RIGHT(@PastaCsv, 1) NOT IN ('\', '/')
        SET @PastaCsv = @PastaCsv + '\';

    DECLARE @d DATE = @DataIni, @ds CHAR(10), @arq NVARCHAR(400), @trunc BIT;

    WHILE @d <= @DataFim
    BEGIN
        SET @ds = CONVERT(CHAR(10), @d, 23);             -- YYYY-MM-DD
        SET @trunc = CASE WHEN @d = @DataIni THEN 1 ELSE 0 END;  -- limpa so no 1o dia

        -- HSPLIT do dia (acrescenta no staging; trunca apenas no primeiro dia)
        SET @arq = @PastaCsv + 'HSPLIT_' + @ds + '.csv';
        EXEC etl.usp_BulkLoad_File @Tabela = 'stg.HSPLIT', @Caminho = @arq, @Truncate = @trunc;

        -- HAGENT do dia
        SET @arq = @PastaCsv + 'HAGENT_' + @ds + '.csv';
        EXEC etl.usp_BulkLoad_File @Tabela = 'stg.HAGENT', @Caminho = @arq, @Truncate = @trunc;

        SET @d = DATEADD(DAY, 1, @d);
    END

    -- Arquivos unicos do Airtable (descomente quando os CSVs existirem)
    -- EXEC etl.usp_BulkLoad_File 'stg.DEPARA_SKILL', @PastaCsv + 'DEPARA_SKILL.csv', 1;
    -- EXEC etl.usp_BulkLoad_File 'stg.FORECAST',     @PastaCsv + 'FORECAST.csv',     1;

    -- Resumo da carga
    SELECT Tabela, Status, COUNT(*) AS Arquivos, SUM(LinhasCarreg) AS Linhas
    FROM etl.ImportLog
    WHERE InicioEm >= CAST(CAST(GETDATE() AS DATE) AS DATETIME2)
    GROUP BY Tabela, Status
    ORDER BY Tabela, Status;
END
GO
