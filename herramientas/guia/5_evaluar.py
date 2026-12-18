import json,csv,sys,numpy as np,torch
from torchvision.ops import batched_nms,box_iou
from cabeza import *; from importlib import import_module; _e=import_module('4_entrenar'); abre,lote,cajas=_e.abre,_e.lote,_e.cajas # abre,lote,cajas
val={r['ImageID'] for r in csv.DictReader(open('dl/val.csv'))}|{r['ImageID'] for r in csv.DictReader(open('dl/img_validation.csv'))}
c=json.load(open('conj.json')); Fs,M=abre('ev'); ne,nd=set(c['ne']),set(c['nd'])
H=Cabeza(); H.load_state_dict(torch.load(sys.argv[1])); H.eval()
R=[]
with torch.no_grad():
    for j in range(0,len(M),32):
        s,d=H(*lote(Fs,range(j,min(len(M),j+32)))); s=s.sigmoid(); b=cajas(d).clamp(0,1)
        for x,y in zip(s,b):
            v,k=x.max(1); q=v>.05; i=batched_nms(y[q],v[q],k[q],.5); R.append((v[q][i],k[q][i],y[q][i]))
def med(gr,cl,u):
    P=[];N=[];L=[]
    for m,(v,k,b) in zip(M,R):
        if (m['id'] in val)!=(gr=='val'): continue
        g=[x[1:5] for x in m['cajas'] if x[0]==cl and x[4]-x[2]>=.3]; q=(k==cl)&(v>=u)
        if g: P.append(bool(q.any())); L.append(bool(q.any() and (box_iou(b[q],torch.tensor(g))>.4).any()))
        elif m['id'] in (ne,nd)[cl]: N.append(bool(q.any()))
    return len(P),len(N),np.mean(P),np.mean(L),np.mean(N)
for cl,n in((0,'escalera'),(1,'puerta')):
    for gr in('val','test'):
        for u in(.2,.25,.3,.35,.4,.45,.5,.6): print(n,gr,u,'n=%d/%d halla %.2f bien ubicada %.2f falsos %.3f'%med(gr,cl,u))
print('--- con la regla de aviso de la app ---')
def avisa(cl,b):
    x=(b[:,0]+b[:,2])/2; h=b[:,3]-b[:,1]; w=b[:,2]-b[:,0]
    return ((x>.15)&(x<.85)&((h>=.25)|(w>=.45))) if cl==0 else ((x>.25)&(x<.75)&(h>=.45))
def med2(gr,cl,u):
    P=[];N=[]
    for m,(v,k,b) in zip(M,R):
        if (m['id'] in val)!=(gr=='val'): continue
        g=[x for x in m['cajas'] if x[0]==cl and not x[5] and avisa(cl,torch.tensor([x[1:5]]))[0]]
        q=(k==cl)&(v>=u); f=bool(avisa(cl,b[q]).any()) if q.any() else False
        if g: P.append(f)
        elif m['id'] in (ne,nd)[cl]: N.append(f)
    return len(P),len(N),np.mean(P),np.mean(N)
for cl,n in((0,'escalera'),(1,'puerta')):
    for gr in('val','test'):
        for u in(.3,.35,.4,.45,.5,.55,.6,.65,.7): print(n,gr,u,'n=%d/%d avisa %.2f falsos %.3f'%med2(gr,cl,u))
