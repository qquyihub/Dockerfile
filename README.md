# GitHub Docker 镜像构建与发布模板

一个可复用的 GitHub Actions Docker 镜像构建模板。参考 [`qquyihub/Custom-PostgreSQL-image`](https://github.com/qquyihub/Custom-PostgreSQL-image) 的自动化与安全门禁思路，但不绑定 PostgreSQL、pglayers 或任何特定应用。

**仓库只负责 Docker 镜像构建、验证、扫描、签名和发布到 Docker Hub。** 不负责部署容器、编排服务、初始化业务数据或执行数据库迁移。

## 功能

- 使用仓库中的 Dockerfile 构建任意 Docker 镜像。
- 支持自定义 Dockerfile 路径和构建上下文。
- 支持公开构建参数（每行一个 `KEY=VALUE`）。
- 默认构建 `linux/amd64` 与 `linux/arm64`，也可选择单一架构。
- Pull Request 只构建、扫描和测试，不登录 Docker Hub、不推送镜像。
- 推送到 `main`、定时运行或手动运行时，可在验证通过后发布镜像。
- GitHub Actions 外部依赖固定到完整 40 位 commit SHA。
- 构建前解析并固定 BuildKit、QEMU 和 SBOM 生成器镜像的 digest。
- 每个目标架构分别构建并运行 Trivy 漏洞/敏感信息扫描。
- 可选运行仓库自定义的 `scripts/smoke-test.sh`。
- 发布时生成 SBOM 和 provenance；推送后按不可变 digest 复查漏洞并生成 CycloneDX SBOM。
- 使用 GitHub OIDC / Sigstore Cosign 对镜像 digest 签名，并将 CycloneDX SBOM 作为 attestation。
- 每次构建保存验证报告；不自动删除 Docker Hub 标签。

## 仓库结构

| 路径 | 用途 |
|---|---|
| `Dockerfile` | 示例 Dockerfile；按实际镜像内容修改 |
| `.dockerignore` | 控制 Docker 构建上下文 |
| `.github/workflows/docker-publish.yml` | 通用构建、验证和发布流程 |
| `.github/dependabot.yml` | 每周检查 GitHub Actions 依赖更新 |
| `tests/smoke-test.sh.example` | 可选功能测试脚本示例 |
| `AGENTS.md` | 后续维护和自动化修改约束 |

## 一、准备 Dockerfile

将实际构建命令写入仓库中的 `Dockerfile`。模板附带一个最小 Alpine 示例：

```dockerfile
FROM alpine:latest

ARG APP_VERSION=dev
LABEL org.opencontainers.image.version="$APP_VERSION"

RUN apk add --no-cache ca-certificates
CMD ["/bin/sh"]
```

你可以替换为 Node.js、Python、Nginx、PostgreSQL、Redis 或其他任意镜像的构建内容。工作流不解析业务 Dockerfile 的内部逻辑，也不会自动安装应用依赖。

生产环境建议在 `FROM` 中使用经过审核的固定版本或 `image:tag@sha256:digest`，避免上游可变标签在验证与发布之间发生变化。不要在 Dockerfile 或仓库文件中写入密码、访问令牌、私钥等敏感信息。

## 二、配置 Docker Hub 凭据

进入 GitHub 仓库：**Settings → Secrets and variables → Actions → Secrets**。

添加以下 Repository secrets：

| Secret | 必填 | 内容 |
|---|---|---|
| `DOCKERHUB_USERNAME` | 发布时必填 | Docker Hub 用户名或组织命名空间 |
| `DOCKERHUB_TOKEN` | 发布时必填 | Docker Hub Access Token，需具备目标仓库的推送权限 |

请使用 Docker Hub Access Token，不要使用账户登录密码。不要将 Secret 写入 Dockerfile、构建参数、README 或提交记录。

## 三、配置 Repository variables

进入 **Settings → Secrets and variables → Actions → Variables**。

| Variable | 必填 | 默认值 | 说明 |
|---|---|---|---|
| `IMAGE_NAME` | 发布时必填 | 无 | Docker Hub 仓库名，只填写仓库名本身，例如 `my-app`；不填写命名空间、斜杠或标签 |
| `DOCKERFILE_PATH` | 否 | `Dockerfile` | Dockerfile 相对仓库根目录的路径 |
| `BUILD_CONTEXT` | 否 | `.` | 构建上下文目录，相对仓库根目录 |
| `BUILD_PLATFORMS` | 否 | `linux/amd64,linux/arm64` | 只支持 `linux/amd64`、`linux/arm64` 或两者组合 |
| `DEFAULT_TAGS` | 否 | `latest,main` | push 和 schedule 事件发布的标签，逗号分隔 |
| `BUILD_ARGS` | 否 | 空 | 非敏感构建参数，每行一个 `KEY=VALUE` |

`IMAGE_NAME`、`DOCKERHUB_USERNAME` 和 `DOCKERHUB_TOKEN` 组成最终镜像名：

```text
<DOCKERHUB_USERNAME>/<IMAGE_NAME>:<TAG>
```

例如：

```bash
docker pull uyihub/example-app:latest
```

不要把 `DOCKERHUB_USERNAME` 放入 `IMAGE_NAME`，也不要在变量中填写完整镜像标签。

## 四、运行方式

### 自动运行

- 推送到 `main`：执行多架构构建与发布。
- 向 `main` 提交 Pull Request：只构建、扫描和可选测试，不推送。
- 每周定时运行：重新构建并发布，便于获取基础镜像上游更新。

工作流由 `.github/workflows/docker-publish.yml` 管理。需要调整触发分支或频率时，修改该文件中的 `on` 配置。

### 手动运行

进入 **Actions → Docker Image Build and Publish → Run workflow**。

| 输入 | 示例 | 说明 |
|---|---|---|
| `dockerfile` | `Dockerfile` | Dockerfile 路径，相对仓库根目录 |
| `context` | `.` | 构建上下文目录 |
| `platforms` | `linux/amd64,linux/arm64` | 一个或两个目标平台 |
| `tags` | `latest,1.0.0,stable` | 镜像标签，支持逗号或换行分隔 |
| `build_args` | `APP_VERSION=1.0.0` | 非敏感构建参数，每行一个 |
| `publish` | `true` | `true` 表示验证通过后推送；`false` 只验证不发布 |

手动发布只能从 `main` 分支启动。每次发布还会自动附加 `sha-<提交短 SHA>` 标签，便于定位具体源码版本。

## 五、启用可选功能测试

通用工作流无法自动知道每个镜像的健康检查方式、启动参数和业务协议。因此，只有在仓库存在 `scripts/smoke-test.sh` 时，才会在各目标架构构建完成后运行它。

复制 `tests/smoke-test.sh.example` 为 `scripts/smoke-test.sh`，再根据实际镜像修改。脚本可使用以下环境变量：

- `IMAGE_TO_TEST`：当前待验证的本地镜像标签。
- `IMAGE_PLATFORM`：当前目标平台，例如 `linux/arm64`。

测试脚本运行在 GitHub Actions Runner 上，可以使用 Docker CLI 启动临时容器并检查其行为。不要将真实生产数据或生产凭据放入测试脚本。

## 六、镜像安全与验证规则

1. Pull Request 不获取 Docker Hub Secret，不执行发布操作。
2. 所有外部 GitHub Actions 使用完整 40 位 SHA 固定版本，并保留版本注释。
3. BuildKit、QEMU binfmt 和 SBOM 生成器镜像在工作流开始时解析 digest，后续步骤使用固定 digest。
4. 每个目标架构独立构建；Trivy 检查 HIGH、CRITICAL 漏洞和敏感信息。
5. 对有修复版本的 OS / 应用库 HIGH、CRITICAL 漏洞执行阻断；无修复版本的问题保留在报告中，不作为同一阻断条件。
6. 发布前所有目标平台均须验证成功；任一平台失败则不发布多架构镜像。
7. 发布时生成 BuildKit SBOM 和 provenance；发布后再按不可变 digest 扫描，并生成 CycloneDX SBOM。
8. 发布后使用 GitHub OIDC 进行 Cosign keyless 签名，SBOM 作为 attestation 附加到镜像 digest。
9. 构建报告保留 30 天，发布后审计报告保留 90 天。
10. 本模板不自动删除 Docker Hub 标签，避免通用场景下误删用户仍在使用的镜像版本。

**重要限制：** 镜像推送发生在发布后 digest 复查之前。如果发布后扫描失败，工作流会标记失败，但已推送的标签不会自动回滚或删除。应以该次 Actions 报告和不可变 digest 为准，修复后重新发布。

## 七、拉取与验证镜像

```bash
# 拉取指定版本
docker pull <DOCKERHUB_USERNAME>/<IMAGE_NAME>:latest

# 指定架构拉取
docker pull --platform linux/amd64 <DOCKERHUB_USERNAME>/<IMAGE_NAME>:latest
docker pull --platform linux/arm64 <DOCKERHUB_USERNAME>/<IMAGE_NAME>:latest

# 查看镜像支持的平台
docker buildx imagetools inspect <DOCKERHUB_USERNAME>/<IMAGE_NAME>:latest
```

默认同时构建 `linux/amd64` 和 `linux/arm64`。Docker 会根据宿主机架构选择合适的镜像；如果配置为单平台，则其他架构无法拉取运行。

## 八、Cosign 验证

先安装 Cosign。将下方镜像名和 digest 替换为 Actions 发布任务输出的实际值：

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

签名绑定不可变 digest，不绑定可变标签。标签更新后，应使用新 digest 验证。

## 九、维护说明

- 只修改 `Dockerfile` 和构建参数即可改变镜像内容；通常不需要修改发布工作流。
- 新增或调整构建输入时，必须同步检查 workflow 的输入校验和 README。
- 不要在 workflow 中写入固定的 Docker Hub 命名空间或仓库名。
- 不要向 `build_args` 传递密码、令牌、私钥或其他敏感值；构建参数可能进入镜像元数据或构建日志。
- 新增 Actions 时必须固定到完整 40 位 commit SHA，并保留上游版本注释。
- 不要使用 `pull_request_target` 执行不可信 Pull Request 中的 Dockerfile 或脚本。
- 不要把容器部署、数据卷、应用运行环境变量或业务初始化脚本混入本仓库的镜像构建职责。

## 许可证

本模板采用 MIT License。Docker 基础镜像、操作系统软件包及其他第三方组件仍受各自许可证约束。
