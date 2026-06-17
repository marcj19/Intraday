# Limitação conhecida — DEPARA_SKILL e FORECAST (Airtable)

## O que aconteceu
Durante a extração (Etapa 1), as chamadas GET aos endpoints do Airtable
retornaram **HTTP 429** com o erro:

```
PUBLIC_API_BILLING_LIMIT_EXCEEDED
"API billing plan limit exceeded. You've reached the maximum number of
 requests allowed for this month."
```

Ou seja: **a autenticação com o Bearer Token funcionou** (não houve 401), mas a
**cota mensal de requisições da API do workspace Airtable foi esgotada**. Isso é
um limite da conta/plano — não um erro do código de extração nem do SQL.

## Impacto nesta etapa (SQL)
Como não foi possível baixar os CSVs reais de `DEPARA_SKILL` e `FORECAST`, **não
conhecemos os nomes/tipos reais das colunas** desses dois arquivos.

Por isso, as tabelas `stg.DEPARA_SKILL`, `stg.FORECAST` e `fact.Forecast` foram
modeladas com uma **estrutura assumida e plausível** (ver `01b_staging_airtable.sql`
e `03_model_tables.sql`):

- **DEPARA_SKILL**: `split` (chave de junção) → `skill_nome`, `segmento`, `descricao`.
- **FORECAST**: `row_date`, `intervalo`, `split` → `chamadas_previstas`, `tma_previsto`.

## Como concluir quando o token for renovado
1. Rodar a extração Python novamente (gera `DEPARA_SKILL.csv` e `FORECAST.csv`).
2. Conferir os cabeçalhos reais e ajustar:
   - colunas em `sql/01b_staging_airtable.sql`;
   - mapeamento no enriquecimento de `dim.Skill` e no bloco FORECAST de
     `sql/04_proc_tratamento.sql`.
3. Descomentar as duas linhas de `EXEC etl.usp_BulkLoad_File` para
   `DEPARA_SKILL`/`FORECAST` em `sql/02_bulk_insert.sql`.

> Toda a lógica de carga, tratamento e unificação já está preparada para esses
> dados — basta confirmar o layout real das colunas.
