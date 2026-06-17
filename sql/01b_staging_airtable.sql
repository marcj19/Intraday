/* ============================================================================
   01b - Tabelas de staging para os dados do Airtable (DEPARA_SKILL e FORECAST).
============================================================================ */

USE IntradayDW;
GO

IF OBJECT_ID('stg.DEPARA_SKILL', 'U') IS NOT NULL DROP TABLE stg.DEPARA_SKILL;
CREATE TABLE stg.DEPARA_SKILL (
    airtable_id  NVARCHAR(50)  NULL,
    split        NVARCHAR(50)  NULL,   -- chave de juncao (numero do skill)
    skill_nome   NVARCHAR(200) NULL,
    segmento     NVARCHAR(200) NULL,
    descricao    NVARCHAR(400) NULL
);
GO

IF OBJECT_ID('stg.FORECAST', 'U') IS NOT NULL DROP TABLE stg.FORECAST;
CREATE TABLE stg.FORECAST (
    airtable_id      NVARCHAR(50) NULL,
    row_date         NVARCHAR(50) NULL,   -- data prevista
    intervalo        NVARCHAR(50) NULL,   -- intervalo (HH:MM ou segundos)
    split            NVARCHAR(50) NULL,   -- chave de juncao
    chamadas_previstas NVARCHAR(50) NULL,
    tma_previsto     NVARCHAR(50) NULL
);
GO
