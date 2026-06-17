/* ============================================================================
   10 - (OPCIONAL / DEMONSTRACAO) Popular fact.Forecast a partir do historico.

   Visto que a API Airtable estava com a cota mensal esgotada (ver sql/LIMITACAO_AIRTABLE.md).
   Este script gera uma PREVISAO-BASE sintetica apenas para que os graficos
   "Forecast x Real" do Power BI tenham dados para demonstracao:

     - RecebidasPrev = media de Recebidas por skill no mesmo horario do dia
     - NsPrev        = 90% (meta de nivel de servico padrao)
     - TmaPrevSeg    = media historica do TMA por skill no mesmo horario

============================================================================ */

USE IntradayDW;
GO

TRUNCATE TABLE fact.Forecast;
GO

;WITH media_horario AS (
    SELECT
        SkillId,
        CAST(IntervaloInicio AS TIME) AS Hora,
        AVG(CAST(Recebidas AS DECIMAL(10,2)))                         AS RecebidasMed,
        AVG(CASE WHEN Atendidas > 0
                 THEN CAST(FaladoSeg AS DECIMAL(10,2)) / Atendidas END) AS TmaMed
    FROM fact.SplitIntervalo
    GROUP BY SkillId, CAST(IntervaloInicio AS TIME)
)
INSERT INTO fact.Forecast (SkillId, DataRef, IntervaloInicio, RecebidasPrev, NsPrev, TmaPrevSeg)
SELECT
    f.SkillId,
    f.DataRef,
    f.IntervaloInicio,
    CAST(ROUND(m.RecebidasMed, 0) AS INT)        AS RecebidasPrev,
    90.00                                        AS NsPrev,
    CAST(ROUND(ISNULL(m.TmaMed, 0), 2) AS DECIMAL(10,2)) AS TmaPrevSeg
FROM fact.SplitIntervalo f
JOIN media_horario m
  ON m.SkillId = f.SkillId AND m.Hora = CAST(f.IntervaloInicio AS TIME);
GO

SELECT 'fact.Forecast' AS Tabela, COUNT(*) AS Linhas FROM fact.Forecast;
GO
