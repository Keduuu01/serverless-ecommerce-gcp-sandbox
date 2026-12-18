"""One Cloud Run service: website, APIs and Pub/Sub consumers."""
import json
import os

from flask import Flask, Response, send_from_directory
from google.cloud import pubsub_v1

import cart
import catalog
import notifier
import orders

app = Flask(__name__)
for module in (catalog, cart, orders):
    app.register_blueprint(module.bp)


@app.get("/")
def home():
    return send_from_directory("static", "index.html")


@app.get("/config.js")
def config():
    body = "window.APP_CONFIG=" + json.dumps({"apiKey": os.environ["API_KEY"]}) + ";"
    return Response(body, mimetype="application/javascript")


def consume(subscription, handle):
    def callback(message):
        try:
            handle(message)
            message.ack()
        except Exception as e:
            print(f"{subscription} failed: {type(e).__name__}: {e}")
            message.nack()

    return subscriber.subscribe(subscription, callback=callback)


def process(message):
    event = json.loads(message.data)
    if orders.save_order(message.message_id, event):
        notifier.notify(event)


subscriber = pubsub_v1.SubscriberClient()
consume(os.environ["ORDERS_SUB"], process)
