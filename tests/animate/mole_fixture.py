"""Synthetic XML test document for the Atelier importer, not an Adobe-authored file."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import math
def shape(edges,col):
    return f'<DOMShape><fills><FillStyle index="1"><SolidColor color="#{col}"/></FillStyle></fills><edges><Edge fillStyle1="1" edges="{edges}"/></edges></DOMShape>'
def pt(x,y):return f'{round(x*20)} {round(y*20)}'
def oval(x,y,a,b,c):
    edge='!'+pt(x+a,y)
    for i in range(8):
        t=(2*i+1)*math.pi/8
        u=(i+1)*math.pi/4
        edge+='['+pt(x+a*math.cos(t)/math.cos(math.pi/8),y+b*math.sin(t)/math.cos(math.pi/8))+' '+pt(x+a*math.cos(u),y+b*math.sin(u))
    return shape(edge,c)
def poly(ps,c):return shape('!'+'|'.join(pt(*p) for p in ps+[ps[0]]),c)
def inst(name,x,y,k='graphic',first=0):
    return f'<DOMSymbolInstance libraryItemName="{name}" symbolType="{k}" firstFrame="{first}" loop="loop"><matrix><Matrix tx="{x}" ty="{y}"/></matrix></DOMSymbolInstance>'
def key(x,d,s,t=''):return f'<DOMFrame index="{x}" duration="{d}" name="{t}"><elements>{s}</elements></DOMFrame>'
def layer(name,s,attrs=''):return f'<DOMLayer name="{name}" {attrs}><frames>{s}</frames></DOMLayer>'
def tl(name,s):return f'<DOMTimeline name="{name}"><layers>{s}</layers></DOMTimeline>'
def sym(name,s,k='graphic'):return f'<DOMSymbolItem name="{name}" symbolType="{k}"><timeline>{tl(name,s)}</timeline></DOMSymbolItem>'
ink='182132'
white='fff2d6'
yellow='ffbd45'
cyan='7ce3d6'
eye=oval(0,0,33,35,ink)+oval(0,0,27,29,cyan)+oval(0,0,24,26,'305169')
pupil=oval(0,0,15,19,ink)+oval(-5,-7,6,6,white)+oval(6,5,3,3,white)
shut=oval(0,2,17,3,ink)
symbols={}
symbols['Eye']=sym('Eye',layer('Зрачок',key(0,18,pupil)+key(18,3,shut)+key(21,27,pupil))+layer('Оправа',key(0,48,eye)))
symbols['Lamp']=sym('Lamp',layer('Свет',key(0,8,oval(0,0,14,14,white))+key(8,4,oval(0,0,14,14,yellow))),'movie clip')
symbols['Glasses']=sym('Glasses',layer('Глаза',key(0,48,inst('Eye',-39,0)+inst('Eye',39,0)))+layer('Мостик',key(0,48,oval(0,0,70,7,ink))))
face=oval(0,15,110,102,ink)+oval(0,15,104,96,'554359')+oval(0,49,85,58,'c88976')+oval(0,56,70,52,'f4be90')+oval(0,65,21,12,ink)+oval(0,59,25,11,'f4be90')
for x in [-1,1]:
    face+=oval(x*24,47,37,22,'ffdfaf')
    for j in range(3):face+=oval(x*(35+j*6),44+(j%2)*7,2,2,'985469')
face+=oval(0,35,23,16,ink)+oval(0,33,20,13,'ee7777')+oval(-6,29,7,4,'ffb397')
hat=oval(0,-54,99,83,ink)+oval(0,-54,93,77,'ed7739')+oval(-5,-62,86,67,yellow)+oval(0,-92,25,42,'ed8537')+oval(0,-50,118,20,ink)+oval(0,-53,113,16,'ff9c36')+oval(0,-58,109,12,'ffd260')+oval(0,-80,28,28,ink)+oval(0,-80,22,22,'547386')+oval(0,-80,18,18,ink)
stars=''
for x,y,a in [(-158,-67,12),(140,-132,8),(165,23,14),(-145,60,7)]:
    stars+=poly([(x,y-a),(x+a*.28,y-a*.26),(x+a,y),(x+a*.28,y+a*.26),(x,y+a),(x-a*.28,y+a*.26),(x-a,y),(x-a*.28,y-a*.26)],yellow)
def at(s):return '<DOMGroup><matrix><Matrix tx="320" ty="200"/></matrix><members>'+s+'</members></DOMGroup>'
layers=layer('Искры',key(0,12,at(stars),'Свет')+key(12,12,'')+key(24,12,at(stars),'Свет')+key(36,12,''))+layer('Фонарь',key(0,48,inst('Lamp',320,120,'movie clip')))+layer('Очки',key(0,48,inst('Glasses',320,203)))+layer('Крот','','layerType="folder"')+layer('Каска',key(0,48,at(hat)),'parentLayerIndex="3"')+layer('Мордочка',key(0,48,at(face)),'parentLayerIndex="3"')+layer('Знак',key(0,48,oval(320,180,167,167,'16394b')+oval(320,180,162,162,'246475')+oval(320,180,157,157,'19485e')))
doc='<DOMDocument width="640" height="360" frameRate="24"><symbols>'+''.join(f'<Include href="{k}.xml"/>' for k in symbols)+'</symbols><timelines>'+tl('Слепой крот',layers)+'</timelines></DOMDocument>'
with ZipFile(Path(__file__).with_name('MoleTest.fla'),'w',ZIP_DEFLATED) as z:
    z.writestr('DOMDocument.xml',doc)
    for k,v in symbols.items():z.writestr('LIBRARY/'+k+'.xml',v)
