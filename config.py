"""Configuracoes centralizadas do projeto de extracao.

Le variaveis do arquivo .env (via python-dotenv) e define os caminhos
de pastas usados por todo o pipeline.
"""
from __future__ import annotations

import os
from pathlib import Path

from dotenv import load_dotenv

# Carrega o .env que esta na raiz do projeto
BASE_DIR = Path(__file__).resolve().parent
load_dotenv(BASE_DIR / ".env")


def _as_bool(value: str | None, default: bool = False) -> bool:
    if value is None:
        return default
    return value.strip().lower() in {"1", "true", "yes", "sim", "s", "y"}


# ---------- Estrutura de pastas ----------
DATA_DIR = BASE_DIR / "data"
DOWNLOAD_DIR = DATA_DIR / "downloads"   # arquivos brutos (.xlsx, .zip)
CSV_DIR = DATA_DIR / "csv"              # saida final (.csv)
LOG_DIR = BASE_DIR / "logs"

for _d in (DOWNLOAD_DIR, CSV_DIR, LOG_DIR):
    _d.mkdir(parents=True, exist_ok=True)

# ---------- Kaggle / Selenium ----------
# Opcionais: Usados somente se o dataset exigir autenticacao
KAGGLE_USERNAME = os.getenv("KAGGLE_USERNAME", "")
KAGGLE_PASSWORD = os.getenv("KAGGLE_PASSWORD", "")
KAGGLE_DATASET_URL = os.getenv(
    "KAGGLE_DATASET_URL",
    "https://www.kaggle.com/datasets/thomassimeo/volumetria-tempos-fictcios",
)
SELENIUM_HEADLESS = _as_bool(os.getenv("SELENIUM_HEADLESS"), default=True)

# Prefixos dos arquivos esperados do Kaggle (o sufixo {DATA} varia por dia)
KAGGLE_FILE_PREFIXES = ("HSPLIT", "HAGENT")

# ---------- Airtable ----------
AIRTABLE_TOKEN = os.getenv("AIRTABLE_TOKEN", "")
AIRTABLE_ENDPOINTS = {
    # nome_logico -> URL
    "FORECAST": os.getenv(
        "FORECAST_URL",
        "https://api.airtable.com/v0/appMDw883DjY0pMej/Result%201",
    ),
    "DEPARA_SKILL": os.getenv(
        "DEPARA_SKILL_URL",
        "https://api.airtable.com/v0/appnlzAmDtFtGBjyt/Result%201",
    ),
}

# ---------- Agendamento ----------
RUN_INTERVAL_MINUTES = int(os.getenv("RUN_INTERVAL_MINUTES", "30"))
