#!/usr/bin/env bash
#
# 打包 ipa（只能在 macOS + Xcode 上跑）
#
#   ./tools/build-ipa.sh                  # 需要签名：读 TEAM_ID
#   ./tools/build-ipa.sh --unsigned       # 不签名，产出可给重签工具用的 ipa
#   ./tools/build-ipa.sh --method ad-hoc  # development / ad-hoc / app-store / enterprise
#
# 环境变量：
#   TEAM_ID   开发者团队 ID（10 位），签名的模式必须有
#

set -euo pipefail

cd "$(dirname "$0")/.."

PROJECT="SodaMusic.xcodeproj"
SCHEME="SodaMusic"
CONFIG="Release"
BUILD_DIR="build"
ARCHIVE="${BUILD_DIR}/SodaMusic.xcarchive"
EXPORT_DIR="${BUILD_DIR}/ipa"
OUT_NAME="SodaMusic.ipa"

METHOD="development"
UNSIGNED=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --unsigned) UNSIGNED=1; shift ;;
    --method)   METHOD="$2"; shift 2 ;;
    *) echo "未知参数: $1"; exit 1 ;;
  esac
done

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "❌ 没找到 xcodebuild：这套脚本必须在 macOS 上跑"
  exit 1
fi

# CI（Codemagic 等）会注入这三个变量，有就带上，让 Xcode 自己去建 App ID 和描述文件
ASC_AUTH=()
if [[ -n "${APP_STORE_CONNECT_KEY_PATH:-}" && -n "${APP_STORE_CONNECT_KEY_IDENTIFIER:-}" && -n "${APP_STORE_CONNECT_ISSUER_ID:-}" ]]; then
  ASC_AUTH=(
    -authenticationKeyPath "${APP_STORE_CONNECT_KEY_PATH}"
    -authenticationKeyID "${APP_STORE_CONNECT_KEY_IDENTIFIER}"
    -authenticationKeyIssuerID "${APP_STORE_CONNECT_ISSUER_ID}"
  )
  echo "==> 检测到 App Store Connect API Key，启用自动签名"
fi

# 构建号：CI 里用提交数，本地没有 git 就用时间戳。Apple 要求同一版本下递增。
if [[ -z "${BUILD_NUMBER:-}" ]]; then
  if git rev-parse --git-dir >/dev/null 2>&1; then
    BUILD_NUMBER="$(git rev-list --count HEAD)"
  else
    BUILD_NUMBER="$(date +%Y%m%d%H)"
  fi
fi
echo "==> 构建号 ${BUILD_NUMBER}"

rm -rf "${BUILD_DIR}"
mkdir -p "${BUILD_DIR}"

echo "==> 生成工程"
node tools/gen-xcodeproj.mjs

if [[ "${UNSIGNED}" == "1" ]]; then
  echo "==> 不签名构建（Release）"
  xcodebuild \
    -project "${PROJECT}" \
    -scheme "${SCHEME}" \
    -configuration "${CONFIG}" \
    -destination 'generic/platform=iOS' \
    -derivedDataPath "${BUILD_DIR}/dd" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CURRENT_PROJECT_VERSION="${BUILD_NUMBER}" \
    CODE_SIGN_IDENTITY="" \
    build

  APP_PATH="$(find "${BUILD_DIR}/dd/Build/Products/${CONFIG}-iphoneos" -maxdepth 1 -name '*.app' | head -1)"
  if [[ -z "${APP_PATH}" ]]; then
    echo "❌ 没找到 .app 产物"
    exit 1
  fi

  echo "==> 打包成 Payload"
  STAGE="${BUILD_DIR}/stage"
  mkdir -p "${STAGE}/Payload"
  cp -R "${APP_PATH}" "${STAGE}/Payload/"
  # 扩展（.appex）在 .app/PlugIns 里，一起打进去
  (cd "${STAGE}" && zip -qry "${OUT_NAME}" Payload)
  mv "${STAGE}/${OUT_NAME}" "${BUILD_DIR}/${OUT_NAME}"
  rm -rf "${STAGE}"

  echo "✅ 未签名 ipa：${BUILD_DIR}/${OUT_NAME}"
  echo "   这种包不能直接装，需要 Sideloadly / AltStore 之类的工具重签。"
  exit 0
fi

: "${TEAM_ID:?请先设置 TEAM_ID，例如：TEAM_ID=ABCDE12345 ./tools/build-ipa.sh}"

echo "==> Archive（${CONFIG}）"
xcodebuild \
  -project "${PROJECT}" \
  -scheme "${SCHEME}" \
  -configuration "${CONFIG}" \
  -destination 'generic/platform=iOS' \
  -archivePath "${ARCHIVE}" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="${TEAM_ID}" \
  CODE_SIGN_STYLE=Automatic \
  CURRENT_PROJECT_VERSION="${BUILD_NUMBER}" \
  ${ASC_AUTH[@]+"${ASC_AUTH[@]}"} \
  archive

echo "==> 生成 ExportOptions（${METHOD}）"
EXPORT_PLIST="${BUILD_DIR}/ExportOptions.plist"
cat > "${EXPORT_PLIST}" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>${METHOD}</string>
	<key>teamID</key>
	<string>${TEAM_ID}</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>stripSwiftSymbols</key>
	<true/>
	<key>compileBitcode</key>
	<false/>
	<key>destination</key>
	<string>export</string>
</dict>
</plist>
PLIST

echo "==> 导出 ipa"
xcodebuild -exportArchive \
  -archivePath "${ARCHIVE}" \
  -exportPath "${EXPORT_DIR}" \
  -exportOptionsPlist "${EXPORT_PLIST}" \
  -allowProvisioningUpdates \
  ${ASC_AUTH[@]+"${ASC_AUTH[@]}"}

FOUND="$(find "${EXPORT_DIR}" -maxdepth 1 -name '*.ipa' | head -1)"
if [[ -z "${FOUND}" ]]; then
  echo "❌ 导出目录里没有 .ipa"
  ls -la "${EXPORT_DIR}"
  exit 1
fi

mv "${FOUND}" "${BUILD_DIR}/${OUT_NAME}"
echo "✅ 已生成：${BUILD_DIR}/${OUT_NAME}"
echo "   method=${METHOD}  team=${TEAM_ID}"
