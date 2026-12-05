#!/usr/bin/env bash
# ======================================================================
# Uptime Kuma + 保活守护 一键部署 (Serv00 / CT8)
#
# 用法:
#   install.sh            安装 (默认; 已安装时等价于安全重装, 保留 data)
#   install.sh update     更新到最新预构建包 (保留 data / 端口 / 保活配置)
#   install.sh uninstall  卸载 (删除站点、DNS、端口与目录; KEEP_DATA=1 保留数据)
#
# 环境变量 (可选):
#   KUMA_VERSION=x.y.z    指定版本 (默认: 最新 Release)
#   KUMA_PORT=xxxxx       指定 Kuma 端口 (默认: 沿用已有或自动分配)
#   KEEPER_USER=xxx       保活面板用户名 (默认 admin)
#   KEEPER_PASS=xxx       保活面板密码 (默认: 沿用已有, 无则随机生成)
#   FORCE=1               update 时即使已是最新也强制重装
#   CONFIRM=1             uninstall 时跳过交互确认
#   KEEP_DATA=1           uninstall 时保留 data 目录 (移到 ~/uptime-kuma-data-<时间戳>)
# ======================================================================
set -euo pipefail

REPO="oyz8/Uptime_Kuma"
APP_JS_URL="https://raw.githubusercontent.com/${REPO}/main/app.js"

USERNAME="$(whoami)"
USERNAME_LOWER="$(printf '%s' "$USERNAME" | tr '[:upper:]' '[:lower:]')"

case "$(hostname)" in
  *ct8*)    DOMAIN_SUFFIX="ct8.pl" ;;
  *serv00*) DOMAIN_SUFFIX="serv00.net" ;;
  *)        DOMAIN_SUFFIX="serv00.net" ;;
esac

MAIN_DOMAIN="${USERNAME_LOWER}.${DOMAIN_SUFFIX}"
KUMA_DIR="${HOME}/domains/${MAIN_DOMAIN}/uptime-kuma"
PORT_FILE="${HOME}/.uptime-kuma.port"

KEEP_SUBDOMAIN="auto-keep"
KEEP_DOMAIN="${KEEP_SUBDOMAIN}.${USERNAME_LOWER}.${DOMAIN_SUFFIX}"
KEEP_DIR="${HOME}/domains/${KEEP_DOMAIN}/public_nodejs"

OLD_BACKUP=""

say()  { printf '==> %s\n' "$*"; }
warn() { printf '!!  %s\n' "$*" >&2; }
die()  { warn "$*"; exit 1; }

# ---------- 基础检查 ----------
check_env() {
  command -v devil >/dev/null 2>&1 || die "请在 Serv00/CT8 环境中运行。"
  command -v node  >/dev/null 2>&1 || die "未找到 node，请先启用 Node.js（如 devil binexec on node22）。"
  command -v npm   >/dev/null 2>&1 || die "未找到 npm。"
  command -v curl  >/dev/null 2>&1 || die "未找到 curl。"
  command -v python3 >/dev/null 2>&1 || die "未找到 python3。"
}

# ---------- 版本解析 ----------
resolve_version() {
  if [ -n "${KUMA_VERSION:-}" ]; then
    printf '%s' "${KUMA_VERSION#v}"
    return
  fi
  local tag=""
  if command -v curl >/dev/null 2>&1; then
    tag="$(curl -fsSL -m 15 "https://api.github.com/repos/${REPO}/releases/latest" 2>/dev/null \
      | grep -o '"tag_name"[[:space:]]*:[[:space:]]*"[^"]*"' | head -1 \
      | sed 's/.*"\([^"]*\)"$/\1/' || true)"
  fi
  printf '%s' "${tag#v}"
}

installed_version() {
  if [ -f "$KUMA_DIR/.version" ]; then
    tr -d '[:space:]' < "$KUMA_DIR/.version"
  fi
}

# ---------- 下载与校验 ----------
download_file() { # url dest
  if command -v curl >/dev/null 2>&1; then
    curl -fL --retry 3 -o "$2" "$1"
  else
    wget -q -O "$2" "$1"
  fi
}

sha256_of() { # file
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  elif command -v sha256 >/dev/null 2>&1; then
    sha256 -q "$1"
  else
    printf ''
  fi
}

download_kuma() { # version dest_zip
  local ver="$1" dest="$2" base
  if [ -n "$ver" ]; then
    base="https://github.com/${REPO}/releases/download/v${ver}"
  else
    base="https://github.com/${REPO}/releases/latest/download"
  fi
  say "下载预构建包: ${base}/uptime-kuma.zip"
  download_file "${base}/uptime-kuma.zip" "$dest" || die "下载失败: ${base}/uptime-kuma.zip"
  if download_file "${base}/uptime-kuma.zip.sha256" "${dest}.sha256" 2>/dev/null; then
    local expected actual
    expected="$(awk '{print $1}' "${dest}.sha256")"
    actual="$(sha256_of "$dest")"
    if [ -n "$actual" ] && [ -n "$expected" ]; then
      [ "$actual" = "$expected" ] || die "校验和不匹配，下载文件可能损坏 (期望 $expected, 实际 $actual)"
      say "校验和验证通过"
    else
      warn "本机无 sha256 工具，跳过校验"
    fi
    rm -f "${dest}.sha256"
  else
    warn "该版本无 .sha256 校验文件，跳过校验"
  fi
}

# ---------- 端口 ----------
port_in_list() {
  devil port list </dev/null 2>/dev/null | grep -qw "$1"
}

current_port() {
  if [ -n "${KUMA_PORT:-}" ]; then printf '%s' "$KUMA_PORT"; return; fi
  if [ -f "$KUMA_DIR/.env" ]; then
    local p
    p="$(grep -E '^UPTIME_KUMA_PORT=' "$KUMA_DIR/.env" 2>/dev/null | tail -1 | cut -d= -f2 | tr -d '[:space:]' || true)"
    if [ -n "$p" ]; then printf '%s' "$p"; return; fi
  fi
  if [ -f "$PORT_FILE" ]; then tr -d '[:space:]' < "$PORT_FILE"; fi
}

alloc_port() {
  local existing
  existing="$(current_port)"
  if [ -n "$existing" ]; then
    if port_in_list "$existing"; then
      printf '%s' "$existing"; return
    fi
    if devil port add tcp "$existing" </dev/null >/dev/null 2>&1; then
      printf '%s\n' "$existing" > "$PORT_FILE"; chmod 600 "$PORT_FILE" 2>/dev/null || true
      printf '%s' "$existing"; return
    fi
    warn "原端口 $existing 放行失败，重新分配"
  fi
  local i port
  for i in $(seq 1 100); do
    port=$((RANDOM % 55535 + 10000))
    if devil port add tcp "$port" </dev/null >/dev/null 2>&1; then
      printf '%s\n' "$port" > "$PORT_FILE"; chmod 600 "$PORT_FILE" 2>/dev/null || true
      printf '%s' "$port"; return
    fi
  done
  die "无法自动分配端口，请手动执行 devil port add tcp <端口> 后用 KUMA_PORT=<端口> 重跑"
}

# ---------- Kuma 程序文件 (保留 data) ----------
extract_zip() { # zip destdir
  rm -rf "$2"; mkdir -p "$2"
  if command -v unzip >/dev/null 2>&1; then
    unzip -q "$1" -d "$2"
  else
    python3 -m zipfile -e "$1" "$2"
  fi
}

install_kuma_files() { # zip port version
  local zip="$1" port="$2" ver="$3"
  local newdir="${KUMA_DIR}.new.$$" olddir="${KUMA_DIR}.old.$$"
  extract_zip "$zip" "$newdir"
  if [ -d "$KUMA_DIR/data" ]; then
    say "保留已有 data 目录"
    rm -rf "$newdir/data"
    cp -a "$KUMA_DIR/data" "$newdir/data"
  fi
  printf 'UPTIME_KUMA_PORT=%s\nDATA_DIR=./data\n' "$port" > "$newdir/.env"
  printf '%s\n' "${ver:-unknown}" > "$newdir/.version"
  chmod -R +x "$newdir/node_modules" 2>/dev/null || true
  if [ -d "$KUMA_DIR" ]; then mv "$KUMA_DIR" "$olddir"; fi
  mv "$newdir" "$KUMA_DIR"
  OLD_BACKUP="$olddir"
}

cleanup_old_backup() {
  if [ -n "$OLD_BACKUP" ] && [ -d "$OLD_BACKUP" ]; then
    rm -rf "$OLD_BACKUP"
    OLD_BACKUP=""
  fi
}

# ---------- 反向代理 ----------
setup_proxy() { # port
  local port="$1"
  local default_index="${HOME}/domains/${MAIN_DOMAIN}/public_html/index.html"
  [ -f "$default_index" ] && rm -f "$default_index"
  if devil www list "$MAIN_DOMAIN" </dev/null 2>/dev/null | grep -q "proxy.*:${port}"; then
    say "反向代理已存在 (${MAIN_DOMAIN} -> ${port})，跳过"
    return
  fi
  devil www del "$MAIN_DOMAIN" </dev/null >/dev/null 2>&1 || true
  local i
  for i in 1 2 3 4 5; do
    sleep 2
    if devil www add "$MAIN_DOMAIN" proxy localhost "$port" </dev/null >/dev/null 2>&1; then
      say "反向代理设置成功: ${MAIN_DOMAIN} -> localhost:${port}"
      return
    fi
  done
  die "反向代理添加失败，请手动在面板设置 Proxy 端口 ${port}"
}

# ---------- sqlite3 原生模块 ----------
# 预构建包在 Linux 上打包, 只带 linux-x64 的 sqlite3 binding; FreeBSD 上缺失会让
# 数据库初始化直接失败 (前端卡在"正在配置数据库中"), 缺失时在本地重建。
ensure_sqlite_binding() {
  local binding="$KUMA_DIR/node_modules/@louislam/sqlite3/lib/binding/napi-v6-freebsd-x64/node_sqlite3.node"
  [ -f "$binding" ] && return 0
  say "缺少 FreeBSD sqlite3 原生模块, 正在重建 (可能需要几分钟) ..."
  if (cd "$KUMA_DIR" && npm install --no-save --no-fund --no-audit @mapbox/node-pre-gyp >/dev/null 2>&1 && npm rebuild @louislam/sqlite3 >/dev/null 2>&1); then
    say "sqlite3 原生模块重建完成"
  else
    warn "sqlite3 重建失败, 请手动执行: cd $KUMA_DIR && npm install --no-save @mapbox/node-pre-gyp && npm rebuild @louislam/sqlite3"
  fi
}

# ---------- 进程控制 ----------
stop_kuma() {
  # Kuma 启动后进程标题变为 "node: uptime-kuma", 按标题杀; 兼顾刚启动未改标题的瞬间
  pkill -f 'node: uptime-kuma' 2>/dev/null || true
  pkill -f 'node server/server.js' 2>/dev/null || true
  local i
  for i in $(seq 1 10); do
    pgrep -f 'node: uptime-kuma' >/dev/null 2>&1 || pgrep -f 'node server/server.js' >/dev/null 2>&1 || return 0
    sleep 1
  done
  warn "旧 Kuma 进程仍未退出，继续 (保活拉起新进程时可能端口冲突)"
}

check_kuma_up() { # port
  local port="$1" i code
  for i in $(seq 1 45); do
    code="$(curl -s -o /dev/null -w '%{http_code}' -m 5 "http://127.0.0.1:${port}/" 2>/dev/null || true)"
    case "$code" in
      200|301|302) say "Uptime Kuma 已响应 (HTTP $code)"; return 0 ;;
    esac
    sleep 2
  done
  [ -f "$KUMA_DIR/kuma.log" ] && tail -20 "$KUMA_DIR/kuma.log" >&2 || true
  die "Uptime Kuma 启动后无响应 (端口 $port)，请检查 $KUMA_DIR/kuma.log"
}

# ---------- 保活面板 ----------
install_keeper() { # kuma_port
  say "配置保活服务 ..."

  if ! devil www list </dev/null 2>/dev/null | grep -qi "${KEEP_SUBDOMAIN}.*${USERNAME_LOWER}"; then
    local server_ip node_bin
    server_ip="$(devil vhost list </dev/null 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true)"
    [ -n "$server_ip" ] || server_ip="$(hostname -i 2>/dev/null | awk '{print $1}')"
    [ -n "$server_ip" ] && devil dns add "${USERNAME_LOWER}.${DOMAIN_SUFFIX}" "${KEEP_SUBDOMAIN}" A "${server_ip}" </dev/null >/dev/null 2>&1 || true
    node_bin="$(command -v node22 || command -v node)"
    devil www add "$KEEP_DOMAIN" nodejs "$node_bin" production </dev/null >/dev/null 2>&1 \
      || die "创建保活站点失败，请手动在面板添加 $KEEP_DOMAIN (nodejs) 后重跑"
    sleep 2
  fi

  if [ ! -d "$KEEP_DIR" ]; then
    local actual
    actual="$(find "${HOME}/domains" -maxdepth 1 -iname "*${KEEP_SUBDOMAIN}*" -type d 2>/dev/null | head -1)"
    [ -n "$actual" ] && KEEP_DIR="${actual}/public_nodejs"
  fi
  mkdir -p "${KEEP_DIR}/tmp" "${KEEP_DIR}/logs"
  cd "$KEEP_DIR"

  say "更新保活 app.js ..."
  [ -f app.js ] && cp -p app.js "app.js.bak.$(date +%Y%m%d%H%M%S)"
  download_file "$APP_JS_URL" app.js || die "下载 app.js 失败"
  chmod 755 app.js

  say "安装保活依赖 (express@4 basic-auth@2) ..."
  if command -v npm22 >/dev/null 2>&1; then
    npm22 install --no-fund --no-audit --loglevel=error express@4 basic-auth@2 </dev/null >/dev/null 2>&1 \
      || die "npm install 失败"
  else
    npm install --no-fund --no-audit --loglevel=error express@4 basic-auth@2 </dev/null >/dev/null 2>&1 \
      || die "npm install 失败"
  fi

  say "生成保活配置 ..."
  KUMA_DIR="$KUMA_DIR" KEEP_DIR="$KEEP_DIR" \
  KEEPER_USER="${KEEPER_USER:-}" KEEPER_PASS="${KEEPER_PASS:-}" \
  python3 - <<'PYEOF'
import json, os, secrets, string
keep_dir = os.environ["KEEP_DIR"]
kuma_dir = os.environ["KUMA_DIR"]
cfg_path = os.path.join(keep_dir, "config.json")
cfg = {"username": "admin", "password": None, "serverPort": 3000,
       "domain": "ct8.pl", "checkInterval": 10, "processes": []}
existed = os.path.exists(cfg_path)
if existed:
    try:
        with open(cfg_path) as f:
            cfg.update(json.load(f))
    except Exception as e:
        print("config.json 解析失败，重置为默认:", e)
if os.environ.get("KEEPER_USER"):
    cfg["username"] = os.environ["KEEPER_USER"]
gen_pwd = ""
if os.environ.get("KEEPER_PASS"):
    cfg["password"] = os.environ["KEEPER_PASS"]
elif not existed or not cfg.get("password") or cfg.get("password") == "admin":
    alphabet = string.ascii_letters + string.digits
    gen_pwd = "".join(secrets.choice(alphabet) for _ in range(16))
    cfg["password"] = gen_pwd
# name 必须能在 ps 输出中匹配: Kuma 启动后进程标题为 "node: uptime-kuma (node)",
# 用完整标题前缀避免误匹配其他命令行中偶然出现的 uptime-kuma 字样
proc = {"name": "node: uptime-kuma",
        "command": "cd %s && nohup node server/server.js > kuma.log 2>&1 &" % kuma_dir}
procs = [p for p in cfg.get("processes", []) if isinstance(p, dict) and p.get("name") not in ("server/server.js", "uptime-kuma", "node: uptime-kuma")]
procs.append(proc)
cfg["processes"] = procs
with open(cfg_path, "w") as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
os.chmod(cfg_path, 0o600)
print("config.json OK (processes=%d)" % len(procs))
print("保活密码: 本次随机生成" if gen_pwd else "保活密码: 沿用已有配置")
if gen_pwd:
    p = os.path.join(keep_dir, ".gen_pwd")
    with open(p, "w") as pf:
        pf.write(gen_pwd + "\n")
    os.chmod(p, 0o600)
PYEOF

  GENERATED_PWD=""
  if [ -f "${KEEP_DIR}/.gen_pwd" ]; then
    GENERATED_PWD="$(cat "${KEEP_DIR}/.gen_pwd")"
    rm -f "${KEEP_DIR}/.gen_pwd"
  fi

  say "重启保活服务 ..."
  devil www restart "$KEEP_DOMAIN" </dev/null >/dev/null 2>&1 || true
  sleep 5
  curl -s -o /dev/null -m 10 -H "Host: ${KEEP_DOMAIN}" http://127.0.0.1/oyz8 2>/dev/null || true
  # 兜底重启: 若旧进程在换文件前被保活拉起 (仍跑旧代码), 杀掉后由保活按新文件拉起
  stop_kuma
  curl -s -o /dev/null -m 10 -H "Host: ${KEEP_DOMAIN}" http://127.0.0.1/oyz8 2>/dev/null || true
}

print_summary() { # port version
  local port="$1" ver="$2"
  cat <<EOF

======================================================
  完成
======================================================
  Uptime Kuma  https://${MAIN_DOMAIN}  (版本 ${ver:-未知}, 端口 ${port})
  保活面板     http://${KEEP_DOMAIN}/control
EOF
  if [ -n "${GENERATED_PWD:-}" ]; then
    printf '  保活账号     %s / %s  (本次随机生成, 请保存)\n' "${KEEPER_USER:-admin}" "$GENERATED_PWD"
  else
    printf '  保活账号     沿用已有配置 (%s/config.json)\n' "$KEEP_DIR"
  fi
  cat <<EOF
  外部保活     http://${KEEP_DOMAIN}/oyz8
               保活面板本身也可能被回收, 请用外部定时服务 (如 cron-job.org)
               每 1-5 分钟 GET 一次上面地址: 唤醒保活面板并触发检查,
               Kuma 不在时自动拉起。
  更新         bash install.sh update
  卸载         bash install.sh uninstall
======================================================
EOF
  if [ ! -f "$KUMA_DIR/data/db-config.json" ] && [ ! -f "$KUMA_DIR/data/kuma.db" ]; then
    printf '  首次使用     请打开 https://%s 在前端完成初始化配置 (选择数据库并创建管理员账号)\n' "$MAIN_DOMAIN"
  fi
}

# ---------- 子命令 ----------
is_installed() {
  [ -f "$KUMA_DIR/server/server.js" ] || [ -f "$KUMA_DIR/.version" ]
}

# FreeBSD 上 /dev/tty 即使无控制终端也是字符设备, 必须实际试开
has_tty() { (exec 3<>/dev/tty) 2>/dev/null; }

interactive_menu() {
  local cur ans=""
  cur="$(installed_version)"
  cat > /dev/tty <<EOF
检测到已安装 Uptime Kuma (版本 ${cur:-未知})，请选择操作:
  1) 更新到最新版 (保留 data/端口/保活配置)
  2) 卸载
  3) 重新安装 (保留 data/端口/保活配置)
  4) 退出
EOF
  printf '输入序号 [1-4]: ' > /dev/tty
  read -r ans < /dev/tty || ans=""
  case "$ans" in
    1) do_update ;;
    2) do_uninstall ;;
    3) install_core ;;
    *) say "已退出，未做任何更改" ;;
  esac
}

do_install() {
  check_env
  if is_installed && [ "${FORCE:-0}" != "1" ]; then
    if has_tty; then
      interactive_menu
    else
      local cur
      cur="$(installed_version)"
      say "已检测到已安装 (版本 ${cur:-未知})，跳过安装。更新请运行: bash install.sh update (强制重装 FORCE=1)"
    fi
    return 0
  fi
  install_core
}

install_core() {
  say "激活二进制执行权限 ..."
  devil binexec on </dev/null >/dev/null 2>&1 || true

  local port ver zip
  port="$(alloc_port)"
  ver="$(resolve_version)"
  say "Uptime Kuma 端口: ${port}  目标版本: ${ver:-latest}"
  mkdir -p "$(dirname "$KUMA_DIR")"
  zip="$(mktemp "${TMPDIR:-/tmp}/uptime-kuma.XXXXXX")"
  download_kuma "$ver" "$zip"
  stop_kuma
  install_kuma_files "$zip" "$port" "$ver"
  rm -f "$zip"
  ensure_sqlite_binding
  setup_proxy "$port"
  install_keeper "$port"
  check_kuma_up "$port"
  cleanup_old_backup
  print_summary "$port" "$ver"
}

do_update() {
  check_env
  [ -d "$KUMA_DIR" ] || die "未检测到已安装的 Uptime Kuma ($KUMA_DIR)，请先运行 install"
  local port ver cur zip
  port="$(alloc_port)"
  ver="$(resolve_version)"
  cur="$(installed_version)"
  say "当前版本: ${cur:-未知}  目标版本: ${ver:-latest}  端口: ${port}"
  if [ -n "$ver" ] && [ "$cur" = "$ver" ] && [ "${FORCE:-0}" != "1" ]; then
    say "已是最新版本，无需更新 (FORCE=1 可强制重装)"
    return 0
  fi
  zip="$(mktemp "${TMPDIR:-/tmp}/uptime-kuma.XXXXXX")"
  download_kuma "$ver" "$zip"
  stop_kuma
  install_kuma_files "$zip" "$port" "$ver"
  rm -f "$zip"
  ensure_sqlite_binding
  setup_proxy "$port"
  install_keeper "$port"
  check_kuma_up "$port"
  cleanup_old_backup
  print_summary "$port" "$ver"
}

do_uninstall() {
  check_env
  local port
  port="$(current_port)"
  cat <<EOF
将卸载以下内容:
  - Uptime Kuma 目录: $KUMA_DIR
  - 保活站点: $KEEP_DOMAIN ($KEEP_DIR)
  - 主域名反向代理站点: $MAIN_DOMAIN
  - DNS 记录: $KEEP_DOMAIN
  - 端口: ${port:-未知}
EOF
  if [ "${CONFIRM:-0}" != "1" ]; then
    if has_tty; then
      printf '确定卸载？输入 yes 继续: ' > /dev/tty
      local ans=""
      read -r ans < /dev/tty || ans=""
      [ "$ans" = "yes" ] || die "已取消"
    else
      die "非交互环境请设置 CONFIRM=1 后重跑"
    fi
  fi

  # 先删保活站点，防止保活在杀进程后 10 秒内把 Kuma 重新拉起
  devil www del "$KEEP_DOMAIN" </dev/null >/dev/null 2>&1 || true
  sleep 2
  stop_kuma

  if [ "${KEEP_DATA:-0}" = "1" ] && [ -d "$KUMA_DIR/data" ]; then
    local backup="${HOME}/uptime-kuma-data-$(date +%Y%m%d%H%M%S)"
    mv "$KUMA_DIR/data" "$backup"
    say "data 已保留到: $backup"
  fi

  devil www del "$MAIN_DOMAIN" </dev/null >/dev/null 2>&1 || true

  local server_ip
  server_ip="$(devil vhost list </dev/null 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true)"
  if [ -n "$server_ip" ]; then
    devil dns del "${USERNAME_LOWER}.${DOMAIN_SUFFIX}" "${KEEP_SUBDOMAIN}" A "${server_ip}" </dev/null >/dev/null 2>&1 || true
  fi

  if [ -n "$port" ]; then
    devil port del tcp "$port" </dev/null >/dev/null 2>&1 || devil port del "$port" </dev/null >/dev/null 2>&1 || true
  fi

  rm -rf "$KUMA_DIR" "${KUMA_DIR}.bak" "${HOME}/domains/${KEEP_DOMAIN}"
  rm -f "$PORT_FILE"

  # 兜底: 若仍有残留 Kuma 进程 (如删除前被保活拉起), 再杀一次
  stop_kuma
  if pgrep -f 'node: uptime-kuma' >/dev/null 2>&1; then
    warn "仍有 Kuma 进程残留，请手动检查: pgrep -af 'uptime-kuma'"
  fi

  say "卸载完成。DNS 与端口如未删净，请在面板确认 (DNS 记录 $KEEP_DOMAIN / 端口 ${port:-未知})。"
}

usage() {
  cat <<'EOF'
用法:
  install.sh            安装 (已安装时交互选择更新/卸载/重装, 非交互跳过, FORCE=1 强制重装)
  install.sh update     更新到最新版 (保留 data/端口/保活配置)
  install.sh uninstall  卸载 (KEEP_DATA=1 保留数据, CONFIRM=1 跳过确认)
EOF
}

main() {
  case "${1:-install}" in
    install)   do_install ;;
    update)    do_update ;;
    uninstall) do_uninstall ;;
    -h|--help|help) usage ;;
    *) usage; die "未知子命令: $1" ;;
  esac
}

main "$@"
