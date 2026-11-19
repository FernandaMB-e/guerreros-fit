from pathlib import Path
from fastapi.responses import FileResponse

from fastapi import Depends, FastAPI

from app.core.config import settings
from app.core.deps import get_current_user
from app.routers import (
    auth, clients, dashboard, files, plans, proofs, schedules, subscriptions,
)
from app.services.client_service import PHOTOS_DIR

app = FastAPI(title=settings.app_name)
PHOTOS_DIR.mkdir(parents=True, exist_ok=True)

# Solo el login queda abierto; todo lo demás exige sesión
app.include_router(auth.router, prefix="/api")

protected = [Depends(get_current_user)]
for module in (clients, plans, subscriptions, proofs, schedules, dashboard, files):
    app.include_router(module.router, prefix="/api", dependencies=protected)


@app.get("/api/health")
def health():
    return {"status": "ok"}



# Directorio donde se encontrarán los archivos compilados de Angular.
FRONTEND_DIR = Path(__file__).resolve().parent / "static"
FRONTEND_INDEX = FRONTEND_DIR / "index.html"

# Si existe Angular compilado, FastAPI también servirá la interfaz.
if FRONTEND_INDEX.is_file():

    @app.get("/{requested_path:path}", include_in_schema=False)
    def serve_frontend(requested_path: str):

        requested_file = (FRONTEND_DIR / requested_path).resolve()

        try:
            requested_file.relative_to(FRONTEND_DIR.resolve())
        except ValueError:
            return FileResponse(FRONTEND_INDEX)

        if requested_file.is_file():
            return FileResponse(requested_file)

        # Permite que Angular maneje rutas internas como /horarios.
        return FileResponse(FRONTEND_INDEX)