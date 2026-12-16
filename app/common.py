"""Shared helpers: Identity Platform auth and Pub/Sub push decoding."""
import base64
import json
import os
from functools import wraps

from flask import g, jsonify, request
from google.auth.transport import requests as google_requests
from google.oauth2 import id_token

_http = google_requests.Request()


def bearer():
    header = request.headers.get("Authorization", "")
    return header[7:] if header.startswith("Bearer ") else ""


def login_required(fn):
    """Replaces the API Gateway Cognito JWT authorizer."""

    @wraps(fn)
    def wrapper(*args, **kwargs):
        project = os.environ["PROJECT_ID"]
        try:
            claims = id_token.verify_firebase_token(bearer(), _http, audience=project)
            if claims["iss"] != f"https://securetoken.google.com/{project}":
                raise ValueError("wrong issuer")
            if not claims.get("email_verified"):
                raise ValueError("email not verified")
        except Exception:
            return jsonify(message="Unauthorized"), 401
        g.user_id, g.email = claims["sub"], claims.get("email")
        return fn(*args, **kwargs)

    return wrapper


def pubsub_message():
    """Return (message_id, payload) from a Pub/Sub push request."""
    msg = request.get_json()["message"]
    return msg["messageId"], json.loads(base64.b64decode(msg["data"]))
