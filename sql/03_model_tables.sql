/* ============================================================================
   03 - Modelo dimensional normalizado.
============================================================================ */

USE IntradayDW;
GO

/* -------------------------- DIMENSOES -------------------------- */

IF OBJECT_ID('fact.SplitIntervalo','U')  IS NOT NULL DROP TABLE fact.SplitIntervalo;
IF OBJECT_ID('fact.AgenteIntervalo','U') IS NOT NULL DROP TABLE fact.AgenteIntervalo;
IF OBJECT_ID('fact.AgenteTempo','U')     IS NOT NULL DROP TABLE fact.AgenteTempo;
IF OBJECT_ID('fact.Forecast','U')        IS NOT NULL DROP TABLE fact.Forecast;
IF OBJECT_ID('dim.Agente','U')           IS NOT NULL DROP TABLE dim.Agente;
IF OBJECT_ID('dim.Skill','U')            IS NOT NULL DROP TABLE dim.Skill;
IF OBJECT_ID('dim.Servidor','U')         IS NOT NULL DROP TABLE dim.Servidor;
GO

CREATE TABLE dim.Servidor (
    ServidorId  INT IDENTITY(1,1) PRIMARY KEY,
    Nome        NVARCHAR(100) NOT NULL,
    CONSTRAINT UQ_Servidor UNIQUE (Nome)
);
GO

CREATE TABLE dim.Skill (
    SkillId     INT IDENTITY(1,1) PRIMARY KEY,
    Acd         INT NOT NULL,
    Split       INT NOT NULL,
    SkillNome   NVARCHAR(200) NULL,   -- enriquecido via DEPARA_SKILL
    Segmento    NVARCHAR(200) NULL,
    Descricao   NVARCHAR(400) NULL,
    CONSTRAINT UQ_Skill UNIQUE (Acd, Split)
);
GO

CREATE TABLE dim.Agente (
    AgenteId    INT IDENTITY(1,1) PRIMARY KEY,
    LogId       BIGINT NOT NULL,
    Extension   NVARCHAR(20) NULL,
    LocId       INT NULL,
    CONSTRAINT UQ_Agente UNIQUE (LogId)
);
GO

/* -------------------------- FATOS -------------------------- */

-- Volumetria/tempos por SKILL e intervalo (origem: HSPLIT) - building blocks
CREATE TABLE fact.SplitIntervalo (
    SplitIntervaloId   BIGINT IDENTITY(1,1) PRIMARY KEY,
    SkillId            INT NOT NULL,
    ServidorId         INT NOT NULL,
    DataRef            DATE NOT NULL,
    IntervaloInicio    DATETIME2(0) NOT NULL,
    IntervaloMin       INT NOT NULL,
    Recebidas          INT NULL,   -- callsoffered
    Atendidas          INT NULL,   -- acdcalls
    AtendidasNs        INT NULL,   -- acceptable (atendidas <= 20s)
    Abandonadas        INT NULL,   -- abncalls
    AbandonadasNs      INT NULL,   -- abncalls1+2+3+4 (aband. <= 20s)
    Transferencia      INT NULL,   -- transferred
    FaladoSeg          BIGINT NULL, -- acdtime
    AcwSeg             BIGINT NULL, -- acwtime
    EsperaSeg          BIGINT NULL, -- anstime (p/ TME)
    CONSTRAINT FK_SI_Skill    FOREIGN KEY (SkillId)    REFERENCES dim.Skill(SkillId),
    CONSTRAINT FK_SI_Servidor FOREIGN KEY (ServidorId) REFERENCES dim.Servidor(ServidorId),
    CONSTRAINT UQ_SplitIntervalo UNIQUE (SkillId, ServidorId, IntervaloInicio)
);
GO

-- Producao por AGENTE x skill x intervalo (origem: HAGENT)
CREATE TABLE fact.AgenteIntervalo (
    AgenteIntervaloId  BIGINT IDENTITY(1,1) PRIMARY KEY,
    AgenteId           INT NOT NULL,
    SkillId            INT NOT NULL,
    ServidorId         INT NOT NULL,
    DataRef            DATE NOT NULL,
    IntervaloInicio    DATETIME2(0) NOT NULL,
    IntervaloMin       INT NOT NULL,
    Atendidas          INT NULL,    -- acdcalls
    FaladoSeg          BIGINT NULL, -- i_acdtime
    AcwSeg             BIGINT NULL, -- i_acwtime
    CONSTRAINT FK_AI_Agente   FOREIGN KEY (AgenteId)   REFERENCES dim.Agente(AgenteId),
    CONSTRAINT FK_AI_Skill    FOREIGN KEY (SkillId)    REFERENCES dim.Skill(SkillId),
    CONSTRAINT FK_AI_Servidor FOREIGN KEY (ServidorId) REFERENCES dim.Servidor(ServidorId),
    CONSTRAINT UQ_AgenteIntervalo UNIQUE (AgenteId, SkillId, IntervaloInicio)
);
GO

-- Estados por AGENTE x intervalo (logado/pausa/disp) - MAX entre skills (sem duplicar)
CREATE TABLE fact.AgenteTempo (
    AgenteTempoId      BIGINT IDENTITY(1,1) PRIMARY KEY,
    AgenteId           INT NOT NULL,
    ServidorId         INT NOT NULL,
    DataRef            DATE NOT NULL,
    IntervaloInicio    DATETIME2(0) NOT NULL,
    IntervaloMin       INT NOT NULL,
    TempoLogadoSeg     BIGINT NULL,  -- MAX(ti_stafftime)
    TempoPausaSeg      BIGINT NULL,  -- MAX(ti_auxtime)
    PausaLancheSeg     BIGINT NULL,  -- MAX(ti_auxtime1)  (NR17)
    PausaDescansoSeg   BIGINT NULL,  -- MAX(ti_auxtime3)  (NR17)
    TempoDispSeg       BIGINT NULL,  -- MAX(ti_availtime)
    CONSTRAINT FK_AT_Agente   FOREIGN KEY (AgenteId)   REFERENCES dim.Agente(AgenteId),
    CONSTRAINT FK_AT_Servidor FOREIGN KEY (ServidorId) REFERENCES dim.Servidor(ServidorId),
    CONSTRAINT UQ_AgenteTempo UNIQUE (AgenteId, IntervaloInicio)
);
GO

-- Previsao por skill e intervalo (origem: FORECAST / Airtable)
CREATE TABLE fact.Forecast (
    ForecastId         BIGINT IDENTITY(1,1) PRIMARY KEY,
    SkillId            INT NOT NULL,
    DataRef            DATE NOT NULL,
    IntervaloInicio    DATETIME2(0) NOT NULL,
    RecebidasPrev      INT NULL,
    NsPrev             DECIMAL(5,2) NULL,   -- NS planejado (%)
    TmaPrevSeg         DECIMAL(10,2) NULL,
    CONSTRAINT FK_FC_Skill FOREIGN KEY (SkillId) REFERENCES dim.Skill(SkillId),
    CONSTRAINT UQ_Forecast UNIQUE (SkillId, IntervaloInicio)
);
GO
