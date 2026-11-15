# 워커 운영 이미지(SEO-65, ADR 0033). arm64(맥북)·amd64(Lightsail) 모두 이 파일로 만든다.
# Linux라 Vision 대체 OCR이 없다(ADR 0032). 운영 Compose가 WORKER_VISION_FALLBACK=false를 넣는다.
# 빌드: 저장소 루트에서 `docker build -f worker/Dockerfile worker`

FROM python:3.12-slim
COPY --from=ghcr.io/astral-sh/uv:0.13.7 /uv /usr/local/bin/uv
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never \
    PYTHONUNBUFFERED=1
WORKDIR /app
# 의존성 층을 먼저 만든다. dev 그룹(pytest, testcontainers, ruff)은 넣지 않는다
COPY pyproject.toml uv.lock .python-version ./
RUN uv sync --frozen --no-dev --no-install-project
COPY src src
RUN uv sync --frozen --no-dev \
 && groupadd --system app && useradd --system --gid app --home /app app
USER app
ENV PATH="/app/.venv/bin:$PATH"
# 어느 커밋으로 만든 이미지인지(docker image inspect로 본다)
ARG GIT_COMMIT=local
LABEL org.opencontainers.image.revision=$GIT_COMMIT
ENTRYPOINT ["python", "-m", "chaekmeokja_worker"]
