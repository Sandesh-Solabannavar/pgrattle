import os, sys, subprocess
src=open('/clients/django1.py').read(); head=src[:src.index("from django.core.management import call_command")]
run=lambda code: subprocess.run([sys.executable,'-c',code],capture_output=True,text=True,cwd='/tmp')
mk='''
from django.core.management import call_command
from django.db.migrations import questioner
for q in (questioner.MigrationQuestioner, questioner.NonInteractiveMigrationQuestioner):
    q.ask_rename = lambda self, *a: True
call_command("makemigrations", "shop", verbosity=1, interactive=False); call_command("migrate", verbosity=0)
from django.db import connection
c = connection.cursor(); c.execute("select table_name, column_name, data_type, numeric_scale, character_maximum_length, column_default from information_schema.columns where table_name in ('shop_book','shop_tag') order by 1, 2"); print(c.fetchall())
c.execute("select indexdef from pg_indexes where tablename = 'shop_book' order by 1"); print(c.fetchall())
'''
r=run(head+mk); print(r.stdout[-300:], r.stderr[-1500:])
i=head.index("open('/tmp/dj/shop/models.py'"); j=head.index("settings.configure"); 
head2=head[:i]+head[j:]
s=open('/tmp/dj/shop/models.py').read().replace("price = models.DecimalField(max_digits=8, decimal_places=2)","price = models.DecimalField(max_digits=12, decimal_places=3)\n    pages = models.IntegerField(default=7, db_index=True)").replace('label = models.SlugField(unique=True)','label = models.SlugField(unique=True, max_length=80)').replace('email = models.EmailField(null=True, blank=True, db_index=True)','email = models.TextField(default="")').replace('uid = models.UUIDField(null=True)','').replace('"-published"','"title"')
open('/tmp/dj/shop/models.py','w').write(s)
r=run(head2+mk); print(r.stdout[-3500:], r.stderr[-2500:])
r=run(head2+'''
from django.core.management import call_command
from django.db import connection
call_command("migrate","shop","0001",verbosity=1); call_command("migrate","shop","zero",verbosity=1); print(connection.introspection.table_names())
call_command("sqlflush")
'''); print(r.stdout[-1500:], r.stderr[-1500:])
