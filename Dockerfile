FROM python:3.11-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    HF_HOME=/tmp/hf_cache \
    YOLO_CONFIG_DIR=/tmp/ultralytics \
    MPLCONFIGDIR=/tmp/matplotlib \
    BACKEND_HOST=0.0.0.0 \
    BACKEND_PORT=7860 \
    LOW_VRAM_SEQUENTIAL=true

RUN apt-get update && apt-get install -y --no-install-recommends \
    ffmpeg \
    libgl1 \
    libglib2.0-0 \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Hugging Face Spaces runs containers as non-root UID 1000
RUN useradd -m -u 1000 user
WORKDIR /app

COPY requirements-hf.txt .
RUN pip install --upgrade pip \
    && pip install --index-url https://download.pytorch.org/whl/cpu torch torchvision \
    && pip install -r requirements-hf.txt

COPY backend/ ./backend/
COPY cv/configs/ ./cv/configs/

RUN mkdir -p /app/data/live_store/artifacts /app/runs/weights /tmp/hf_cache /tmp/ultralytics /tmp/matplotlib \
    && chown -R user:user /app /tmp/hf_cache /tmp/ultralytics /tmp/matplotlib

USER user

EXPOSE 7860

CMD ["uvicorn", "backend.app.main:app", "--host", "0.0.0.0", "--port", "7860"]
