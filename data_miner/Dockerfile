# Aylık güncel değer işi (Google Cloud Run Jobs). Kurulum: data_miner/CLOUD_RUN.md
# data_miner klasöründen derlenir:  docker build -t scoutiq-guncel-degerler data_miner
# İmajda Transfermarkt API (felipeall/transfermarkt-api, repodaki transfermarkt-api alt modülüyle aynı commit) ve
# guncel_degerler.py vardır. Supabase anahtarı imaja girmez: çalışırken SUPABASE_KEY ortam değişkeniyle verilir
# (Secret Manager). .env dosyası imaja kopyalanmaz (.dockerignore).

# 1) Transfermarkt API ve bağımlılıkları (API'nin kendi Dockerfile'ındaki gibi uv ile)
FROM python:3.12.15-slim-trixie AS tmapi
ARG TM_API_COMMIT=93908b14cd3aec47e9e57efc8ea118f9fd2d8ca8
RUN apt-get update \
    && apt-get install -y --no-install-recommends git ca-certificates \
    && rm -rf /var/lib/apt/lists/*
RUN git clone https://github.com/felipeall/transfermarkt-api.git /tm \
    && git -C /tm checkout "$TM_API_COMMIT"
COPY --from=ghcr.io/astral-sh/uv:0.12.23 /uv /bin/uv
WORKDIR /tm
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy UV_PYTHON_DOWNLOADS=0
RUN uv sync --frozen --no-dev --no-install-project

# 2) Çalışan imaj: aynı Python tabanı (API'nin sanal ortamı bu Python'a bağlıdır)
FROM python:3.12.15-slim-trixie
ENV PYTHONUNBUFFERED=1
COPY --from=tmapi /tm/.venv /tm/.venv
COPY --from=tmapi /tm/app /tm/app
WORKDIR /data_miner
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY main.py guncel_degerler.py aylik_guncel_degerler.py ./
RUN useradd --create-home isci
USER isci
ENTRYPOINT ["python", "aylik_guncel_degerler.py"]
