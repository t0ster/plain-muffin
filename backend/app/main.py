import os

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware


def _csv(name: str, default: str) -> list[str]:
    return [o.strip() for o in os.getenv(name, default).split(",") if o.strip()]


# Origins allowed to call the API from a browser (the Cloudflare-hosted Astro site).
CORS_ALLOW_ORIGINS = _csv("CORS_ALLOW_ORIGINS", "http://localhost:4321")
# Optional regex, e.g. to allow https://plain-muffin.<account>.workers.dev.
CORS_ALLOW_ORIGIN_REGEX = os.getenv("CORS_ALLOW_ORIGIN_REGEX") or None

app = FastAPI(title="plain-muffin API")
app.add_middleware(
    CORSMiddleware,
    allow_origins=CORS_ALLOW_ORIGINS,
    allow_origin_regex=CORS_ALLOW_ORIGIN_REGEX,
    allow_methods=["GET"],
    allow_headers=["*"],
)


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/api/hello")
def hello(name: str = "muffin") -> dict[str, str]:
    return {"message": f"Hello, {name}!", "version": os.getenv("APP_VERSION", "dev")}
