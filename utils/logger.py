"""Configuracao de logging detalhado para o pipeline de extracao.

Gera logs simultaneamente no console e em arquivo rotativo dentro de logs/.
"""
from __future__ import annotations

import logging
from logging.handlers import RotatingFileHandler

from config import LOG_DIR

_LOG_FORMAT = "%(asctime)s | %(levelname)-8s | %(name)s | %(message)s"
_DATE_FORMAT = "%Y-%m-%d %H:%M:%S"


def get_logger(name: str = "intraday") -> logging.Logger:
    """Retorna um logger configurado (console + arquivo rotativo)."""
    logger = logging.getLogger(name)
    if logger.handlers:  # evita handlers duplicados em re-execucoes
        return logger

    logger.setLevel(logging.INFO)
    formatter = logging.Formatter(_LOG_FORMAT, datefmt=_DATE_FORMAT)

    console = logging.StreamHandler()
    console.setFormatter(formatter)
    logger.addHandler(console)

    file_handler = RotatingFileHandler(
        LOG_DIR / "extracao.log",
        maxBytes=5 * 1024 * 1024,  # 5 MB por arquivo
        backupCount=5,
        encoding="utf-8",
    )
    file_handler.setFormatter(formatter)
    logger.addHandler(file_handler)

    return logger
