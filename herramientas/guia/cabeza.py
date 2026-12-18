import torch,torch.nn as nn,torch.nn.functional as F
def cbr(a,b,k=3,g=1): return nn.Sequential(nn.Conv2d(a,b,k,padding=k//2,groups=g,bias=False),nn.BatchNorm2d(b),nn.ReLU())
class Cabeza(nn.Module):
    def __init__(s,c=128,drop=.1):
        super().__init__()
        s.b=cbr(1024,c,1); s.p1=cbr(256,c,1); s.p0=cbr(256,c,1)
        s.f20=cbr(2*c,c); s.ctx=cbr(c,c,5,c); s.f40=cbr(2*c,c); s.d=nn.Dropout2d(drop)
        s.cls=nn.Sequential(cbr(c,c),cbr(c,c),nn.Conv2d(c,2,1)); s.box=nn.Sequential(cbr(c,c),nn.Conv2d(c,4,1))
        nn.init.constant_(s.cls[-1].bias,-4.); nn.init.zeros_(s.box[-1].weight); nn.init.constant_(s.box[-1].bias,-.7)
    def forward(s,p0,p1,b):
        x=s.f20(torch.cat([s.b(b),s.p1(p1)],1)); x=x+s.ctx(x)
        y=s.f40(torch.cat([s.p0(p0),F.interpolate(x,scale_factor=2.,mode='nearest')],1))
        C=[];B=[]
        for f in(y,x):
            f=s.d(f); C.append(s.cls(f).flatten(2)); B.append(F.softplus(s.box(f)).flatten(2)*.25)
        return torch.cat(C,2).transpose(1,2),torch.cat(B,2).transpose(1,2)   # [N,2000,2] [N,2000,4] ltrb 0..1
def centros():
    o=[]
    for n in(40,20):
        g=(torch.arange(n)+.5)/n; y,x=torch.meshgrid(g,g,indexing='ij'); o.append(torch.stack([x,y],-1).reshape(-1,2))
    return torch.cat(o)
