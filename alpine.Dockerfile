# Multi-platform, reproducible Go image.
# Build with: docker buildx build --platform linux/amd64,linux/arm64 -f alpine.Dockerfile .

FROM --platform=$BUILDPLATFORM golang:1.27.5@sha256:a9a48511c94092783cd3f8021dc1588e1a8c38c7a1a1365dc14014785c9da7bc AS builder

ARG TARGETOS
ARG TARGETARCH

ENV CGO_ENABLED=0 \
    GOTOOLCHAIN=local

WORKDIR /src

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
    set -eux; \
    mkdir -p /out; \
    go mod init webserver; \
    go mod tidy; \
    GOOS="${TARGETOS}" GOARCH="${TARGETARCH}" CGO_ENABLED=0 \
      go build -trimpath -ldflags="-s -w" -o /out/webserver .

FROM alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS production

LABEL org.opencontainers.image.title="Multi-architecture Go web server" \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.source="https://github.com/nomulabhavani/multiarch-docker-ci-optimization"

ENV PORT=8080

COPY --from=builder --chown=nobody:nogroup /out/webserver /app/webserver

USER nobody

EXPOSE 8080/tcp
ENTRYPOINT ["/app/webserver"]
CMD ["--text=Nothing to see here!"]

# Alpine's built-in BusyBox wget avoids installing curl in the runtime image.
HEALTHCHECK --interval=10s --timeout=3s --retries=3 CMD busybox wget -q --spider http://127.0.0.1:8080/ || exit 1
