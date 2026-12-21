"""Orders in Firestore: written by the Pub/Sub consumer, read by GET /api/orders."""
import os
from datetime import datetime, timezone

from flask import Blueprint, g, jsonify
from google.api_core.exceptions import AlreadyExists
from google.cloud import firestore
from google.cloud.firestore_v1.base_query import FieldFilter

from common import login_required

bp = Blueprint("orders", __name__)
orders = firestore.Client(database=os.environ["FIRESTORE_DB"]).collection("orders")


def save_order(event_id, d):
    """Return False if this event was already saved (Pub/Sub can redeliver)."""
    try:
        orders.document(event_id).create(
            {
                "user_id": d["userId"],
                "items": d["items"],
                "total": d["total"],
                "status": "PLACED",
                "created_at": datetime.now(timezone.utc),
            }
        )
    except AlreadyExists:
        return False
    return True


@bp.get("/api/orders")
@login_required
def list_orders():
    query = orders.where(filter=FieldFilter("user_id", "==", g.user_id))
    # Sorted here so that no composite index is needed
    docs = sorted(query.stream(), key=lambda d: d.to_dict()["created_at"], reverse=True)[:50]
    rows = []
    for doc in docs:
        r = doc.to_dict()
        r["id"] = doc.id
        r["created_at"] = r["created_at"].strftime("%Y-%m-%d %H:%M:%S")
        rows.append(r)
    return jsonify(user_id=g.user_id, orders=rows)
