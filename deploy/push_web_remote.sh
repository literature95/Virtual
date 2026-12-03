#!/usr/bin/env bash
# 远端 web 部署（tar 文件已 scp 到 /tmp/webdist.tar）
# 清空重建 web 静态文件，但保留：线上 APK 与备份、models/（内置模型勿删）
set -e
if [ ! -s /tmp/webdist.tar ]; then echo "missing /tmp/webdist.tar"; exit 1; fi
find /var/www/virtual/dist -mindepth 1 -maxdepth 1 \
  ! -name "app-release.apk" ! -name "app-release.apk.bak-*" ! -name "Virtual_Setup*" ! -name "*.exe" ! -name "models" \
  ! -name "app_download_qr.png" ! -name "download" ! -name "virtual.apk" \
  -exec rm -rf {} +
tar -C /var/www/virtual/dist -xf /tmp/webdist.tar
chmod -R a+rX /var/www/virtual/dist
rm -f /tmp/webdist.tar /tmp/push_web.sh
echo "---- dist ----"
ls -la /var/www/virtual/dist | head -20
echo "---- keep ----"
ls -lh /var/www/virtual/dist/app-release.apk /var/www/virtual/dist/version.json
ls -lh /var/www/virtual/dist/models/
echo REMOTE_DEPLOY_OK
