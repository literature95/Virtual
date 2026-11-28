#!/usr/bin/env bash
# 后端部署（tgz 已传 /tmp/backend.tgz：routes lib pubspec.yaml pubspec.lock）
# 解压 → dart_frog build（重新生成路由表：新增路由文件必须 build 才会生效）→ 重启
# 注意：JIT 启动约 15-20 秒才监听 8080，健康检查要 sleep 足够
set -e
cd /opt/virtual/Virtual_background
tar -xzf /tmp/backend.tgz
rm -f /tmp/backend.tgz /tmp/backend_deploy.sh

export PATH=/opt/dart/bin:$PATH
export PUB_CACHE=/root/.pub-cache
dart pub global run dart_frog_cli:dart_frog build

systemctl restart virtual-backend
sleep 16
systemctl is-active virtual-backend
curl -fsS http://127.0.0.1:8080/api/health
echo
echo BACKEND_DEPLOY_OK
