import numpy as np, glob, os, json
from PIL import Image
R='/home/claude/aurea/Aurae/Resources'; os.makedirs(R+'/Bottles',exist_ok=True)
D=lambda p: np.asarray(Image.open(p).convert('RGBA')).astype(np.float32)/255
tot=0
def sv(a,n):
    global tot; p=f'{R}/Bottles/{n}.webp'; Image.fromarray((np.clip(a,0,1)*255+.5).astype('uint8'),'RGB').save(p,lossless=True,quality=80,method=5); tot+=os.path.getsize(p)
for s in 'column square round faceted tall shoulder'.split():
    fr=[0] if s=='tall' else list(range(0,29,4)); L=[]
    for g in fr:
        w,k=D(f'r/{s}_w_{g:02d}.png'),D(f'r/{s}_k_{g:02d}.png'); W=w[...,:3].mean(2)*w[...,3]; K=k[...,:3].mean(2)*k[...,3]; L.append((K,np.clip(W-K,0,1),np.maximum(w[...,3],k[...,3])))
    gain=.96/np.percentile(np.concatenate([d[d>.05] for _,d,_ in L]),97); print(s,'gain',round(gain,2))
    for i,(K,d,a) in enumerate(L):
        a=np.where(a<.012,0,a); sv(np.dstack([K*(a>0),np.minimum(d*gain,1-K*.6)*(a>0),a]),f'body-{s}-{i}')
for s in 'block sphere cylinder faceted stone'.split():
    for i,g in enumerate(range(0,29,4) if s in('block','faceted') else [0]):
        c=D(f'r/cap{s}_{g:02d}.png'); a=c[...,3]; sv(np.dstack([c[...,:3].mean(2)*(a>0),a*0,a]),f'cap-{s}-{i}')
print('bottles MB',tot/1e6)
if os.path.exists('n/leather.png'):
    for p in glob.glob('n/*.png'):
        n=os.path.basename(p)[:-4]; im=Image.open(p).convert('RGBA'); b=im.getchannel('A').point(lambda v:255 if v>12 else 0).getbbox(); im=im.crop(b); k=300/max(im.size); im=im.resize((round(im.width*k),round(im.height*k)),3)
        o=Image.new('RGBA',(312,312)); o.paste(im,((312-im.width)//2,(312-im.height)//2)); d=f'{R}/Assets.xcassets/art-{n}.imageset'; os.makedirs(d,exist_ok=True); o.save(d+'/a.png')
        json.dump({"images":[{"filename":"a.png","idiom":"universal"}],"info":{"author":"xcode","version":1}},open(d+'/Contents.json','w'))
