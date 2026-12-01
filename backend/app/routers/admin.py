import secrets
from datetime import datetime, timezone

import httpx
from bson import ObjectId
from bson.errors import InvalidId
from fastapi import APIRouter, Header, HTTPException, Request
from pydantic import BaseModel

from .. import push
from ..config import settings

router = APIRouter()


class NotifyIn(BaseModel):
    article_id: str
    force: bool = False  # send again even if this article was already notified


def require_admin(token: str | None) -> None:
    if not settings.admin_token:
        raise HTTPException(status_code=503, detail="Admin API disabled (ADMIN_TOKEN not set)")
    if not token or not secrets.compare_digest(token, settings.admin_token):
        raise HTTPException(status_code=401, detail="Invalid admin token")


@router.post("/notify")
async def notify(
    body: NotifyIn, request: Request, x_admin_token: str | None = Header(default=None)
):
    """Send a breaking-news push for an article. Editorial trigger: nothing is sent automatically."""
    require_admin(x_admin_token)
    try:
        oid = ObjectId(body.article_id)
    except InvalidId:
        raise HTTPException(status_code=400, detail="Invalid article id")
    articles = request.app.state.db.articles
    doc = await articles.find_one({"_id": oid})
    if not doc:
        raise HTTPException(status_code=404, detail="Article not found")
    if doc.get("notified_at") and not body.force:
        raise HTTPException(status_code=409, detail="Already notified; pass force=true to resend")
    try:
        result = await push.send_breaking(doc)
    except push.PushNotConfigured as e:
        raise HTTPException(status_code=503, detail=str(e))
    except httpx.HTTPError:
        raise HTTPException(status_code=502, detail="FCM request failed")
    await articles.update_one({"_id": oid}, {"$set": {"notified_at": datetime.now(timezone.utc)}})
    return {"sent": True, "topic": push.topic_for(doc["language"]), "fcm": result}
