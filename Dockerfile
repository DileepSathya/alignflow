FROM debian:bookworm-slim AS frontend
# Match the SDK used by this project; do not silently upgrade the build toolchain.
ARG FLUTTER_REVISION=c197ca5199e9ee5661e865596c9c07294dfab51c
ARG FLUTTER_VERSION=3.47.9
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates git curl unzip xz-utils libglu1-mesa && rm -rf /var/lib/apt/lists/*
RUN git init /opt/flutter && cd /opt/flutter \
    && git remote add origin https://github.com/flutter/flutter.git \
    && git fetch --depth 1 origin "refs/tags/$FLUTTER_VERSION:refs/tags/$FLUTTER_VERSION" \
    && git checkout -b stable "$FLUTTER_VERSION" \
    && test "$(git rev-parse HEAD)" = "$FLUTTER_REVISION"
ENV PATH="/opt/flutter/bin:${PATH}" CI=true
RUN flutter config --enable-web --no-analytics && flutter precache --web
WORKDIR /build
COPY flutter_app/pubspec.yaml flutter_app/pubspec.lock ./
RUN flutter pub get --enforce-lockfile
COPY flutter_app/lib lib
COPY flutter_app/assets assets
COPY flutter_app/web web
RUN flutter build web --release --no-pub --no-web-resources-cdn --dart-define=SAME_ORIGIN_API=true

FROM mongo:7.0-jammy AS mongodb
FROM postgres:17-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends python3-venv libcurl4 tini && rm -rf /var/lib/apt/lists/* \
    && useradd --system --user-group alignflow && useradd --system --user-group mongod
COPY --from=mongodb /usr/bin/mongod /usr/local/bin/mongod
RUN mongod --version
WORKDIR /opt/vclear
COPY backend/requirements.txt .
RUN python3 -m venv /opt/venv && /opt/venv/bin/pip install --no-cache-dir -r requirements.txt
ENV PATH="/opt/venv/bin:${PATH}" DATA_DIR=/storage/uploads
COPY backend/app app
COPY backend/config.yaml database/setup.sql docker/ ./
COPY --from=frontend /build/build/web web
RUN sed -i 's/\r$//' start.sh && chmod +x start.sh
VOLUME /storage
EXPOSE 8000
HEALTHCHECK --interval=15s --timeout=5s --start-period=90s CMD python -c "from urllib.request import urlopen; urlopen('http://localhost:8000/health', timeout=3)"
ENTRYPOINT ["tini", "--", "/opt/vclear/start.sh"]
