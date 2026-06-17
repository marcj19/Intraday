/* ============================================================================
   PROJETO: Relatorio Intraday  |  ETAPA 2 - Carga e Tratamento (SQL Server)
   00 - Criacao do banco, schemas e tabela de log de importacao.

   Ordem de execucao dos scripts:
     00_database_e_schemas.sql
     01_staging_tables_generated.sql   (gerado por _gen_staging_ddl.py)
     01b_staging_airtable.sql
     02_bulk_insert.sql
     03_model_tables.sql
     04_proc_tratamento.sql
     05_view_powerbi.sql
     09_run_pipeline.sql              
============================================================================ */

IF DB_ID('IntradayDW') IS NULL
BEGIN
    CREATE DATABASE IntradayDW;
END
GO

USE IntradayDW;
GO

-- Schemas separam camadas: staging (bruto), dim/fact (modelo), etl (controle)
IF SCHEMA_ID('stg')  IS NULL EXEC('CREATE SCHEMA stg');
IF SCHEMA_ID('dim')  IS NULL EXEC('CREATE SCHEMA dim');
IF SCHEMA_ID('fact') IS NULL EXEC('CREATE SCHEMA fact');
IF SCHEMA_ID('etl')  IS NULL EXEC('CREATE SCHEMA etl');
GO

/* ----------------------------------------------------------------------------
   Tabela de log de importacao: registra cada tentativa de BULK INSERT,
   sucesso/erro, linhas carregadas e mensagem de erro. (controle de erros)
---------------------------------------------------------------------------- */
IF OBJECT_ID('etl.ImportLog', 'U') IS NULL
BEGIN
    CREATE TABLE etl.ImportLog (
        LogId        INT IDENTITY(1,1) PRIMARY KEY,
        Tabela       SYSNAME        NOT NULL,
        Arquivo      NVARCHAR(400)  NOT NULL,
        Status       VARCHAR(10)    NOT NULL,   -- SUCESSO | ERRO
        LinhasCarreg INT            NULL,
        Mensagem     NVARCHAR(2000) NULL,
        InicioEm     DATETIME2(0)   NOT NULL DEFAULT SYSDATETIME(),
        FimEm        DATETIME2(0)   NULL
    );
END
GO
