"""Product catalog: Firestore lookups, category filter and name search."""
import os

from flask import Blueprint, jsonify, request
from google.cloud import firestore
from google.cloud.firestore_v1.base_query import FieldFilter

bp = Blueprint("catalog", __name__)
products = firestore.Client(database=os.environ["FIRESTORE_DB"]).collection("products")


@bp.get("/api/products")
def list_products():
    category = request.args.get("category")
    q = request.args.get("q", "").strip().lower()
    query = products.where(filter=FieldFilter("category", "==", category)) if category else products
    items = [d.to_dict() for d in query.stream()]
    if q:  # Firestore has no "contains"; fine for a small catalogue
        items = [
            p for p in items
            if q in p.get("name_lower", "")
            or q in p.get("author", "").lower()
            or q in p.get("description", "").lower()
            or q in p.get("category", "").lower()
        ]
    return jsonify(count=len(items), items=items)


@bp.get("/api/products/<product_id>")
def get_product(product_id):
    doc = products.document(product_id).get()
    if not doc.exists:
        return jsonify(message="Product not found"), 404
    return jsonify(doc.to_dict())
