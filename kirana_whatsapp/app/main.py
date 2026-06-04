import os
from fastapi import FastAPI
from contextlib import asynccontextmanager
from apscheduler.schedulers.asyncio import AsyncIOScheduler
from app.api.webhook import router as webhook_router
from app.services.timeout import check_timed_out_sessions
from app.utils.logger import get_logger

logger = get_logger(__name__)
scheduler = AsyncIOScheduler()


@asynccontextmanager
async def lifespan(app: FastAPI):
    scheduler.add_job(check_timed_out_sessions, "interval", minutes=15, id="timeout_check")
    scheduler.start()
    logger.info("Scheduler started")
    yield
    scheduler.shutdown()
    logger.info("Scheduler stopped")


app = FastAPI(title="AISmartLive", version="1.0.0", lifespan=lifespan)
app.include_router(webhook_router)


@app.get("/health")
async def health():
    return {"status": "ok", "environment": os.getenv("ENVIRONMENT", "development")}
