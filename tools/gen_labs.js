// 生成 web/labs.js：实验目录 + 控件定义 + 学习路径阶段
const fs = require('fs');
const path = 'D:/wbSpace/SigSysLab/tools/_extracted/';
const exps = JSON.parse(fs.readFileSync(path + 'exps.json', 'utf8'));
const cat = JSON.parse(fs.readFileSync(path + 'catalog.json', 'utf8'));
const src = fs.readFileSync(path + 'app.js', 'utf8');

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
    if (ch === '"' || ch === "'" || ch === '`') { inStr = ch; out += ch; continue; }
    if ('[{('.includes(ch)) depth++;
    if (']})'.includes(ch)) { depth--; if (depth === 0) { out += ch; break; } }
    out += ch;
  }
  return out.trim();
}

const stIdx = src.search(/const\s+STAGES\s*=\s*\[/);
const STAGES = eval('(' + grabLiteral(src.indexOf('[', stIdx)) + ')');

const meta = {};
cat.catalog.forEach(c => { meta[c.key] = c; });

const labs = exps.map(e => {
  const m = meta[e.key] || {};
  return {
    key: e.key,
    num: e.num,
    name: e.name,
    desc: e.desc,
    level: m.level || '',
    minutes: m.minutes || 0,
    stepCount: m.stepCount || 0,
    goal: m.goal || '',
    stage: e.stage || m.stage || '',
    ctl: e.ctl
  };
});

const out = '/* 由 tools/gen_labs.js 依据仓颉内核的讲义数据生成：实验目录、控件定义、学习路径阶段 */\n' +
  '(function (g) {\n' +
  '  g.LABS = ' + JSON.stringify(labs, null, 2).replace(/\n/g, '\n  ') + ';\n\n' +
  '  g.STAGES = ' + JSON.stringify(STAGES, null, 2).replace(/\n/g, '\n  ') + ';\n' +
  '})(window);\n';
fs.writeFileSync('D:/wbSpace/SigSysLab/web/labs.js', out);
console.log('labs=' + labs.length + ' stages=' + STAGES.length + ' bytes=' + out.length);
console.log(JSON.stringify(STAGES).slice(0, 400));
console.log(labs.map(l => l.num + ' ' + l.name + ' ' + l.level + ' ' + l.minutes + 'min ' + l.stepCount + '步').join('\n'));
