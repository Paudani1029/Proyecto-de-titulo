import csv,random,json,os,io,time,urllib.request
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
S,D='/m/01lynh','/m/02dgv'; random.seed(2)
caj={};dep=set()
for r in csv.DictReader(open('dl/train_cajas.csv')):
    i=r['ImageID']; caj.setdefault(i,[]).append([0 if r['LabelName']==S else 1,*[float(r[k]) for k in('XMin','YMin','XMax','YMax')],int(r['IsGroupOf'])])
    if r['IsDepiction']=='1': dep.add(i)
ver={}
for r in csv.DictReader(open('dl/train_img.csv')):
    ver.setdefault(r['ImageID'],{})[0 if r['LabelName']==S else 1]=float(r['Confidence'])
esc=[i for i,c in caj.items() if i not in dep and any(x[0]==0 for x in c)]
pue=[i for i,c in caj.items() if i not in dep and any(x[0]==1 and x[4]-x[2]>.2 for x in c)]
ns=[i for i,v in ver.items() if v.get(0)==0]; nd=[i for i,v in ver.items() if v.get(1)==0]
sel=set(esc)|set(random.sample(sorted(pue),3000))|set(random.sample(sorted(ns),1800))|set(random.sample(sorted(nd),900))
lst=sorted(sel); random.shuffle(lst)
json.dump({i:dict(cajas=caj.get(i,[]),ver=ver.get(i,{})) for i in lst},open('tren.json','w')); print(len(esc),len(pue),len(lst),flush=True)
def b(i):
    p=f'tren/{i}.jpg'
    if os.path.exists(p): return 1
    for k in range(4):
        try:
            d=urllib.request.urlopen(f'https://s3.amazonaws.com/open-images-dataset/train/{i}.jpg',timeout=40).read()
            im=Image.open(io.BytesIO(d)).convert('RGB'); im.thumbnail((900,900)); im.save(p+'.t','JPEG',quality=88); os.replace(p+'.t',p); return 1
        except Exception as e: time.sleep(1+k)
    return 0
n=0;t=time.time()
with ThreadPoolExecutor(12) as e:
    for j,x in enumerate(e.map(b,lst)):
        n+=x
        if j%250==249: print(j+1,n,int(time.time()-t),flush=True)
print('FIN',n)
