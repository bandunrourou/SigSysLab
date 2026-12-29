// 抽取旧前端里的常量数组与 EXPS 元数据
const fs = require('fs');
const src = fs.readFileSync('D:/wbSpace/SigSysLab/tools/_extracted/app.js', 'utf8');

function grabLiteral(startIdx) {
  let i = startIdx, depth = 0, inStr = null, out = '';
  for (; i < src.length; i++) {
    const ch = src[i];
    if (inStr) {
      out += ch;
      if (ch === '\\') { out += src[i + 1]; i++; continue; }
      if (ch === inStr) inStr = null;
      continue;
    }
    if (ch === '/' && src[i + 1] === '/') { while (i < src.length && src[i] !== '\n') i++; out += '\n'; continue; }
    if (ch === '/' && src[i + 1] === '*') { i += 2; while (i < src.length && !(src[i] === '*' && src[i + 1] === '/')) i++; i++; continue; }
    if (ch === '"' || ch === "'" || ch === '`') { inStr = ch; out += ch; continue; }
    if ('[{('.includes(ch)) depth++;
    if (']})'.includes(ch)) { depth--; if (depth === 0) { out += ch; break; } }
    out += ch;
  }
  return out.trim();
}

const consts = {};
const re = /const\s+([A-Z_][A-Z0-9_]*)\s*=\s*([\[{])/g;
let m;
while ((m = re.exec(src))) {
  const lit = grabLiteral(m.index + m[0].length - 1);
  try {
    consts[m[1]] = eval('(' + lit + ')');
  } catch (e) { /* 忽略含外部引用的常量 */ }
}

const exIdx = src.search(/const\s+EXPS\s*=\s*\[/);
const exLit = grabLiteral(src.indexOf('[', exIdx));
const names = Object.keys(consts);
let EXPS;
try {
  EXPS = eval('(function(){' + names.map(n => 'var ' + n + '=' + JSON.stringify(consts[n]) + ';').join('') + 'return (' + exLit + ');})()');
} catch (e) {
  console.error('eval EXPS failed:', e.message);
  process.exit(1);
}
fs.writeFileSync('D:/wbSpace/SigSysLab/tools/_extracted/exps.json', JSON.stringify(EXPS, null, 2));
console.log('consts: ' + names.join(','));
console.log(EXPS.map(e => `${e.id}|${e.num}|${e.name || e.title}|${(e.controls || []).length}|${(e.path || e.stage || '')}`).join('\n'));
