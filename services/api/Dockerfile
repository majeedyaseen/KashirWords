# Owner: Backend stream. Multi-stage image for the Kashir Words API.
# Build context: services/api. Used by infra/local-development/docker-compose.yml.
ARG SWIFT_VERSION=6.2

# ---------- Build ----------
FROM swift:${SWIFT_VERSION}-noble AS build
WORKDIR /build

# Resolve dependencies first so they cache independently of source changes.
COPY Package.swift Package.resolved ./
RUN swift package resolve --skip-update

COPY Sources ./Sources
COPY Tests ./Tests
RUN swift build -c release --product App --static-swift-stdlib \
    && mkdir -p /staging \
    && cp "$(swift build -c release --show-bin-path)/App" /staging/App \
    && find -L "$(swift build -c release --show-bin-path)" -regex '.*\.resources$' -exec cp -Ra {} /staging \;

# ---------- Run ----------
FROM ubuntu:noble
RUN export DEBIAN_FRONTEND=noninteractive \
    && apt-get -q update \
    && apt-get -q install -y --no-install-recommends ca-certificates tzdata libcurl4 \
    && rm -rf /var/lib/apt/lists/*

RUN useradd --user-group --create-home --system --skel /dev/null --home-dir /app vapor
WORKDIR /app
COPY --from=build --chown=vapor:vapor /staging /app
USER vapor:vapor

ENV API_HOST=0.0.0.0 \
    API_PORT=8080 \
    LOG_FORMAT=json
EXPOSE 8080

ENTRYPOINT ["./App"]
CMD ["serve", "--env", "production"]
