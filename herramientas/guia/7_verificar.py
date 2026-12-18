import sys
import glob,time,numpy as np,onnx,onnxruntime as ort,torch
from onnx import TensorProto,shape_inference
from PIL import Image
m=shape_inference.infer_shapes(onnx.load(sys.argv[1] if len(sys.argv)>1 else 'final.onnx'))
tipos={v.name:v.type.tensor_type.elem_type for v in list(m.graph.value_info)+list(m.graph.input)}
print('ops float64:',sorted({n.op_type for n in m.graph.node if any(tipos.get(t)==TensorProto.DOUBLE for t in list(n.input)+list(n.output))}))
print('ops nuevas:',sorted({n.op_type for n in m.graph.node if n.output[0].startswith(('lumina/','l_'))}))
o=ort.SessionOptions(); o.intra_op_num_threads=2
A=ort.InferenceSession('base.onnx',o); B=ort.InferenceSession(sys.argv[1] if len(sys.argv)>1 else 'final.onnx',o)
# 1) las 365 clases iguales; 2) la cabeza en ONNX = la de PyTorch (que fue la evaluada)
import sys; _a=sys.argv; sys.argv=['x']; from cabeza import *; from importlib import import_module; _e=import_module('4_entrenar'); abre,lote,cajas=_e.abre,_e.lote,_e.cajas # lote
H=Cabeza(); H.load_state_dict(torch.load('cab.pt')); H.eval()
T=ort.InferenceSession('tronco.onnx',o); E=list(np.load('escalas.npz').values())
fotos=sorted(glob.glob('fotos/*.jpg'))[::40]; ok=True; dif=0
for p in fotos+['negro']:
    x=np.zeros((1,640,640,3),np.uint8) if p=='negro' else np.asarray(Image.open(p).convert('RGB').resize((640,640)))[None]
    a=A.run(None,{'imagen':x}); b=B.run(None,{'imagen':x})
    ok&=all(np.array_equal(u,v[:,:300]) for u,v in zip(a,b))
    r=T.run(None,{'imagen':x}); q=[np.clip(np.round(z/e[None,:,None,None]),-127,127).astype(np.int8) for z,e in zip(r,E)]
    with torch.no_grad():
        s,_=H(*[torch.from_numpy(z).float()*torch.tensor(e)[None,:,None,None]/(float(e.mean())*40) for z,e in zip(q,E)])
    pt=s.sigmoid()[0].max(0).values.numpy()      # mejor puntaje por clase (PyTorch, entrada cuantizada)
    on=np.array([max([sc for sc,k in zip(b[1][0,300:],b[2][0,300:]) if k==c] or [0]) for c in (365,366)])
    dif=max(dif,np.abs(np.where(pt>=.3,pt,0)-np.where(on>=.3,on,0)).max())
    if p=='negro': print('negro -> extra',b[1].shape[1]-300)
print('365 iguales:',ok,'| dif. máx cabeza ONNX vs PyTorch (sin cuantizar vs cuantizado):',round(float(dif),3))
x=np.asarray(Image.open(fotos[0]).convert('RGB').resize((640,640)))[None]
for nom,S in(('actual',A),('nuevo',B)):
    S.run(None,{'imagen':x}); t=time.time()
    for _ in range(10): S.run(None,{'imagen':x})
    print(nom,'%.0f ms'%((time.time()-t)*100))
