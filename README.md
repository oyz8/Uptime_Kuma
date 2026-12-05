# Uptime Kuma 一键部署（Serv00 / CT8）

⭐ **觉得有用？给个 Star 支持一下！**

把 [Uptime Kuma](https://github.com/louislam/uptime-kuma) 部署到 Serv00 / CT8 免费主机：一条命令完成下载、端口分配、域名反向代理和保活守护，全部自动。预构建包由 GitHub Actions 每日跟随上游最新稳定版构建，并已包含在 FreeBSD 上编译好的 sqlite3 原生模块，解压即用。

---

## 快速开始

SSH 登录后执行（会删除默认网站并切换为 Proxy 模式，请先备份数据）：

```shell
bash <(fetch -o - https://raw.githubusercontent.com/oyz8/Uptime_Kuma/main/install.sh)
```

脚本自动完成：

1. 下载最新 Release 预构建包并校验 sha256；
2. 分配端口并配置域名反向代理；
3. 部署保活面板守护进程（密码随机生成，在结尾汇总里打印，请保存）。

装完后打开你的域名做首次配置：选择 SQLite 数据库 → 创建管理员账户 → 开始添加监控。未完成这一步前页面会停在配置引导，安装汇总里也会提醒。

## 日常维护

子命令需要先把脚本下到本地（`bash <(fetch ...)` 形式无法传子命令）：

```shell
fetch -o install.sh https://raw.githubusercontent.com/oyz8/Uptime_Kuma/main/install.sh
```

| 操作 | 命令 | 说明 |
|---|---|---|
| 更新 | `bash install.sh update` | 升级到最新版，保留 `data/`、端口和保活配置；已是最新会跳过 |
| 强制重装 | `FORCE=1 bash install.sh update` | 重装当前版本，同样保留数据 |
| 卸载 | `bash install.sh uninstall` | 确认后删除站点 / DNS / 端口 / 目录 |
| 卸载保数据 | `KEEP_DATA=1 bash install.sh uninstall` | 卸载前把监控数据备份到 `~/uptime-kuma-data-时间戳` |

已安装的情况下再跑一键安装命令不会重装：交互终端会弹出菜单（1 更新 / 2 卸载 / 3 重新安装 / 4 退出），非交互环境自动跳过。

可选环境变量：

| 变量 | 作用 |
|---|---|
| `KUMA_VERSION=2.5.13` | 指定安装/更新的版本（默认最新） |
| `KUMA_PORT=7070` | 指定端口（默认自动分配，更新时沿用已有端口） |
| `KEEPER_USER` / `KEEPER_PASS` | 指定保活面板账号密码（默认 `admin` + 随机密码） |
| `FORCE=1` | 强制重装 |
| `KEEP_DATA=1` | 卸载时保留数据备份 |
| `CONFIRM=1` | 卸载跳过确认 |

## 保活说明

保活由安装时自动部署的保活面板负责：进程不在就自动拉起，面板地址和密码见安装结尾的汇总。无需手动添加 cron。

保活面板本身也可能被主机回收，需要外部保活：用外部定时服务（如 [cron-job.org](https://cron-job.org)）每 1–5 分钟 GET 一次 `http://auto-keep.你的域名/oyz8`。这个请求会唤醒保活面板（被回收后按需重新拉起）并触发一次检查，Kuma 不在时自动启动。安装结尾的汇总里会打印这个地址。

## 常见问题

### 页面卡在"正在配置数据库中"
新版预构建包已包含 FreeBSD 版 sqlite3 原生模块，正常不会出现。若用的是旧包或模块被删，跑一次 `bash install.sh update` 即可自动修复；或在项目目录手动执行：

```bash
npm install --no-save @mapbox/node-pre-gyp && npm rebuild @louislam/sqlite3
```

### 网页空白 / 502
打开保活面板看进程状态，或直接重跑 `bash install.sh update` 让脚本自检修复；同时确认域名反向代理端口与安装汇总里打印的端口一致。

### 端口冲突
用 `KUMA_PORT=新端口 bash install.sh` 指定端口重装（保留数据）。

## 仓库说明

- `.github/workflows/Build.yml`：每日自动检查上游最新稳定版并构建发布（标签 `v<版本号>`），构建时在 FreeBSD 虚拟机里编译 sqlite3 原生模块并校验后打包；也可手动 Run workflow 指定版本和端口。
- `install.sh`：一键安装 / 更新 / 卸载脚本。
- `app.js`：保活面板。
- `patches/`：FreeBSD 兼容补丁（构建时自动应用）。

---

🎉 现在你已成功在 Serv00 & CT8 上运行 Uptime Kuma，监控你的所有服务吧！
