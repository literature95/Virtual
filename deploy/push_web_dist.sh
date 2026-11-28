#!/usr/bin/env bash
# 官网部署：npm build → tar 打包 → scp → 远端解压（三步法，文件传输，无二进制管道）。
#
# 为什么要三步法：`tar | ssh 'bash /tmp/push_web.sh'` 的二进制管道在跨 shell
# 调用（PowerShell→bash -c→ssh）时容易被引号展开破坏，tar 流会被远端 shell
# 当命令逐行执行（2026-11-28 踩过，幸未执行到 rm）。文件中转最稳。
#
# 保留：线上 APK 与备份、models/（内置模型勿删，详见 push_web_remote.sh）。
# 用法：D:\Git\Git\bin\bash.exe deploy/push_web_dist.sh（仓库根运行）
set -euo pipefail
export PATH=/usr/bin:/bin:$PATH
unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy || true

KEY="${VIRTUAL_SSH_KEY:-$HOME/.ssh/virtual_ecs_ed25519}"
HOST=root@120.55.194.238
ROOT=/d/Documents/Desktop/Virtual
WEB=$ROOT/Virtual_web
TGZ=$ROOT/webdist.tgz

cd "$WEB"
npm run build

tar --exclude=./app-release.apk -czf "$TGZ" -C "$WEB/dist" .
scp -i "$KEY" -o BatchMode=yes -q "$TGZ" "$HOST:/tmp/webdist.tar"
scp -i "$KEY" -o BatchMode=yes -q "$ROOT/deploy/push_web_remote.sh" "$HOST:/tmp/push_web.sh"
ssh -i "$KEY" -o BatchMode=yes "$HOST" 'bash /tmp/push_web.sh'

ASSET=$(ls dist/assets/index-*.js | xargs -n1 basename | head -1)
curl -fsS --noproxy '*' -o /dev/null -w "index %{http_code}\n" https://virtual.literature95.com/
curl -fsS --noproxy '*' -o /dev/null -w "asset %{http_code}\n" "https://virtual.literature95.com/assets/$ASSET"
curl -fsS --noproxy '*' https://virtual.literature95.com/version.json | head -2
echo DEPLOY_OK
