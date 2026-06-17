"""Extracao de dados das APIs Airtable (FORECAST e DEPARA_SKILL).

As APIs usam autenticacao via Bearer Token enviado no cabecalho de TODAS as
requisicoes. Os endpoints retornam JSON paginado (campo 'records' + 'offset').

O resultado e normalizado em um DataFrame e salvo como .xlsx em data/downloads/
para seguir o mesmo fluxo de conversao para .csv dos demais arquivos.
"""
from __future__ import annotations

import time
from pathlib import Path

import pandas as pd
import requests

from config import AIRTABLE_ENDPOINTS, AIRTABLE_TOKEN, DOWNLOAD_DIR
from utils.logger import get_logger

logger = get_logger("airtable")

REQUEST_TIMEOUT = 30  # segundos
PAGE_SIZE = 100       # maximo permitido pela API do Airtable
MAX_RETRIES = 5       # tentativas em caso de rate limit (429)


def _get_with_retry(url: str, params: dict) -> requests.Response:
    """GET com retry/backoff exponencial para o rate limit (429) do Airtable."""
    for attempt in range(1, MAX_RETRIES + 1):
        response = requests.get(
            url, headers=_headers(), params=params, timeout=REQUEST_TIMEOUT
        )
        if response.status_code == 429:
            # Distingue rate limit (temporario) de cota mensal esgotada (billing)
            body = response.text or ""
            if "BILLING_LIMIT_EXCEEDED" in body:
                raise RuntimeError(
                    "Cota mensal da API do Airtable esgotada "
                    "(PUBLIC_API_BILLING_LIMIT_EXCEEDED). "
                    "Aguarde o reset mensal ou faca upgrade do plano."
                )
            wait = min(2 ** attempt, 30)  # 2,4,8,16,30...
            logger.warning("429 (rate limit). Tentativa %d/%d; aguardando %ds",
                           attempt, MAX_RETRIES, wait)
            time.sleep(wait)
            continue
        response.raise_for_status()
        return response
    raise RuntimeError(f"Rate limit persistente apos {MAX_RETRIES} tentativas: {url}")


def _headers() -> dict[str, str]:
    return {
        "Authorization": f"Bearer {AIRTABLE_TOKEN}",
        "Content-Type": "application/json",
    }


def _fetch_all_records(url: str) -> list[dict]:
    """Busca todos os registros do endpoint, tratando paginacao via 'offset'."""
    records: list[dict] = []
    offset: str | None = None
    page = 0

    while True:
        params = {"pageSize": PAGE_SIZE}
        if offset:
            params["offset"] = offset

        response = _get_with_retry(url, params)
        payload = response.json()

        page += 1
        batch = payload.get("records", [])
        records.extend(batch)
        logger.info("Pagina %d: %d registros (acumulado: %d)",
                    page, len(batch), len(records))

        offset = payload.get("offset")
        if not offset:
            break

    return records


def _records_to_dataframe(records: list[dict]) -> pd.DataFrame:
    """Achata os 'fields' de cada registro do Airtable em um DataFrame."""
    rows = []
    for rec in records:
        row = {"airtable_id": rec.get("id")}
        row.update(rec.get("fields", {}))
        rows.append(row)
    return pd.DataFrame(rows)


def extract_airtable(name: str, url: str) -> Path:
    """Extrai um endpoint e salva como <name>.xlsx em data/downloads/."""
    logger.info("Iniciando extracao Airtable: %s", name)

    if not AIRTABLE_TOKEN:
        raise RuntimeError("AIRTABLE_TOKEN nao configurado no .env")

    records = _fetch_all_records(url)
    df = _records_to_dataframe(records)

    out_path = DOWNLOAD_DIR / f"{name}.xlsx"
    df.to_excel(out_path, index=False, engine="openpyxl")
    logger.info("%s salvo: %s (%d registros, %d colunas)",
                name, out_path.name, len(df), df.shape[1])
    return out_path


def extract_all_airtable() -> list[Path]:
    """Extrai todos os endpoints configurados. Continua mesmo se um falhar."""
    saved: list[Path] = []
    for name, url in AIRTABLE_ENDPOINTS.items():
        try:
            saved.append(extract_airtable(name, url))
        except Exception:
            logger.exception("Falha na extracao do endpoint %s", name)
    return saved
