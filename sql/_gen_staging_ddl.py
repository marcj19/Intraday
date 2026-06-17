"""Gera a DDL das tabelas de staging (stg.HSPLIT / stg.HAGENT) a partir do
cabecalho real dos CSVs, evitando digitar 250+ colunas manualmente.

Saida: sql/01_staging_tables.sql  (parte gerada automaticamente)

Regras:
- Todas as colunas entram como NVARCHAR para tolerar dados "sujos" na carga.
  O tratamento/conversao de tipos acontece depois, na procedure.
- Colunas de auditoria (texto longo) recebem tamanho maior.
"""
from __future__ import annotations

from pathlib import Path

CSV_DIR = Path(__file__).resolve().parent.parent / "data" / "csv"
OUT_FILE = Path(__file__).resolve().parent / "01_staging_tables_generated.sql"

# Amostra de cada tipo de arquivo para ler o cabecalho
SOURCES = {
    "stg.HSPLIT": "HSPLIT_2024-08-01.csv",
    "stg.HAGENT": "HAGENT_2024-08-01.csv",
}

# Colunas que devem ser maiores (texto livre de auditoria)
WIDE_COLS = {"Carregado_de", "Carregado_em", "SERVIDOR"}


def col_type(name: str) -> str:
    if name in WIDE_COLS:
        return "NVARCHAR(255)"
    return "NVARCHAR(50)"


def build_table_ddl(table: str, header: list[str]) -> str:
    lines = [f"IF OBJECT_ID('{table}', 'U') IS NOT NULL DROP TABLE {table};",
             f"CREATE TABLE {table} ("]
    col_defs = [f"    [{c}] {col_type(c)} NULL" for c in header]
    lines.append(",\n".join(col_defs))
    lines.append(");")
    lines.append("GO\n")
    return "\n".join(lines)


def main() -> None:
    blocks = [
        "-- ============================================================",
        "-- ARQUIVO GERADO AUTOMATICAMENTE por sql/_gen_staging_ddl.py",
        "-- Tabelas de staging (carga bruta via BULK INSERT).",
        "-- Todas as colunas sao NVARCHAR: o tratamento ocorre na procedure.",
        "-- ============================================================\n",
        "USE IntradayDW;",
        "GO\n",
    ]
    for table, fname in SOURCES.items():
        header = (CSV_DIR / fname).open(encoding="utf-8-sig").readline().strip().split(";")
        blocks.append(f"-- {table}: {len(header)} colunas (origem: {fname})")
        blocks.append(build_table_ddl(table, header))

    OUT_FILE.write_text("\n".join(blocks), encoding="utf-8")
    print(f"Gerado: {OUT_FILE}")


if __name__ == "__main__":
    main()
