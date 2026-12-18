import json,time,sys,numpy as np,torch,torch.nn.functional as F
from torchvision.ops import generalized_box_iou_loss,box_iou
from cabeza import *
torch.manual_seed(0); np.random.seed(0)
EP=int(sys.argv[1]) if len(sys.argv)>1 and sys.argv[1].isdigit() else 8
E=[torch.tensor(v) for v in np.load('escalas.npz').values()]
P=centros(); NIV=torch.cat([torch.zeros(1600),torch.ones(400)])
def abre(n): return [np.load(f'{n}_{k}.npy',mmap_mode='r') for k in range(3)],json.load(open(f'{n}.json'))
def lote(Fs,ix): return [torch.from_numpy(np.stack([f[i] for i in ix])).float()*e[None,:,None,None]*(1/ (e.mean()*40)) for f,e in zip(Fs,E)]
def objetivos(m):
    cl=torch.zeros(2000,2); bx=torch.zeros(2000,4); w=torch.zeros(2000,dtype=torch.bool); ms=torch.zeros(2)
    for k,v in m['ver'].items(): ms[int(k)]=1
    ig=torch.zeros(2000,2,dtype=torch.bool)
    for c,a,b,x,y,g in sorted(m['cajas'],key=lambda q:-(q[3]-q[1])*(q[4]-q[2])):
        if x-a<.015 or y-b<.015: continue
        t=max(x-a,y-b); lv=((NIV==0)&(t<.45))|((NIV==1)&(t>.3))
        d=((P[:,0]>a)&(P[:,0]<x)&(P[:,1]>b)&(P[:,1]<y))
        ig[d,c]=True
        cx,cy=(a+x)/2,(b+y)/2; rx=torch.where(NIV==0,1.5/40,1.5/20); rx2=torch.maximum(rx,torch.tensor((x-a)*.2)); ry2=torch.maximum(rx,torch.tensor((y-b)*.2))
        q=d&lv&((P[:,0]-cx).abs()<rx2)&((P[:,1]-cy).abs()<ry2)
        if not q.any(): continue
        cl[q]=0; cl[q,c]=1; bx[q]=torch.tensor([a,b,x,y]); w[q]=not g
    return cl,bx,w,ms,ig
def cajas(d): return torch.cat([P-d[...,:2],P+d[...,2:]],-1)
if __name__=='__main__':
    Fs,M=abre('tr'); n=len(M); H=Cabeza(); B=32; pasos=EP*(n//B)
    op=torch.optim.AdamW(H.parameters(),2e-3,weight_decay=.03); sc=torch.optim.lr_scheduler.OneCycleLR(op,2e-3,total_steps=pasos,pct_start=.1)
    ema={k:v.clone() for k,v in H.state_dict().items()}; t=time.time(); it=0
    for e in range(EP):
        H.train(); pr=np.random.permutation(n); tot=0
        for j in range(n//B):
            ix=np.sort(pr[j*B:j*B+B]); c,d=H(*lote(Fs,ix)); T=[torch.stack(z) for z in zip(*[objetivos(M[i]) for i in ix])]
            cl,bx,w,ms,ig=T; pc=cl.sum(-1)>0; b=cajas(d)
            with torch.no_grad():   # calidad: el puntaje aprende tambien a medir que tan buena es la caja
                q=torch.ones(b.shape[:2])
                if w.any():
                    p,g=b[w],bx[w]; iw=(torch.min(p[:,2:],g[:,2:])-torch.max(p[:,:2],g[:,:2])).clamp(0).prod(1); u=(p[:,2:]-p[:,:2]).prod(1)+(g[:,2:]-g[:,:2]).prod(1)-iw; q[w]=(iw/u).clamp(.3,1)
                tg=cl*q[...,None]
            s=c.sigmoid(); l=F.binary_cross_entropy_with_logits(c,tg,reduction='none')
            wt=torch.where(cl>0,torch.ones_like(s),.75*s.detach()**2); wt=torch.where((cl==0)&ig,torch.zeros_like(wt),wt)*ms[:,None]
            np_=max(1,pc.sum().item()); L=(l*wt).sum()/np_
            if w.any(): L=L+2*generalized_box_iou_loss(b[w],bx[w],reduction='mean')
            op.zero_grad(); L.backward(); torch.nn.utils.clip_grad_norm_(H.parameters(),5.); op.step(); sc.step(); it+=1; tot+=L.item()
            k=min(.998,it/(it+20))
            for a,v in H.state_dict().items(): ema[a]=ema[a]*k+v*(1-k) if v.is_floating_point() else v.clone()
            if j%50==0: print(e,j,n//B,'%.3f'%(tot/(j+1)),int(time.time()-t),flush=True)
        torch.save(ema,f'cab_{e}.pt')
    torch.save(ema,'cab.pt'); print('FIN')
