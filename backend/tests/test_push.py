import pytest
from bson import ObjectId
from fastapi import HTTPException

from app import push
from app.config import settings
from app.routers.admin import require_admin


def article(**kw):
    base = {
        "_id": ObjectId(),
        "title": "Big story",
        "summary": "Short summary.",
        "source": "NDTV",
        "language": "hi",
    }
    return {**base, **kw}


def test_message_targets_language_topic_and_carries_article_id():
    a = article()
    m = push.build_message(a)["message"]
    assert m["topic"] == "breaking-hi"
    assert m["data"]["article_id"] == str(a["_id"])
    assert m["android"]["notification"]["channel_id"] == "breaking_news"
    assert m["notification"]["title"] == "Big story"


def test_long_summary_truncated_and_empty_falls_back_to_source():
    long = push.build_message(article(summary="x" * 500))["message"]["notification"]["body"]
    assert len(long) <= 140 and long.endswith("…")
    assert push.build_message(article(summary=""))["message"]["notification"]["body"] == "NDTV"


def test_admin_disabled_without_token(monkeypatch):
    monkeypatch.setattr(settings, "admin_token", "")
    with pytest.raises(HTTPException) as e:
        require_admin("anything")
    assert e.value.status_code == 503


def test_admin_rejects_wrong_token(monkeypatch):
    monkeypatch.setattr(settings, "admin_token", "secret")
    require_admin("secret")
    for bad in (None, "", "nope"):
        with pytest.raises(HTTPException) as e:
            require_admin(bad)
        assert e.value.status_code == 401
