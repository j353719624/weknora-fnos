# 构建指南（BUILD）

从腾讯上游 [Tencent/WeKnora v0.9.1](https://github.com/Tencent/WeKnora/tree/v0.9.1) 复现本仓库 `.fpk` 的完整配方。`patches/` 里的三个补丁是相对上游 v0.9.1 的全部本地改动，`fpk/` 是 fnOS 打包工程。

## 0. 前置

- Go 1.27+（本地交叉编译）、Node 20+、zig 0.13+（cgo 交叉编译）、fnpack 1.3.4（[下载](https://developer.fnnas.com/docs/cli/fnpack)）+ 飞牛开发者证书
- 目标设备：fnOS（Debian 12 基座，x86_64，glibc 2.36）

## 1. 源码准备

```sh
git clone --depth 1 --branch v0.9.1 https://github.com/Tencent/WeKnora WeKnora-v091
cd WeKnora-v091
git apply /path/to/repo/patches/*.patch
```

三个补丁：

| 补丁 | 作用 |
|---|---|
| `0001-cmd-server-gateway-unix-socket` | 统一网关模式：`WEKNORA_UNIX_SOCKET`（unix 监听 + stale socket 清理）、`WEKNORA_GATEWAY_PREFIX`（宽松前缀剥离，LAN 直连不带前缀也放行）、`WEKNORA_LAN_LISTEN`（第二 TCP 监听，CLI/MCP 用） |
| `0002-frontend-protectedfileaccess-baseurl` | 修复统一网关模式下画廊/聊天/Wiki 图片加载失败：`protectedFileAccess.ts` 四个代理请求 URL 补 `getApiBaseUrl()` 前缀（上游只给 axios/SSE 做了适配） |
| `0003-postgres-keyword-exclusion-goside` | ParadeDB pg_search 0.25.x 的 BM25 planner 拒绝 generated-question 排除子句（`substr` 谓词 → "Unsupported query shape"），改为检索后 Go 侧过滤 |

## 2. 前端

```sh
cd frontend
npm ci
# Git Bash 必须加 MSYS 防护，否则 VITE_BASE_PATH 被 MSYS 路径转换毁掉（产物白屏根因）
MSYS_NO_PATHCONV=1 MSYS2_ENV_CONV_EXCL="VITE_BASE_PATH" \
VITE_BASE_PATH=/app/weknora/ npm run build
# 产物 frontend/dist → 打包工程的 app/web
```

## 3. 服务端二进制（Linux amd64，zig cc 交叉编译）

四个已知坑（都踩过）：
1. **musl 目标编不过**：sqlite-vec 用 `u_int8_t` 等 glibc 类型 → 必须用 `*-linux-gnu` 目标
2. **sqlite-vec 缺 `sqlite3.h`**：mattn/go-sqlite3 只有 `sqlite3-binding.h` → 做一个转发头 shim 目录
3. **zig cc 吞掉 `-lstdc++`**：换 libc++ 后 `__cxx11` 符号解析不了 → 把 Debian 12 的 `libstdc++.so` 以文件路径直接传给 CGO_LDFLAGS
4. **UBSan 运行时崩溃**：pg_query/duckdb 触发 float-cast-overflow → CGO_CFLAGS 加 `-fno-sanitize=undefined -fno-sanitize=float-cast-overflow`

```sh
export Z=/path/to/zig
eval "$(./scripts/get_version.sh env)"   # 版本信息进 ldflags
CC="$Z cc -target x86_64-linux-gnu" CXX="$Z c++ -target x86_64-linux-gnu" \
CGO_ENABLED=1 GOOS=linux GOARCH=amd64 \
CGO_CFLAGS="-Wno-deprecated-declarations -fno-sanitize=undefined -fno-sanitize=float-cast-overflow \
  -I<path>/sqlite-shim -I$(go env GOMODCACHE)/github.com/mattn/go-sqlite3@v1.14.24" \
CGO_LDFLAGS="<path>/gcc-libs/libstdc++.so" \
go build -tags "anydoc sqlite_fts5" \
  -ldflags="-w -s $(./scripts/get_version.sh ldflags) -X 'google.golang.org/protobuf/reflect/protoregistry.conflictPolicy=warn'" \
  -o out/WeKnora-lite ./cmd/server
```

标准版/轻量版的差异只是 `-tags` 与运行时 env（`EDITION`），二进制同一份源码。

## 4. FPK 工程（fpk/ 目录）

| 文件/目录 | 说明 |
|---|---|
| `manifest` | 版本、平台 x86、无 service_port（统一网关应用）、`os_min_version=1.1.3100` |
| `cmd/` | 9 个生命周期脚本。`main`：unix socket + 网关 env 注入 + `ENV_FILE` 传递 + 首启标准版引导（检测 `app/docker/.env` → 等 pg 就绪 → 写标准配置；Docker 缺失则**报错退出，不静默降级**） |
| `cmd/install_init` | 生成 `app/docker/.env`（随机 DB/Redis 密码，0600）——compose 拉起前的种子 |
| `config/resource` | `docker-project`（三容器随应用装卸）+ `data-share` + `usr-local-linker`（CLI 全局化） |
| `app/docker/docker-compose.yaml` | ParadeDB v0.25.11-pg17 / Redis 7 / DocReader，均 127.0.0.1 回环 |
| `app/migrations/` | versioned（postgres，137+ 个）+ paradedb + sqlite 全套，**必须打进包**（Lite 包缺 versioned 会在标准环境报迁移失败） |
| `app/web` | 前端 dist（构建产物，不入库） |
| `app/dict/jieba` | gojieba 词库（内置，否则包 init panic） |
| `app/duckdb-ext` | spatial/excel 离线扩展 |
| `app/setup-containers.sh` | 手动部署三容器的等价脚本（新机器走 install_init 自动路径，无需手跑） |

## 5. 打包与签名

```sh
fnpack cert import -key developer.key -crt developer.crt   # 一次性
MSYS_NO_PATHCONV=1 fnpack build -d weknora                  # 产物 weknora.fpk（已签名）
```

CSR 生成注意：Git Bash 加 `MSYS_NO_PATHCONV=1`，否则 `/CN=` 被路径转换毁掉。

## 6. 运维坑位速查

- **env 文件所有权**：任何以 root 改写 `weknora.env` 的操作后必须 `chown weknora:weknora`，否则应用读不到配置（godotenv 整体失败 → `unsupported database driver: ` 空 panic）
- **同版本覆盖安装**：App Center 会跳过（code 10900），需卸载（保留数据）重装
- **手动容器已存在的机器勿卸载重装**：compose 会撞容器名/端口
- **pkill 自杀**：`pkill -f WeKnora-lite` 会匹配执行脚本自身命令行，用 `pkill -f 'WeKnora[-]lite'`
- **GraphRAG**：Neo4j 需 APOC 插件（版本与 Neo4j 严格一致）；KB 需同时开 `indexing_strategy.graph_enabled` 和 `extract_config.enabled`；图构建挂在解析流水线上，通过 batch-reparse 触发
- **Neo4j jsonb**：postgres 端 `indexing_strategy`/`extract_config` 是原生 jsonb 列，SQL 更新不要再 `::text`
