# Uptime Kuma 部署到 Serv00 & CT8 教程
# ⭐ **觉得有用？给个 Star 支持一下！**

---
## 一键部署 Uptime Kuma
- 登录 SSH 输入以下命令：
- 会删除默认网站并切换为 Proxy 模式，请注意备份数据
```shell
bash <(fetch -o - https://raw.githubusercontent.com/oyz8/Uptime_Kuma/main/install.sh)
```
- 脚本自动下载最新 Release 预构建包并校验 sha256，自动分配端口、配置反向代理和保活面板；保活面板密码随机生成并在结尾打印，请保存。
- 预构建包已包含在 FreeBSD 上编译好的 sqlite3 原生模块，解压即可用，不需要再手动 `npm rebuild`（脚本仍会在模块缺失时自动重建兜底）。
- 已安装的情况下再跑安装命令不会重装：交互终端会弹出菜单（1 更新 / 2 卸载 / 3 重新安装 / 4 退出）；非交互环境自动跳过，`FORCE=1` 可强制重装。重装/更新都会保留已有 `data/`、端口和保活配置。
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

> 预构建包由 GitHub Actions 每日自动检查上游最新稳定版并构建发布（`v<版本号>`），无需手动跟进版本。

---

## 目录
- [更新与卸载](#更新与卸载)
- [前期设置（端口与域名）](#前期设置端口与域名)
- [方式一：直接下载预构建压缩包（推荐）](#方式一直接下载预构建压缩包推荐)
- [方式二：通过 GitHub Actions 构建（自定义端口/版本）](#方式二通过-github-actions-构建自定义端口版本)
- [部署到 Serv00 & CT8（通用步骤）](#部署到-serv00--ct8通用步骤)
- [设置后台保活（Cron Job）](#设置后台保活cron-job)
- [完成安装](#完成安装)
- [常见问题](#常见问题)

---

## 前期设置（端口与域名）

1. **创建端口**  
   Serv00 & CT8 面板 → **附加功能 → Custom applications** → Add a new application  
   - Name：`uptime`  
   - Command：留空  
   - Working directory：`/home/你的用户名/domains/你的域名/uptime-kuma`  
   - Port：输入一个端口（如 `7070`），记下这个数字。

2. **配置域名反向代理**  
   Serv00 & CT8 面板 → **WWW 站点**  
   - 删除旧的域名记录（可选）  
   - 点击 Add website：  
     - Domain：你的域名（如 `xxx.ct8.pl`）  
     - Website type：**Proxy**  
     - Proxy port：填入刚才的端口（如 `7070`）  
   - 保存。

---

## 方式一：直接下载预构建压缩包（推荐）

我们已为你准备好修复了 FreeBSD 兼容性的压缩包（已包含 FreeBSD 版 sqlite3 原生模块），只需修改端口即可。

### 下载与配置
```bash
# SSH 登录 Serv00 & CT8，进入域名目录
cd /home/你的用户名/domains/你的域名

# 下载压缩包（自动获取最新版本）
wget https://github.com/oyz8/Uptime_Kuma/releases/latest/download/uptime-kuma.zip

# 解压
unzip uptime-kuma.zip -d uptime-kuma
cd uptime-kuma

# 修改端口（如果默认端口与你创建的不一致）
echo "UPTIME_KUMA_PORT=7070" > .env
echo "DATA_DIR=./data" >> .env
```

然后跳转到 **[部署到 Serv00 & CT8（通用步骤）](#部署到-serv00--ct8通用步骤)**。

---

## 方式二：通过 GitHub Actions 构建（自定义端口/版本）

如果你需要**构建时直接指定端口**，或者想使用特定版本，可使用仓库中已配置好的 Workflow。

### 步骤
1. 访问仓库 [oyz8/Uptime_Kuma](https://github.com/oyz8/Uptime_Kuma)（或你自己的 Fork）。
2. 点击 **Actions** 标签 → 选择 **“构建 FreeBSD 专用版 Uptime Kuma”** → **Run workflow**。
3. 输入你的 **端口号**（如 `7070`）和 **版本**（留空则自动用上游最新稳定版），点击 Run。
4. 等待构建完成，进入仓库 **Releases** 页面下载生成的 `uptime-kuma.zip`。
5. 将 zip 上传到 Serv00 & CT8 域名目录，解压：
   ```bash
   cd /home/你的用户名/domains/你的域名
   unzip uptime-kuma.zip -d uptime-kuma
   ```
   （因为构建时已写入端口，无需再修改 `.env`）

---

## 部署到 Serv00 & CT8（通用步骤）

```bash
cd ~/domains/你的域名/uptime-kuma

# 预构建包已包含 FreeBSD 版 sqlite3 原生模块，一般可直接启动；
# 若启动时报 Cannot find module .../napi-v6-freebsd-x64/node_sqlite3.node，再执行：
# npm install --no-save @mapbox/node-pre-gyp && npm rebuild @louislam/sqlite3

# 前台测试（看到 Listening on 端口后 Ctrl+C 退出）
node server/server.js
```

---

## 设置后台保活（Cron Job）

为了确 Uptime Kuma 持续运行，我们使用 Cron 定时检查进程状态，若未运行则自动启动。

> 注意：Uptime Kuma 启动后进程标题会变成 `node: uptime-kuma`，检查命令必须按标题匹配，写 `node server/server.js` 永远匹配不上、会反复拉起新进程。

### 方法一：SSH 命令行添加（推荐，一键完成）
登录 Serv00 & CT8 SSH，执行以下命令（**请先替换命令中的“你的用户名”和“你的域名”**）：
```bash
(crontab -l 2>/dev/null; echo "*/2 * * * * pgrep -f 'node: uptime-kuma' >/dev/null || (cd /home/你的用户名/domains/你的域名/uptime-kuma && nohup node server/server.js >/dev/null 2>&1 &)") | crontab -
```
> 该命令会将一个新的 cron 任务追加到当前用户的 crontab 中，每 2 分钟检查一次 Uptime Kuma 是否在运行，不在就启动。

执行完成后，可以用 `crontab -l` 查看是否添加成功。

### 方法二：通过 Serv00 & CT8 面板添加（可视化操作）
1. 进入 **Serv00 & CT8 面板 → Cron jobs** → **Add cron job**。
2. **Command** 填写（同样替换用户名和域名）：
   ```
   pgrep -f "node: uptime-kuma" >/dev/null || (cd /home/你的用户名/domains/你的域名/uptime-kuma && nohup node server/server.js >/dev/null 2>&1 &)
   ```
3. **Interval** 选择 `*/2 * * * *`（每2分钟执行一次）。
4. 勾选 **Enabled**，保存。

---

## 完成安装

浏览器访问 `http://你的域名` 做首次配置：先在数据库配置页选择 SQLite（默认），然后创建管理员账户，即可开始添加监控。未完成这一步前，页面会一直停在配置引导。

---

## 常见问题

### 端口冲突
- 修改 Custom applications 中的端口，并同步更新反向代理端口。
- 在项目目录重新生成 `.env`：  
  `echo "UPTIME_KUMA_PORT=新端口" > .env && echo "DATA_DIR=./data" >> .env`

### 页面卡在"正在配置数据库中" / sqlite3 模块报错
- 新版预构建包已包含 FreeBSD 版 sqlite3 原生模块，正常不会出现。若用的是旧包或模块被删，在项目目录执行：
  ```bash
  npm install --no-save @mapbox/node-pre-gyp && npm rebuild @louislam/sqlite3
  ```
- 若重建时提示缺少 `python`/`make`/`gcc`，尝试：
  ```bash
  pkg install python3 gmake gcc
  ```

### 网页空白/502
- 检查反向代理端口与 `.env` 中的一致。
- 直接访问 `http://服务器IP:端口` 判断服务是否正常。
- 确认 Cron 已启用，或手动运行一次 `node server/server.js`。

---

🎉 现在你已成功在 Serv00 & CT8 上运行 Uptime Kuma，监控你的所有服务吧！
