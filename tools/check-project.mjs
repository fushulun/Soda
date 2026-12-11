// 工程静态体检：没有 Swift 工具链时，把能查的都查一遍
import fs from 'node:fs';
import path from 'node:path';

const ROOT = path.resolve(import.meta.dirname, '..');
const problems = [];
const stats = { files: 0, lines: 0, types: 0 };

// ---------- 收集源码 ----------
function walk(dir, out = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (entry.name.startsWith('.')) continue;
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) walk(full, out);
    else if (entry.name.endsWith('.swift')) out.push(full);
  }
  return out;
}

const appFiles = walk(path.join(ROOT, 'SodaMusic'));
const widgetFiles = walk(path.join(ROOT, 'SodaMusicWidget'));
const allFiles = [...appFiles, ...widgetFiles];

const sources = new Map();
for (const file of allFiles) {
  const text = fs.readFileSync(file, 'utf8');
  sources.set(file, text);
  stats.files += 1;
  stats.lines += text.split('\n').length;
  if (text.includes('\r')) problems.push(`${path.basename(file)} 含 CRLF 换行`);
  if (!text.endsWith('\n')) problems.push(`${path.basename(file)} 末尾没有换行`);
}

// ---------- 1. 工程文件 vs 磁盘 ----------
const pbx = fs.readFileSync(path.join(ROOT, 'SodaMusic.xcodeproj/project.pbxproj'), 'utf8');
for (const file of allFiles) {
  const name = path.basename(file);
  if (!pbx.includes(`path = "${name}"`) && !pbx.includes(`path = ${name};`)) {
    problems.push(`pbxproj 里没有 ${name}`);
  }
}

// ---------- 2. 顶层类型重名 ----------
const typeDecl = /^(?:@[\w()]+\s+)?(?:public |internal |private |fileprivate |final )*(struct|class|enum|protocol|actor)\s+([A-Za-z_]\w*)/;
const declared = new Map();
for (const [file, text] of sources) {
  const lines = text.split('\n');
  lines.forEach((line, index) => {
    const match = line.match(typeDecl);
    if (!match) return;
    stats.types += 1;
    const name = match[2];
    const record = `${path.basename(file)}:${index + 1} (${match[1]})`;
    if (!declared.has(name)) declared.set(name, []);
    declared.get(name).push(record);
  });
}
for (const [name, places] of declared) {
  if (places.length > 1) problems.push(`类型 ${name} 重复定义: ${places.join(' / ')}`);
}

// ---------- 3. 路由枚举的 switch 覆盖 ----------
const routePattern = /enum\s+(ProfileRoute|PlayerSheetRoute|PlayMode|HistoryGroup)[^{]*\{([\s\S]*?)\n\}/;
for (const [file, text] of sources) {
  for (const match of text.matchAll(new RegExp(routePattern, 'g'))) {
    const enumName = match[1];
    const body = match[2];
    const cases = [...body.matchAll(/case\s+([a-zA-Z, ]+)/g)]
      .flatMap((m) => m[1].split(',').map((s) => s.trim()))
      .filter((s) => s && !s.includes('('));
    for (const name of cases) {
      const used = new RegExp(`\\.${name}\\b`).test(text);
      if (!used) problems.push(`${enumName}.${name} 声明了但没被使用（switch 可能漏分支）`);
    }
  }
}

// ---------- 4. 括号平衡 ----------
function stripCode(text) {
  let out = '';
  let index = 0;
  const length = text.length;
  while (index < length) {
    const char = text[index];
    if (char === '/' && text[index + 1] === '/') {
      while (index < length && text[index] !== '\n') index += 1;
      continue;
    }
    if (char === '/' && text[index + 1] === '*') {
      index += 2;
      while (index < length && !(text[index] === '*' && text[index + 1] === '/')) index += 1;
      index += 2;
      continue;
    }
    if (char === '"') {
      index += 1;
      while (index < length) {
        if (text[index] === '\\') { index += 2; continue; }
        if (text[index] === '"') { index += 1; break; }
        index += 1;
      }
      continue;
    }
    out += char;
    index += 1;
  }
  return out;
}

for (const [file, text] of sources) {
  const code = stripCode(text.replace(/"""[\s\S]*?"""/g, '""'));
  for (const [open, close] of [['{', '}'], ['(', ')'], ['[', ']']]) {
    const a = code.split(open).length - 1;
    const b = code.split(close).length - 1;
    if (a !== b) problems.push(`${path.basename(file)} 括号不平衡 ${open}${close}: ${a} vs ${b}`);
  }
}

// ---------- 5. 危险标记 ----------
for (const [file, text] of sources) {
  text.split('\n').forEach((line, index) => {
    if (/fatalError\(|TODO|FIXME|<<<<<<<|>>>>>>>/.test(line)) {
      problems.push(`${path.basename(file)}:${index + 1} ${line.trim().slice(0, 60)}`);
    }
  });
}

// ---------- 6. 单例唯一性 ----------
const sharedDecl = [...sources.entries()].filter(([, t]) => /static let shared =/.test(t));
if (sharedDecl.length === 0) problems.push('一个 shared 单例都没找到，可疑');

// ---------- 输出 ----------
console.log(`Swift 文件 ${stats.files} 个 / ${stats.lines} 行 / 顶层类型 ${stats.types} 个`);
console.log(`单例 ${sharedDecl.length} 个 / 工程引用检查 ${allFiles.length} 个文件`);

if (problems.length) {
  console.log(`\n❌ 发现 ${problems.length} 个问题：`);
  for (const p of problems.slice(0, 40)) console.log('  -', p);
  if (problems.length > 40) console.log(`  ... 还有 ${problems.length - 40} 条`);
  process.exit(1);
}
console.log('\n✅ 静态体检全部通过');
