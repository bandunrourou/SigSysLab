const fs = require('fs');
const cssPath = 'D:/wbSpace/SigSysLab/web/style.css';
let css = fs.readFileSync(cssPath, 'utf8');
css = css
  .replace(/^\.stage \{/m, '.stage-row {')
  .replace(/\.stage\.first/g, '.stage-row.first')
  .replace(/\.stage\.current/g, '.stage-row.current')
  .replace(/\.stage-head/g, '.stage-row-head')
  .replace(/\.stage-cards/g, '.stage-row-cards');
fs.writeFileSync(cssPath, css);

const appPath = 'D:/wbSpace/SigSysLab/web/app.js';
let app = fs.readFileSync(appPath, 'utf8');
const n = (app.match(/<div class="stage'/g) || []).length;
app = app.split('<div class="stage\'').join('<div class="stage-row\'');
fs.writeFileSync(appPath, app);
console.log('css stage-row rules:', (css.match(/stage-row/g) || []).length, '| app replacements:', n);
