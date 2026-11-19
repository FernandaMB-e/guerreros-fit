
from __future__ import annotations

import ctypes
import logging
import os
import secrets
import socket
import sys
import threading
import time
import urllib.request
import webbrowser

from pathlib import Path


# ==========================================
# CONFIGURACION GENERAL
# ==========================================

APP_NAME = "Guerreros Fit"

HEALTH_TIMEOUT = 30
SERVER_HOST = "127.0.0.1"


# ==========================================
# OBTENER DIRECTORIO DE RECURSOS
# ==========================================

def resource_root() -> Path:

    if getattr(sys, "frozen", False):

        return Path(sys._MEIPASS).resolve()

    return Path(__file__).resolve().parent


ROOT = resource_root()


# ==========================================
# DIRECTORIO DE DATOS DEL USUARIO
# ==========================================

def user_data_dir() -> Path:

    base = os.environ.get("LOCALAPPDATA")

    if base:

        return Path(base) / "GuerrerosFit"

    return Path.home() / ".local" / "share" / "GuerrerosFit"


# ==========================================
# CONFIGURAR LOGGING
# ==========================================

def configure_logging(logs_dir: Path) -> Path:

    log_path = logs_dir / "guerreros-fit.log"

    root_logger = logging.getLogger()

    root_logger.setLevel(logging.INFO)

    # Eliminar configuraciones anteriores
    # para evitar conflictos con Uvicorn y Alembic.

    for handler in list(root_logger.handlers):

        root_logger.removeHandler(handler)

        try:
            handler.close()

        except Exception:
            pass

    # Crear nuestro propio archivo de registros.

    file_handler = logging.FileHandler(
        str(log_path),
        mode="a",
        encoding="utf-8"
    )

    file_handler.setLevel(logging.INFO)

    formatter = logging.Formatter(
        "%(asctime)s | %(levelname)s | %(name)s | %(message)s",
        datefmt="%Y-%m-%d %H:%M:%S"
    )

    file_handler.setFormatter(formatter)

    root_logger.addHandler(file_handler)

    logging.captureWarnings(True)

    return log_path


# ==========================================
# CONFIGURAR ENTORNO DE EJECUCION
# ==========================================

def configure_runtime() -> Path:

    data_dir = user_data_dir()

    uploads_dir = data_dir / "uploads"

    logs_dir = data_dir / "logs"

    # Crear directorios necesarios.

    data_dir.mkdir(parents=True, exist_ok=True)

    uploads_dir.mkdir(parents=True, exist_ok=True)

    logs_dir.mkdir(parents=True, exist_ok=True)

    # Configurar primero los registros.

    configure_logging(logs_dir)

    logging.info("Preparando entorno de Guerreros Fit.")

    # Configurar base de datos SQLite.

    database_path = data_dir / "guerreros.db"

    database_url = (
        "sqlite:///"
        + database_path.as_posix()
    )

    os.environ["DATABASE_URL"] = database_url

    logging.info("Base de datos: %s", database_path)

    # Configurar directorio de archivos.

    os.environ["UPLOAD_DIR"] = str(uploads_dir)

    logging.info("Directorio de archivos: %s", uploads_dir)

    # Generar clave secreta persistente.

    secret_file = data_dir / ".secret_key"

    if not secret_file.exists():

        try:

            with secret_file.open(
                "x",
                encoding="utf-8"
            ) as file:

                file.write(secrets.token_urlsafe(48))

        except FileExistsError:

            pass

    secret_key = secret_file.read_text(
        encoding="utf-8"
    ).strip()

    if not secret_key:

        raise RuntimeError(
            "No se pudo generar la clave secreta."
        )

    os.environ["SECRET_KEY"] = secret_key

    logging.info("Entorno configurado correctamente.")

    return data_dir


# ==========================================
# INICIALIZAR BASE DE DATOS
# ==========================================

def initialize_database():

    logging.info("Iniciando migraciones de SQLite.")

    # Agregar la ruta del backend a Python.

    root_path = str(ROOT)

    if root_path not in sys.path:

        sys.path.insert(0, root_path)

    os.chdir(ROOT)

    from alembic import command

    from alembic.config import Config

    # Crear configuracion de Alembic sin cargar
    # la configuracion de logging del archivo .ini.
    #
    # Esto evita que fileConfig() reemplace
    # nuestros registros durante el arranque.

    alembic_config = Config()

    migrations_path = str(
        (ROOT / "alembic").resolve()
    )

    alembic_config.set_main_option(
        "script_location",
        migrations_path.replace("%", "%%")
    )

    alembic_config.set_main_option(
        "sqlalchemy.url",
        os.environ["DATABASE_URL"].replace("%", "%%")
    )

    # Ejecutar migraciones.

    command.upgrade(
        alembic_config,
        "head"
    )

    logging.info("Migraciones completadas.")

    # Crear datos iniciales.

    from app.db.seed import run as seed_database

    seed_database()

    logging.info("Datos iniciales preparados.")


# ==========================================
# OBTENER PUERTO DISPONIBLE
# ==========================================

def get_free_port() -> int:

    with socket.socket(
        socket.AF_INET,
        socket.SOCK_STREAM
    ) as sock:

        sock.bind((SERVER_HOST, 0))

        return int(sock.getsockname()[1])


# ==========================================
# INICIAR SERVIDOR FASTAPI
# ==========================================

def start_server():

    import uvicorn

    port = get_free_port()

    logging.info(
        "Iniciando FastAPI en el puerto %s.",
        port
    )

    # Desactivar la configuracion predeterminada
    # de logging de Uvicorn.

    config = uvicorn.Config(
        "app.main:app",
        host=SERVER_HOST,
        port=port,
        log_level="warning",
        access_log=False,
        log_config=None,
    )

    server = uvicorn.Server(config)

    # Ejecutar servidor en un hilo independiente.

    def run_server():

        try:

            server.run()

        except Exception:

            logging.exception(
                "Error interno del servidor FastAPI."
            )

    server_thread = threading.Thread(
        target=run_server,
        name="GuerrerosFitAPI",
        daemon=True
    )

    server_thread.start()

    # Comprobar que FastAPI responde.

    health_url = (
        f"http://{SERVER_HOST}:{port}/api/health"
    )

    for _ in range(HEALTH_TIMEOUT * 4):

        if not server_thread.is_alive():

            logging.error(
                "El hilo del servidor se detuvo durante el arranque."
            )

            break

        try:

            with urllib.request.urlopen(
                health_url,
                timeout=1
            ) as response:

                if response.status == 200:

                    logging.info(
                        "FastAPI iniciado correctamente."
                    )

                    return (
                        server,
                        server_thread,
                        f"http://{SERVER_HOST}:{port}/"
                    )

        except Exception:

            time.sleep(0.25)

    # Si no pudo iniciar, detener el servidor.

    server.should_exit = True

    server_thread.join(timeout=8)

    raise RuntimeError(
        "FastAPI no pudo iniciar correctamente. "
        "Consulta el archivo guerreros-fit.log."
    )


# ==========================================
# MOSTRAR MENSAJE DE WINDOWS
# ==========================================

def show_windows_message(
    message: str,
    title: str = APP_NAME,
    flags: int = 0x40
):

    try:

        if os.name == "nt":

            return ctypes.windll.user32.MessageBoxW(
                None,
                message,
                title,
                flags | 0x10000
            )

    except Exception:

        logging.exception(
            "No se pudo mostrar el mensaje de Windows."
        )

    print(message)

    return 0


# ==========================================
# VENTANA DEL LANZADOR
# ==========================================

def show_launcher(app_url: str):

    message = (
        "Guerreros Fit esta funcionando correctamente.\n\n"
        f"Direccion: {app_url}\n\n"
        "La aplicacion esta abierta en tu navegador.\n\n"
        "IMPORTANTE:\n"
        "Mantén esta ventana abierta mientras utilizas "
        "Guerreros Fit.\n\n"
        "Al pulsar Aceptar se detendra el servidor "
        "y se cerrara la aplicacion."
    )

    show_windows_message(
        message,
        APP_NAME,
        0x40
    )


# ==========================================
# DETENER SERVIDOR
# ==========================================

def stop_server(server, server_thread):

    if server is None:

        return

    logging.info(
        "Cerrando servidor de Guerreros Fit."
    )

    server.should_exit = True

    if server_thread is not None:

        if server_thread.is_alive():

            server_thread.join(timeout=10)

            if server_thread.is_alive():

                logging.warning(
                    "El servidor no termino dentro del tiempo esperado."
                )

    logging.info(
        "Servidor detenido."
    )


# ==========================================
# FUNCION PRINCIPAL
# ==========================================

def main() -> int:

    data_dir = user_data_dir()

    server = None

    server_thread = None

    app_url = None

    # --------------------------------------
    # PREPARAR SISTEMA
    # --------------------------------------

    try:

        data_dir = configure_runtime()

        logging.info(
            "========================================"
        )

        logging.info(
            "Iniciando %s",
            APP_NAME
        )

        logging.info(
            "Version ejecutable: %s",
            getattr(sys, "frozen", False)
        )

        # Preparar base de datos.

        initialize_database()

        # Iniciar servidor.

        server, server_thread, app_url = start_server()

    except Exception as error:

        error_text = (
            f"{type(error).__name__}: {error}"
        )

        try:

            logging.exception(
                "No se pudo iniciar Guerreros Fit."
            )

            logging.shutdown()

        except Exception:

            pass

        show_windows_message(
            (
                "No se pudo iniciar Guerreros Fit.\n\n"
                f"{error_text}\n\n"
                "Consulta el registro del sistema en:\n\n"
                f"{data_dir / 'logs' / 'guerreros-fit.log'}"
            ),
            APP_NAME,
            0x10
        )

        return 1

    # --------------------------------------
    # ABRIR INTERFAZ
    # --------------------------------------

    try:

        logging.info(
            "Abriendo navegador."
        )

        browser_opened = webbrowser.open(
            app_url,
            new=2
        )

        if not browser_opened:

            logging.warning(
                "No se pudo abrir el navegador automaticamente."
            )

        # Mantener el servidor funcionando
        # hasta que el usuario cierre la ventana.

        show_launcher(app_url)

    except Exception as error:

        logging.exception(
            "Error al abrir la interfaz de Guerreros Fit."
        )

        show_windows_message(
            (
                "Ocurrio un error al abrir Guerreros Fit.\n\n"
                f"{type(error).__name__}: {error}\n\n"
                "Consulta el archivo de registros."
            ),
            APP_NAME,
            0x10
        )

        return 1

    finally:

        # Garantizar el cierre del servidor.

        stop_server(
            server,
            server_thread
        )

    logging.info(
        "Guerreros Fit se cerro correctamente."
    )

    logging.shutdown()

    return 0


# ==========================================
# INICIO DEL PROGRAMA
# ==========================================

if __name__ == "__main__":

    raise SystemExit(main())
