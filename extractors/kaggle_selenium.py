"""Download dos arquivos HSPLIT e HAGENT do Kaggle via Selenium.

Fluxo:
1. Abre o Chrome (headless opcional) configurando a pasta de download.
2. Faz login automatico no Kaggle com usuario/senha do .env.
3. Navega ate a pagina do dataset e aciona o download (zip com os arquivos).
4. Descompacta o zip e localiza os arquivos pelos prefixos HSPLIT / HAGENT.

Observacao: o Kaggle tambem possui uma API oficial (pip install kaggle) que
seria mais estavel; este modulo usa Selenium por exigencia do projeto.
"""
from __future__ import annotations

import time
import zipfile
from pathlib import Path

from selenium import webdriver
from selenium.webdriver.chrome.options import Options
from selenium.webdriver.chrome.service import Service
from selenium.webdriver.common.by import By
from selenium.webdriver.support import expected_conditions as EC
from selenium.webdriver.support.ui import WebDriverWait
from webdriver_manager.chrome import ChromeDriverManager

from config import (
    DOWNLOAD_DIR,
    KAGGLE_DATASET_URL,
    KAGGLE_FILE_PREFIXES,
    KAGGLE_PASSWORD,
    KAGGLE_USERNAME,
    SELENIUM_HEADLESS,
)
from utils.logger import get_logger

logger = get_logger("kaggle")

LOGIN_URL = "https://www.kaggle.com/account/login?phase=emailSignIn"
WAIT_TIMEOUT = 40  # segundos


def _build_driver() -> webdriver.Chrome:
    options = Options()
    if SELENIUM_HEADLESS:
        options.add_argument("--headless=new")
    options.add_argument("--no-sandbox")
    options.add_argument("--disable-dev-shm-usage")
    options.add_argument("--disable-gpu")
    options.add_argument("--window-size=1920,1080")

    # Define a pasta de download automatico do Chrome
    prefs = {
        "download.default_directory": str(DOWNLOAD_DIR),
        "download.prompt_for_download": False,
        "download.directory_upgrade": True,
        "safebrowsing.enabled": True,
    }
    options.add_experimental_option("prefs", prefs)

    service = Service(ChromeDriverManager().install())
    driver = webdriver.Chrome(service=service, options=options)
    driver.set_page_load_timeout(120)
    return driver


def _login(driver: webdriver.Chrome) -> None:
    if not KAGGLE_USERNAME or not KAGGLE_PASSWORD:
        raise RuntimeError("KAGGLE_USERNAME/KAGGLE_PASSWORD nao configurados no .env")

    logger.info("Acessando pagina de login do Kaggle")
    driver.get(LOGIN_URL)
    wait = WebDriverWait(driver, WAIT_TIMEOUT)

    email = wait.until(EC.presence_of_element_located((By.NAME, "email")))
    email.clear()
    email.send_keys(KAGGLE_USERNAME)

    password = driver.find_element(By.NAME, "password")
    password.clear()
    password.send_keys(KAGGLE_PASSWORD)

    # Botao de sign in
    driver.find_element(
        By.XPATH, "//button[contains(., 'Sign In') or contains(., 'Entrar')]"
    ).click()

    # Aguarda redirecionamento (URL deixa de conter '/login')
    wait.until(lambda d: "login" not in d.current_url.lower())
    logger.info("Login no Kaggle realizado com sucesso")


def _trigger_download(driver: webdriver.Chrome) -> None:
    logger.info("Abrindo dataset: %s", KAGGLE_DATASET_URL)
    driver.get(KAGGLE_DATASET_URL)
    wait = WebDriverWait(driver, WAIT_TIMEOUT)

    # O botao "Download" do dataset costuma ter aria-label/texto "Download"
    download_btn = wait.until(
        EC.element_to_be_clickable(
            (By.XPATH, "//button[contains(., 'Download') or @aria-label='Download']")
        )
    )
    download_btn.click()
    
    # Kaggle UI Update: Clica na opcao "Download dataset as zip" dentro do popup
    try:
        # Procuramos por qualquer elemento que tenha o texto indicando o download em zip
        zip_option = wait.until(
            EC.element_to_be_clickable(
                (By.XPATH, "//*[contains(text(), 'Download dataset as zip')]")
            )
        )
        zip_option.click()
        logger.info("Opcao 'Download dataset as zip' clicada.")
    except Exception:
        logger.info("Nenhuma opcao de zip extra encontrada, aguardando download direto.")
        
    logger.info("Download acionado; aguardando conclusao do arquivo")


def _wait_download_complete(timeout: int = 180) -> Path:
    """Aguarda ate nao haver arquivos .crdownload ou .tmp e retorna o mais recente .zip."""
    start_time = time.time()
    deadline = start_time + timeout
    
    # Aguarda o Chrome registrar o inicio do download
    time.sleep(2)
    
    while time.time() < deadline:
        partial = list(DOWNLOAD_DIR.glob("*.crdownload")) + list(DOWNLOAD_DIR.glob("*.tmp"))
        finished = [
            p for p in DOWNLOAD_DIR.iterdir()
            if p.is_file() and p.suffix.lower() == ".zip" and p.stat().st_mtime >= start_time - 10
        ]
        
        if not partial and finished:
            newest = max(finished, key=lambda p: p.stat().st_mtime)
            logger.info("Download concluido: %s", newest.name)
            return newest
        time.sleep(2)
    raise TimeoutError("Download do Kaggle nao concluiu no tempo esperado")


def _extract_target_files(archive: Path) -> list[Path]:
    """Descompacta (se zip) e retorna os arquivos HSPLIT/HAGENT encontrados."""
    found: list[Path] = []

    if archive.suffix.lower() == ".zip":
        logger.info("Descompactando %s", archive.name)
        with zipfile.ZipFile(archive) as zf:
            zf.extractall(DOWNLOAD_DIR)

    for path in DOWNLOAD_DIR.rglob("*.xlsx"):
        if path.name.upper().startswith(KAGGLE_FILE_PREFIXES):
            found.append(path)
            logger.info("Arquivo alvo localizado: %s", path.name)

    if not found:
        logger.warning("Nenhum arquivo com prefixos %s encontrado",
                       KAGGLE_FILE_PREFIXES)
    return found


def extract_kaggle_files() -> list[Path]:
    """Executa o fluxo completo de download e retorna os .xlsx alvo."""
    driver = None
    try:
        driver = _build_driver()
        _login(driver)
        _trigger_download(driver)
        archive = _wait_download_complete()
        return _extract_target_files(archive)
    except Exception:
        logger.exception("Falha na extracao via Kaggle/Selenium")
        return []
    finally:
        if driver is not None:
            driver.quit()
            logger.info("Navegador encerrado")
