/* ============================================================================
   09 - Orquestracao da carga + tratamento (executar apos criar objetos 00-05).
============================================================================ */

USE IntradayDW;
GO

DECLARE @PastaCsv NVARCHAR(400) = N'C:\Users\saoroque\Downloads\Prova_Paulo_Junior\data\csv';

-- 1) Carga bruta (BULK INSERT) de todos os dias disponiveis
EXEC etl.usp_LoadAll
     @PastaCsv = @PastaCsv,
     @DataIni  = '2024-08-01',
     @DataFim  = '2024-08-30';

-- 2) Tratamento + carga do modelo dimensional + indicadores
EXEC etl.usp_Tratamento;

-- 3) Conferencia rapida
SELECT TOP 20 * FROM dbo.vw_IntradaySplit ORDER BY IntervaloInicio, Split;
SELECT * FROM etl.ImportLog ORDER BY LogId DESC;
GO
