import sqlite3,sys,shutil
src,dst=sys.argv[1:]
shutil.copyfile(src,dst); c=sqlite3.connect(dst,isolation_level=None)
print('journal',c.execute('pragma journal_mode').fetchone(),'pagesize',c.execute('pragma page_size').fetchone())
c.execute('pragma foreign_keys=off'); c.execute('begin')
ts=[r[0] for r in c.execute("select name from sqlite_master where type='table' and name not like 'sqlite_%'")]
print('triggers',c.execute("select name from sqlite_master where type='trigger'").fetchall())
for t in ts: c.execute(f'delete from "{t}"')
c.execute('insert into TraitConflicts(TraitID,IncompatibleTraitID) values(15,21)')
c.execute('commit'); c.execute('vacuum')
print('integrity',c.execute('pragma integrity_check').fetchone(),'tables',len(ts))
c.close()
