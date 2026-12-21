"""Seed Firestore from data/products.json.
Run by deploy.yml. Locally: PROJECT_ID=<id> FIRESTORE_DB=bravebooks python scripts/seed_products.py
"""
import json
import os
from pathlib import Path

from google.cloud import firestore

db = firestore.Client(project=os.environ["PROJECT_ID"], database=os.environ["FIRESTORE_DB"])
products = json.loads((Path(__file__).parent.parent / "data" / "products.json").read_text())
batch = db.batch()
for p in products:
    p["name_lower"] = p["name"].lower()
    batch.set(db.collection("products").document(p["product_id"]), p)
batch.commit()
print(f"Seeded {len(products)} products")
