"""Breaking-news push via Firebase Cloud Messaging (HTTP v1).

Devices subscribe to one topic per language (``breaking-en``, ``breaking-hi``, ``breaking-mr``);
the app does that itself when the user turns "Breaking news" on, so the server never stores tokens.
"""
import asyncio
import json
import logging

import httpx

from .config import settings

log = logging.getLogger("newsapp.push")

FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging"
CHANNEL_ID = "breaking_news"  # created natively in MainActivity.kt


class PushNotConfigured(RuntimeError):
    pass


def topic_for(language: str) -> str:
    return f"breaking-{language}"


def build_message(article: dict) -> dict:
    """FCM v1 message body for one article document. Pure, so it is unit-tested."""
    summary = (article.get("summary") or "").strip()
    if len(summary) > 140:
        summary = summary[:139].rstrip() + "…"
    return {
        "message": {
            "topic": topic_for(article["language"]),
            "notification": {"title": article["title"], "body": summary or article["source"]},
            "data": {"article_id": str(article["_id"]), "source": article["source"]},
            "android": {
                "priority": "HIGH",
                "notification": {"channel_id": CHANNEL_ID, "tag": str(article["_id"])},
            },
        }
    }


def _access_token() -> str:
    from google.auth.transport.requests import Request
    from google.oauth2 import service_account

    creds = service_account.Credentials.from_service_account_info(
        json.loads(settings.fcm_service_account_json), scopes=[FCM_SCOPE]
    )
    creds.refresh(Request())
    return creds.token


async def send_breaking(article: dict) -> dict:
    if not (settings.fcm_project_id and settings.fcm_service_account_json):
        raise PushNotConfigured("FCM_PROJECT_ID and FCM_SERVICE_ACCOUNT_JSON are not set")
    token = await asyncio.to_thread(_access_token)
    url = f"https://fcm.googleapis.com/v1/projects/{settings.fcm_project_id}/messages:send"
    async with httpx.AsyncClient(timeout=15) as client:
        res = await client.post(
            url, json=build_message(article), headers={"Authorization": f"Bearer {token}"}
        )
    if res.status_code != 200:
        log.error("FCM rejected message: %s %s", res.status_code, res.text)
        res.raise_for_status()
    return res.json()
