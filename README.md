# 通用 GitHub Docker 镜像构建与发布

本仓库提供通用 Docker 镜像构建模板。设计参考 [`qquyihub/Custom-PostgreSQL-image`](https://github.com/qquyihub/Custom-PostgreSQL-image)，但不绑定 PostgreSQL、pglayers 或某一种应用。

## 核心原则：只修改 Dockerfile

**每个项目只需要修改仓库根目录的 `Dockerfile`。** GitHub Actions 会自动读取 Dockerfile 第一个 `FROM` 之前的全局 `ARG`，从中发现唯一的 Docker Hub 镜像仓库名称、标签、目标架构以及普通构建参数。一个 GitHub 仓库只发布到一个 Docker Hub 镜像仓库；不支持在同一次运行中发布多个镜像仓库。

换一种基础镜像、增加系统依赖、复制应用文件、改变启动命令、调整标签或切换构建架构，都在 Dockerfile 中完成。不需要为每个镜像去修改 workflow、Repository Variables 或手动运行输入。

唯一需要在仓库初始化时配置的是 Docker Hub 发布凭据（两个 GitHub Secrets）。凭据不属于 Dockerfile 配置，不会明文写入仓库、构建参数、镜像标签或工作流日志。

一个仓库对应一个 Docker Hub 镜像仓库。本模板默认使用仓库根目录的 `Dockerfile` 和 `.` 构建上下文。

## 1. Dockerfile 配置格式

在 Dockerfile 的**第一个 FROM 之前**放置以下配置：

```dockerfile
# syntax=docker/dockerfile:1.7

# 必填：Docker Hub 仓库名，不包含用户名、斜杠和标签
ARG IMAGE_NAME=my-image

# 发布标签，逗号分隔
ARG IMAGE_TAGS=latest,stable

# 目标平台
ARG BUILD_PLATFORMS=linux/amd64,linux/arm64

# 普通构建参数，也在这里声明
ARG BASE_IMAGE=alpine:3.21
ARG APP_VERSION=1.0.0

FROM ${BASE_IMAGE}

# 全局 ARG 在具体构建 stage 中需要再次声明才能引用
ARG APP_VERSION

RUN apk add --no-cache ca-certificates
LABEL org.opencontainers.image.version="${APP_VERSION}"
CMD ["/bin/sh"]
```

### 三个保留配置项

`IMAGE_NAME` 是本 GitHub 仓库唯一对应的 Docker Hub 仓库名，不能填写多个名称或逗号分隔的列表。调整镜像构建内容时保持它不变；需要发布到另一个 Docker Hub 仓库，应建立另一个 GitHub 仓库。

| ARG | 用途 | 示例 |
|---|---|---|
| `IMAGE_NAME` | Docker Hub 仓库名 | `my-app` |
| `IMAGE_TAGS` | 要推送的标签，逗号分隔 | `latest,1.2.0,stable` |
| `BUILD_PLATFORMS` | 目标 CPU 架构 | `linux/amd64,linux/arm64` |

支持的平台值：

- `linux/amd64`
- `linux/arm64`
- `linux/amd64,linux/arm64`

不允许其他平台组合；如果需要增加架构，需要同步扩展工作流中的构建、QEMU 和验证矩阵。

### 普通构建参数自动发现

除三个保留配置项外，工作流会将第一个 `FROM` 之前声明的所有 `ARG` 自动作为 BuildKit 构建参数传入。

例如：

```dockerfile
ARG BASE_IMAGE=debian:bookworm-slim
ARG NODE_VERSION=22
ARG APP_VERSION=2.5.0

FROM ${BASE_IMAGE}

ARG NODE_VERSION
ARG APP_VERSION

# 后续按你的镜像需求编写安装、复制和启动指令
```

如果某个全局 ARG 需要在构建阶段中使用，必须在对应的 stage 里再次声明，例如 `ARG APP_VERSION`。仅放在第一个 FROM 之前的 ARG 不会自动进入后续 stage 的变量作用域。

解析器要求全局 ARG 使用一行一个的标准写法：

```dockerfile
ARG NAME=value
```

不要在同一个 ARG 行中声明多个变量，也不要将内嵌换行放入 ARG 值。构建参数不得包含密码、令牌、私钥或其他秘密。

## 2. 更换不同需求的镜像

### 示例 A：Alpine 基础工具镜像

```dockerfile
ARG IMAGE_NAME=base-tools
ARG IMAGE_TAGS=latest,alpine
ARG BUILD_PLATFORMS=linux/amd64,linux/arm64
ARG BASE_IMAGE=alpine:3.21

FROM ${BASE_IMAGE}
RUN apk add --no-cache bash curl ca-certificates
CMD ["/bin/sh"]
```

### 示例 B：Debian 运行环境

```dockerfile
ARG IMAGE_NAME=debian-runtime
ARG IMAGE_TAGS=latest,bookworm
ARG BUILD_PLATFORMS=linux/amd64,linux/arm64
ARG BASE_IMAGE=debian:bookworm-slim

FROM ${BASE_IMAGE}
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/*
CMD ["/bin/sh"]
```

### 示例 C：自定义应用镜像

```dockerfile
ARG IMAGE_NAME=my-service
ARG IMAGE_TAGS=latest,1.0.0
ARG BUILD_PLATFORMS=linux/amd64
ARG BASE_IMAGE=python:3.13-slim
ARG APP_VERSION=1.0.0

FROM ${BASE_IMAGE}
ARG APP_VERSION
WORKDIR /app
COPY . /app
RUN pip install --no-cache-dir -r requirements.txt
LABEL org.opencontainers.image.version="${APP_VERSION}"
CMD ["python", "app.py"]
```

切换上述镜像方案时，只需要修改 Dockerfile。工作流会按新的配置重新生成构建矩阵和标签。

## 3. Docker Hub 一次性凭据配置

敏感值只能保存在 GitHub Repository Secrets 中。Docker Hub 用户名和访问令牌不会写入 Dockerfile、README、构建参数或 Docker 镜像标签。不要在聊天、提交信息或 Actions 日志中复制凭据。

进入 GitHub 仓库：

**Settings → Secrets and variables → Actions → Secrets**

添加：

| Secret | 内容 |
|---|---|
| `DOCKERHUB_USERNAME` | Docker Hub 用户名或组织命名空间 |
| `DOCKERHUB_TOKEN` | Docker Hub Access Token，需有目标仓库推送权限 |

Dockerfile 示例中的 `ARG IMAGE_NAME=your-image` 是占位值。Pull Request 阶段可以保留它进行验证，但正式推送前必须改成真正的 Docker Hub 仓库名；工作流会拒绝把占位名称推送出去。

例如，当 `DOCKERHUB_USERNAME=uyihub`、Dockerfile 中 `ARG IMAGE_NAME=my-service` 时，生成的镜像为：

```text
uyihub/my-service:latest
uyihub/my-service:1.0.0
uyihub/my-service:sha-<提交短 SHA>
```

不需要设置 `IMAGE_NAME`、`BUILD_PLATFORMS`、`DEFAULT_TAGS` 等 Repository Variables。镜像仓库名、标签、平台和构建参数都以 Dockerfile 为准。

如果 Docker Hub 用户名或组织发生变化，只需更新凭据 Secret；不要把访问令牌写进 Dockerfile。

## 4. 自动构建与发布规则

| 触发方式 | 行为 |
|---|---|
| 推送到 `main` | 读取 Dockerfile → 构建 → 扫描 → 发布 |
| Pull Request 到 `main` | 构建、扫描、可选冒烟测试，不登录、不推送 |
| 每周定时任务 | 按当前 Dockerfile 配置重新构建并发布 |
| 手动 Run workflow | 从 `main` 读取 Dockerfile 配置并发布 |

发布标签由 `IMAGE_TAGS` 决定，并自动附加一个 `sha-<提交短 SHA>` 标签。所有标签指向同一次构建产生的多架构镜像。

工作流固定使用仓库根目录的 `Dockerfile` 和根目录构建上下文。因此，Dockerfile 中的 `COPY`、`ADD` 路径均相对于仓库根目录。

## 5. 可选功能测试

不同镜像的启动方式和健康检查不同，模板不会猜测应用协议。如果需要真实运行测试，可以复制 `tests/smoke-test.sh.example` 为 `scripts/smoke-test.sh` 并按镜像功能编写检查。

工作流会在每个目标架构验证后运行脚本，并提供：

- `IMAGE_TO_TEST`：本次构建的本地镜像名称。
- `IMAGE_PLATFORM`：当前目标平台。

没有 `scripts/smoke-test.sh` 时会跳过这一步。

## 6. 安全、验证与发布

- 所有外部 GitHub Actions 均固定为完整 40 位 SHA，并保留版本注释。
- BuildKit、QEMU binfmt、SBOM 生成器镜像在本次工作流中解析 digest，并使用固定 digest。
- Pull Request 不读取 Docker Hub Secret、不登录、不推送。
- AMD64 和 ARM64 分别构建、扫描和生成 SBOM；任一平台验证失败就不会进入发布任务。
- Trivy 扫描 HIGH / CRITICAL 漏洞和敏感信息；有修复版本的 OS / 应用库 HIGH / CRITICAL 漏洞会阻断发布。
- 发布时生成 BuildKit SBOM 与 provenance。
- 推送完成后，再按不可变 digest 执行漏洞/敏感信息复查并生成 CycloneDX SBOM。
- 使用 GitHub OIDC / Cosign 对最终镜像 digest 进行 keyless 签名，并附加 SBOM attestation。
- 验证报告保留 30 天，发布后审计报告保留 90 天。
- 不自动删除 Docker Hub 标签，避免误删仍在使用的镜像。

**注意：** 发布后审计发生在镜像推送之后。如果发布后扫描失败，工作流会失败，但已推送的标签不会自动回滚或删除。请根据审计报告修复后重新发布。

## 7. 拉取镜像

```bash
docker pull <DOCKERHUB_USERNAME>/<IMAGE_NAME>:latest

# 多架构镜像会自动选择当前设备适用的架构
docker pull --platform linux/amd64 <DOCKERHUB_USERNAME>/<IMAGE_NAME>:latest
docker pull --platform linux/arm64 <DOCKERHUB_USERNAME>/<IMAGE_NAME>:latest

# 查看镜像平台和 digest
docker buildx imagetools inspect <DOCKERHUB_USERNAME>/<IMAGE_NAME>:latest
```

## 8. 验证 Cosign 签名

将仓库所有者、仓库名、镜像名和 digest 替换为实际值：

```bash
cosign verify \
  --certificate-identity-regexp '^https://github.com/OWNER/REPOSITORY/.github/workflows/docker-publish.yml@refs/heads/main$' \
  --certificate-oidc-issuer 'https://token.actions.githubusercontent.com' \
  <DOCKERHUB_USERNAME>/<IMAGE_NAME>@sha256:<DIGEST>

cosign verify-attestation \
  --type cyclonedx \
  --certificate-identity-regexp '^https://github.com/OWNER/REPOSITORY/.github/workflows/docker-publish.yml@refs/heads/main$' \
  --certificate-oidc-issuer 'https://token.actions.githubusercontent.com' \
  <DOCKERHUB_USERNAME>/<IMAGE_NAME>@sha256:<DIGEST>
```

签名绑定不可变 digest，而不是可变标签。标签更新后应使用新 digest 验证。

## 9. 维护边界

- 需要更换镜像内容、标签、目标架构或构建参数时，只修改 Dockerfile。
- 除仓库首次配置 Docker Hub 两个 Secrets 外，不要求为不同镜像配置 Repository Variables。
- 不要把密码、访问令牌或私钥写入 ARG；ARG 不是秘密存储机制。
- 生产基础镜像建议使用版本固定且经过审核的引用；条件允许时使用 digest。
- 容器部署、运行环境变量、数据卷、服务编排和业务数据初始化不属于本仓库职责。
- 没有真实运行的测试，不得在提交说明中报告为通过。

## 许可证

本模板采用 MIT License。Docker 基础镜像、软件包和其他第三方组件仍受各自许可证约束。
