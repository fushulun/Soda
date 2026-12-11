#!/usr/bin/env node
/**
 * 生成 SodaMusic.xcodeproj/project.pbxproj
 *
 * 为什么用脚本而不是手写 pbxproj：
 *   pbxproj 里每个对象都要一个 24 位十六进制 UUID，手写极易错位。
 *   这里用 sha1(kind:path) 前 24 位做稳定 ID —— 同一个文件永远同一 ID，
 *   增删文件后重跑一遍即可，不会把工程搞乱。
 *
 * 用法： node tools/gen-xcodeproj.mjs
 */

import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";

const ROOT = path.resolve(import.meta.dirname, "..");
const SRC_DIR = path.join(ROOT, "SodaMusic");        // 源码根目录
const PROJ_NAME = "SodaMusic";                        // 工程名 / target 名
const BUNDLE_ID = "com.soda.music";
// 主屏显示的名字（改这里，别去改 pbxproj）
const APP_DISPLAY_NAME = "Soda";
// 版本号：只改这两行
//   MARKETING_VERSION      用户看到的版本（主.次.修）
//   CURRENT_PROJECT_VERSION 构建号，CI 里会被 git 提交数覆盖
const MARKETING_VERSION = "0.1.0";
const CURRENT_PROJECT_VERSION = "1";
const WIDGET_DISPLAY_NAME = "Soda";
const WIDGET_NAME = "SodaMusicWidget";                 // 小组件扩展 target
const WIDGET_BUNDLE_ID = "com.soda.music.widget";
const WIDGET_DIR = path.join(ROOT, WIDGET_NAME);
const DEPLOYMENT_TARGET = "17.0";

// ---------------------------------------------------------------- id

const idOf = (key) =>
  crypto.createHash("sha1").update(key).digest("hex").slice(0, 24).toUpperCase();

const ID = {
  project: idOf("project"),
  mainGroup: idOf("group:main"),
  productsGroup: idOf("group:products"),
  target: idOf("target"),
  product: idOf("product"),
  sourcesPhase: idOf("phase:sources"),
  frameworksPhase: idOf("phase:frameworks"),
  resourcesPhase: idOf("phase:resources"),
  projectConfigList: idOf("configlist:project"),
  targetConfigList: idOf("configlist:target"),
  projectDebug: idOf("config:project:debug"),
  projectRelease: idOf("config:project:release"),
  targetDebug: idOf("config:target:debug"),
  targetRelease: idOf("config:target:release"),

  // 小组件扩展
  widgetTarget: idOf("target:widget"),
  widgetProduct: idOf("product:widget"),
  widgetSourcesPhase: idOf("phase:widget:sources"),
  widgetFrameworksPhase: idOf("phase:widget:frameworks"),
  widgetResourcesPhase: idOf("phase:widget:resources"),
  widgetConfigList: idOf("configlist:widget"),
  widgetDebug: idOf("config:widget:debug"),
  widgetRelease: idOf("config:widget:release"),
  embedPhase: idOf("phase:embed"),
  widgetDependency: idOf("dependency:widget"),
  widgetProxy: idOf("proxy:widget"),
  widgetGroup: idOf("group:widget"),
};

// ---------------------------------------------------------------- 扫描

const folderGroups = [];   // { id, name, path, parent, children: [] }
const fileEntries = [];    // { id, buildId, name, type, kind, groupPath }

const isDir = (p) => fs.statSync(p).isDirectory();

function scan(dir, groupKey) {
  const entries = fs.readdirSync(dir, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name));
  const children = [];

  for (const e of entries) {
    if (e.name.startsWith(".")) continue;
    const full = path.join(dir, e.name);
    const key = `${groupKey}/${e.name}`;

    if (isDir(full)) {
      // 只有 .xcassets 当成文件，其余目录建 group
      if (e.name.endsWith(".xcassets")) {
        // Preview Content 里的资源只做引用，不进 Resources 构建阶段（和 Xcode 模板一致）
        const kind = path.basename(dir) === "Preview Content" ? "preview" : "resource";
        children.push({ type: "file", id: addFile(key, e.name, "folder.assetcatalog", kind) });
      } else {
        children.push({ type: "group", id: addGroup(key, e.name, groupKey) });
        scan(full, key);
      }
    } else if (e.name.endsWith(".swift")) {
      children.push({ type: "file", id: addFile(key, e.name, "sourcecode.swift", "source") });
    } else if (e.name.endsWith(".js")) {
      // 内置示例音源：打进 App 包，Resources 阶段拷贝
      children.push({ type: "file", id: addFile(key, e.name, "sourcecode.javascript", "resource") });
    }
  }
  const g = folderGroups.find((x) => x.key === groupKey);
  if (g) g.children = children;
}

function addGroup(key, name, parentKey) {
  const id = idOf("group:" + key);
  folderGroups.push({ key, id, name, parent: parentKey, children: [] });
  return id;
}

function addFile(key, name, type, kind) {
  const id = idOf("fileref:" + key);
  fileEntries.push({ id, key, name, type, kind, buildId: idOf("buildfile:" + key) });
  return id;
}

const rootGroup = addGroup(PROJ_NAME, PROJ_NAME, null);   // 对应磁盘上的 SodaMusic/ 目录
scan(SRC_DIR, PROJ_NAME);

const swiftFiles = fileEntries.filter((f) => f.kind === "source");
const resourceFiles = fileEntries.filter((f) => f.kind === "resource");
const assetFiles = resourceFiles.filter((f) => f.name.endsWith(".xcassets"));

// ---------------------------------------------------------------- 输出片段

// ---------------------------------------------------------------- 小组件扩展

// 扩展自己的源码 + 与 App 共享的 PlaybackActivity.swift（fileRef 复用 App 里的那份）
const widgetSwift = {
  id: idOf("wfile:SodaMusicWidget.swift"),
  buildId: idOf("wbuild:SodaMusicWidget.swift"),
  name: "SodaMusicWidget.swift",
};
const widgetPlist = {
  id: idOf("wfile:Info.plist"),
  name: "Info.plist",
};
const sharedActivity = fileEntries.find((f) => f.name === "PlaybackActivity.swift");
const sharedActivityBuild = {
  buildId: idOf("wbuild:PlaybackActivity.swift"),
  name: "PlaybackActivity.swift",
  id: sharedActivity ? sharedActivity.id : idOf("wfile:PlaybackActivity.swift"),
};
const widgetProductBuildId = idOf("embed:SodaMusicWidget.appex");

const T = "\t";
const lines = [];
const push = (...s) => lines.push(...s);

push("// !$*UTF8*$!");
push("{");
push(`${T}archiveVersion = 1;`);
push(`${T}classes = {`, `${T}};`);
push(`${T}objectVersion = 56;`);
push(`${T}objects = {`);
push("");

// PBXBuildFile
push("/* Begin PBXBuildFile section */");
// 资源阶段用到的都要有 PBXBuildFile（含 .xcassets 和 .js）
const buildFiles = [...swiftFiles, ...resourceFiles.filter((f) => f.kind === "resource")];
for (const f of buildFiles) {
  push(`${T}${T}${f.buildId} /* ${f.name} in ${f.kind === "source" ? "Sources" : "Resources"} */ = {isa = PBXBuildFile; fileRef = ${f.id} /* ${f.name} */; };`);
}
push(`${T}${T}${widgetSwift.buildId} /* ${widgetSwift.name} in Sources */ = {isa = PBXBuildFile; fileRef = ${widgetSwift.id} /* ${widgetSwift.name} */; };`);
push(`${T}${T}${sharedActivityBuild.buildId} /* ${sharedActivityBuild.name} in Sources */ = {isa = PBXBuildFile; fileRef = ${sharedActivityBuild.id} /* ${sharedActivityBuild.name} */; };`);
push(`${T}${T}${widgetProductBuildId} /* ${WIDGET_NAME}.appex in Embed Foundation Extensions */ = {isa = PBXBuildFile; fileRef = ${ID.widgetProduct} /* ${WIDGET_NAME}.appex */; settings = {ATTRIBUTES = (RemoveHeadersOnCopy, ); }; };`);
push("/* End PBXBuildFile section */");
push("");

// PBXFileReference
push("/* Begin PBXFileReference section */");
push(`${T}${T}${ID.product} /* ${PROJ_NAME}.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = ${PROJ_NAME}.app; sourceTree = BUILT_PRODUCTS_DIR; };`);
for (const f of fileEntries) {
  push(`${T}${T}${f.id} /* ${f.name} */ = {isa = PBXFileReference; lastKnownFileType = ${f.type}; path = ${JSON.stringify(f.name)}; sourceTree = "<group>"; };`);
}
push(`${T}${T}${ID.widgetProduct} /* ${WIDGET_NAME}.appex */ = {isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = ${WIDGET_NAME}.appex; sourceTree = BUILT_PRODUCTS_DIR; };`);
push(`${T}${T}${widgetSwift.id} /* ${widgetSwift.name} */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ${JSON.stringify(widgetSwift.name)}; sourceTree = "<group>"; };`);
push(`${T}${T}${widgetPlist.id} /* Info.plist */ = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = "Info.plist"; sourceTree = "<group>"; };`);
push("/* End PBXFileReference section */");
push("");

// PBXFrameworksBuildPhase
push("/* Begin PBXFrameworksBuildPhase section */");
push(`${T}${T}${ID.frameworksPhase} /* Frameworks */ = {`);
push(`${T}${T}${T}isa = PBXFrameworksBuildPhase;`);
push(`${T}${T}${T}buildActionMask = 2147483647;`);
push(`${T}${T}${T}files = (`, `${T}${T}${T});`);
push(`${T}${T}${T}runOnlyForDeploymentPostprocessing = 0;`);
push(`${T}${T}};`);
push(`${T}${T}${ID.widgetFrameworksPhase} /* Frameworks */ = {`);
push(`${T}${T}${T}isa = PBXFrameworksBuildPhase;`);
push(`${T}${T}${T}buildActionMask = 2147483647;`);
push(`${T}${T}${T}files = (`, `${T}${T}${T});`);
push(`${T}${T}${T}runOnlyForDeploymentPostprocessing = 0;`);
push(`${T}${T}};`);
push("/* End PBXFrameworksBuildPhase section */");
push("");

// PBXGroup
push("/* Begin PBXGroup section */");
push(`${T}${T}${ID.mainGroup} = {`);
push(`${T}${T}${T}isa = PBXGroup;`);
push(`${T}${T}${T}children = (`);
push(`${T}${T}${T}${T}${rootGroup} /* ${PROJ_NAME} */,`);
push(`${T}${T}${T}${T}${ID.widgetGroup} /* ${WIDGET_NAME} */,`);
push(`${T}${T}${T}${T}${ID.productsGroup} /* Products */,`);
push(`${T}${T}${T});`);
push(`${T}${T}${T}sourceTree = "<group>";`);
push(`${T}${T}};`);

push(`${T}${T}${ID.productsGroup} /* Products */ = {`);
push(`${T}${T}${T}isa = PBXGroup;`);
push(`${T}${T}${T}children = (`);
push(`${T}${T}${T}${T}${ID.product} /* ${PROJ_NAME}.app */,`);
push(`${T}${T}${T}${T}${ID.widgetProduct} /* ${WIDGET_NAME}.appex */,`);
push(`${T}${T}${T});`);
push(`${T}${T}${T}name = Products;`);
push(`${T}${T}${T}sourceTree = "<group>";`);
push(`${T}${T}};`);

push(`${T}${T}${ID.widgetGroup} /* ${WIDGET_NAME} */ = {`);
push(`${T}${T}${T}isa = PBXGroup;`);
push(`${T}${T}${T}children = (`);
push(`${T}${T}${T}${T}${widgetSwift.id} /* ${widgetSwift.name} */,`);
push(`${T}${T}${T}${T}${widgetPlist.id} /* Info.plist */,`);
push(`${T}${T}${T});`);
push(`${T}${T}${T}path = ${JSON.stringify(WIDGET_NAME)};`);
push(`${T}${T}${T}sourceTree = "<group>";`);
push(`${T}${T}};`);

for (const g of folderGroups) {
  push(`${T}${T}${g.id} /* ${g.name} */ = {`);
  push(`${T}${T}${T}isa = PBXGroup;`);
  push(`${T}${T}${T}children = (`);
  for (const c of g.children) {
    const label = c.type === "group"
      ? folderGroups.find((x) => x.id === c.id)?.name
      : fileEntries.find((x) => x.id === c.id)?.name;
    push(`${T}${T}${T}${T}${c.id} /* ${label} */,`);
  }
  push(`${T}${T}${T});`);
  push(`${T}${T}${T}path = ${JSON.stringify(g.name)};`);
  push(`${T}${T}${T}sourceTree = "<group>";`);
  push(`${T}${T}};`);
}
push("/* End PBXGroup section */");
push("");

// PBXNativeTarget
push("/* Begin PBXNativeTarget section */");
push(`${T}${T}${ID.target} /* ${PROJ_NAME} */ = {`);
push(`${T}${T}${T}isa = PBXNativeTarget;`);
push(`${T}${T}${T}buildConfigurationList = ${ID.targetConfigList} /* Build configuration list for PBXNativeTarget "${PROJ_NAME}" */;`);
push(`${T}${T}${T}buildPhases = (`);
push(`${T}${T}${T}${T}${ID.sourcesPhase} /* Sources */,`);
push(`${T}${T}${T}${T}${ID.frameworksPhase} /* Frameworks */,`);
push(`${T}${T}${T}${T}${ID.resourcesPhase} /* Resources */,`);
push(`${T}${T}${T}${T}${ID.embedPhase} /* Embed Foundation Extensions */,`);
push(`${T}${T}${T});`);
push(`${T}${T}${T}buildRules = (`, `${T}${T}${T});`);
push(`${T}${T}${T}dependencies = (`);
push(`${T}${T}${T}${T}${ID.widgetDependency} /* PBXTargetDependency */,`);
push(`${T}${T}${T});`);
push(`${T}${T}${T}name = ${PROJ_NAME};`);
push(`${T}${T}${T}productName = ${PROJ_NAME};`);
push(`${T}${T}${T}productReference = ${ID.product} /* ${PROJ_NAME}.app */;`);
push(`${T}${T}${T}productType = "com.apple.product-type.application";`);
push(`${T}${T}};`);
push(`${T}${T}${ID.widgetTarget} /* ${WIDGET_NAME} */ = {`);
push(`${T}${T}${T}isa = PBXNativeTarget;`);
push(`${T}${T}${T}buildConfigurationList = ${ID.widgetConfigList} /* Build configuration list for PBXNativeTarget "${WIDGET_NAME}" */;`);
push(`${T}${T}${T}buildPhases = (`);
push(`${T}${T}${T}${T}${ID.widgetSourcesPhase} /* Sources */,`);
push(`${T}${T}${T}${T}${ID.widgetFrameworksPhase} /* Frameworks */,`);
push(`${T}${T}${T}${T}${ID.widgetResourcesPhase} /* Resources */,`);
push(`${T}${T}${T});`);
push(`${T}${T}${T}buildRules = (`, `${T}${T}${T});`);
push(`${T}${T}${T}dependencies = (`, `${T}${T}${T});`);
push(`${T}${T}${T}name = ${WIDGET_NAME};`);
push(`${T}${T}${T}productName = ${WIDGET_NAME};`);
push(`${T}${T}${T}productReference = ${ID.widgetProduct} /* ${WIDGET_NAME}.appex */;`);
push(`${T}${T}${T}productType = "com.apple.product-type.app-extension";`);
push(`${T}${T}};`);
push("/* End PBXNativeTarget section */");
push("");

// PBXProject
push("/* Begin PBXProject section */");
push(`${T}${T}${ID.project} /* Project object */ = {`);
push(`${T}${T}${T}isa = PBXProject;`);
push(`${T}${T}${T}attributes = {`);
push(`${T}${T}${T}${T}BuildIndependentTargetsInParallel = 1;`);
push(`${T}${T}${T}${T}LastSwiftUpdateCheck = 1600;`);
push(`${T}${T}${T}${T}LastUpgradeCheck = 1600;`);
push(`${T}${T}${T}${T}TargetAttributes = {`);
push(`${T}${T}${T}${T}${T}${ID.target} = {`);
push(`${T}${T}${T}${T}${T}${T}CreatedOnToolsVersion = 16.0;`);
push(`${T}${T}${T}${T}${T}};`);
push(`${T}${T}${T}${T}${T}${ID.widgetTarget} = {`);
push(`${T}${T}${T}${T}${T}${T}CreatedOnToolsVersion = 16.0;`);
push(`${T}${T}${T}${T}${T}};`);
push(`${T}${T}${T}${T}};`);
push(`${T}${T}${T}};`);
push(`${T}${T}${T}buildConfigurationList = ${ID.projectConfigList} /* Build configuration list for PBXProject "${PROJ_NAME}" */;`);
push(`${T}${T}${T}compatibilityVersion = "Xcode 14.0";`);
push(`${T}${T}${T}developmentRegion = en;`);
push(`${T}${T}${T}hasScannedForEncodings = 0;`);
push(`${T}${T}${T}knownRegions = (`, `${T}${T}${T}${T}en,`, `${T}${T}${T}${T}Base,`, `${T}${T}${T});`);
push(`${T}${T}${T}mainGroup = ${ID.mainGroup};`);
push(`${T}${T}${T}productRefGroup = ${ID.productsGroup} /* Products */;`);
push(`${T}${T}${T}projectDirPath = "";`);
push(`${T}${T}${T}projectRoot = "";`);
push(`${T}${T}${T}targets = (`);
push(`${T}${T}${T}${T}${ID.target} /* ${PROJ_NAME} */,`);
push(`${T}${T}${T}${T}${ID.widgetTarget} /* ${WIDGET_NAME} */,`);
push(`${T}${T}${T});`);
push(`${T}${T}};`);
push("/* End PBXProject section */");
push("");

// PBXResourcesBuildPhase
push("/* Begin PBXResourcesBuildPhase section */");
push(`${T}${T}${ID.resourcesPhase} /* Resources */ = {`);
push(`${T}${T}${T}isa = PBXResourcesBuildPhase;`);
push(`${T}${T}${T}buildActionMask = 2147483647;`);
push(`${T}${T}${T}files = (`);
for (const f of resourceFiles.filter((x) => x.kind === "resource")) {
  push(`${T}${T}${T}${T}${f.buildId} /* ${f.name} in Resources */,`);
}
push(`${T}${T}${T});`);
push(`${T}${T}${T}runOnlyForDeploymentPostprocessing = 0;`);
push(`${T}${T}};`);
push(`${T}${T}${ID.widgetResourcesPhase} /* Resources */ = {`);
push(`${T}${T}${T}isa = PBXResourcesBuildPhase;`);
push(`${T}${T}${T}buildActionMask = 2147483647;`);
push(`${T}${T}${T}files = (`, `${T}${T}${T});`);
push(`${T}${T}${T}runOnlyForDeploymentPostprocessing = 0;`);
push(`${T}${T}};`);
push("/* End PBXResourcesBuildPhase section */");
push("");

// PBXSourcesBuildPhase
push("/* Begin PBXSourcesBuildPhase section */");
push(`${T}${T}${ID.sourcesPhase} /* Sources */ = {`);
push(`${T}${T}${T}isa = PBXSourcesBuildPhase;`);
push(`${T}${T}${T}buildActionMask = 2147483647;`);
push(`${T}${T}${T}files = (`);
for (const f of swiftFiles) push(`${T}${T}${T}${T}${f.buildId} /* ${f.name} in Sources */,`);
push(`${T}${T}${T});`);
push(`${T}${T}${T}runOnlyForDeploymentPostprocessing = 0;`);
push(`${T}${T}};`);
push(`${T}${T}${ID.widgetSourcesPhase} /* Sources */ = {`);
push(`${T}${T}${T}isa = PBXSourcesBuildPhase;`);
push(`${T}${T}${T}buildActionMask = 2147483647;`);
push(`${T}${T}${T}files = (`);
push(`${T}${T}${T}${T}${widgetSwift.buildId} /* ${widgetSwift.name} in Sources */,`);
push(`${T}${T}${T}${T}${sharedActivityBuild.buildId} /* ${sharedActivityBuild.name} in Sources */,`);
push(`${T}${T}${T});`);
push(`${T}${T}${T}runOnlyForDeploymentPostprocessing = 0;`);
push(`${T}${T}};`);
push("/* End PBXSourcesBuildPhase section */");
push("");

// PBXCopyFilesBuildPhase（把 .appex 塞进 App）
push("/* Begin PBXCopyFilesBuildPhase section */");
push(`${T}${T}${ID.embedPhase} /* Embed Foundation Extensions */ = {`);
push(`${T}${T}${T}isa = PBXCopyFilesBuildPhase;`);
push(`${T}${T}${T}buildActionMask = 2147483647;`);
push(`${T}${T}${T}dstPath = "";`);
push(`${T}${T}${T}dstSubfolderSpec = 13;`);
push(`${T}${T}${T}files = (`);
push(`${T}${T}${T}${T}${widgetProductBuildId} /* ${WIDGET_NAME}.appex in Embed Foundation Extensions */,`);
push(`${T}${T}${T});`);
push(`${T}${T}${T}name = "Embed Foundation Extensions";`);
push(`${T}${T}${T}runOnlyForDeploymentPostprocessing = 0;`);
push(`${T}${T}};`);
push("/* End PBXCopyFilesBuildPhase section */");
push("");

// PBXContainerItemProxy + PBXTargetDependency
push("/* Begin PBXContainerItemProxy section */");
push(`${T}${T}${ID.widgetProxy} /* PBXContainerItemProxy */ = {`);
push(`${T}${T}${T}isa = PBXContainerItemProxy;`);
push(`${T}${T}${T}containerPortal = ${ID.project} /* Project object */;`);
push(`${T}${T}${T}proxyType = 1;`);
push(`${T}${T}${T}remoteGlobalIDString = ${ID.widgetTarget};`);
push(`${T}${T}${T}remoteInfo = ${WIDGET_NAME};`);
push(`${T}${T}};`);
push("/* End PBXContainerItemProxy section */");
push("");

push("/* Begin PBXTargetDependency section */");
push(`${T}${T}${ID.widgetDependency} /* PBXTargetDependency */ = {`);
push(`${T}${T}${T}isa = PBXTargetDependency;`);
push(`${T}${T}${T}target = ${ID.widgetTarget} /* ${WIDGET_NAME} */;`);
push(`${T}${T}${T}targetProxy = ${ID.widgetProxy} /* PBXContainerItemProxy */;`);
push(`${T}${T}};`);
push("/* End PBXTargetDependency section */");
push("");

// XCBuildConfiguration
const projectCommon = [
  "ALWAYS_SEARCH_USER_PATHS = NO;",
  "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;",
  "CLANG_ANALYZER_NONNULL = YES;",
  "CLANG_ANALYZER_NUMBER_OBJECT_CONVERSION = YES_AGGRESSIVE;",
  "CLANG_CXX_LANGUAGE_STANDARD = \"gnu++20\";",
  "CLANG_ENABLE_MODULES = YES;",
  "CLANG_ENABLE_OBJC_ARC = YES;",
  "CLANG_ENABLE_OBJC_WEAK = YES;",
  "CLANG_WARN_BLOCK_CAPTURE_AUTORELEASING = YES;",
  "CLANG_WARN_BOOL_CONVERSION = YES;",
  "CLANG_WARN_COMMA = YES;",
  "CLANG_WARN_CONSTANT_CONVERSION = YES;",
  "CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS = YES;",
  "CLANG_WARN_DIRECT_OBJC_ISA_USAGE = YES_ERROR;",
  "CLANG_WARN_DOCUMENTATION_COMMENTS = YES;",
  "CLANG_WARN_EMPTY_BODY = YES;",
  "CLANG_WARN_ENUM_CONVERSION = YES;",
  "CLANG_WARN_INFINITE_RECURSION = YES;",
  "CLANG_WARN_INT_CONVERSION = YES;",
  "CLANG_WARN_NON_LITERAL_NULL_CONVERSION = YES;",
  "CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF = YES;",
  "CLANG_WARN_OBJC_LITERAL_CONVERSION = YES;",
  "CLANG_WARN_OBJC_ROOT_CLASS = YES_ERROR;",
  "CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER = YES;",
  "CLANG_WARN_RANGE_LOOP_ANALYSIS = YES;",
  "CLANG_WARN_STRICT_PROTOTYPES = YES;",
  "CLANG_WARN_SUSPICIOUS_MOVE = YES;",
  "CLANG_WARN_UNGUARDED_AVAILABILITY = YES_AGGRESSIVE;",
  "CLANG_WARN_UNREACHABLE_CODE = YES;",
  "CLANG_WARN__DUPLICATE_METHOD_MATCH = YES;",
  "COPY_PHASE_STRIP = NO;",
  "ENABLE_STRICT_OBJC_MSGSEND = YES;",
  "ENABLE_USER_SCRIPT_SANDBOXING = YES;",
  "GCC_C_LANGUAGE_STANDARD = gnu17;",
  "GCC_NO_COMMON_BLOCKS = YES;",
  "GCC_WARN_64_TO_32_BIT_CONVERSION = YES;",
  "GCC_WARN_ABOUT_RETURN_TYPE = YES_ERROR;",
  "GCC_WARN_UNDECLARED_SELECTOR = YES;",
  "GCC_WARN_UNINITIALIZED_AUTOS = YES_AGGRESSIVE;",
  "GCC_WARN_UNUSED_FUNCTION = YES;",
  "GCC_WARN_UNUSED_VARIABLE = YES;",
  `IPHONEOS_DEPLOYMENT_TARGET = ${DEPLOYMENT_TARGET};`,
  "LOCALIZATION_PREFERS_STRING_CATALOGS = YES;",
  "MTL_FAST_MATH = YES;",
  "SDKROOT = iphoneos;",
];

const projectDebug = [
  ...projectCommon,
  "DEBUG_INFORMATION_FORMAT = dwarf;",
  "ENABLE_TESTABILITY = YES;",
  "GCC_DYNAMIC_NO_PIC = NO;",
  "GCC_OPTIMIZATION_LEVEL = 0;",
  'GCC_PREPROCESSOR_DEFINITIONS = (',
  `${T}${T}${T}${T}${T}"DEBUG=1",`,
  `${T}${T}${T}${T}${T}"$(inherited)",`,
  `${T}${T}${T}${T});`,
  "MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;",
  "ONLY_ACTIVE_ARCH = YES;",
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";',
  'SWIFT_OPTIMIZATION_LEVEL = "-Onone";',
];

const projectRelease = [
  ...projectCommon,
  "DEBUG_INFORMATION_FORMAT = \"dwarf-with-dsym\";",
  "ENABLE_NS_ASSERTIONS = NO;",
  "MTL_ENABLE_DEBUG_INFO = NO;",
  'SWIFT_COMPILATION_MODE = wholemodule;',
  "VALIDATE_PRODUCT = YES;",
];

const targetCommon = [
  "ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;",
  "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;",
  "CODE_SIGN_STYLE = Automatic;",
  `CURRENT_PROJECT_VERSION = ${CURRENT_PROJECT_VERSION};`,
  `DEVELOPMENT_ASSET_PATHS = "\\"${PROJ_NAME}/Preview Content\\"";`,
  "ENABLE_PREVIEWS = YES;",
  "GENERATE_INFOPLIST_FILE = YES;",
  `INFOPLIST_KEY_CFBundleDisplayName = "${APP_DISPLAY_NAME}";`,
  "INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;",
  "INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;",
  "INFOPLIST_KEY_UIBackgroundModes = audio;",
  "INFOPLIST_KEY_NSSupportsLiveActivities = YES;",
  "INFOPLIST_KEY_UILaunchScreen_Generation = YES;",
  "INFOPLIST_KEY_UIStatusBarStyle = UIStatusBarStyleLightContent;",
  'INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";',
  'INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = "UIInterfaceOrientationPortrait";',
  'LD_RUNPATH_SEARCH_PATHS = (',
  `${T}${T}${T}${T}${T}"$(inherited)",`,
  `${T}${T}${T}${T}${T}"@executable_path/Frameworks",`,
  `${T}${T}${T}${T});`,
  `MARKETING_VERSION = ${MARKETING_VERSION};`,
  `PRODUCT_BUNDLE_IDENTIFIER = ${BUNDLE_ID};`,
  'PRODUCT_NAME = "$(TARGET_NAME)";',
  'SWIFT_EMIT_LOC_STRINGS = YES;',
  "SWIFT_VERSION = 5.0;",
  'TARGETED_DEVICE_FAMILY = "1,2";',
];

const widgetSettings = [
  "CODE_SIGN_STYLE = Automatic;",
  `CURRENT_PROJECT_VERSION = ${CURRENT_PROJECT_VERSION};`,
  "GENERATE_INFOPLIST_FILE = YES;",
  `INFOPLIST_FILE = "${WIDGET_NAME}/Info.plist";`,
  `INFOPLIST_KEY_CFBundleDisplayName = "${WIDGET_DISPLAY_NAME}";`,
  'INFOPLIST_KEY_NSHumanReadableCopyright = "";',
  'LD_RUNPATH_SEARCH_PATHS = (',
  `${T}${T}${T}${T}${T}"$(inherited)",`,
  `${T}${T}${T}${T}${T}"@executable_path/Frameworks",`,
  `${T}${T}${T}${T}${T}"@executable_path/../../Frameworks",`,
  `${T}${T}${T}${T});`,
  `MARKETING_VERSION = ${MARKETING_VERSION};`,
  `PRODUCT_BUNDLE_IDENTIFIER = ${WIDGET_BUNDLE_ID};`,
  'PRODUCT_NAME = "$(TARGET_NAME)";',
  "SKIP_INSTALL = YES;",
  "SWIFT_EMIT_LOC_STRINGS = YES;",
  "SWIFT_VERSION = 5.0;",
  'TARGETED_DEVICE_FAMILY = "1,2";',
  `IPHONEOS_DEPLOYMENT_TARGET = ${DEPLOYMENT_TARGET};`,
];

function emitConfig(id, name, settings, comment) {
  push(`${T}${T}${id} /* ${comment} */ = {`);
  push(`${T}${T}${T}isa = XCBuildConfiguration;`);
  push(`${T}${T}${T}buildSettings = {`);
  for (const s of settings) push(`${T}${T}${T}${T}${s}`);
  push(`${T}${T}${T}};`);
  push(`${T}${T}${T}name = ${name};`);
  push(`${T}${T}};`);
}

push("/* Begin XCBuildConfiguration section */");
emitConfig(ID.projectDebug, "Debug", projectDebug, "Debug");
emitConfig(ID.projectRelease, "Release", projectRelease, "Release");
emitConfig(ID.targetDebug, "Debug", targetCommon, "Debug");
emitConfig(ID.targetRelease, "Release", targetCommon, "Release");
emitConfig(ID.widgetDebug, "Debug", widgetSettings, "Debug");
emitConfig(ID.widgetRelease, "Release", widgetSettings, "Release");
push("/* End XCBuildConfiguration section */");
push("");

// XCConfigurationList
push("/* Begin XCConfigurationList section */");
push(`${T}${T}${ID.projectConfigList} /* Build configuration list for PBXProject "${PROJ_NAME}" */ = {`);
push(`${T}${T}${T}isa = XCConfigurationList;`);
push(`${T}${T}${T}buildConfigurations = (`);
push(`${T}${T}${T}${T}${ID.projectDebug} /* Debug */,`);
push(`${T}${T}${T}${T}${ID.projectRelease} /* Release */,`);
push(`${T}${T}${T});`);
push(`${T}${T}${T}defaultConfigurationIsVisible = 0;`);
push(`${T}${T}${T}defaultConfigurationName = Release;`);
push(`${T}${T}};`);

push(`${T}${T}${ID.targetConfigList} /* Build configuration list for PBXNativeTarget "${PROJ_NAME}" */ = {`);
push(`${T}${T}${T}isa = XCConfigurationList;`);
push(`${T}${T}${T}buildConfigurations = (`);
push(`${T}${T}${T}${T}${ID.targetDebug} /* Debug */,`);
push(`${T}${T}${T}${T}${ID.targetRelease} /* Release */,`);
push(`${T}${T}${T});`);
push(`${T}${T}${T}defaultConfigurationIsVisible = 0;`);
push(`${T}${T}${T}defaultConfigurationName = Release;`);
push(`${T}${T}};`);
push(`${T}${T}${ID.widgetConfigList} /* Build configuration list for PBXNativeTarget "${WIDGET_NAME}" */ = {`);
push(`${T}${T}${T}isa = XCConfigurationList;`);
push(`${T}${T}${T}buildConfigurations = (`);
push(`${T}${T}${T}${T}${ID.widgetDebug} /* Debug */,`);
push(`${T}${T}${T}${T}${ID.widgetRelease} /* Release */,`);
push(`${T}${T}${T});`);
push(`${T}${T}${T}defaultConfigurationIsVisible = 0;`);
push(`${T}${T}${T}defaultConfigurationName = Release;`);
push(`${T}${T}};`);
push("/* End XCConfigurationList section */");
push("");

push(`${T}};`);
push(`${T}rootObject = ${ID.project} /* Project object */;`);
push("}");

// ---------------------------------------------------------------- 写盘

const projDir = path.join(ROOT, `${PROJ_NAME}.xcodeproj`);
fs.mkdirSync(projDir, { recursive: true });
fs.writeFileSync(path.join(projDir, "project.pbxproj"), lines.join("\n") + "\n", "utf8");

// 共享 scheme：命令行 xcodebuild / 直接 archive 都需要它，Xcode 自动生成的那个本机才有
const schemeDir = path.join(projDir, "xcshareddata", "xcschemes");
fs.mkdirSync(schemeDir, { recursive: true });
fs.writeFileSync(
  path.join(schemeDir, `${PROJ_NAME}.xcscheme`),
  `<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1600" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "${ID.target}"
               BuildableName = "${PROJ_NAME}.app"
               BlueprintName = "${PROJ_NAME}"
               ReferencedContainer = "container:${PROJ_NAME}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "${ID.target}"
            BuildableName = "${PROJ_NAME}.app"
            BlueprintName = "${PROJ_NAME}"
            ReferencedContainer = "container:${PROJ_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "${ID.target}"
            BuildableName = "${PROJ_NAME}.app"
            BlueprintName = "${PROJ_NAME}"
            ReferencedContainer = "container:${PROJ_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
`,
  "utf8"
);

// workspace 元数据（Xcode 会自己补，但先给一份更干净）
const wsDir = path.join(projDir, "project.xcworkspace");
fs.mkdirSync(wsDir, { recursive: true });
fs.writeFileSync(
  path.join(wsDir, "contents.xcworkspacedata"),
  `<?xml version="1.0" encoding="UTF-8"?>\n<Workspace\n   version = "1.0">\n   <FileRef\n      location = "self:">\n   </FileRef>\n</Workspace>\n`,
  "utf8"
);

const rel = (p) => path.relative(ROOT, p).replace(/\\/g, "/");
console.log(`✅ 生成 ${rel(path.join(projDir, "project.pbxproj"))}`);
console.log(`   Swift 文件 ${swiftFiles.length} 个，资源 ${resourceFiles.length} 个，分组 ${folderGroups.length} 个`);
