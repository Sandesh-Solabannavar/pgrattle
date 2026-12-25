"""Writes an HTML chart of memory.tsv's medians, as a multiple of PostgreSQL's speed. usage: chart.py RESULT.tsv OUT.html"""
import sys, collections, statistics as st
data = collections.defaultdict(list)
for line in open(sys.argv[1]):
    server, name, unit, value = line.rstrip('\n').split('\t')
    if unit not in ('text', 'hash'): data[name, server].append(float(value))
med = lambda n, s: st.median(data[n, s])
# Each group has a scale of its own, which ends at this many times PostgreSQL's speed.
groups = [
 ('Transactions', 'tps', 3, [('select-prepared-c1', 'Read one row, 1 client'), ('select-prepared-c8', 'Read one row, 8 clients'),
   ('tpcb-prepared-c1', 'Bank transfer, 1 client'), ('tpcb-prepared-c8', 'Bank transfer, 8 clients')]),
 ('Loading 2 million rows', 's', 3, [('load', 'Load and index')]),
 ('Queries over 2 million rows (longer scale)', 'ms', 45, [('sql-count', 'Count all rows'), ('sql-filter_sum', 'Filter and sum'), ('sql-group_by', 'Group into 20'),
   ('sql-group_many', 'Group into 100,000'), ('sql-join', 'Join and group'), ('sql-top_n', 'Sort, keep top 10'),
   ('sql-text_scan', 'Search in text'), ('sql-range', 'Index range, 50,000 rows')])]
show = lambda v, u: f'{v:,.0f} tps' if u == 'tps' else f'{v:.2f} s' if u == 's' else (f'{v:,.0f} ms' if v >= 100 else f'{v:.1f} ms')
rows = table = ''
for title, unit, top, tests in groups:
    rows += f'<h3>{title}</h3><div style="--top:{top}">'
    for name, label in tests:
        base = med(name, 'postgres'); bars = ''
        for s, who in (('pgrust', 'pgrust'), ('pgrattle', 'Rattle port')):
            v = med(name, s); x = v / base if unit == 'tps' else base / v
            bars += (f'<div class="bar {s}" tabindex="0" title="{who}: {show(v, unit)}; PostgreSQL: {show(base, unit)}">'
                     f'<i style="width:{x / top * 100:.2f}%"></i><b>{x:.1f}×</b></div>')
        rows += f'<div class="row"><span>{label}</span><div class="plot">{bars}</div></div>'
        table += f'<tr><td>{label}</td>' + ''.join(f'<td>{show(med(name, s), unit)}</td>' for s in ('postgres', 'pgrust', 'pgrattle')) + '</tr>'
    rows += '</div>'
open(sys.argv[2], 'w').write('''<!DOCTYPE html><html><head><meta charset="utf-8"><title>Speed against PostgreSQL</title><style>
:root{--a:#257de0;--b:#f47230}@media(prefers-color-scheme:dark){:root{--a:#338ced;--b:#e76624}}.dark{--a:#338ced;--b:#e76624}
body{margin:0;font-size:13px}p{margin:0 0 8px;color:var(--muted-foreground)}h3{font-size:13px;font-weight:600;margin:16px 0 6px}
.key{display:flex;gap:16px;flex-wrap:wrap}.key i{display:inline-block;width:10px;height:10px;border-radius:2px;margin-right:6px}
.row{display:grid;grid-template-columns:minmax(110px,28%) 1fr;gap:12px;align-items:center;padding:5px 0}
.row span{text-align:right}.plot{position:relative;display:grid;gap:2px}
.plot:before{content:"";position:absolute;left:calc((100% - 44px)/var(--top));top:-5px;bottom:-5px;border-left:1px dashed var(--muted-foreground);z-index:1}
.bar{display:flex;align-items:center;gap:6px;padding-right:44px;height:13px}.bar i{height:12px;border-radius:0 4px 4px 0;background:var(--a);flex:none}
.bar.pgrattle i{background:var(--b)}.bar b{position:relative;z-index:2;background:var(--background);font-weight:500;font-size:12px;margin-right:-44px;font-variant-numeric:tabular-nums}.bar:hover i,.bar:focus i{opacity:.8}
.wrap{overflow-x:auto}table{border-collapse:collapse;width:100%;font-variant-numeric:tabular-nums;margin-top:6px}td,th{padding:4px 8px;text-align:right;border-bottom:1px solid var(--border);white-space:nowrap}
td:first-child,th:first-child{text-align:left}th{font-weight:500;color:var(--muted-foreground)}h3.t{margin-top:20px}
</style></head><body><p>Speed as a multiple of PostgreSQL 18.7, which is the dashed line at 1×. Longer is faster.</p>
<div class="key"><span><i style="background:var(--a)"></i>pgrust 0.4-beta</span><span><i style="background:var(--b)"></i>Rattle port</span></div>'''
 + rows + '<h3 class="t">Medians</h3><div class="wrap"><table><tr><th></th><th>PostgreSQL</th><th>pgrust</th><th>Rattle port</th></tr>' + table + '</table></div></body></html>')
