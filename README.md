# WeKnora 飞牛 fnOS 应用包（FPK）

WeKnora（维娜拉）是腾讯开源的知识库问答系统，支持导入 PDF、Word、网页以及飞书、Notion、Confluence、语雀、钉钉等平台的资料。用户可以围绕这些资料提问，并通过回答中的引用查看原文。

本仓库提供 WeKnora 的**飞牛 fnOS 原生应用包**——Lite 单机版，零 Docker 依赖，通过飞牛统一网关访问。

## 特性

- 基于[官方 v0.9.1](https://github.com/Tencent/WeKnora/releases/tag/v0.9.1) 源码构建，前后端与官方 release 同源
- **统一网关**接入：`https://<NAS>/app/weknora`，不占用任何端口
- **anydoc 进程内解析引擎**：docx/pptx/xlsx 等复杂格式无需外部服务；Simple 引擎处理文本/图片
- 内置 SQLite（FTS5 + sqlite-vec 向量检索）+ 内存队列，开箱即用
- DuckDB 离线扩展内置（spatial/excel），断外网不影响启动与 Excel 摄取
- jieba 中文分词字典内置
- 卸载时可选**保留数据**（知识库/配置/上传文件）
- 架构：x86_64（fnOS Debian 12 基座验证通过）

## 安装

1. 下载 [Releases](../../releases) 中的 `weknora_0.9.1_final_gw.fpk`
2. fnOS 应用中心 → 手动安装 → 选择该文件（签名校验提示点"继续安装"）
3. 桌面点击 WeKnora 图标即可使用，首次进入后在设置中配置模型供应商（Ollama 或任意 OpenAI 兼容 API）

## 数据位置

| 内容 | 路径 |
|---|---|
| 数据库 / 日志 | `/vol2/@appdata/weknora` |
| 配置 / 密钥 | `/vol2/@appconf/weknora` |
| 上传文件 | 共享目录 `weknora/files`（文件管理器可见） |

卸载时可选**保留数据**，重新安装后自动恢复。

## 说明

- PDF 高精度 OCR 场景可在设置中配置 WeKnora Cloud / MinerU 等云端解析源
- 打包脚本与构建管线基于 zig cc 交叉编译 + fnpack 签名

## License

应用本身遵循 [WeKnora 上游许可](https://github.com/Tencent/WeKnora)。打包与文档由 Lunn 维护。

## weknora CLI

应用内置 `weknora` 命令行工具（安装后自动链接到 NAS 的 `/usr/local/bin/weknora`，SSH 终端可直接使用）。服务端同时监听 `127.0.0.1:8080` 回环地址供 CLI 访问（不对局域网暴露）。

```bash
weknora profile add local --host http://127.0.0.1:8080 --use
weknora auth login              # 或 echo "sk-..." | weknora auth login --with-token
weknora kb list
weknora chat "你的问题"
weknora mcp serve               # 作为 MCP server 供 AI agent 调用
```
