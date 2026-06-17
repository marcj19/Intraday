# Relatório Intraday — Documentação Técnica

**Autor:** Paulo Junior
**Stack:** Python · SQL Server · Power BI
**Período dos dados:** agosto/2024 (30 dias)

---

## 1. Objetivo do projeto

O objetivo foi construir, de ponta a ponta, um **relatório intraday** para
acompanhamento em tempo quase real dos indicadores produtivos de uma operação
de atendimento telefônico (call center): **volumetria de chamadas, tempos de
atendimento e métricas de produtividade dos agentes**.

A solução automatiza todo o fluxo: **extração** dos dados de diferentes sistemas
e APIs com Python, **carga e tratamento** em SQL Server, e **visualização** em um
dashboard interativo no Power BI — eliminando trabalho manual e dando aos
gestores uma visão clara para decisões rápidas.

## 2. Arquitetura geral

```
   FONTES                 EXTRAÇÃO (Python)         ARMAZENAMENTO/TRATAMENTO        VISUALIZAÇÃO
┌──────────────┐        ┌───────────────────┐      ┌────────────────────────┐     ┌──────────────┐
│ Kaggle       │  Selenium │ download .xlsx  │      │  BULK INSERT (staging) │     │  Power BI    │
│ (HSPLIT,     │────────►│  → conversão CSV  │─────►│  Procedure de          │────►│  Dashboard   │
│  HAGENT)     │        │                   │ CSV  │  tratamento            │     │  (4 páginas) │
│              │        │                   │      │  Modelo dimensional    │     │              │
│ Airtable     │  API    │  GET Bearer Token │      │  (dim + fact)          │     │  Medidas DAX │
│ (FORECAST,   │────────►│  → conversão CSV  │      │                        │     │              │
│  DEPARA)     │        └───────────────────┘      └────────────────────────┘     └──────────────┘
└──────────────┘            logs + agendamento          SQL Server (IntradayDW)
```

Camadas bem separadas, cada uma com responsabilidade única, o que facilita
manutenção e evolução.

---

## 3. Etapa 1 — Extração automatizada (Python)

### 3.1. Fontes e métodos
São quatro arquivos, extraídos de duas origens diferentes:

| Arquivo | Origem | Método |
|---|---|---|
| `HSPLIT_{data}.xlsx` | Kaggle | Selenium (login + download) |
| `HAGENT_{data}.xlsx` | Kaggle | Selenium (login + download) |
| `FORECAST` | API Airtable | GET com Bearer Token |
| `DEPARA_SKILL` | API Airtable | GET com Bearer Token |

### 3.2. Organização do código
Estruturei o projeto em módulos com responsabilidade única:

```
config.py              Configurações e caminhos (lê variáveis do .env)
main.py                Orquestrador + agendamento periódico
extractors/
  kaggle_selenium.py   Download HSPLIT/HAGENT via Selenium
  airtable_api.py      FORECAST/DEPARA_SKILL via API (Bearer Token)
utils/
  converter.py         Conversão .xlsx → .csv
  logger.py            Logs detalhados (console + arquivo rotativo)
data/downloads/        Arquivos brutos baixados
data/csv/              Saída convertida (.csv)
logs/                  Logs de execução
```

### 3.3. Decisões técnicas
- **Selenium (Kaggle):** automação de login, navegação até a página do dataset,
  download do `.zip`, descompactação e localização dos arquivos pelos prefixos
  `HSPLIT`/`HAGENT`. A pasta de download do Chrome é configurada por código e o
  processo aguarda a conclusão do download antes de prosseguir.
- **Requests + Bearer Token (Airtable):** o token é enviado no cabeçalho
  `Authorization: Bearer ...` de **todas** as requisições. Tratei a **paginação**
  da API (campo `offset`) e implementei **retry com backoff exponencial** para o
  rate limit (HTTP 429).
- **Conversão para CSV:** todos os arquivos são convertidos para `.csv` com
  separador `;` e encoding `utf-8-sig`, garantindo compatibilidade direta com o
  Excel/Power BI e com o `BULK INSERT` do SQL Server.
- **Segurança:** credenciais e tokens ficam em um arquivo `.env` (não versionado),
  nunca no código.
- **Agendamento:** o script roda de forma única (`python main.py`) ou periódica
  (`python main.py --loop`), mantendo os dados sempre atualizados sem intervenção
  manual. Em produção, pode ser agendado pelo Agendador de Tarefas do Windows.
- **Logs:** cada etapa gera log detalhado (console + `logs/extracao.log` rotativo),
  facilitando o monitoramento e a manutenção.

### 3.4. Limitação encontrada (documentada)
As APIs de `FORECAST` e `DEPARA_SKILL` (Airtable) retornaram **HTTP 429 –
PUBLIC_API_BILLING_LIMIT_EXCEEDED**: a **cota mensal de requisições do token
estava esgotada**. A autenticação funcionou (não houve 401) — o bloqueio é de
cota da conta. Por isso, segui o restante do projeto modelando essas duas
tabelas com uma **estrutura assumida e plausível**, deixando tudo preparado para
quando o token for renovado. Os dados do Kaggle (HSPLIT/HAGENT) foram extraídos
normalmente.

---

## 4. Etapa 2 — Carga e tratamento (SQL Server)

### 4.1. Visão geral
Os CSVs são carregados de forma eficiente no SQL Server via **BULK INSERT**,
tratados por uma **procedure** e organizados em um **modelo dimensional
normalizado**, pronto para consumo no Power BI.

Volume processado: **~313 mil linhas** (HSPLIT) e **~1,2 milhão de linhas**
(HAGENT), referentes a 30 dias de operação.

### 4.2. Organização dos scripts
| Script | Função |
|---|---|
| `00_database_e_schemas.sql` | Cria o banco `IntradayDW`, schemas (`stg/dim/fact/etl`) e a tabela de log de importação |
| `01_staging_tables_generated.sql` | Tabelas de staging de HSPLIT/HAGENT (geradas automaticamente a partir do cabeçalho real) |
| `01b_staging_airtable.sql` | Staging de DEPARA_SKILL/FORECAST |
| `02_bulk_insert.sql` | Procedures de carga via BULK INSERT, com controle de erros |
| `03_model_tables.sql` | Modelo dimensional (dimensões + fatos) |
| `04_proc_tratamento.sql` | Procedure de tratamento (datas, duplicatas, nulos, indicadores) |
| `05_view_powerbi.sql` | Views de apoio/conferência |
| `09_run_pipeline.sql` | Orquestra a carga + tratamento |

### 4.3. Carga (BULK INSERT) com controle de erros
A carga é feita por uma procedure que percorre o intervalo de datas e carrega o
HSPLIT e o HAGENT de cada dia. Cada arquivo é importado dentro de um bloco
`TRY/CATCH`, e **cada tentativa é registrada** na tabela `etl.ImportLog`
(sucesso/erro, linhas carregadas, mensagem de erro). Se um arquivo falha, os
demais continuam sendo carregados — a carga não é interrompida.

**Estratégia de staging completo:** como os arquivos do Avaya CMS têm **266
colunas (HSPLIT)** e **199 colunas (HAGENT)**, optei por carregar **todas** as
colunas em tabelas de staging do tipo `NVARCHAR` (tolerantes a dados "sujos"). A
DDL dessas tabelas é **gerada automaticamente** a partir do cabeçalho dos CSVs,
evitando erro manual. O tratamento e a seleção das colunas relevantes acontecem
na procedure. Isso deixa o BULK INSERT simples e resistente a mudanças de layout.

### 4.4. Modelo dimensional (normalização)
Projetei um **star schema enxuto**, extraindo das ~250 colunas apenas o que
importa para o intraday:

- **Dimensões:** `dim.Skill`, `dim.Agente`, `dim.Servidor` — eliminam redundância
  e garantem integridade (chaves e FKs).
- **Fatos:**
  - `fact.SplitIntervalo` (skill × intervalo) — volumetria e tempos
  - `fact.AgenteIntervalo` (agente × skill × intervalo) — produção por skill
  - `fact.AgenteTempo` (agente × intervalo) — estados (logado/pausa/disponível)
  - `fact.Forecast` (skill × intervalo) — previsão

### 4.5. Procedure de tratamento
A `etl.usp_Tratamento` faz todo o tratamento dos dados de staging:
- **Conversão de tipos** com `TRY_CONVERT` (dados inválidos viram NULL, sem
  quebrar a carga);
- **Formatação de datas:** o início do intervalo é calculado a partir de
  `row_date` + `starttime`. Identifiquei que o `starttime` vem no formato
  **HHMM** (ex.: 1430 = 14:30) e tratei a conversão de acordo;
- **Remoção de duplicatas** com `ROW_NUMBER()`, mantendo sempre a versão mais
  recente de cada registro (pela data de carga);
- **Tratamento de nulos** (`ISNULL`) nas métricas;
- **Carga incremental idempotente** com `MERGE` — reexecutar a procedure não
  duplica dados;
- **Cálculo dos building blocks** dos indicadores (somas brutas), deixando os
  indicadores finais para o DAX.

Para o tempo logado dos agentes, como o agente aparece em várias skills, usei o
**MAX por agente/intervalo**, evitando dupla contagem.

### 4.6. Indicadores (cálculos oficiais)
**Volumetria (HSPLIT):**
- **Recebidas** = soma das chamadas recebidas (`callsoffered`)
- **Atendidas** = soma das atendidas (`acdcalls`)
- **AtendidasNs** = atendidas até 20s (`acceptable`)
- **AbandonadasNs** = abandonadas até 20s (`abncalls1..4`)
- **NS** = AtendidasNs / (Recebidas − AbandonadasNs)
- **Falado** = tempo falado (`acdtime`)
- **TMA** = Falado / Atendidas
- **TME** = TempoEspera / Atendidas
- **% Transferência** = Transferidas / Atendidas

**Tempos / agentes (HAGENT):**
- **TempoLogado** = tempo logado (`ti_stafftime`)
- **% Pausas** = TempoPausa / TempoLogado
- **% Pausas NR17** = (Lanche + Descanso) / TempoLogado
- **% Outras Pausas** = (TempoPausa − NR17) / TempoLogado
- **% Ocupação** = (Logado − Pausa − Disponível) / (Logado − Pausa)

---

## 5. Etapa 3 — Dashboard (Power BI)

### 5.1. Conexão e modelo
Importei o modelo estrela do SQL Server (Importação + atualização). Complementei
com duas dimensões criadas em DAX:
- **`DimCalendario`** — tabela de datas (Ano, Mês, Semana, Dia), marcada como
  tabela de datas;
- **`DimIntervalo`** — faixas de horário do dia (48 intervalos de 30 min), usada
  como **eixo compartilhado** que filtra Real e Forecast nos gráficos intra-hora.

Os relacionamentos são **1 → muitos** (dimensão filtra fato), direção única,
ligando calendário, skill, agente, servidor e intervalo aos fatos.

### 5.2. Medidas (DAX)
Centralizei os indicadores em medidas DAX (tabela `_Medidas`), seguindo a regra
de **building blocks no SQL + cálculo final no DAX** — assim os indicadores
(NS, TMA, %Pausas, %Ocupação, etc.) **agregam corretamente em qualquer nível**
(dia, mês, semana, intervalo, segmento), evitando "média de médias".

### 5.3. Páginas do dashboard
| Página | Conteúdo |
|---|---|
| **Visão Geral** | Cards dos KPIs (Volume, NS, TMA, Pausas, Ocupação, Abandono), medidor de NS Real × Planejado e donut de composição de pausas (NR17 × Outras) |
| **Forecast × Real** | Comparativos planejado × realizado: Volume (mensal), NS e TMA (diários) |
| **Intradiário** | Comparativo Forecast × Real por intervalo de tempo (00:00 → 23:30), revelando em quais horas o desempenho mais desvia |
| **Esteira de Impacto** | Cadeia de fatores (Volume → Pessoas Logadas → TMA → Pausas → NS), cards de desvio, resumo do dia e o impacto de cada fator no NS |

### 5.4. Filtros dinâmicos
Adicionei filtros (slicers) por **Data**, **Mês** e **Intervalo de hora**,
permitindo segmentar os dados por período e por faixa do dia. Os filtros podem
ser sincronizados entre as páginas para uma navegação consistente.

### 5.5. Esteira de Impacto (NS Planejado × NS Real)
Esta página conta a história de **causa → efeito** sobre o NS: mostra o resultado
do NS frente à meta e os fatores que o explicam — **Volume do dia, Pessoas
Logadas, TMA do dia e Pausas (NR17 e outras)** — além dos desvios e da
contribuição de cada fator. É a visão que ajuda o gestor a entender *por que* o
NS ficou onde ficou e onde agir.

---

## 6. Boas práticas adotadas
- Separação clara de camadas (extração / armazenamento / visualização);
- Código modular e configuração externa (`.env`), sem segredos no código;
- Carga eficiente e resistente (staging completo, BULK INSERT, log de erros);
- Modelo normalizado com chaves e integridade referencial;
- Tratamento robusto (tipos, datas, duplicatas, nulos) e cargas idempotentes;
- Indicadores calculados no nível certo (building blocks no SQL + DAX),
  garantindo agregações corretas;
- Documentação das decisões e das limitações encontradas.
- Utilizado dos recursos disponíveis de Inteligência Artificial para auxiliar no desenvolvimento do projeto.

## 7. Limitações conhecidas
- **Forecast / DEPARA_SKILL (Airtable):** não foi possível extrair os dados reais
  por esgotamento da cota mensal do token (HTTP 429). O modelo e o pipeline já
  estão preparados; para a demonstração dos gráficos *Forecast × Real*, gerei uma
  previsão-base a partir do histórico, claramente identificada como provisória.
- **Pausas/Ocupação no Forecast × Real:** há previsão apenas de Volume, NS e TMA;
  Pausas e Ocupação são apresentadas como realizado, por não fazerem parte do
  forecast.

## 8. Como executar

**Etapa 1 — Extração (Python):**
```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
copy .env.example .env   # preencher credenciais
python main.py           # execução única  (ou: python main.py --loop)
```

**Etapa 2 — SQL Server:** executar os scripts da pasta `sql/` na ordem
`00 → 01 → 01b → 02 → 03 → 04 → 05 → 09`. A conta de serviço do SQL Server
precisa de leitura na pasta `data/csv/`.

**Etapa 3 — Power BI:** abrir o Power BI Desktop, conectar ao banco `IntradayDW`,
importar o modelo (dimensões + fatos), criar as medidas/colunas conforme a pasta
`powerbi/` e montar as páginas do dashboard.

---

*Documento elaborado por Paulo Junior como material de apoio à avaliação técnica.*
