FROM python:3.12-slim
WORKDIR /service
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt && mkdir /data && chown 65532:65532 /data
COPY main.py catalog.py ./
ENV DB_PATH=/data/centavento.db
USER 65532
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--threads", "8", "--timeout", "90", "main:app"]
