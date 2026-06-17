# Extração de Dados — Relatório Intraday

Automação em Python que extrai os 4 arquivos-fonte do relatório intraday,
converte para `.csv` e mantém os dados atualizados periodicamente.

| Arquivo | Origem | Método |
|---|---|---|
| `HSPLIT_{DATA}.xlsx` | Kaggle | Selenium (login + download) |
| `HAGENT_{DATA}.xlsx` | Kaggle | Selenium (login + download) |
| `FORECAST` | API Airtable | GET + Bearer Token |
| `DEPARA_SKILL` | API Airtable | GET + Bearer Token |

## 1. Instalação

```powershell
cd C:\Users\saoroque\Downloads\Prova_Paulo_Junior
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

> É necessário ter o **Google Chrome** instalado. O driver é baixado
> automaticamente pelo `webdriver-manager`.

## 2. Configuração

Copie `.env.example` para `.env` e preencha as credenciais:

```powershell
Copy-Item .env.example .env
```

- `KAGGLE_USERNAME` / `KAGGLE_PASSWORD`: login do Kaggle
- `AIRTABLE_TOKEN`: token Bearer das APIs
- `RUN_INTERVAL_MINUTES`: intervalo do modo periódico

## 3. Execução

```powershell
# Execução única
python main.py

# Execução periódica (a cada RUN_INTERVAL_MINUTES)
python main.py --loop
```

## 4. Estrutura

```
config.py              Configurações e caminhos
main.py                Orquestrador + agendamento
extractors/
  kaggle_selenium.py   Download HSPLIT/HAGENT (Selenium)
  airtable_api.py      FORECAST/DEPARA_SKILL (API Bearer)
utils/
  converter.py         xlsx -> csv
  logger.py            Logs (console + logs/extracao.log)
data/downloads/        Arquivos brutos baixados
data/csv/              Saída convertida (.csv)
logs/                  Logs detalhados (rotativos)
```

## 5. Agendamento em produção (Windows)

Em vez do `--loop`, é possível usar o **Agendador de Tarefas** do Windows
chamando `python main.py` no intervalo desejado.

## Notas

- Logs detalhados ficam em `logs/extracao.log` (rotação 5 MB × 5 arquivos).
- O `.env` contém segredos e **não** deve ser versionado (já está no `.gitignore`).
- CSVs são gerados com separador `;` e encoding `utf-8-sig` (compatível com Excel/Power BI).
- O Kaggle possui API oficial (`pip install kaggle`); aqui usamos Selenium por requisito do projeto.
```
