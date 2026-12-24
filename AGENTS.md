# AGENTS.md — Dockerfile 单一配置入口维护规范

本仓库是通用 Docker 镜像构建与发布仓库。**Dockerfile 是唯一的项目构建配置入口。** 更换镜像类型、镜像仓库名、标签、目标架构和普通构建参数时，只修改仓库根目录的 Dockerfile；不得要求用户为每个镜像修改 GitHub Actions workflow、Repository Variables 或手动运行参数。

## 1. 唯一配置入口

Dockerfile 第一个 `FROM` 之前的全局 ARG 用于声明：
- `IMAGE_NAME`：唯一的 Docker Hub 仓库名，不含 namespace、斜杠和标签。一个 GitHub 仓库只对应一个 Docker Hub 仓库，不得实现多仓库发布。
- `IMAGE_TAGS`：逗号分隔的发布标签。
- `BUILD_PLATFORMS`：受支持的构建平台。
- 其他全局 ARG：普通非敏感构建参数，全部自动传入 BuildKit。

约束：
- 所有全局 ARG 必须位于第一个 FROM 之前。
- 每个 ARG 独占一行，格式为 `ARG KEY=value`。
- 同名 ARG 不允许重复。
- 普通全局 ARG 若需在某个 build stage 内使用，必须在该 stage 中再次声明。
- 禁止通过 ARG 或 build-arg 传递秘密；拒绝名称明显表示密码、令牌、凭据、私钥等敏感用途的 ARG。
- 构建前执行仓库秘密扫描；失败时日志不得输出匹配到的秘密内容，也不得上传包含秘密匹配详情的报告。
- Docker Hub 凭据只通过 GitHub Repository Secrets 使用，禁止 echo、写入 GITHUB_OUTPUT、镜像标签或 Docker build args。
- Dockerfile 路径固定为仓库根目录 `Dockerfile`，构建上下文固定为仓库根目录 `.`。
- 一个仓库对应一个 Docker Hub 镜像仓库；如需多个独立镜像输出，应使用独立仓库或另行设计明确的 target 矩阵。

## 2. Workflow 边界

- Workflow 只负责解析 Dockerfile 顶部 ARG、校验、构建、扫描、可选 smoke test、推送、SBOM 和 Cosign 签名。
- 禁止在 workflow 中维护第二份 IMAGE_NAME、IMAGE_TAGS、BUILD_PLATFORMS 或应用构建参数。
- 除 Docker Hub 用户名和令牌两个 Repository secrets 外，不得要求用户配置构建相关 Repository Variables。
- 修改 Dockerfile 配置语法时，必须同步修改 workflow 的解析器和 README 示例。
- PR 验证不得获得 Docker Hub secrets，不得登录或推送。
- 手动发布只能从 main 分支执行。
- Actions 均固定完整 40 位 SHA，并保留版本注释。
- 保持最小权限；只有发布签名任务需要 `id-token: write`。
- 构建前解析 BuildKit、QEMU、SBOM 生成器镜像 digest。
- 所有目标平台分别构建并通过扫描后才发布多平台镜像。
- 发布后按不可变 digest 扫描、生成 SBOM，再 Cosign 签名与 attestation。
- 自动清理 Docker Hub 标签默认禁止；本仓库不实施标签删除。

## 3. 安全约束

- 从 Dockerfile 读取的值必须先校验再写入 GitHub outputs。
- 镜像名必须符合小写 Docker Hub repository 名规则。
- 标签必须符合 Docker 标签长度和字符规则。
- 平台只允许 workflow 明确支持的值。
- 不使用 eval 执行构建参数。
- 不允许在 Dockerfile ARG 中放置密码、token、私钥或生产凭据。
- 不使用 `pull_request_target` 执行不可信 Dockerfile 或测试脚本。

## 4. 验证要求

```bash
git diff --check
actionlint .github/workflows/docker-publish.yml
docker buildx build --check -f Dockerfile .
docker buildx build --platform linux/amd64 --load -t local/template:test .
```

未执行的检查不得报告为通过。需要变更 workflow 时，确保所有平台矩阵、发布门禁、PR 隔离、报告和签名步骤仍保持一致。
