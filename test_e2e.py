import urllib.request, json

# 1. Test health
h = urllib.request.urlopen('http://localhost:8080/api/health')
print('Health status:', h.status)

# 2. Test publications
p = urllib.request.urlopen('http://localhost:8080/api/publications')
pubs = json.loads(p.read().decode('utf-8')).get('data', [])
print('Publications count:', len(pubs))
pub6 = next((x for x in pubs if x.get('id') == 6), None)
if pub6:
    print('Pub 6 title:', pub6.get('title'), 'is_premium:', pub6.get('is_premium'))
    print('Pub 6 pages:', len(pub6.get('pages', [])))

# 3. Test reading mode on page 1, 2, 4, 5, 8
for pg in [1, 2, 4, 5, 8]:
    rm = urllib.request.urlopen(f'http://localhost:8080/api/reading-mode?publication_id=6&page={pg}')
    items = json.loads(rm.read().decode('utf-8')).get('data', [])
    print(f'Page {pg} articles ({len(items)}):')
    for item in items:
        cat = item.get('category_name')
        t = item.get('title')
        print(f'   - [{cat}] {t}')

# 4. Test online news articles
art = urllib.request.urlopen('http://localhost:8080/api/articles')
arts = json.loads(art.read().decode('utf-8')).get('data', [])
print('Public online news count:', len(arts))
print('First article:', arts[0].get('title'), 'category:', arts[0].get('category_name'))

# 5. Test portal web & admin web HTML loading
portal = urllib.request.urlopen('http://localhost:8080/portal-web/')
print('Portal Web HTTP Status:', portal.status, 'HTML bytes:', len(portal.read()))

admin = urllib.request.urlopen('http://localhost:8080/admin-web/')
print('Admin Web HTTP Status:', admin.status, 'HTML bytes:', len(admin.read()))
