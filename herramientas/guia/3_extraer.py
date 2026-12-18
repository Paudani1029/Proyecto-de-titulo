import json,os,random,time,numpy as np,onnx,onnxruntime as ort
from PIL import Image
M='base.onnx'  # D-FINE-S Objects365 sin la cabeza (ver README)
T=['/modelo/model/encoder/pan_blocks.0/conv4/activation/Mul_output_0','/modelo/model/encoder/pan_blocks.1/conv4/activation/Mul_output_0','/modelo/model/backbone/model/encoder/stages.3/blocks.0/aggregation/aggregation.1/lab/Add_output_0']
if not os.path.exists('tronco.onnx'): onnx.utils.extract_model(M,'tronco.onnx',['imagen'],T)
o=ort.SessionOptions(); o.intra_op_num_threads=6
s=ort.InferenceSession('tronco.onnx',o)
random.seed(3)
def foto(p): return Image.open(p).convert('RGB')
def rec(im,cajas,flip,crop):
    W,H=im.size; x0=y0=0.;x1=y1=1.
    if crop:
        for _ in range(20):
            if random.random()<.6: # vertical, como el celular
                h=random.uniform(.65,1); w=min(1,h*H/W*random.uniform(.56,.85))
            else: h=random.uniform(.5,.95); w=random.uniform(.5,.95)
            a=random.uniform(0,1-w); b=random.uniform(0,1-h); ok=True; q=[]
            for c in cajas:
                iw=min(c[3],a+w)-max(c[1],a); ih=min(c[4],b+h)-max(c[2],b)
                v=max(iw,0)*max(ih,0)/max(1e-9,(c[3]-c[1])*(c[4]-c[2]))
                if v<=.03: continue
                if v<.35: ok=False;break
                q.append([c[0],(max(c[1],a)-a)/w,(max(c[2],b)-b)/h,(min(c[3],a+w)-a)/w,(min(c[4],b+h)-b)/h,c[5]])
            if ok: x0,y0,x1,y1=a,b,a+w,b+h; cajas=q; break
    im=im.resize((640,640),Image.BILINEAR,box=(x0*W,y0*H,x1*W,y1*H))
    a=np.asarray(im)
    if flip: a=a[:,::-1]; cajas=[[c[0],1-c[3],c[2],1-c[1],c[4],c[5]] for c in cajas]
    return np.ascontiguousarray(a)[None],cajas
def corre(nombre,items):
    n=len(items); F=[np.lib.format.open_memmap(f'{nombre}_{k}.npy','w+',np.int8,(n,)+d) for k,d in enumerate([(256,40,40),(256,20,20),(1024,20,20)])]
    meta=[];t=time.time()
    for j,(i,p,c,v,fl,cr) in enumerate(items):
        a,c=rec(foto(p),c,fl,cr); r=s.run(None,{'imagen':a})
        for f,x,e in zip(F,r,ESC): f[j]=np.clip(np.round(x[0]/e[:,None,None]),-127,127)
        meta.append(dict(id=i,cajas=c,ver=v))
        if j%500==499: print(nombre,j+1,n,int(time.time()-t),flush=True)
    json.dump(meta,open(f'{nombre}.json','w'))
c=json.load(open('conj.json')); S,D='/m/01lynh','/m/02dgv'
ids=[i for i in sorted(set(c['esc']+c['pue']+c['ne']+c['nd'])) if os.path.exists(f'fotos/{i}.jpg')]
R=[s.run(None,{'imagen':rec(foto(f'fotos/{i}.jpg'),[],0,0)[0]}) for i in ids[::8]]
ESC=[np.maximum(np.percentile(np.abs(np.concatenate([r[k][0].reshape(r[k].shape[1],-1) for r in R],1)),99.97,axis=1),1e-3).astype(np.float32)/127 for k in range(3)]
np.savez('escalas.npz',*ESC)
corre('ev',[(i,f'fotos/{i}.jpg',[[0 if x[0]==S else 1,*x[1:6]] for x in c['cajas'].get(i,[])],dict(),0,0) for i in ids])
t=json.load(open('tren.json')); it=[]
for i,d in t.items():
    p=f'tren/{i}.jpg'
    if not os.path.exists(p): continue
    v=dict(d['ver']); 
    for x in d['cajas']: v[str(x[0])]=1.
    f=random.random()<.5; it.append((i,p,d['cajas'],v,f,False))
    if any(x[0]==0 for x in d['cajas']) or random.random()<.25: it.append((i,p,d['cajas'],v,not f,True))
random.shuffle(it); print(len(it),flush=True); corre('tr',it); print('FIN')
