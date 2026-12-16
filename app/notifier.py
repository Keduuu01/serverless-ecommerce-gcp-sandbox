"""Order-confirmation email over SMTP (Pub/Sub push). Use port 587 or 465; GCP blocks 25."""
import os
import smtplib
import ssl
from email.message import EmailMessage
from email.utils import formataddr
from html import escape

from flask import Flask

from common import pubsub_message

SMTP_HOST = os.environ["SMTP_HOST"]
SMTP_PORT = int(os.environ.get("SMTP_PORT", "587"))
SMTP_USERNAME = os.environ["SMTP_USERNAME"]
FROM_EMAIL = os.environ["FROM_EMAIL"]
FROM_NAME = os.environ.get("FROM_NAME", "Mastermind Books")
SMTP_PASSWORD = os.environ["SMTP_PASSWORD"]  # injected from Secret Manager
app = Flask(__name__)


def build_message(to, d):
    lines = [f"- {i['name']} x{i['qty']}  (${float(i['price']):.2f} each)" for i in d["items"]]
    text = (
        "Thanks for shopping at Mastermind Books!\n\n"
        "Your order has been received:\n\n"
        + "\n".join(lines)
        + f"\n\nTotal: ${float(d['total']):.2f}\n\nWe will let you know when it ships.\n"
    )
    rows = "".join(
        f"<li>{escape(str(i['name']))} &times; {int(i['qty'])} "
        f"(${float(i['price']):.2f} each)</li>"
        for i in d["items"]
    )
    html = (
        "<p>Thanks for shopping at Mastermind Books!</p><p>Your order has been received:</p>"
        f"<ul>{rows}</ul><p><b>Total: ${float(d['total']):.2f}</b></p>"
        "<p>We will let you know when it ships.</p>"
    )
    msg = EmailMessage()
    msg["Subject"] = "Your Mastermind Books order confirmation"
    msg["From"] = formataddr((FROM_NAME, FROM_EMAIL))
    msg["To"] = to
    msg.set_content(text)
    msg.add_alternative(html, subtype="html")
    return msg


def send(msg):
    ctx = ssl.create_default_context()
    if SMTP_PORT == 465:
        server = smtplib.SMTP_SSL(SMTP_HOST, SMTP_PORT, timeout=10, context=ctx)
    else:
        server = smtplib.SMTP(SMTP_HOST, SMTP_PORT, timeout=10)
    with server:
        if SMTP_PORT != 465:
            server.starttls(context=ctx)
        server.login(SMTP_USERNAME, SMTP_PASSWORD)
        server.send_message(msg)


@app.post("/pubsub")
def handler():
    # Caller is authenticated by Cloud Run IAM (push service account only)
    _, d = pubsub_message()
    to = d.get("email")
    if not to:
        print("No email on event, skipping")
        return "", 204
    try:
        send(build_message(to, d))
        print(f"Confirmation sent to {to}")
    except (smtplib.SMTPException, OSError) as e:
        # Log and acknowledge, do not retry forever
        print(f"SMTP send failed for {to}: {type(e).__name__}: {e}")
    return "", 204
