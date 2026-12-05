# Uptime Kuma 部署到 Serv00 & CT8 教程
# ⭐ **觉得有用？给个 Star 支持一下！**

---
## 一键部署 Uptime Kuma
- 登录 SSH 输入以下命令：
- 会删除默认网站并切换为 Proxy 模式，请注意备份数据
```shell
bash <(fetch -o - https://raw.githubusercontent.com/oyz8/Uptime_Kuma/main/install.sh)
```
- 全自动：下载最新 Release 预构建包并校验 sha256，自动分配端口、配置域名反向代理、部署保活面板；保活面板密码随机生成并在结尾打印，请保存。
- 预构建包已包含在 FreeBSD 上编译好的 sqlite3 原生模块，解压即可用，不需要手动重建（脚本仍会在模块缺失时自动重建兜底）。
- 已安装的情况下再跑安装命令不会重装：交互终端会弹出菜单（1 更新 / 2 卸载 / 3 重新安装 / 4 退出）；非交互环境自动跳过，`FORCE=1` 可强制重装。更新/重装都会保留已有 `data/`、端口和保活配置。
- 装完后请打开你的域名做首次配置：选择 SQLite 数据库 → 创建管理员账户。脚本结尾的汇总也会提醒这一步。

## 更新与卸载

先把脚本下到本地再带子命令运行（`bash <(fetch ...)` 形式无法传子命令）：

```shell
fetch -o install.sh https://raw.githubusercontent.com/oyz8/Uptime_Kuma/main/install.sh

# 更新到最新版（保留 data / 端口 / 保活配置；已是最新会跳过）
bash install.sh update

# 强制重装当前版本
FORCE=1 bash install.sh update

# 卸载（删站点 / DNS / 端口 / 目录；会先让你确认）
bash install.sh uninstall

# 卸载但保留监控数据（备份到 ~/uptime-kuma-data-时间戳）
KEEP_DATA=1 bash install.sh uninstall
```

可选环境变量：`KUMA_VERSION=2.5.13` 指定版本、`KUMA_PORT=7070` 指定端口、`KEEPER_USER` / `KEEPER_PASS` 指定保活面板账号密码、`CONFIRM=1` 跳过卸载确认。

> 预构建包由 GitHub Actions 每日自动检查上游最新稳定版并构建发布（`v<版本号>`，含 FreeBSD sqlite3 原生模块），无需手动跟进版本。

## 完成安装

浏览器访问 `http://你的域名` 做首次配置：先在数据库配置页选择 SQLite（默认），然后创建管理员账户，即可开始添加监控。未完成这一步前，页面会一直停在配置引导。

保活由脚本自动部署的保活面板负责（地址和密码在安装结尾的汇总里），无需手动加 cron。

## 常见问题

### 页面卡在"正在配置数据库中" / sqlite3 模块报错
- 新版预构建包已包含 FreeBSD 版 sqlite3 原生模块，正常不会出现。若用的是旧包或模块被删，跑一次 `bash install.sh update` 即可自动修复；或在项目目录手动执行：
  ```bash
  npm install --no-save @mapbox/node-pre-gyp && npm rebuild @louislam/sqlite3
  ```

### 网页空白 / 502
- 打开保活面板看进程状态，或直接重跑 `bash install.sh update` 让脚本自检修复。
- 确认域名反向代理端口与安装汇总里打印的端口一致。

### 端口冲突
- 用 `KUMA_PORT=新端口 bash install.sh` 指定端口重装（保留数据）。

---

🎉 现在你已成功在 Serv00 & CT8 上运行 Uptime Kuma，监控你的所有服务吧！
