import csv,random,json,urllib.request,os
from concurrent.futures import ThreadPoolExecutor
S,D='/m/01lynh','/m/02dgv'
random.seed(1); caj={}; split={}
for s,f in(('validation','val'),('test','test')):
    for r in csv.DictReader(open(f'dl/{f}.csv')):
        if r['LabelName'] in(S,D):
            caj.setdefault(r['ImageID'],[]).append([r['LabelName'],*[float(r[k]) for k in('XMin','YMin','XMax','YMax')],int(r['IsGroupOf']),int(r['IsDepiction'])]); split[r['ImageID']]=s
neg={S:set(),D:set()}
for s in('validation','test'):
    for r in csv.DictReader(open(f'dl/img_{s}.csv')):
        if r['LabelName'] in neg and float(r['Confidence'])==0: neg[r['LabelName']].add(r['ImageID']); split[r['ImageID']]=s
esc=[i for i,c in caj.items() if any(x[0]==S for x in c)]
pue=random.sample(sorted(i for i in caj if any(x[0]==D for x in caj[i])),200)
ne=random.sample(sorted(neg[S]),min(200,len(neg[S]))); nd=random.sample(sorted(neg[D]),min(200,len(neg[D])))
print(len(esc),len(pue),len(neg[S]),len(neg[D]))
def b(i):
    p=f'fotos/{i}.jpg'
    if os.path.exists(p): return 1
    try: urllib.request.urlretrieve(f'https://s3.amazonaws.com/open-images-dataset/{split[i]}/{i}.jpg',p); return 1
    except Exception as e: print(type(e),e); return 0
ids=sorted(set(esc+pue+ne+nd))
with ThreadPoolExecutor(6) as e: print(sum(e.map(b,ids)),len(ids))
json.dump(dict(esc=esc,pue=pue,ne=ne,nd=nd,cajas=caj),open('conj.json','w'))
