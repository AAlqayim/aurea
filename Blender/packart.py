import sys,os,glob
from PIL import Image
R='/home/claude/aurea/Aurae/Resources/Art'; os.makedirs(R,exist_ok=True); t=0
for d in sys.argv[1:]:
    for p in glob.glob(d+'/*.png'):
        im=Image.open(p).convert('RGBA'); b=im.getchannel('A').point(lambda v:255 if v>12 else 0).getbbox(); im=im.crop(b); k=min(1.15,320/max(im.size)); k=320/max(im.size); im=im.resize((round(im.width*k),round(im.height*k)),3)
        o=Image.new('RGBA',(332,332)); o.paste(im,((332-im.width)//2,(332-im.height)//2)); q=f'{R}/art-{os.path.basename(p)[:-4]}.webp'; o.save(q,quality=88,alpha_quality=95,method=6); 
print(len(os.listdir(R)),sum(os.path.getsize(f'{R}/{f}') for f in os.listdir(R))/1e6,'MB')
