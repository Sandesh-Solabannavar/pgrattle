import datetime, decimal, uuid, enum, asyncio
from sqlalchemy import *
from sqlalchemy.orm import *
from sqlalchemy.dialects.postgresql import JSONB, ARRAY, UUID, insert, ENUM, INTERVAL, TIMESTAMP, BYTEA, array_agg, aggregate_order_by
def step(name, f):
    try: r=f(); print('ok  ', name, '' if r is None else str(r)[:300])
    except Exception as e: print('FAIL', name, type(e).__name__, str(e)[:400])
e=create_engine('postgresql+psycopg://postgres@127.0.0.1/postgres')
class Base(DeclarativeBase): pass
class Color(enum.Enum): red=1; blue=2
link=Table('link', Base.metadata, Column('a', ForeignKey('item.id', ondelete='cascade'), primary_key=True), Column('b', ForeignKey('label.id'), primary_key=True))
class Item(Base):
    __tablename__='item'; __table_args__=(Index('ix_name_lower', func.lower(text('name'))), CheckConstraint('qty >= 0', name='qty_ok'), {'comment':'things'})
    id: Mapped[int]=mapped_column(Identity(), primary_key=True); name: Mapped[str]=mapped_column(String(50), unique=True, comment='what it is called'); qty: Mapped[int]=mapped_column(server_default='0')
    color: Mapped[Color]; data: Mapped[dict]=mapped_column(JSONB, default=dict); tags: Mapped[list]=mapped_column(ARRAY(Text), default=list)
    made: Mapped[datetime.datetime]=mapped_column(TIMESTAMP(timezone=True), server_default=func.now()); uid: Mapped[uuid.UUID]=mapped_column(default=uuid.uuid4); price: Mapped[decimal.Decimal]=mapped_column(Numeric(10,2), default=1); raw: Mapped[bytes|None]
    twice: Mapped[int]=mapped_column(Computed('qty * 2', persisted=True)); parent_id: Mapped[int|None]=mapped_column(ForeignKey('item.id')); kids=relationship('Item'); labels=relationship('Label', secondary=link)
class Label(Base): __tablename__='label'; id: Mapped[int]=mapped_column(primary_key=True); t: Mapped[str]
step('create_all', lambda: Base.metadata.create_all(e)); step('create_all again', lambda: Base.metadata.create_all(e))
S=sessionmaker(e)
def add():
    with S.begin() as s:
        a=Item(name='A', color=Color.red, data={'x':[1,{'y':2}]}, tags=['p','q'], raw=b'\0\1', labels=[Label(t='l1'),Label(t='l2')]); a.kids=[Item(name=f'k{i}', color=Color.blue, qty=i) for i in range(5)]; s.add(a)
step('insert', add)
def q():
    with S() as s:
        a=s.scalars(select(Item).options(selectinload(Item.kids), joinedload(Item.labels)).where(Item.name=='A')).unique().one(); return a.id,a.twice,a.data,a.tags,a.raw,len(a.kids),len(a.labels),a.color,a.price,a.made.tzinfo is not None
step('load', q)
def more(stmt): 
    def f():
        with S.begin() as s: return s.execute(stmt).fetchall()
    return f
step('json ops', more(select(Item.name).where(Item.data['x'][1]['y'].as_integer()==2, Item.data.has_key('x'), Item.data.contains({'x':[1]}))))
step('array ops', more(select(Item.name).where(Item.tags.any('p'), Item.tags.contains(['q']))))
step('upsert', more(insert(Item).values(name='A', color=Color.red, qty=9).on_conflict_do_update(index_elements=['name'], set_={'qty': 9}).returning(Item.id, Item.qty)))
c=select(Item.id, Item.parent_id).where(Item.parent_id==None).cte(recursive=True); c=c.union_all(select(Item.id, Item.parent_id).join(c, Item.parent_id==c.c.id))
step('recursive cte', more(select(func.count()).select_from(c)))
step('window', more(select(Item.name, func.rank().over(partition_by=Item.color, order_by=Item.qty.desc())).order_by(Item.id).limit(3)))
step('agg', more(select(Item.color, func.count(), array_agg(aggregate_order_by(Item.name, Item.name.desc())), func.string_agg(Item.name, ','), func.percentile_cont(.5).within_group(Item.qty)).group_by(Item.color).order_by(Item.color)))
step('lateral', more(select(Item.name, (l:=select(func.max(text('k.qty')).label('m')).select_from(text('item k')).where(text('k.parent_id = item.id')).lateral()).c.m).join(l, true()).order_by(Item.id).limit(2)))
step('values', more(select(values(column('a',Integer),column('b',String),name='v').data([(1,'x'),(2,'y')]))))
step('update from', more(update(Item).where(Item.parent_id==select(Item.id).where(Item.name=='A').scalar_subquery()).values(qty=Item.qty+1).returning(Item.qty)))
step('delete using', more(delete(link).where(link.c.b==Label.id, Label.t=='l2').returning(link.c.a)))
i=inspect(e)
for n in ('get_table_names','get_view_names','get_schema_names','get_enums'): step(n, lambda: getattr(i,n)())
for n in ('get_columns','get_pk_constraint','get_foreign_keys','get_indexes','get_unique_constraints','get_check_constraints','get_table_comment'): step(n, lambda: getattr(i,n)('item'))
def refl():
    m=MetaData(); m.reflect(e); return {t.name:len(t.columns) for t in m.sorted_tables}
step('reflect', refl)
def alem():
    from alembic.migration import MigrationContext; from alembic.autogenerate import compare_metadata
    with e.connect() as c: return compare_metadata(MigrationContext.configure(c, opts={'compare_type':True,'compare_server_default':True}), Base.metadata)
step('alembic sees no difference', alem)
def alem2():
    from alembic.migration import MigrationContext; from alembic.operations import Operations
    with e.begin() as c:
        o=Operations(MigrationContext.configure(c)); o.add_column('item', Column('extra', Integer, server_default='5', nullable=False)); o.alter_column('item','extra', type_=BigInteger(), new_column_name='more', server_default=None); o.create_index('ix_more','item',['more'], postgresql_where=text('more > 3'), postgresql_include=['qty']); o.create_unique_constraint('uq','item',['more','id']); o.drop_constraint('uq','item'); o.drop_column('item','more'); o.rename_table('label','label2'); o.rename_table('label2','label'); o.create_check_constraint('ck','item','qty < 1000'); o.alter_column('item','raw',nullable=True); o.execute('alter type color add value if not exists \'green\'')
step('alembic operations', alem2)
def savep():
    with S() as s:
        with s.begin():
            try:
                with s.begin_nested(): s.add(Item(name='A', color=Color.red)); s.flush()
            except Exception as x: return type(x).__name__, x.orig.diag.constraint_name, x.orig.diag.table_name, x.orig.diag.column_name, x.orig.diag.schema_name, x.orig.diag.message_detail
step('savepoint', savep)
def stream():
    with e.connect() as c: return sum(1 for _ in c.execution_options(yield_per=100).execute(text('select generate_series(1,1000)')))
step('server side cursor', stream)
def copy():
    import psycopg
    with psycopg.connect('host=127.0.0.1 user=postgres') as c:
        cur=c.cursor(); cur.execute('create temp table t(a int, b text, c timestamptz, d numeric, e jsonb)')
        with cur.copy('copy t from stdin (format binary)') as w:
            w.set_types(['int4','text','timestamptz','numeric','jsonb'])
            from psycopg.types.json import Jsonb
            for k in range(100): w.write_row((k,'x',datetime.datetime.now(datetime.timezone.utc),decimal.Decimal('1.25'),Jsonb({'a':k})))
        with cur.copy('copy t to stdout (format binary)') as r: r.set_types(['int4','text','timestamptz','numeric','jsonb']); n=list(r.rows())
        cur.executemany('insert into t(a) values (%s)', [(1,),(2,)]); 
        with c.pipeline(): x=[c.execute('select %s::int',[k]) for k in range(3)]
        cur=c.cursor(binary=True); cur.execute('select a,b,c,d,e, array[1,2], interval \'1 day\', date \'2020-01-01\', time \'10:00\', 1.5::float8, true, \'a\'::bytea from t limit 1'); return len(n), n[3][3:], [y.fetchone()[0] for y in x], cur.fetchone()[5:]
step('psycopg copy and pipeline', copy)
async def a():
    import asyncpg
    c=await asyncpg.connect('postgresql://postgres@127.0.0.1/postgres'); out=[]
    out.append(await c.fetch('select * from item where id = any($1::int[])', [1,2])); await c.execute('create table ap(a int, b text[], c jsonb, d color, e numeric, f timestamptz, g interval, h uuid, i inet)') if False else await c.execute('create table ap(a int, b text[], c jsonb, d color, e numeric, f timestamptz, g interval, h uuid)')
    await c.copy_records_to_table('ap', records=[(k,['a',None],'{}','red',decimal.Decimal('1.5'),datetime.datetime.now(datetime.timezone.utc),datetime.timedelta(days=1),uuid.uuid4()) for k in range(10)])
    out=[dict(await c.fetchrow('select * from ap where a=$1',3)).keys().__len__()]
    async with c.transaction(isolation='repeatable_read'):
        async for r in c.cursor('select a from ap order by a'): out.append(r[0])
    out.append(await c.fetchval('select row(1,\'x\')::text')); out.append(await c.fetchval('select array[row(1,2)]')); 
    p=await c.prepare('select $1::color, $2::numeric(5,2)'); out.append([str(x.name) for x in p.get_parameters()]); await c.add_listener('ch', lambda *x: out.append(x[2:])); await c.execute("notify ch, 'hi'"); await asyncio.sleep(.2); await c.close(); return out
step('asyncpg', lambda: asyncio.run(a()))
step('drop_all', lambda: (e.connect().exec_driver_sql("select 1"), Base.metadata.reflect(e), Base.metadata.drop_all(e))[0] and None)
