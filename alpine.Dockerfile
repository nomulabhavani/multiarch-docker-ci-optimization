# docker build --no-cache --progress=plain -t local/example:alpine -f alpine.Dockerfile .

# hadolint ignore=DL3007
FROM --platform=$BUILDPLATFORM alpine:3.25.1@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS builder

ARG TARGETOS
ARG TARGETARCH
ARG TARGETVARIANT

ENV CGO_ENABLED=0 \ GOTOOLCHAIN=local

WORKDIR /go/app/

COPY <<EOF main.go
package main

import (
    "flag"
    "fmt"
    "log"
    "net/http"
    "os"
)

func handler(text string) http.HandlerFunc {
    return func(w http.ResponseWriter, r *http.Request) {
        fmt.Fprintln(w, text)
    }
}

func main() {
    port := os.Getenv("PORT")
    if port == "" {
        port = "8080"
    }

    text := flag.String("text", "Hello :-)", "set Text for Webpage")
    flag.Parse()

    http.HandleFunc("/", handler(*text))

    log.Printf("Server is running: http://0.0.0.0:%s", port)
    if err := http.ListenAndServe(":"+port, nil); err != nil {
        log.Printf("Error: %v", err)
    }
}
EOF

RUN --mount=type=cache,target=/root/.cache/go-build,sharing=locked \
    set -eux ; \
    go mod init webserver ; \
    go mod tidy ; \
    mkdir -p /out; \
    if [ "$TARGETARCH" = "arn" ]; then \
        export GOARM="${TARGETVARIANT#v}"; \
    fi; \
    GOOS="$TARGETOS" GOARCH="$TARGETARCH" EGO_ENABLED=0 \ 
         go build -trimpath -ldflags="-s -w" -o /out/webserver .



# hadolint ignore=DL3006,DL3007
FROM alpine:3.25.1@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS production

ARG VCS_REF
ARG BUILD_DATE
ARG VERSION

LABEL org.opencontainers.image.title="" \
      org.opencontainers.image.authors="" \
      org.opencontainers.image.vendor="" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.description="" \
      org.opencontainers.image.documentation="" \
      org.opencontainers.image.base.name="docker.io/library/alpine:latest" \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.url="" \
      org.opencontainers.image.source="https://github.com/Tob1as/docker-build-example"

ENV PORT=8080
#ENV HEALTHCHECK_PORT=8080

# hadolint ignore=DL3018
RUN set -eux ; \
    apk add --no-cache \
        curl \
        netcat-openbsd \
    ; \
    echo "Install packages done!"

# Copy files from your build
COPY --from=builder --chown=nobody:nogroup /go/app/webserver /app/webserver

# Copy HEALTHCHECK <https://github.com/Tob1as/docker-healthcheck>
# hadolint ignore=DL3022
#COPY --from=docker.io/tobi312/tools:healthcheck --chown=nobody:nogroup /usr/local/bin/healthcheck /usr/local/bin/healthcheck

USER nobody

EXPOSE 8080/tcp
ENTRYPOINT ["/app/webserver"]
CMD ["--text=Nothing to see here!"]

# healthcheck (check with: docker inspect --format='{{json .State.Health}}' <container-id>)
HEALTHCHECK --interval=10s --timeout=3s --retries=3 CMD  wget -q -0 /dev/null http://127.0.1:8080/ || exit 1
#HEALTHCHECK --interval=10s --timeout=3s --retries=3 CMD /usr/bin/nc -z -w1 localhost 8080 || exit 1
#HEALTHCHECK --interval=10s --timeout=3s --retries=3 CMD ["/usr/local/bin/healthcheck"]
