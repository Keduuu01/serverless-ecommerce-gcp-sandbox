"""Shopping cart: CRUD in Firestore + checkout event to Pub/Sub."""
import json
import os
from datetime import datetime, timedelta, timezone

from flask import Blueprint, g, jsonify, request
from google.cloud import firestore, pubsub_v1

from common import login_required

bp = Blueprint("cart", __name__)
db = firestore.Client(database=os.environ["FIRESTORE_DB"])
publisher = pubsub_v1.PublisherClient()
TOPIC = os.environ["CHECKOUT_TOPIC"]


def cart_ref():
    return db.collection("carts").document(g.user_id)


def stored_items():
    return (cart_ref().get().to_dict() or {}).get("items", [])


@bp.get("/api/cart")
@login_required
def get_cart():
    return jsonify(items=stored_items())


@bp.put("/api/cart")
@login_required
def put_cart():
    items = (request.get_json(force=True, silent=True) or {}).get("items", [])
    cart_ref().set({"items": items, "expire_at": datetime.now(timezone.utc) + timedelta(days=7)})
    return jsonify(items=items)


@bp.post("/api/cart/checkout")
@login_required
def checkout():
    items = []
    for line in stored_items():
        # Price and name come from the catalogue, never from the browser
        doc = db.collection("products").document(str(line.get("product_id"))).get()
        qty = int(line.get("qty", 0))
        if doc.exists and qty > 0:
            p = doc.to_dict()
            items.append({"product_id": doc.id, "name": p["name"], "price": p["price"], "qty": qty})
    if not items:
        return jsonify(message="Cart is empty"), 400

    total = round(sum(i["price"] * i["qty"] for i in items), 2)
    event = {"userId": g.user_id, "email": g.email, "items": items, "total": total}
    publisher.publish(TOPIC, json.dumps(event).encode()).result(timeout=10)
    cart_ref().delete()
    return jsonify(message="Order accepted - confirmation email on its way", total=total), 202
