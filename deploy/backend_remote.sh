#!/usr/bin/env bash
# 后端部署（tgz 已传 /tmp/backend.tgz：routes lib pubspec.yaml pubspec.lock）
# 同步源码与 dart_frog 产物目录并重启 virtual-backend
set -e
cd /opt/virtual/Virtual_background
tar -xzf /tmp/backend.tgz
rm -rf build/routes build/lib
cp -a routes build/routes
cp -a lib build/lib
cp -f pubspec.yaml pubspec.lock build/ 2>/dev/null || true
rm -f /tmp/backend.tgz /tmp/backend_deploy.sh
systemctl restart virtual-backend
sleep 3
systemctl is-active virtual-backend
curl -fsS http://127.0.0.1:8080/api/health
echo
echo BACKEND_DEPLOY_OK
