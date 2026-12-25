import os, sys, types, traceback
import django
from django.conf import settings
os.makedirs('/tmp/dj/shop/migrations', exist_ok=True); sys.path.insert(0, '/tmp/dj')
open('/tmp/dj/shop/__init__.py','w').close(); open('/tmp/dj/shop/migrations/__init__.py','w').close()
open('/tmp/dj/shop/models.py','w').write('''
from django.db import models
from django.contrib.postgres.fields import ArrayField
class Author(models.Model):
    name = models.CharField(max_length=100, unique=True)
    email = models.EmailField(null=True, blank=True, db_index=True)
    born = models.DateField(null=True)
class Tag(models.Model):
    label = models.SlugField(unique=True)
class Book(models.Model):
    title = models.CharField(max_length=200)
    author = models.ForeignKey(Author, on_delete=models.CASCADE, related_name="books")
    tags = models.ManyToManyField(Tag)
    price = models.DecimalField(max_digits=8, decimal_places=2)
    meta = models.JSONField(default=dict)
    words = ArrayField(models.CharField(max_length=20), default=list)
    published = models.DateTimeField(auto_now_add=True)
    length = models.DurationField(null=True)
    uid = models.UUIDField(null=True)
    class Meta:
        ordering = ["title"]
        constraints = [models.CheckConstraint(condition=models.Q(price__gte=0), name="price_ok"), models.UniqueConstraint(fields=["author","title"], name="one_title")]
        indexes = [models.Index(fields=["author", "-published"]), models.Index(models.functions.Lower("title"), name="lower_title")]
''')
settings.configure(DATABASES={'default': {'ENGINE': 'django.db.backends.postgresql', 'NAME': 'postgres', 'USER': 'postgres', 'HOST': '127.0.0.1', 'PORT': 5432}},
  INSTALLED_APPS=['django.contrib.contenttypes','django.contrib.auth','django.contrib.sessions','django.contrib.admin','django.contrib.messages','django.contrib.postgres','shop'], DEFAULT_AUTO_FIELD='django.db.models.BigAutoField', USE_TZ=True, SECRET_KEY='x',
  MIDDLEWARE=['django.contrib.sessions.middleware.SessionMiddleware','django.contrib.auth.middleware.AuthenticationMiddleware','django.contrib.messages.middleware.MessageMiddleware'],
  TEMPLATES=[{'BACKEND':'django.template.backends.django.DjangoTemplates','APP_DIRS':True,'OPTIONS':{'context_processors':['django.template.context_processors.request','django.contrib.auth.context_processors.auth','django.contrib.messages.context_processors.messages']}}])
django.setup()
from django.core.management import call_command
from django.db import connection, transaction, IntegrityError, models
from django.db.models import *
from django.db.models.functions import *
def step(name, f):
    try:
        r = f(); print('ok  ', name, '' if r is None else r)
    except Exception as e:
        print('FAIL', name, type(e).__name__, str(e).strip()[:300])
        try: connection.rollback()
        except Exception: pass
step('makemigrations', lambda: call_command('makemigrations', 'shop', verbosity=0))
step('migrate', lambda: call_command('migrate', verbosity=0))
from shop.models import *
from django.contrib.auth.models import User, Permission
step('user', lambda: User.objects.create_superuser('ann', 'a@b.c', 'pw').pk)
step('permissions', lambda: Permission.objects.count())
import datetime, uuid, decimal
def make():
    a = Author.objects.create(name='Ann', born=datetime.date(1970,1,2)); b = Author.objects.create(name='Bob')
    t = [Tag.objects.create(label=l) for l in ('x','y')]
    for i in range(20):
        k = Book.objects.create(title=f'T{i:02}', author=a if i%2 else b, price=decimal.Decimal(i)+decimal.Decimal('.5'), meta={'n':i,'k':{'z':[1,2]}}, words=['a',str(i)], length=datetime.timedelta(hours=i), uid=uuid.UUID(int=i))
        k.tags.set(t[:1+i%2])
step('create', make)
step('bulk_create', lambda: len(Book.objects.bulk_create([Book(title=f'B{i}', author=Author.objects.first(), price=1) for i in range(5)])))
step('upsert', lambda: len(Author.objects.bulk_create([Author(name='Ann', email='q@q.q')], update_conflicts=True, unique_fields=['name'], update_fields=['email'])))
step('filter', lambda: Book.objects.filter(author__name__icontains='an', price__gt=3).count())
step('json', lambda: [Book.objects.filter(meta__n__gte=15).count(), Book.objects.filter(meta__k__z__0=1).count(), Book.objects.filter(meta__has_key='n').count(), Book.objects.filter(meta__contains={'n': 3}).count()])
step('array', lambda: [Book.objects.filter(words__contains=['3']).count(), Book.objects.filter(words__overlap=['3','4']).count(), Book.objects.filter(words__len=2).count(), Book.objects.filter(words__0='a').count()])
step('annotate', lambda: list(Author.objects.annotate(n=Count('books', distinct=True), s=Sum('books__price'), m=Max('books__length')).values_list('name','n','s','m').order_by('name')))
step('window', lambda: list(Book.objects.annotate(r=Window(RowNumber(), partition_by=[F('author')], order_by=F('price').desc())).filter(r=1).values_list('title','r')))
step('subquery', lambda: list(Author.objects.annotate(last=Subquery(Book.objects.filter(author=OuterRef('pk')).order_by('-price').values('title')[:1])).values_list('name','last').order_by('name')))
step('exists', lambda: Author.objects.filter(Exists(Book.objects.filter(author=OuterRef('pk'), tags__label='y'))).count())
step('trunc', lambda: list(Book.objects.annotate(d=TruncMonth('published')).values('d').annotate(c=Count('id')).order_by('d').values_list('c', flat=True)))
step('regex', lambda: Book.objects.filter(title__iregex=r'^t0[0-4]$').count())
step('dates', lambda: [Book.objects.filter(published__year=datetime.datetime.now().year).count(), list(Book.objects.dates('published','day'))[:1].__len__()])
step('case', lambda: Book.objects.aggregate(x=Sum(Case(When(price__lt=5, then=1), default=0, output_field=IntegerField()))))
step('update F', lambda: Book.objects.update(price=F('price')+1))
step('prefetch', lambda: sum(len(b.tags.all()) for b in Book.objects.select_related('author').prefetch_related('tags')))
def locked():
    with transaction.atomic(): return Book.objects.select_for_update(skip_locked=True).filter(price__gt=5).count()
step('for update', locked)
def bad():
    try:
        with transaction.atomic(): Book.objects.create(title='neg', author=Author.objects.first(), price=-1)
    except IntegrityError as e: return str(e).split('\n')[0]
step('check violation', bad)
def deferred():
    with transaction.atomic():
        b = Book(title='late', author_id=9999, price=1); b.save()
        Author.objects.create(id=9999, name='Late')
step('deferred foreign key', deferred)
def broken():
    try:
        with transaction.atomic(): Book(title='orphan', author_id=8888, price=1).save()
    except IntegrityError as e: return str(e).split('\n')[0]
step('foreign key at commit', broken)
from django.contrib.postgres.aggregates import ArrayAgg, StringAgg
step('ArrayAgg', lambda: Author.objects.annotate(t=ArrayAgg('books__title', order_by='books__title')).filter(name='Bob').values_list('t', flat=True)[0][:3])
from django.contrib.postgres.search import SearchVector, SearchQuery
step('search', lambda: Book.objects.annotate(s=SearchVector('title')).filter(s=SearchQuery('T01')).count())
step('delete', lambda: Author.objects.filter(name='Bob').delete()[0])
step('raw', lambda: [a.name for a in Author.objects.raw('select * from shop_author order by id')])
step('iterator', lambda: sum(1 for _ in Book.objects.iterator(chunk_size=3)))
from django.test import Client
settings.ROOT_URLCONF='urls'; m=types.ModuleType('urls'); from django.contrib import admin; from django.urls import path
settings.ALLOWED_HOSTS=['*']; admin.site.register(Book); admin.site.register(Author); m.urlpatterns=[path('admin/', admin.site.urls)]; sys.modules['urls']=m
def adm():
    c=Client(); c.force_login(User.objects.get(username='ann')); return [c.get(u).status_code for u in ('/admin/','/admin/shop/book/','/admin/shop/book/?q=','/admin/shop/author/add/')] + [c.post('/admin/shop/author/add/', {'name':'Via admin','email':'','born':'2000-01-01'}).status_code]
step('admin', adm)
def inspect():
    import io; o=io.StringIO(); call_command('inspectdb', stdout=o); t=o.getvalue(); return t.count('class '), t.count('ForeignKey')
step('inspectdb', inspect)
open('/tmp/dj/shop/models.py','a').write('''
    pages = models.IntegerField(default=0)
''') if False else None
s=open('/tmp/dj/shop/models.py').read().replace("price = models.DecimalField(max_digits=8, decimal_places=2)","price = models.DecimalField(max_digits=12, decimal_places=3)\n    pages = models.IntegerField(default=7, db_index=True)").replace('label = models.SlugField(unique=True)','name = models.SlugField(unique=True, max_length=80)')
open('/tmp/dj/shop/models2.py','w').write(s)
step('second migration', lambda: __import__('subprocess').run([sys.executable, '-c', open(__file__).read().split('from django.core.management')[0].replace("open('/tmp/dj/shop/models.py','w').write('''", "('''") + '''
import shutil; 
from django.core.management import call_command
from django.db.migrations.questioner import MigrationQuestioner
MigrationQuestioner.ask_rename = lambda self, *a: True
call_command("makemigrations", "shop", verbosity=0, interactive=False); call_command("migrate", verbosity=0)
from django.db import connection
c = connection.cursor(); c.execute("select column_name, data_type, numeric_scale from information_schema.columns where table_name in ('shop_book','shop_tag') order by 1"); print(c.fetchall())
call_command("migrate", "shop", "zero", verbosity=0); print(len(connection.introspection.table_names()))
'''], capture_output=True, text=True, env={**os.environ, 'PYTHONPATH':'/tmp/dj'}).__repr__()[-900:]) if not os.replace('/tmp/dj/shop/models2.py','/tmp/dj/shop/models.py') else None
