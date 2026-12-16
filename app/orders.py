"""Orders: Pub/Sub push writes to Cloud SQL MySQL; GET /api/orders reads them."""
import json
import os

import pymysql
from flask import Flask, g, jsonify
from google.oauth2 import id_token

from common import _http, bearer, login_required, pubsub_message

app = Flask(__name__)

SCHEMA = """
CREATE TABLE IF NOT EXISTS orders (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  event_id VARCHAR(64) NOT NULL UNIQUE,
  user_id VARCHAR(128) NOT NULL,
  total DECIMAL(10,2) NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'PLACED',
  items JSON NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_user (user_id)
)
"""


def connect():
    conn = pymysql.connect(
        unix_socket=f"/cloudsql/{os.environ['INSTANCE_CONNECTION_NAME']}",
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
        database=os.environ["DB_NAME"],
        connect_timeout=5,
        autocommit=True,
        cursorclass=pymysql.cursors.DictCursor,
    )
    with conn.cursor() as cur:
        cur.execute(SCHEMA)
    return conn


@app.post("/pubsub")
def consume():
    # Only the Pub/Sub push service account may call this
    try:
        claims = id_token.verify_oauth2_token(bearer(), _http, audience="orders-push")
        if claims.get("email") != os.environ["PUSH_SA"] or not claims.get("email_verified"):
            raise ValueError("wrong caller")
    except Exception:
        return "forbidden", 403

    event_id, d = pubsub_message()
    conn = connect()
    try:
        with conn.cursor() as cur:
            # UNIQUE event_id makes redelivery harmless
            cur.execute(
                "INSERT INTO orders (event_id, user_id, total, items) VALUES (%s, %s, %s, %s) "
                "ON DUPLICATE KEY UPDATE event_id = event_id",
                (event_id, d["userId"], d["total"], json.dumps(d["items"])),
            )
    finally:
        conn.close()
    return "", 204


@app.get("/api/orders")
@login_required
def list_orders():
    conn = connect()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT id, total, status, items, created_at FROM orders "
                "WHERE user_id=%s ORDER BY id DESC LIMIT 50",
                (g.user_id,),
            )
            rows = cur.fetchall()
    finally:
        conn.close()
    for r in rows:
        r["items"] = json.loads(r["items"]) if isinstance(r["items"], str) else r["items"]
        r["total"] = float(r["total"])
        r["created_at"] = str(r["created_at"])
    return jsonify(user_id=g.user_id, orders=rows)
