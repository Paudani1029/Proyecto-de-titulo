import sys,numpy as np,torch,onnx,onnxruntime as ort
from onnx import compose,helper,TensorProto as TP,numpy_helper as nh
from cabeza import *
M='base.onnx'
T=['/modelo/model/encoder/pan_blocks.0/conv4/activation/Mul_output_0','/modelo/model/encoder/pan_blocks.1/conv4/activation/Mul_output_0','/modelo/model/backbone/model/encoder/stages.3/blocks.0/aggregation/aggregation.1/lab/Add_output_0']
H=Cabeza(); H.load_state_dict(torch.load(sys.argv[2] if len(sys.argv)>2 else 'cab.pt')); H.eval(); P=centros()
E=[torch.tensor(v) for v in np.load('escalas.npz').values()]
K=[float(1/(e.mean()*40)) for e in E]
class W(torch.nn.Module):
    def __init__(s):
        super().__init__(); s.h=H; s.register_buffer('p',P)
        for i,e in enumerate(E): s.register_buffer(f'e{i}',e.float()[None,:,None,None])
    def forward(s,a,b,c):
        # igual que en el entrenamiento: las caracteristicas se guardaron en int8
        q=lambda z,e: torch.round(z/e).clamp(-127,127)*e
        x,d=s.h(q(a,s.e0)*K[0],q(b,s.e1)*K[1],q(c,s.e2)*K[2]); return (torch.cat([s.p-d[...,:2],s.p+d[...,2:]],-1)*640).clamp(0,640),x.sigmoid().transpose(1,2)
torch.onnx.export(W(),(torch.zeros(1,256,40,40),torch.zeros(1,256,20,20),torch.zeros(1,1024,20,20)),'cab.onnx',input_names=['a','b','c'],output_names=['cj','pj'],opset_version=17,dynamo=False)
m=onnx.load(M); h=compose.add_prefix(onnx.load('cab.onnx'),'lumina/'); mp=dict(zip(['lumina/a','lumina/b','lumina/c'],T))
for n in h.graph.node:
    for i,x in enumerate(n.input):
        if x in mp: n.input[i]=mp[x]
g=m.graph; ren=dict(cajas='cajas365',puntajes='puntajes365',clases='clases365')
for n in g.node:
    for L in(n.input,n.output):
        for i,x in enumerate(L):
            if x in ren: L[i]=ren[x]
g.node.extend(h.graph.node); g.initializer.extend(h.graph.initializer)
def k(n,a): g.initializer.append(nh.from_array(np.array(a),n))
k('l_max',np.array([10],np.int64));k('l_iou',np.array([.5],np.float32));k('l_min',np.array([.3],np.float32));k('l_1',np.array([1],np.int64));k('l_2',np.array([2],np.int64));k('l_ax',np.array([0],np.int64));k('l_365',np.array(365,np.int64))
k('l_sc',np.array([1,-1],np.int64)); k('l_caja',np.array([0,2],np.int64))
N=helper.make_node
g.node.extend([N('NonMaxSuppression',['lumina/cj','lumina/pj','l_max','l_iou','l_min'],['l_sel']),
 N('Gather',['l_sel','l_1'],['l_c'],axis=1),N('Gather',['l_sel','l_caja'],['l_bi'],axis=1),
 N('GatherND',['lumina/cj','l_bi'],['l_cj']),N('GatherND',['lumina/pj','l_sel'],['l_pj']),
 N('Add',['l_c','l_365'],['l_cl']),N('Reshape',['l_cl','l_sc'],['l_cl1']),N('Reshape',['l_pj','l_sc'],['l_pj1']),N('Unsqueeze',['l_cj','l_ax'],['l_cj1']),
 N('Concat',['cajas365','l_cj1'],['cajas'],axis=1),N('Concat',['puntajes365','l_pj1'],['puntajes'],axis=1),N('Concat',['clases365','l_cl1'],['clases'],axis=1)])
del g.output[:]
V=helper.make_tensor_value_info
g.output.extend([V('cajas',TP.FLOAT,[1,'n',4]),V('puntajes',TP.FLOAT,[1,'n']),V('clases',TP.INT64,[1,'n'])])
del g.value_info[:]
onnx.checker.check_model(m); onnx.save(m,sys.argv[1]); print('ok',m.ir_version)
