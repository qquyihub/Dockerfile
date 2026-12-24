# AGENTS.md — 通用 Docker 镜像构建仓库约束

本仓库是通用 Docker 镜像构建与发布模板。职责限于从仓库 Dockerfile 构建镜像、验证、扫描、生成 SBOM、签名并发布到 Docker Hub。不得加入具体业务系统的部署、容器编排、数据迁移或运行时初始化职责。

## 1. 修改前检查

1. 阅读 README 与本文件。
2. 检查 `.github/workflows/docker-publish.yml` 完整内容。
3. 不覆盖用户已有的 Dockerfile、构建脚本或工作流修改。
4. 检查 workflow 所有外部 Actions 是否固定为完整 40 位 SHA。
5. 对输入字段执行严格校验；不要直接把用户输入拼接到 shell 命令中。

## 2. 镜像构建约束

- Dockerfile 为镜像内容的唯一构建定义。
- 构建上下文必须是仓库内目录；不允许使用绝对路径、目录穿越或未经审查的远程 context。
- 支持平台仅为 `linux/amd64`、`linux/arm64` 或两者组合，新增平台必须同步增加验证、QEMU 和发布逻辑。
- 构建参数仅用于非敏感值。禁止通过 `ARG` / `--build-arg` 传递密码、令牌、私钥或其他秘密。
- 对生产依赖尽可能使用固定版本和镜像 digest；不应假设 tag 不会变化。
- 不得将 PostgreSQL、pglayers 或其他某个应用专属逻辑写入通用工作流。

## 3. 工作流与供应链安全

- Pull Request 仅执行无凭据验证；禁止在 PR 工作流中登录 Docker Hub 或执行发布。
- 不使用 `pull_request_target` 执行不可信 PR 内容。
- 所有外部 Actions 固定到完整 40 位 commit SHA，并附版本注释。
- BuildKit、QEMU binfmt、SBOM 生成器等容器依赖在运行时解析 digest，构建步骤使用完整 digest 引用。
- 保持最小 GitHub Token 权限；只有 Cosign 发布任务需要 `id-token: write`。
- Docker Hub 凭据只能从 `secrets.DOCKERHUB_USERNAME` 和 `secrets.DOCKERHUB_TOKEN` 读取。
- 镜像仓库名从 Repository variable `IMAGE_NAME` 读取，不得硬编码到 workflow。
- 发布前对所有目标架构分别构建与扫描，所有验证通过后才进入多架构发布任务。
- 发布后扫描不可变镜像 digest，再进行 Cosign 签名和 SBOM attestation。
- 任何标签清理功能必须默认关闭并有严格白名单；当前仓库不实现自动删除标签。

## 4. 输入与脚本要求

- 从 GitHub 输入或 Repository variables 获取的值必须先校验再使用。
- 路径仅允许仓库内相对路径，不能允许 `..` 目录穿越。
- Docker 标签必须符合 Docker 标签字符范围和长度限制。
- 构建参数每行必须为 `KEY=VALUE`，不能使用 `eval` 执行。
- `scripts/smoke-test.sh` 是可选脚本；如果存在，必须对每个目标平台执行。
- 测试脚本不得访问生产数据或依赖生产凭据。

## 5. 文档同步

修改 workflow 输入、变量、Secret、标签策略、平台支持、扫描门禁或签名规则时，必须同步更新 README。没有真实执行的检查不得报告为通过。

## 6. 建议验证

```bash
git diff --check
# 如已安装 actionlint：
actionlint .github/workflows/docker-publish.yml
# 校验 Dockerfile：
docker buildx build --check -f Dockerfile .
# 单平台构建：
docker buildx build --platform linux/amd64 --load -t local/template:test .
```
