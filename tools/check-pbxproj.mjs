// 轻量校验 pbxproj：不依赖 Xcode，只能查结构性问题
// 1) 大括号/圆括号平衡 2) 引用到的 24 位 ID 都有定义 3) 每个 target 的阶段都存在
import fs from 'node:fs';

const file = process.argv[2] || 'SodaMusic.xcodeproj/project.pbxproj';
const text = fs.readFileSync(file, 'utf8');
const problems = [];

// 括号平衡（去掉行注释里的花括号干扰）
const stripped = text.replace(/\/\*[\s\S]*?\*\//g, '');
const count = (ch) => stripped.split(ch).length - 1;
for (const [open, close] of [['{', '}'], ['(', ')']]) {
  if (count(open) !== count(close)) {
    problems.push(`${open}${close} 不平衡：${count(open)} vs ${count(close)}`);
  }
}

// 定义对象
const defined = new Set();
for (const m of text.matchAll(/^\t\t([0-9A-F]{24})\s+(?:\/\*[\s\S]*?\*\/\s+)?= \{/gm)) {
  defined.add(m[1]);
}
if (defined.size === 0) problems.push('一个对象都没解析出来');

// 所有引用
const referenced = new Set(text.match(/\b[0-9A-F]{24}\b/g) || []);
for (const id of referenced) {
  if (!defined.has(id)) problems.push(`引用了未定义的 ID: ${id}`);
}

// target 的阶段
const phases = new Set();
for (const m of text.matchAll(/([0-9A-F]{24})\s+\/\* (Sources|Frameworks|Resources|Embed Foundation Extensions) \*\/ = \{/g)) {
  phases.add(m[1]);
}
const targets = [...text.matchAll(/isa = PBXNativeTarget;[\s\S]{0,600}?buildPhases = \(([\s\S]*?)\);/g)];
if (targets.length === 0) problems.push('没有找到任何 target');
for (const t of targets) {
  for (const id of (t[1].match(/\b[0-9A-F]{24}\b/g) || [])) {
    if (!phases.has(id)) problems.push(`target 的阶段不存在: ${id}`);
  }
}

console.log(`对象 ${defined.size} 个 / 引用 ${referenced.size} 个 / target ${targets.length} 个`);
for (const name of ['PBXCopyFilesBuildPhase', 'PBXTargetDependency', 'PBXContainerItemProxy',
                    'wrapper.app-extension', 'com.apple.product-type.app-extension',
                    'NSSupportsLiveActivities']) {
  if (!text.includes(name)) problems.push(`缺少 ${name}`);
}

if (problems.length) {
  console.log('❌ 发现问题：');
  for (const p of problems.slice(0, 20)) console.log('  -', p);
  process.exit(1);
}
console.log('✅ 结构检查通过');
