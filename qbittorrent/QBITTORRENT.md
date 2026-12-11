# qBittorrent FPK（下载中心应用）

fnOS 下载中心的 qBittorrent 应用包，当前版本 **5.3.1**（上游 [qbittorrent/qBittorrent](https://github.com/qbittorrent/qBittorrent) 最新 release）。

## 结构

```
qbittorrent/
├── manifest            # appname=qBittorrent, version=5.3.1, service_port=9085
├── cmd/main            # 生命周期：端口从 qBittorrent.conf 的 WebUI\Port 自适应
├── cmd/…               # 其余 8 个生命周期脚本（桩）
├── config/privilege    # run-as root（下载中心应用惯例）
└── app/
    ├── bin/qbittorrent-nox   # 不入库：构建产物，见下
    ├── ui/                   # 桌面入口（端口 9085）+ 图标
    ├── qbmonitor             # 商店原版的监控脚本片段（参考用）
    └── config-tpl/           # 初始配置模板
```

## 二进制来源

`app/bin/qbittorrent-nox` 不入库（72MB 静态二进制）。来源：

```
https://github.com/userdocs/qbittorrent-nox-static/releases/download/release-5.3.1_v2.1.3/x86_64-qbittorrent-nox
```

静态链接（musl），在 fnOS Debian 12 基座直接运行，无 Qt/libtorrent 依赖。

## 打包

```sh
# 1. 下载二进制放入 app/bin/qbittorrent-nox（chmod +x）
# 2. 打包
MSYS_NO_PATHCONV=1 fnpack build -d qbittorrent
# 3. 签名需要 fnpack cert import（开发者证书）
```

## 升级既有安装

`appname=qBittorrent` 与商店包一致，版本更高时 App Center 走升级流程，配置（`qBittorrent_conf/`）保留。若商店签名不同被判为不同应用，则需先卸载重装——**务必先备份 `qBittorrent_conf/`**（配置+种子状态），装完放回 `app/` 同级即可原样恢复。

## 坑位

- 桌面入口端口必须与 qB 实际 WebUI 端口一致（本包 9085）；入口写在 `app/ui/config` 的 `"port"` 字段
- cmd/main 生命周期里 **禁止 `${var#*\}` 这类带反斜杠的参数展开**——`\}` 被 bash 当转义后，扩展会吞掉脚本尾部（`unexpected EOF looking for matching quote`）；用三参数函数传段名/键名替代
- 二进制替换是升级商店托管 qB 的标准做法（appcenter-cli 无 upgrade 命令；store 源版本滞后于上游）
