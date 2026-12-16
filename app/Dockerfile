FROM python:3.12-slim
WORKDIR /srv
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY *.py .
ENV PYTHONUNBUFFERED=1
# One image for all services; Cloud Run sets APP=catalog|cart|orders|notifier
CMD exec gunicorn --bind :$PORT --workers 1 --threads 8 "$APP:app"
