"""Orquestrador da extracao do Relatorio Intraday.

Pipeline executado a cada ciclo:
    1. Baixa HSPLIT/HAGENT do Kaggle (Selenium).
    2. Extrai FORECAST/DEPARA_SKILL das APIs Airtable (Bearer Token).
    3. Converte todos os .xlsx baixados para .csv.

Modos de uso:
    python main.py            -> executa uma unica vez
    python main.py --loop     -> executa periodicamente (RUN_INTERVAL_MINUTES)

Para agendamento em producao no Windows, tambem e possivel usar o
Agendador de Tarefas chamando "python main.py" (modo unico) no intervalo desejado.
"""
from __future__ import annotations

import argparse
import time

import schedule

from config import RUN_INTERVAL_MINUTES
from extractors.airtable_api import extract_all_airtable
from extractors.kaggle_selenium import extract_kaggle_files
from utils.converter import convert_all
from utils.logger import get_logger

logger = get_logger("main")


def run_pipeline() -> None:
    """Executa um ciclo completo de extracao + conversao."""
    logger.info("=" * 60)
    logger.info("INICIO DO CICLO DE EXTRACAO")
    logger.info("=" * 60)

    xlsx_files = []

    # 1) Kaggle (Selenium)
    try:
        xlsx_files += extract_kaggle_files()
    except Exception:
        logger.exception("Erro inesperado na etapa Kaggle")

    # 2) Airtable (API)
    try:
        xlsx_files += extract_all_airtable()
    except Exception:
        logger.exception("Erro inesperado na etapa Airtable")

    # 3) Conversao xlsx -> csv
    if xlsx_files:
        csvs = convert_all(xlsx_files)
        logger.info("Total de arquivos CSV gerados: %d", len(csvs))
    else:
        logger.warning("Nenhum arquivo .xlsx foi extraido neste ciclo")

    logger.info("FIM DO CICLO DE EXTRACAO")


def run_loop() -> None:
    """Agenda e executa o pipeline periodicamente."""
    logger.info("Modo agendado: execucao a cada %d minutos", RUN_INTERVAL_MINUTES)
    run_pipeline()  # executa imediatamente na inicializacao
    schedule.every(RUN_INTERVAL_MINUTES).minutes.do(run_pipeline)
    while True:
        schedule.run_pending()
        time.sleep(1)


def main() -> None:
    parser = argparse.ArgumentParser(description="Extracao Relatorio Intraday")
    parser.add_argument(
        "--loop",
        action="store_true",
        help="Executa periodicamente conforme RUN_INTERVAL_MINUTES",
    )
    args = parser.parse_args()

    if args.loop:
        run_loop()
    else:
        run_pipeline()


if __name__ == "__main__":
    main()
