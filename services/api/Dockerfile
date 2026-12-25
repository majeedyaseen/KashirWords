# Owner: Backend stream. Multi-stage image for the Kashir Words API.
# Build context: services/api. Used by infra/local-development/docker-compose.yml.
ARG SWIFT_VERSION=6.4

# ---------- Build ----------
FROM swift:${SWIFT_VERSION}-noble AS build
WORKDIR /build

# Resolve dependencies first so they cache independently of source changes.
COPY Package.swift Package.resolved ./
RUN swift package resolve
# Then compile them with an empty app, so a source change only recompiles our own code.
RUN mkdir -p Sources/App Tests/ContractKit Tests/AppTests Tests/ContractTests \
    && touch Tests/ContractKit/stub.swift Tests/AppTests/stub.swift Tests/ContractTests/stub.swift \
    && echo 'print("stub")' > Sources/App/main.swift \
    && swift build -c release --product App --static-swift-stdlib \
    && rm -r Sources Tests

COPY Sources ./Sources
COPY Tests ./Tests
RUN swift build -c release --product App --static-swift-stdlib \
    && mkdir -p /staging \
    && cp "$(swift build -c release --show-bin-path)/App" /staging/App \
    && cp /usr/libexec/swift/linux/swift-backtrace-static /staging/ \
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
    LOG_FORMAT=json \
    SWIFT_BACKTRACE=enable=yes,sanitize=yes,threads=all,images=all,interactive=no,swift-backtrace=./swift-backtrace-static
EXPOSE 8080

# Liveness only: a database outage must not make the container restart. bash can open TCP
# connections itself, so the image needs no curl.
HEALTHCHECK --interval=10s --timeout=3s --start-period=20s --retries=3 \
    CMD ["bash", "-c", "exec 3<>/dev/tcp/127.0.0.1/${API_PORT} && printf 'GET /v1/health/live HTTP/1.1\\r\\nHost: localhost\\r\\nConnection: close\\r\\n\\r\\n' >&3 && head -n 1 <&3 | grep -q ' 200 '"]

ENTRYPOINT ["./App"]
CMD ["serve", "--env", "production"]
