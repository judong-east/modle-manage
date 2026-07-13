# Model Proxy 启动与维护指南

本仓库是一套面向 Windows 的本地模型代理部署脚本，用于安装、配置和管理以下三个进程：

- **CLIProxyAPI（CPA）**：提供 OpenAI 兼容 API，默认监听 `127.0.0.1:8317`。
- **CPA Manager Plus（CPAMP）**：提供管理面板和用量统计，默认监听 `127.0.0.1:18317`。
- **Auth Proxy Sanitizer**：监控 CPA 认证文件；发现 xAI 账号中存在单账号 `proxy_url` 时，先备份原文件，再移除该字段，使账号继承 CPA 的全局代理。

项目不需要编译。首次部署时，PowerShell 脚本会从 GitHub Release 下载 CPA 和 CPAMP 的 Windows AMD64 二进制文件；以后直接通过仓库根目录中的脚本启动和停止服务。

运行关系如下：

```text
OpenAI 兼容客户端
        |
        | Bearer CpaClientApiKey
        v
CPA :8317  -----------------------> 上游模型服务
   ^                                      ^
   | 管理 API                            | HTTP 代理
   |                                      |
CPAMP :18317                       127.0.0.1:7897
   ^
   |
浏览器管理面板

Auth Proxy Sanitizer ---> data/cpa/auth/ ---> CPA 加载认证账号
```

## 一、快速启动：当前机器已经安装过

当前仓库已经包含应用二进制、密钥文件和运行数据时，只需在 PowerShell 中执行：

```powershell
cd D:\judong\code\model-proxy

powershell -NoProfile -ExecutionPolicy Bypass -File .\status.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\start.ps1
```

`start.ps1` 可以重复执行。如果 PID 文件对应的进程仍在运行，脚本会输出 `already running`，不会重复启动同一个服务。启动完成后，脚本会自动执行健康检查。

健康检查的正常结果是：

```text
PanelStatus         : 200
ModelsStatus        : 200
ManagerConfigStatus : 200
```

启动后访问：

- CPAMP 管理面板：<http://127.0.0.1:18317/management.html>
- CPA API 根地址：`http://127.0.0.1:8317`
- OpenAI 兼容 Base URL：`http://127.0.0.1:8317/v1`

管理密钥和客户端 API Key 保存在 `config/secrets.ps1`。该文件是本地私密文件，已被 `.gitignore` 排除，不要提交、截图或发送给其他人。

首次初始化时，三个密钥的默认值均为：

```text
jd123456
```

对应 `CpaManagementKey`、`CpaClientApiKey` 和 `CpampAdminKey`。如果 `config/secrets.ps1` 已经存在，启动和部署脚本会保留文件中的现有值，不会重新覆盖。

通过 `bootstrap.ps1` 初始化时，命令行参数 `-CpaManagementKey`、`-CpaClientApiKey`、`-CpampAdminKey` 或同名环境变量仍可覆盖该默认值。直接运行 `setup.ps1` 时，如需自定义初始密钥，应在运行前先创建 `config/secrets.ps1`。

## 二、首次安装：新机器或应用目录缺失

### 1. 环境要求

- Windows 10/11 或 Windows Server，x64 架构。
- Windows PowerShell 5.1；也可以安装 PowerShell 7。
- `curl.exe` 可用。现代 Windows 通常已经自带。
- 能访问 GitHub API 和 GitHub Release 下载地址。
- 如保留项目当前配置，需要本机代理监听 `127.0.0.1:7897`。

可先检查基本命令：

```powershell
powershell -NoProfile -Command "$PSVersionTable.PSVersion"
curl.exe --version
```

检查本机 `7897` 代理端口：

```powershell
Get-NetTCPConnection -LocalPort 7897 -State Listen -ErrorAction SilentlyContinue
```

当前生成配置中的 `proxy-url` 固定为 `http://127.0.0.1:7897`。如果你的代理端口不同，需修改 `scripts/common.ps1` 中 `Write-CpaConfig` 函数的 `proxy-url`，然后重新执行 `start.ps1`。不要只改 `config/cpa.config.yaml`，因为每次启动都会重新生成该文件并覆盖手工修改。

### 2. 一键安装并启动

在仓库根目录运行：

```powershell
cd D:\path\to\model-proxy
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
```

`setup.ps1` 会依次执行：

1. 创建 `config/secrets.ps1`，并将三个初始密钥默认设置为 `jd123456`；如果文件已存在则保留原密钥。
2. 调用 `deploy.ps1`。
3. 创建运行目录。
4. 下载 CPA 和 CPAMP。
5. 生成 CPA、CPAMP 配置。
6. 启动三个进程。
7. 初始化 CPAMP 与 CPA 的连接。
8. 执行健康检查。

如需固定版本，可执行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1 `
  -CpaVersion v7.2.71 `
  -CpampVersion v1.10.5
```

仅安装和生成配置、不立即启动：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1 -NoStart
```

### 3. 已有二进制时跳过下载

如果 `apps/` 下已经存在 `config/versions.json` 所指定版本的可执行文件：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\deploy.ps1 -SkipDownload
```

注意：`-SkipDownload` 不是离线安装器。它要求正确版本的 CPA、CPAMP 二进制已经位于 `apps/cpa/<版本>/` 和 `apps/cpamp/<版本>/` 下。

## 三、导入认证文件

CPA 的认证目录是：

```text
data/cpa/auth/
```

将 CPA 支持的认证 JSON 文件放入该目录，然后启动或重启服务。没有可用认证文件时，服务和管理面板仍可能通过健康检查，但实际模型请求可能没有可用账号。

启动时，Auth Proxy Sanitizer 会扫描该目录中的 JSON 文件。对于 `type` 为 `xai` 且包含 `proxy_url` 的文件，它会：

1. 将原文件备份到 `backups/auth-sanitizer/`。
2. 移除账号级 `proxy_url`。
3. 让该账号继承 CPA 的全局代理 `http://127.0.0.1:7897`。

因此，如果你确实需要某个 xAI 账号使用独立代理，需要先调整或禁用 `Start-AuthProxySanitizer` 的启动逻辑。

## 四、日常运维命令

所有命令都应在仓库根目录执行。

### 查看状态

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\status.ps1
```

正常情况下会看到：

- `cpa: running`
- `cpamp: running`
- `auth-sanitizer: running`
- `127.0.0.1:8317` 处于 `Listen`
- `127.0.0.1:18317` 处于 `Listen`

### 启动

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\start.ps1
```

### 停止

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\stop.ps1
```

### 普通重启

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\stop.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\start.ps1
```

> **不要把 `restart.ps1` 当作普通重启脚本。** 当前 `restart.ps1` 会递归删除 `data/cpamp/`，从而清空 CPAMP 数据并触发重新初始化；它还会输出硬编码的示例密钥，而非可靠地显示 `config/secrets.ps1` 中的实际值。只有在明确需要重置 CPAMP 状态、并且已经备份数据时才考虑使用它。

### 手工健康检查

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -Command `
  ". .\scripts\common.ps1; Test-CpaStackHealth | Format-List"
```

### 查看日志

```powershell
Get-Content .\logs\cpa.out.log -Tail 100 -Wait
Get-Content .\logs\cpa.err.log -Tail 100 -Wait
Get-Content .\logs\cpamp.err.log -Tail 100 -Wait
Get-Content .\logs\auth-sanitizer.out.log -Tail 100 -Wait
```

三个进程的标准输出和错误输出都写入 `logs/`。CPA 自身启用了文件日志时，还可能在它的工作目录或配置指定位置产生应用日志。

## 五、调用 CPA API

客户端使用 `config/secrets.ps1` 中的 `CpaClientApiKey`，不要使用 CPAMP 管理密钥代替。

PowerShell 示例：

```powershell
. .\config\secrets.ps1

$headers = @{
  Authorization = "Bearer $script:CpaClientApiKey"
}

Invoke-RestMethod `
  -Uri 'http://127.0.0.1:8317/v1/models' `
  -Headers $headers
```

OpenAI 兼容客户端的核心配置为：

```text
Base URL: http://127.0.0.1:8317/v1
API Key:  config/secrets.ps1 中的 CpaClientApiKey
```

## 六、升级与备份

### 升级 CPA 和 CPAMP

升级到 GitHub 最新 Release：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\update.ps1
```

升级到指定版本：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\update.ps1 `
  -CpaVersion v7.2.71 `
  -CpampVersion v1.10.5
```

升级脚本会保留 `config/` 和 `data/`。如果升级前服务正在运行，升级完成后会自动重新启动；如果原先未运行，则只更新文件，不自动启动。

### 备份

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\backup.ps1
```

备份文件会生成在 `backups/`。迁移或修改密钥、认证文件、CPAMP 数据之前，建议先备份。

真正需要长期保留的是：

- `config/secrets.ps1`：CPA 管理密钥、CPA 客户端 API Key、CPAMP 管理密钥。
- `data/cpa/auth/`：模型账号认证文件。
- `data/cpamp/`：CPAMP 数据库、数据加密密钥和管理状态。
- `config/versions.json`：当前选择的 CPA、CPAMP 版本。

更完整的部署和迁移说明见 [README-DEPLOY.md](README-DEPLOY.md)。

## 七、目录和脚本说明

| 路径 | 用途 | 是否应备份 |
| --- | --- | --- |
| `apps/` | 按版本存放 CPA、CPAMP 二进制 | 可重新下载 |
| `config/` | 密钥、版本状态、生成的 CPA 配置 | 是，尤其是密钥 |
| `data/cpa/auth/` | CPA 账号认证文件 | 是 |
| `data/cpamp/` | CPAMP 数据库和加密密钥 | 是 |
| `downloads/` | GitHub Release 下载缓存 | 否 |
| `logs/` | 进程输出和错误日志 | 按需 |
| `run/` | PID 文件 | 否 |
| `backups/` | 迁移包和认证文件修改前备份 | 是 |
| `scripts/common.ps1` | 安装、配置、启动、停止和健康检查的核心逻辑 | 是 |

主要入口脚本：

| 脚本 | 作用 |
| --- | --- |
| `setup.ps1` | 新机器首选的一键安装入口 |
| `deploy.ps1` | 下载/安装、生成配置，并按参数决定是否启动 |
| `start.ps1` | 启动三个进程、初始化 CPAMP、执行健康检查 |
| `stop.ps1` | 停止三个进程 |
| `status.ps1` | 查看 PID 和端口状态 |
| `update.ps1` | 更新 CPA、CPAMP，保留配置和数据 |
| `backup.ps1` | 创建迁移备份压缩包 |
| `bootstrap.ps1` | 从 Git 仓库初始化一台新机器 |
| `restart.ps1` | 清空 CPAMP 数据后重新初始化，不是普通重启 |

## 八、常见故障

### `Missing secrets file`

缺少 `config/secrets.ps1`。首选运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
```

也可以直接复制 `config/secrets.example.ps1` 为 `config/secrets.ps1`。示例文件中的三个初始密钥均为 `jd123456`。

### `CPA executable not found` 或 `CPAMP executable not found`

当前 `apps/` 中没有 `config/versions.json` 指定版本的二进制。执行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\deploy.ps1
```

### `PanelStatus` 或 `ManagerConfigStatus` 失败

先检查 CPAMP 状态和日志：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\status.ps1
Get-Content .\logs\cpamp.err.log -Tail 200
```

同时检查 `18317` 是否被其他进程占用：

```powershell
Get-NetTCPConnection -LocalPort 18317 -ErrorAction SilentlyContinue
```

### `ModelsStatus` 失败

检查 CPA 日志、客户端 API Key 和 `8317` 端口：

```powershell
Get-Content .\logs\cpa.out.log -Tail 200
Get-Content .\logs\cpa.err.log -Tail 200
Get-NetTCPConnection -LocalPort 8317 -ErrorAction SilentlyContinue
```

### 健康检查正常，但模型请求失败

健康检查中的 `/v1/models` 成功并不保证上游模型网络一定畅通。继续检查：

- `127.0.0.1:7897` 代理是否正在监听。
- `data/cpa/auth/` 中是否存在有效且未过期的认证文件。
- CPA 日志中是否有代理连接、认证、额度或上游请求错误。
- CPAMP 管理面板中的请求错误记录。

### PID 文件过期

`status.ps1` 如果显示 `stale PID`，可先执行 `stop.ps1` 清理，再执行 `start.ps1`。不要直接删除整个 `run/` 目录，除非已经确认三个服务进程都不存在。

## 九、当前实现的已知注意事项

- 服务配置本身只绑定 `127.0.0.1`，默认不会直接监听所有网卡。
- `proxy-url`、端口和部分运行策略写死在 `scripts/common.ps1`，每次启动都会重建 `config/cpa.config.yaml`。
- `setup.ps1`、`bootstrap.ps1` 和 `run-setup-logged.ps1` 在密钥文件不存在时，都会使用默认初始密钥 `jd123456`；已有密钥文件不会被覆盖。
- `run-setup-logged.ps1` 会把默认密钥写入转录日志，不建议在正式环境保留该日志。
- `restart.ps1` 会删除 `data/cpamp/`，并含有硬编码的密钥提示文本，使用前必须备份并人工核对。
- 默认密钥 `jd123456` 便于本机首次初始化。如果服务通过局域网、Tailnet、反向代理或其他方式对外开放，应及时将 `config/secrets.ps1` 中的三个密钥更换为不同的高强度值。

## 十、本仓库当前验证结果

以下状态已于 2026-07-13 在当前工作区验证：

- CPA：`v7.2.71`，进程正常，监听 `127.0.0.1:8317`。
- CPAMP：`v1.10.5`，进程正常，监听 `127.0.0.1:18317`。
- Auth Proxy Sanitizer：进程正常。
- CPAMP 管理面板：HTTP 200。
- CPA `/v1/models`：HTTP 200。
- CPAMP 配置接口：HTTP 200。
- 本机 `127.0.0.1:7897` 当前由 Clash Verge 的代理核心监听。
- CPA 当前成功加载了 11 个认证条目。

当前机器还存在 `tailscaled` 在 Tailscale 地址上监听/转发 `8317`。这不是 `scripts/common.ps1` 创建的监听；如果不希望通过 Tailnet 暴露 CPA，请单独检查 Tailscale Serve/Funnel 或相关转发配置。
