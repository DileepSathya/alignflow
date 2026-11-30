from fastapi.staticfiles import StaticFiles
from fastapi.responses import FileResponse
from pathlib import Path
from app.main import app


class ReleaseStaticFiles(StaticFiles):
    async def get_response(self, path, scope):
        response = await super().get_response(path, scope)
        # Flutter uses stable filenames; require validation after each release.
        response.headers["Cache-Control"] = "no-cache, must-revalidate"
        return response


@app.get("/flutter_service_worker.js", include_in_schema=False)
def retire_flutter_service_worker():
    return FileResponse(
        Path(__file__).with_name("flutter_service_worker.js"),
        media_type="application/javascript",
        headers={"Cache-Control": "no-store"},
    )


# Register after all API routes so the packaged web client can share their origin.
app.mount("/", ReleaseStaticFiles(directory="/opt/vclear/web", html=True), name="web")
