# WeKnora 飞牛 fnOS 应用包（FPK）

WeKnora 是腾讯开源的知识库问答系统（RAG），支持导入 PDF、Word、网页及飞书、Notion、Confluence、语雀、钉钉等平台资料，围绕资料提问并通过引用回溯原文。

本仓库提供 WeKnora 的**飞牛 fnOS 原生标准版应用包**，通过飞牛统一网关访问。

## weknora_0.9.1_standard.fpk — 标准版·全自动

- **安装即全自动**：App Center 装包时自动拉起 ParadeDB（PostgreSQL 17 + BM25 + pgvector）、Redis、DocReader 三个容器（fnOS docker-project 机制，随应用装卸）
- 首次启动自动生成配置、跑数据库迁移（version 0 → 137+），开箱即标准版
- 多空间 / RBAC / 邀请体系 / API Key 能力域 / MCP 端点发布
- 可选 **GraphRAG**（Neo4j 知识图谱）与 **MinerU 云解析**
- **Docker 为硬性前置**：检测不到 Docker 或容器栈未就绪时启动失败并给出明确原因，不静默降级
- 容器数据：`${TRIM_PKGVAR}/docker/{pgdata,redis-data}`，密码安装时自动生成（`app/docker/.env`，0600），三容器仅绑定 127.0.0.1 回环端口
- 基于[官方 v0.9.1](https://github.com/Tencent/WeKnora/releases/tag/v0.9.1) 源码构建，前后端与官方 release 同源
- **统一网关**接入：桌面图标走 `/app/weknora`，不占用任何端口
- **API 直连端口**（安装向导可配，默认 18081）：weknora CLI / MCP 端点 / 局域网 API（`X-API-Key` 认证）
- 内置 DocReader 兜底（扫描件 OCR）、DuckDB 离线扩展、jieba 词典
- 已修复：统一网关模式下画廊/聊天/Wiki 图片加载失败（前端 protectedFileAccess 补部署前缀）；ParadeDB 关键词检索 planner 兼容（Go 侧排除过滤）
- 卸载时可选**保留数据**
- 架构：x86_64（fnOS Debian 12 基座验证通过）

## 安装

1. 下载 [Releases](../../releases) 中的 `weknora_0.9.1_standard.fpk`
2. fnOS 应用中心 → 手动安装 → 选择文件（签名校验提示点"继续安装"）
3. 桌面点击 WeKnora 图标；首次进入在设置中配置模型供应商（Ollama 或任意 OpenAI 兼容 API）
4. 首次注册的账号自动成为系统管理员（可用 `WEKNORA_BOOTSTRAP_SYSTEM_ADMIN_EMAIL` 指定提权邮箱）

### ⚠️ 重装须知

- **手动部署过容器的机器**（`weknora-pg` / `weknora-redis` / `weknora-docreader` 名字已占用）请勿卸载重装，会触发容器名/端口冲突——直接升级即可（保留原配置）
- 同版本覆盖安装可能被 App Center 跳过，需要先卸载（选保留数据）再安装

## 数据位置

| 内容 | 路径 |
|---|---|
| 应用目录 | `/vol2/@appcenter/weknora` |
| 配置 / 密钥 | `/vol2/@appconf/weknora/weknora.env` |
| 容器数据 | `/vol2/@appdata/weknora/docker/{pgdata,redis-data}` |
| 上传文件 | 共享目录 `weknora/files`（文件管理器可见） |

## 升级与清理

- 升级：直接安装新包覆盖（配置与数据保留）
- 卸载：容器与数据保留（数据安全优先）；彻底清理需手动 `docker rm` 三容器并删除数据目录
