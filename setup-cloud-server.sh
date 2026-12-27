#!/usr/bin/env bash
# ==============================================================================
# zyDirection 腾讯云轻量服务器一键配置脚本（Ubuntu + Nginx）
# ==============================================================================
set -euo pipefail

UPDATE_DIR="/zyDirection"
RELEASES_REPO="1500385678/zydirection-releases"
SNIPPET_FILE="/etc/nginx/snippets/zydirection-updates.conf"

if [ "$(id -u)" -ne 0 ]; then
  echo "请使用 root / sudo 运行此脚本"
  exit 1
fi

echo "==> [1/3] 准备更新目录 ${UPDATE_DIR}"
mkdir -p "${UPDATE_DIR}"
chmod 755 "${UPDATE_DIR}"

echo "==> [2/3] 配置 Nginx 映射 /zyDirection/ -> ${UPDATE_DIR}/"
mkdir -p /etc/nginx/snippets
cat > "${SNIPPET_FILE}" <<'NGINX_EOF'
# zyDirection Desktop 自动更新目录（Windows + macOS）
location = /zyDirection {
    return 301 /zyDirection/;
}

location ^~ /zyDirection/ {
    alias /zyDirection/;
    autoindex on;
    autoindex_exact_size on;
    autoindex_localtime on;
    charset utf-8;
    sendfile on;
    tcp_nopush on;
    add_header Cache-Control "no-cache";
    add_header Access-Control-Allow-Origin "*";
}
NGINX_EOF

python3 - <<'PY_EOF'
import glob, os, re, shutil, sys

snippet_include = "    include /etc/nginx/snippets/zydirection-updates.conf;"
candidates = []
for pattern in ("/etc/nginx/sites-enabled/*", "/etc/nginx/conf.d/*.conf", "/etc/nginx/nginx.conf"):
    for p in sorted(glob.glob(pattern)):
        if os.path.isfile(p) and not p.endswith(".bak-zydirection"):
            candidates.append(p)

listen80_re = re.compile(r"^([ \t]*listen\s+[^;]*\b80\b[^;]*;[ \t]*)$", re.MULTILINE)
targets = [p for p in candidates if listen80_re.search(open(p, "r", encoding="utf-8", errors="ignore").read())]

if not targets:
    fallback = "/etc/nginx/conf.d/zydirection-updates.conf"
    with open(fallback, "w", encoding="utf-8") as f:
        f.write("server {\n    listen 80;\n    server_name _;\n" + snippet_include + "\n}\n")
    print(f"Created standalone Nginx site: {fallback}")
    sys.exit(0)

for p in targets:
    txt = open(p, "r", encoding="utf-8", errors="ignore").read()
    if "zydirection-updates.conf" in txt:
        print(f"Already included in {p}")
        continue
    shutil.copy2(p, p + ".bak-zydirection")
    new_txt, count = listen80_re.subn(r"\1\n" + snippet_include, txt, count=1)
    if count > 0:
        with open(p, "w", encoding="utf-8") as f:
            f.write(new_txt)
        print(f"Injected update route into {p}")
PY_EOF

nginx -t
systemctl reload nginx || nginx -s reload
curl -fsSI http://127.0.0.1/zyDirection/ | head -n 5
echo "==> [3/3] 完成：可通过 /zyDirection/ 对外提供双平台更新源"
