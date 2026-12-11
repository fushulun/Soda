#!/usr/bin/env bash
#
# 从命令行触发 Codemagic 构建（不用点网页）
#
#   export CM_API_TOKEN=xxx      # Codemagic → Teams → Integrations → API token
#   export CM_APP_ID=xxxxx       # 应用设置页 URL 里那一段
#
#   ./tools/trigger-codemagic.sh                     # 跑 ios-unsigned
#   ./tools/trigger-codemagic.sh ios-signed main     # 指定工作流和分支
#   ./tools/trigger-codemagic.sh --status <buildId>  # 查状态
#

set -euo pipefail

API="https://api.codemagic.io"
WORKFLOW="${1:-ios-unsigned}"
BRANCH="${2:-main}"

if [[ "${WORKFLOW}" == "--status" ]]; then
  : "${CM_API_TOKEN:?先 export CM_API_TOKEN}"
  curl -fsS -H "x-auth-token: ${CM_API_TOKEN}" "${API}/builds/${BRANCH}" \
    | python3 -c 'import json,sys; b=json.load(sys.stdin)["build"]; print(f"id={b[\"id\"]}\n状态={b[\"status\"]}\n工作流={b[\"workflow\"][\"name\"]}\n提交={b[\"commit\"][\"hash\"][:7]}")'
  exit 0
fi

: "${CM_API_TOKEN:?先 export CM_API_TOKEN（Codemagic → Teams → API token）}"
: "${CM_APP_ID:?先 export CM_APP_ID（应用设置页 URL 里那段）}"

echo "==> 触发 ${WORKFLOW} @ ${BRANCH}"
RESPONSE="$(curl -fsS -X POST "${API}/builds" \
  -H "x-auth-token: ${CM_API_TOKEN}" \
  -H "Content-Type: application/json" \
  -d "{\"appId\":\"${CM_APP_ID}\",\"workflowId\":\"${WORKFLOW}\",\"branch\":\"${BRANCH}\"}")"

echo "${RESPONSE}" | python3 -c '
import json,sys
d = json.load(sys.stdin)
b = d.get("buildId") or d.get("build", {}).get("id")
if not b:
    print("响应：", json.dumps(d, ensure_ascii=False)[:400])
    sys.exit(1)
print(f"✅ 已提交，build id = {b}")
print(f"   进度：https://codemagic.io/app/{sys.argv[1]}/build/{b}" if len(sys.argv) > 1 else "")
' "${CM_APP_ID:-}"
