# syntax=docker/dockerfile:1.7
# 示例 Dockerfile：请按实际应用修改基础镜像、安装步骤和启动命令。
# 生产环境建议将 FROM 固定到经过审核的 sha256 digest。
FROM alpine:latest

ARG APP_VERSION=dev
LABEL org.opencontainers.image.title="custom-image" \
      org.opencontainers.image.description="Built by GitHub Actions" \
      org.opencontainers.image.version="$APP_VERSION"

RUN apk add --no-cache ca-certificates

CMD ["/bin/sh"]
