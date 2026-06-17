# Etapa 2 — Carga e Tratamento SQL (SQL Server)

Pipeline T-SQL que carrega os CSVs gerados pela automação Python, trata os dados
e entrega um modelo pronto para o Power BI.

## Ordem de execução

| # | Script | O que faz |
|---|--------|-----------|
| 00 | `00_database_e_schemas.sql` | Cria DB `IntradayDW`, schemas (`stg/dim/fact/etl`) e `etl.ImportLog` |
| 01 | `01_staging_tables_generated.sql` | Staging de HSPLIT/HAGENT (**gerado** por `_gen_staging_ddl.py`) |
| 01b| `01b_staging_airtable.sql` | Staging de DEPARA_SKILL/FORECAST (estrutura assumida) |
| 02 | `02_bulk_insert.sql` | Procedures de **BULK INSERT** com controle de erros |
| 03 | `03_model_tables.sql` | Modelo dimensional normalizado (dim + fact) |
| 04 | `04_proc_tratamento.sql` | **Procedure de tratamento** (datas, dedup, nulos, TMA, NS) |
| 05 | `05_view_powerbi.sql` | Views de unificação para o Power BI |
| 09 | `09_run_pipeline.sql` | Orquestra carga + tratamento + conferência |

```powershell
# Exemplo com sqlcmd (ajuste o servidor)
sqlcmd -S localhost -E -i 00_database_e_schemas.sql
sqlcmd -S localhost -E -i 01_staging_tables_generated.sql
sqlcmd -S localhost -E -i 01b_staging_airtable.sql
sqlcmd -S localhost -E -i 02_bulk_insert.sql
sqlcmd -S localhost -E -i 03_model_tables.sql
sqlcmd -S localhost -E -i 04_proc_tratamento.sql
sqlcmd -S localhost -E -i 05_view_powerbi.sql
sqlcmd -S localhost -E -i 09_run_pipeline.sql
```

> Regenerar staging se o layout do CSV mudar: `python _gen_staging_ddl.py`

## Decisões de arquitetura (boas práticas)

- **Staging completo + modelo enxuto**: o BULK INSERT carrega *todas* as colunas
  (266 HSPLIT / 199 HAGENT) em tabelas `stg.*` como `NVARCHAR` (tolera dado sujo).
  A procedure projeta só as ~25 colunas úteis no modelo dimensional. O BULK INSERT
  fica simples e resistente a mudanças de layout.
- **Controle de erros**: cada carga é registrada em `etl.ImportLog` (SUCESSO/ERRO,
  linhas, mensagem) dentro de `TRY/CATCH`; um arquivo com erro não interrompe os demais.
- **Normalização**: `dim.Skill`, `dim.Agente`, `dim.Servidor` eliminam redundância;
  fatos guardam apenas métricas + chaves surrogate (FK).
- **Tratamento** (`etl.usp_Tratamento`): `TRY_CONVERT` para tipos, `IntervaloInicio
  = row_date + starttime`, dedup por `ROW_NUMBER()` (mantém `Carregado_em` mais recente),
  `ISNULL` para nulos, e **MERGE** idempotente (reexecução não duplica).
- **Indicadores calculados**:
  - **TMA** (seg) = `(TempoAcd + TempoAcw) / Atendidas`
  - **NS** (%) = `Aceitaveis / Ofertadas * 100`
  - **Ocupação** agente (%) = `(ACD + ACW) / Staff`
- **Unificação p/ Power BI**: junções mínimas pelas chaves surrogate indexadas;
  `vw_IntradaySplit` une realizado × previsto (forecast) por `SkillId + IntervaloInicio`.

## Indicadores entregues
Chamadas **ofertadas / atendidas / abandonadas**, **TMA**, **Nível de Serviço (NS)**,
ocupação por agente e **aderência volume realizado × previsto**.

## Limitação conhecida
DEPARA_SKILL e FORECAST não puderam ser extraídos (cota mensal do token Airtable
esgotada). Ver [`LIMITACAO_AIRTABLE.md`](LIMITACAO_AIRTABLE.md).
```
