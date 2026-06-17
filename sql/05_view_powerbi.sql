/* ============================================================================
   05 - Views de apoio para o Power BI.
============================================================================ */

USE IntradayDW;
GO

CREATE OR ALTER VIEW dbo.vw_IntradaySplit AS
SELECT
    f.DataRef, f.IntervaloInicio, f.IntervaloMin,
    CAST(f.IntervaloInicio AS TIME) AS HoraIntervalo,
    sv.Nome AS Servidor, sk.Split, sk.SkillNome, sk.Segmento,
    f.Recebidas, f.Atendidas, f.AtendidasNs, f.Abandonadas, f.AbandonadasNs,
    f.Transferencia, f.FaladoSeg, f.AcwSeg, f.EsperaSeg,
    fc.RecebidasPrev, fc.NsPrev, fc.TmaPrevSeg
FROM fact.SplitIntervalo f
JOIN dim.Skill    sk ON sk.SkillId    = f.SkillId
JOIN dim.Servidor sv ON sv.ServidorId = f.ServidorId
LEFT JOIN fact.Forecast fc ON fc.SkillId = f.SkillId AND fc.IntervaloInicio = f.IntervaloInicio;
GO

CREATE OR ALTER VIEW dbo.vw_IntradayAgenteTempo AS
SELECT
    t.DataRef, t.IntervaloInicio, CAST(t.IntervaloInicio AS TIME) AS HoraIntervalo,
    sv.Nome AS Servidor, ag.LogId, ag.Extension,
    t.TempoLogadoSeg, t.TempoPausaSeg, t.PausaLancheSeg, t.PausaDescansoSeg, t.TempoDispSeg
FROM fact.AgenteTempo t
JOIN dim.Agente   ag ON ag.AgenteId   = t.AgenteId
JOIN dim.Servidor sv ON sv.ServidorId = t.ServidorId;
GO
