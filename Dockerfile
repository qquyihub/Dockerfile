# syntax=docker/dockerfile:1.7
#
# 通用镜像配置区：以后更换镜像项目，优先只修改本文件。
# 下列 ARG 必须放在第一个 FROM 之前，GitHub Actions 会自动读取。
#
# Docker Hub 仓库名（不含用户名、斜杠和标签）
ARG IMAGE_NAME=your-image
# 需要发布的标签，逗号分隔
ARG IMAGE_TAGS=latest
# 支持 linux/amd64、linux/arm64 或两者组合
ARG BUILD_PLATFORMS=linux/amd64,linux/arm64
#
# 普通、非敏感 Docker 构建参数也在这里声明；工作流会自动把第一个 FROM 前的普通 ARG
# 作为 --build-arg 传入。禁止在 ARG 中放置密码、令牌、私钥或任何访问凭据。
# 需要在具体构建阶段使用时，请在对应 stage 中再次声明。
ARG BASE_IMAGE=alpine:3.21
ARG APP_VERSION=1.0.0

FROM ${BASE_IMAGE}

ARG IMAGE_NAME
ARG APP_VERSION
LABEL org.opencontainers.image.title="${IMAGE_NAME}" \
      org.opencontainers.image.version="${APP_VERSION}" \
      org.opencontainers.image.description="Built by the generic GitHub Docker image builder"

RUN apk add --no-cache ca-certificates

CMD ["/bin/sh"]
