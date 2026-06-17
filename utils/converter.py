"""Conversao de arquivos .xlsx para .csv."""
from __future__ import annotations

from pathlib import Path

import pandas as pd

from config import CSV_DIR
from utils.logger import get_logger

logger = get_logger("converter")


def xlsx_to_csv(xlsx_path: Path, out_dir: Path = CSV_DIR) -> list[Path]:
    """Converte um arquivo .xlsx em um ou mais .csv (um por planilha).

    - Planilha unica  -> <nome>.csv
    - Multiplas abas  -> <nome>__<aba>.csv

    Retorna a lista de arquivos .csv gerados.
    """
    xlsx_path = Path(xlsx_path)
    out_dir.mkdir(parents=True, exist_ok=True)

    try:
        sheets = pd.read_excel(xlsx_path, sheet_name=None, engine="openpyxl")
    except Exception:
        logger.exception("Falha ao ler o arquivo XLSX: %s", xlsx_path.name)
        raise

    generated: list[Path] = []
    stem = xlsx_path.stem

    for sheet_name, df in sheets.items():
        if len(sheets) == 1:
            csv_path = out_dir / f"{stem}.csv"
        else:
            safe_sheet = "".join(c if c.isalnum() else "_" for c in sheet_name)
            csv_path = out_dir / f"{stem}__{safe_sheet}.csv"

        df.to_csv(csv_path, index=False, encoding="utf-8-sig", sep=";")
        generated.append(csv_path)
        logger.info("Convertido: %s -> %s (%d linhas)",
                    xlsx_path.name, csv_path.name, len(df))

    return generated


def convert_all(xlsx_paths: list[Path], out_dir: Path = CSV_DIR) -> list[Path]:
    """Converte uma lista de arquivos .xlsx, ignorando os que falharem."""
    results: list[Path] = []
    for path in xlsx_paths:
        try:
            results.extend(xlsx_to_csv(path, out_dir))
        except Exception:
            logger.error("Pulando arquivo com erro de conversao: %s", path)
    return results
