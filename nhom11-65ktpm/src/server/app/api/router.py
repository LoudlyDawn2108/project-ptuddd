"""Router gốc `/api`: mỗi module tính năng đăng ký router con tại đây."""

from fastapi import APIRouter

from app.api.routes import ai, auth, daily_plan, events, health, leaderboard, lessons, me, path, placement, pronunciation, statistics, sync

api_router = APIRouter()
api_router.include_router(health.router)
api_router.include_router(auth.router)
api_router.include_router(me.router)
api_router.include_router(lessons.router)
api_router.include_router(ai.router)
api_router.include_router(events.router)
api_router.include_router(path.router)
api_router.include_router(placement.router)
api_router.include_router(pronunciation.router)
api_router.include_router(statistics.router)
api_router.include_router(daily_plan.router)
api_router.include_router(leaderboard.router)
api_router.include_router(sync.router)
