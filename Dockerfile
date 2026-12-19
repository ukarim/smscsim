# syntax=docker/dockerfile:1
# --platform=$BUILDPLATFORM pins this stage to the host's own
# architecture regardless of which platform buildx is building for, so
# `go build` below runs the NATIVE Go toolchain instead of an
# arm64/whatever one under QEMU emulation. TARGETOS/TARGETARCH are
# buildx's own per-target build args -- Go's compiler cross-compiles to
# them natively (GOOS/GOARCH), no emulation involved for the build itself.
FROM --platform=$BUILDPLATFORM golang:1.26.3-alpine3.23 AS build

ARG TARGETOS
ARG TARGETARCH

WORKDIR /app

COPY . /app

RUN apk upgrade --update \
    && apk add -U tzdata \
    && rm -rf /var/cache/apk/*

# CGO_ENABLED=0: this project has no cgo dependencies (checked: smsc.go/
# main.go/web.go only import stdlib), and cross-compiling cgo would need a
# target-arch C toolchain, which this image doesn't have.
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -o /app/smscsim .

##########################################

# No --platform here on purpose: buildx defaults an unpinned FROM to
# $TARGETPLATFORM, so this final stage is still the real target arch
# (arm64, say) -- it just never runs any code during the build (COPY
# only), so there's nothing to emulate either way.
FROM alpine:3.23.6

COPY --from=build /usr/share/zoneinfo /usr/share/zoneinfo

COPY --from=build /app/smscsim /app/smscsim

ENTRYPOINT ["/app/smscsim"]

