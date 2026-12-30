const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const source = fs.readFileSync(process.argv[2] || 'MonitorDetail.qml', 'utf8');
const fn = source.slice(source.indexOf('    function groupedRows() {'), source.indexOf('    property var armed:', source.indexOf('    function groupedRows() {')));
function run(rows, mode='memory', query='', expanded={}) {
  return vm.runInNewContext(fn + '\ngroupedRows()', {rows, mode, query, expanded});
}
let reads = 0;
const rows = Array.from({length: 120}, (_, i) => ({name: 'app'+(i%20), detail: 'PID '+(i+1000), groupKey: 'g'+(i%20), get amount(){reads++; return i+1;}}));
const result = run(rows);
assert.equal(result.length, 20);
assert.equal(result[0].amount, 20+40+60+80+100+120);
assert.ok(reads <= rows.length, 'amount getter reads '+reads+' exceed linear budget '+rows.length);
let expanded = run([{name:'A',detail:'PID 5',groupKey:'A',amount:2},{name:'A',detail:'PID 6',groupKey:'A',amount:3}], 'memory','',{A:true});
assert.equal(expanded.length,3); assert.equal(expanded[0].amount,5); assert.equal(expanded[1].child,true);
assert.equal(run([{name:'A',detail:'PID 5',amount:2},{name:'B',detail:'PID 6',amount:3}], 'memory','pid 6').length,1);
let net = run([{name:'X',detail:'PID 1',groupKey:'X',amount:3,down:2,up:1},{name:'X',detail:'PID 2',groupKey:'X',amount:4,down:3,up:1}], 'network');
assert.equal(net[0].value,'↓ 5.00 / ↑ 2.00 kB/s');
assert.equal(run([{name:'Disk',detail:'partition',amount:1}], 'storage').length,1);
console.log('PASS grouped rows, expansion, query, network, storage; amount getter reads='+reads);
