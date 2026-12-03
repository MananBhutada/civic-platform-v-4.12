FROM python:3.11-slim
WORKDIR /app

# libgl1 + libglib2.0-0 are required by opencv-python-headless at runtime
RUN apt-get update && apt-get install -y --no-install-recommends \
    libgl1 libglib2.0-0 \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt requirements-trained.txt ./
ARG INSTALL_TRAINED_ML=false
RUN pip install --no-cache-dir -r requirements.txt && \
    if [ "$INSTALL_TRAINED_ML" = "true" ]; then pip install --no-cache-dir torch==2.3.0 torchvision==0.18.0; fi

COPY . .
EXPOSE 8000
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
