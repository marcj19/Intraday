/* ============================================================================
   04 - Procedure de tratamento e carga do modelo dimensional.
============================================================================ */

USE IntradayDW;
GO

CREATE OR ALTER PROCEDURE etl.usp_Tratamento
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        /* ---------- 1) DIM SERVIDOR ---------- */
        ;WITH servidores AS (
            SELECT LTRIM(RTRIM(SERVIDOR)) AS Nome FROM stg.HSPLIT
            WHERE NULLIF(LTRIM(RTRIM(SERVIDOR)),'') IS NOT NULL
            UNION
            SELECT LTRIM(RTRIM(SERVIDOR)) FROM stg.HAGENT
            WHERE NULLIF(LTRIM(RTRIM(SERVIDOR)),'') IS NOT NULL
        )
        MERGE dim.Servidor AS d
        USING servidores AS s ON d.Nome = s.Nome
        WHEN NOT MATCHED THEN INSERT (Nome) VALUES (s.Nome);

        /* ---------- 2) DIM SKILL ---------- */
        ;WITH skills AS (
            SELECT DISTINCT TRY_CONVERT(INT,acd) Acd, TRY_CONVERT(INT,split) Split
            FROM stg.HSPLIT WHERE TRY_CONVERT(INT,acd) IS NOT NULL AND TRY_CONVERT(INT,split) IS NOT NULL
            UNION
            SELECT DISTINCT TRY_CONVERT(INT,acd), TRY_CONVERT(INT,split)
            FROM stg.HAGENT WHERE TRY_CONVERT(INT,acd) IS NOT NULL AND TRY_CONVERT(INT,split) IS NOT NULL
        )
        MERGE dim.Skill AS d
        USING skills AS s ON d.Acd = s.Acd AND d.Split = s.Split
        WHEN NOT MATCHED THEN INSERT (Acd, Split) VALUES (s.Acd, s.Split);

        IF EXISTS (SELECT 1 FROM stg.DEPARA_SKILL)
            UPDATE d SET d.SkillNome = dp.skill_nome, d.Segmento = dp.segmento, d.Descricao = dp.descricao
            FROM dim.Skill d JOIN stg.DEPARA_SKILL dp ON d.Split = TRY_CONVERT(INT, dp.split);

        /* ---------- 3) DIM AGENTE ---------- */
        ;WITH agentes AS (
            SELECT logid_n, MAX(extension) extension, MAX(locid_n) loc_id
            FROM (SELECT TRY_CONVERT(BIGINT,logid) logid_n, LTRIM(RTRIM(extension)) extension,
                         TRY_CONVERT(INT,loc_id) locid_n
                  FROM stg.HAGENT WHERE TRY_CONVERT(BIGINT,logid) IS NOT NULL) x
            GROUP BY logid_n
        )
        MERGE dim.Agente AS d
        USING agentes AS s ON d.LogId = s.logid_n
        WHEN NOT MATCHED THEN INSERT (LogId, Extension, LocId) VALUES (s.logid_n, s.extension, s.loc_id);

        /* ---------- 4) FATO SPLIT/INTERVALO (HSPLIT) ---------- */
        ;WITH base AS (
            SELECT
                TRY_CONVERT(INT,acd) Acd, TRY_CONVERT(INT,split) Split,
                LTRIM(RTRIM(SERVIDOR)) Servidor,
                TRY_CONVERT(DATE,row_date) DataRef,
                DATEADD(MINUTE, (ISNULL(TRY_CONVERT(INT,starttime),0)/100)*60 + (ISNULL(TRY_CONVERT(INT,starttime),0)%100),
                        CAST(TRY_CONVERT(DATE,row_date) AS DATETIME2(0))) IntervaloInicio,
                ISNULL(TRY_CONVERT(INT,intrvl),0)       IntervaloMin,
                ISNULL(TRY_CONVERT(INT,callsoffered),0) Recebidas,
                ISNULL(TRY_CONVERT(INT,acdcalls),0)     Atendidas,
                ISNULL(TRY_CONVERT(INT,acceptable),0)   AtendidasNs,
                ISNULL(TRY_CONVERT(INT,abncalls),0)     Abandonadas,
                ISNULL(TRY_CONVERT(INT,abncalls1),0)+ISNULL(TRY_CONVERT(INT,abncalls2),0)
                  +ISNULL(TRY_CONVERT(INT,abncalls3),0)+ISNULL(TRY_CONVERT(INT,abncalls4),0) AbandonadasNs,
                ISNULL(TRY_CONVERT(INT,transferred),0)  Transferencia,
                ISNULL(TRY_CONVERT(BIGINT,acdtime),0)   FaladoSeg,
                ISNULL(TRY_CONVERT(BIGINT,acwtime),0)   AcwSeg,
                ISNULL(TRY_CONVERT(BIGINT,anstime),0)   EsperaSeg,
                ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT,acd), TRY_CONVERT(INT,split),
                        LTRIM(RTRIM(SERVIDOR)), TRY_CONVERT(DATE,row_date), TRY_CONVERT(INT,starttime)
                        ORDER BY TRY_CONVERT(DATETIME2,Carregado_em) DESC) rn
            FROM stg.HSPLIT WHERE TRY_CONVERT(DATE,row_date) IS NOT NULL
        ),
        dedup AS (
            SELECT b.*, sk.SkillId, sv.ServidorId
            FROM base b
            JOIN dim.Skill sk ON sk.Acd=b.Acd AND sk.Split=b.Split
            JOIN dim.Servidor sv ON sv.Nome=b.Servidor
            WHERE b.rn=1
        )
        MERGE fact.SplitIntervalo AS f
        USING dedup AS s ON f.SkillId=s.SkillId AND f.ServidorId=s.ServidorId AND f.IntervaloInicio=s.IntervaloInicio
        WHEN MATCHED THEN UPDATE SET
            Recebidas=s.Recebidas, Atendidas=s.Atendidas, AtendidasNs=s.AtendidasNs,
            Abandonadas=s.Abandonadas, AbandonadasNs=s.AbandonadasNs, Transferencia=s.Transferencia,
            FaladoSeg=s.FaladoSeg, AcwSeg=s.AcwSeg, EsperaSeg=s.EsperaSeg
        WHEN NOT MATCHED THEN INSERT
            (SkillId,ServidorId,DataRef,IntervaloInicio,IntervaloMin,Recebidas,Atendidas,
             AtendidasNs,Abandonadas,AbandonadasNs,Transferencia,FaladoSeg,AcwSeg,EsperaSeg)
        VALUES
            (s.SkillId,s.ServidorId,s.DataRef,s.IntervaloInicio,s.IntervaloMin,s.Recebidas,s.Atendidas,
             s.AtendidasNs,s.Abandonadas,s.AbandonadasNs,s.Transferencia,s.FaladoSeg,s.AcwSeg,s.EsperaSeg);

        /* ---------- 5) FATO AGENTE x SKILL x INTERVALO (HAGENT) ---------- */
        ;WITH base AS (
            SELECT
                TRY_CONVERT(BIGINT,logid) LogId, TRY_CONVERT(INT,acd) Acd, TRY_CONVERT(INT,split) Split,
                LTRIM(RTRIM(SERVIDOR)) Servidor, TRY_CONVERT(DATE,row_date) DataRef,
                DATEADD(MINUTE, (ISNULL(TRY_CONVERT(INT,starttime),0)/100)*60 + (ISNULL(TRY_CONVERT(INT,starttime),0)%100),
                        CAST(TRY_CONVERT(DATE,row_date) AS DATETIME2(0))) IntervaloInicio,
                ISNULL(TRY_CONVERT(INT,intrvl),0)     IntervaloMin,
                ISNULL(TRY_CONVERT(INT,acdcalls),0)   Atendidas,
                ISNULL(TRY_CONVERT(BIGINT,i_acdtime),0) FaladoSeg,
                ISNULL(TRY_CONVERT(BIGINT,i_acwtime),0) AcwSeg,
                ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(BIGINT,logid), TRY_CONVERT(INT,acd),
                        TRY_CONVERT(INT,split), TRY_CONVERT(DATE,row_date), TRY_CONVERT(INT,starttime)
                        ORDER BY TRY_CONVERT(DATETIME2,Carregado_em) DESC) rn
            FROM stg.HAGENT WHERE TRY_CONVERT(DATE,row_date) IS NOT NULL AND TRY_CONVERT(BIGINT,logid) IS NOT NULL
        ),
        dedup AS (
            SELECT b.*, ag.AgenteId, sk.SkillId, sv.ServidorId
            FROM base b
            JOIN dim.Agente ag ON ag.LogId=b.LogId
            JOIN dim.Skill sk ON sk.Acd=b.Acd AND sk.Split=b.Split
            JOIN dim.Servidor sv ON sv.Nome=b.Servidor
            WHERE b.rn=1
        )
        MERGE fact.AgenteIntervalo AS f
        USING dedup AS s ON f.AgenteId=s.AgenteId AND f.SkillId=s.SkillId AND f.IntervaloInicio=s.IntervaloInicio
        WHEN MATCHED THEN UPDATE SET
            ServidorId=s.ServidorId, Atendidas=s.Atendidas, FaladoSeg=s.FaladoSeg, AcwSeg=s.AcwSeg
        WHEN NOT MATCHED THEN INSERT
            (AgenteId,SkillId,ServidorId,DataRef,IntervaloInicio,IntervaloMin,Atendidas,FaladoSeg,AcwSeg)
        VALUES
            (s.AgenteId,s.SkillId,s.ServidorId,s.DataRef,s.IntervaloInicio,s.IntervaloMin,s.Atendidas,s.FaladoSeg,s.AcwSeg);

        /* ---------- 6) FATO AGENTE x INTERVALO: estados (logado/pausa/disp) ----------
           Tempos de estado sao agente-level: tomamos MAX entre as linhas de skill
           do mesmo agente/intervalo para nao duplicar (decisao: "MAX por agente"). */
        ;WITH agg AS (
            SELECT
                TRY_CONVERT(BIGINT,logid) LogId, LTRIM(RTRIM(SERVIDOR)) Servidor,
                TRY_CONVERT(DATE,row_date) DataRef,
                DATEADD(MINUTE, (ISNULL(TRY_CONVERT(INT,starttime),0)/100)*60 + (ISNULL(TRY_CONVERT(INT,starttime),0)%100),
                        CAST(TRY_CONVERT(DATE,row_date) AS DATETIME2(0))) IntervaloInicio,
                MAX(ISNULL(TRY_CONVERT(INT,intrvl),0))        IntervaloMin,
                MAX(ISNULL(TRY_CONVERT(BIGINT,ti_stafftime),0)) TempoLogadoSeg,
                MAX(ISNULL(TRY_CONVERT(BIGINT,ti_auxtime),0))   TempoPausaSeg,
                MAX(ISNULL(TRY_CONVERT(BIGINT,ti_auxtime1),0))  PausaLancheSeg,
                MAX(ISNULL(TRY_CONVERT(BIGINT,ti_auxtime3),0))  PausaDescansoSeg,
                MAX(ISNULL(TRY_CONVERT(BIGINT,ti_availtime),0)) TempoDispSeg
            FROM stg.HAGENT
            WHERE TRY_CONVERT(DATE,row_date) IS NOT NULL AND TRY_CONVERT(BIGINT,logid) IS NOT NULL
            GROUP BY TRY_CONVERT(BIGINT,logid), LTRIM(RTRIM(SERVIDOR)), TRY_CONVERT(DATE,row_date),
                     DATEADD(MINUTE, (ISNULL(TRY_CONVERT(INT,starttime),0)/100)*60 + (ISNULL(TRY_CONVERT(INT,starttime),0)%100), CAST(TRY_CONVERT(DATE,row_date) AS DATETIME2(0)))
        ),
        j AS (
            SELECT a.*, ag.AgenteId, sv.ServidorId
            FROM agg a
            JOIN dim.Agente ag ON ag.LogId=a.LogId
            JOIN dim.Servidor sv ON sv.Nome=a.Servidor
        )
        MERGE fact.AgenteTempo AS f
        USING j AS s ON f.AgenteId=s.AgenteId AND f.IntervaloInicio=s.IntervaloInicio
        WHEN MATCHED THEN UPDATE SET
            ServidorId=s.ServidorId, TempoLogadoSeg=s.TempoLogadoSeg, TempoPausaSeg=s.TempoPausaSeg,
            PausaLancheSeg=s.PausaLancheSeg, PausaDescansoSeg=s.PausaDescansoSeg, TempoDispSeg=s.TempoDispSeg
        WHEN NOT MATCHED THEN INSERT
            (AgenteId,ServidorId,DataRef,IntervaloInicio,IntervaloMin,TempoLogadoSeg,TempoPausaSeg,
             PausaLancheSeg,PausaDescansoSeg,TempoDispSeg)
        VALUES
            (s.AgenteId,s.ServidorId,s.DataRef,s.IntervaloInicio,s.IntervaloMin,s.TempoLogadoSeg,s.TempoPausaSeg,
             s.PausaLancheSeg,s.PausaDescansoSeg,s.TempoDispSeg);

        /* ---------- 7) FORECAST (se houver dados) ---------- */
        IF EXISTS (SELECT 1 FROM stg.FORECAST)
        BEGIN
            ;WITH fc AS (
                SELECT sk.SkillId, TRY_CONVERT(DATE,f.row_date) DataRef,
                       DATEADD(SECOND, ISNULL(TRY_CONVERT(INT,f.intervalo),0),
                               CAST(TRY_CONVERT(DATE,f.row_date) AS DATETIME2(0))) IntervaloInicio,
                       ISNULL(TRY_CONVERT(INT,f.chamadas_previstas),0) RecebidasPrev,
                       TRY_CONVERT(DECIMAL(10,2),f.tma_previsto) TmaPrevSeg
                FROM stg.FORECAST f JOIN dim.Skill sk ON sk.Split=TRY_CONVERT(INT,f.split)
                WHERE TRY_CONVERT(DATE,f.row_date) IS NOT NULL
            )
            MERGE fact.Forecast AS t
            USING fc AS s ON t.SkillId=s.SkillId AND t.IntervaloInicio=s.IntervaloInicio
            WHEN MATCHED THEN UPDATE SET RecebidasPrev=s.RecebidasPrev, TmaPrevSeg=s.TmaPrevSeg
            WHEN NOT MATCHED THEN INSERT (SkillId,DataRef,IntervaloInicio,RecebidasPrev,TmaPrevSeg)
            VALUES (s.SkillId,s.DataRef,s.IntervaloInicio,s.RecebidasPrev,s.TmaPrevSeg);
        END

        COMMIT TRAN;
        PRINT 'Tratamento concluido com sucesso.';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRAN;
        INSERT INTO etl.ImportLog (Tabela, Arquivo, Status, Mensagem, FimEm)
        VALUES ('etl.usp_Tratamento', '(procedure)', 'ERRO', ERROR_MESSAGE(), SYSDATETIME());
        THROW;
    END CATCH
END
GO
