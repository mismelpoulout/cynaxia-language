# -*- coding: utf-8 -*-
import re
from PIL import Image, ImageDraw, ImageFont
W,H=1280,720
BG=(18,22,30); FG=(235,238,245); DIM=(150,160,178); ACC=(78,205,196); ACC2=(255,184,77)
def F(sz,bold=False): return ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',sz,index=1 if bold else 0)
def M(sz): return ImageFont.truetype('/System/Library/Fonts/Menlo.ttc',sz)
import os
HERE=os.path.dirname(os.path.abspath(__file__))
SCREEN=os.path.join(HERE,'../../docs/media/editor.png')
LOGO=os.path.join(HERE,'../../docs/media/logo.png')

def base(title,n,total):
    im=Image.new('RGB',(W,H),BG); d=ImageDraw.Draw(im)
    d.rectangle([0,0,W,6],fill=ACC)
    d.text((64,52),title,font=F(46,True),fill=FG)
    d.text((64,H-44),'CYN · Cynaxia Engine · MIT',font=F(18),fill=DIM)
    d.text((W-64-80,H-44),f'{n}/{total}',font=F(18),fill=DIM)
    return im,d

def bullets(d,items,x=64,y=150,size=30,gap=22,width=W-128):
    for it in items:
        d.ellipse([x,y+13,x+12,y+25],fill=ACC)
        lines=wrap(d,it,F(size),width-40)
        for ln in lines:
            d.text((x+32,y),ln,font=F(size),fill=FG); y+=size+10
        y+=gap
    return y
def wrap(d,text,font,maxw):
    out=[];cur=''
    for w in text.split():
        t=(cur+' '+w).strip()
        if d.textlength(t,font=font)<=maxw: cur=t
        else: out.append(cur);cur=w
    if cur: out.append(cur)
    return out

KW=r'\b(?:class|extends|func|var|let|const|if|else|for|in|return|new|self|true|false|null)\b'
def code(d,src,x,y,size=26,box=None):
    f=M(size); lh=size+10
    lines=src.split('\n')
    if box: d.rounded_rectangle([x-20,y-16,x+box[0],y+len(lines)*lh+8],radius=14,fill=(28,34,46))
    for ln in lines:
        cx=x
        for tok in re.split(r'(//.*$|"[^"]*"|\b\d+(?:\.\d+)?\b|'+KW+')',ln):
            if not tok: continue
            col=FG
            if tok.startswith('//'): col=(110,125,145)
            elif tok.startswith('"'): col=(152,214,128)
            elif re.fullmatch(KW,tok): col=ACC2
            elif re.fullmatch(r'\d+(\.\d+)?',tok): col=(130,170,255)
            d.text((cx,y),tok,font=f,fill=col); cx+=d.textlength(tok,font=f)
        y+=lh

TOTAL=10
slides=[]
# 1 portada
im=Image.new('RGB',(W,H),BG); d=ImageDraw.Draw(im); d.rectangle([0,0,W,6],fill=ACC)
try:
    lg=Image.open(LOGO).convert('RGBA'); lg.thumbnail((220,220)); im.paste(lg,(W//2-lg.width//2,90),lg)
except Exception: pass
d.text((W//2,360),'CYN',font=F(120,True),fill=ACC,anchor='mm')
d.text((W//2,455),'El lenguaje de scripting de Cynaxia Engine',font=F(40),fill=FG,anchor='mm')
d.text((W//2,525),'Video tutorial inicial · Código abierto (MIT)',font=F(28),fill=DIM,anchor='mm')
d.text((W//2,640),'github.com/mismelpoulout/cynaxia-language',font=M(24),fill=ACC2,anchor='mm')
slides.append(im)
# 2 qué es
im,d=base('¿Qué es CYN?',2,TOTAL)
bullets(d,['Un lenguaje de programación pequeño, pensado para escribir la lógica de videojuegos 2D.','Orientado a objetos, con sintaxis de llaves y tipado opcional.','Es el lenguaje de Cynaxia Engine: un motor 2D para macOS e iOS hecho con Swift y Metal.','Es un lenguaje abierto: lo define una especificación, no depende de Swift.','Los archivos terminan en .cyn'],y=170)
slides.append(im)
# 3 cómo surgió
im,d=base('¿Cómo surgió?',3,TOTAL)
steps=[('11 dic 2026','Primer commit: el lenguaje CYN, el núcleo del motor y la herramienta cyn.'),
('Después','Plantilla CYN Adventure, editor visual y render Metal.'),
('UMBRA','Un juego completo escrito en CYN para ponerlo a prueba.'),
('Hoy','Especificación abierta, implementación de referencia en Swift, suite de conformidad, extensión de VS Code y documentación.')]
y=160
for a,b in steps:
    d.rounded_rectangle([64,y,300,y+80],radius=14,fill=(28,34,46)); d.text((182,y+40),a,font=F(28,True),fill=ACC2,anchor='mm')
    for i,ln in enumerate(wrap(d,b,F(28),W-64-340-30)): d.text((330,y+6+i*34),ln,font=F(28),fill=FG)
    y+=122
slides.append(im)
# 4 para qué sirve
im,d=base('¿Para qué sirve?',4,TOTAL)
bullets(d,['Definir el comportamiento de cada entidad: jugador, enemigos, monedas, puertas, interfaces.','Reaccionar a eventos del juego: entrar en una zona, chocar, pulsar un botón.','Controlar la cámara, el audio, las escenas, la iluminación y los datos guardados.','Probar la lógica con pruebas automáticas, sin abrir el juego.'],y=170,size=30)
slides.append(im)
# 5 cómo funciona
im,d=base('¿Cómo funciona?',5,TOTAL)
boxes=['Texto\n.cyn','Lexer','Parser','Checker','Intérprete']
sub=['tu código','separa en\npalabras','construye el\nárbol','avisa errores\nantes de ejecutar','ejecuta el\nscript']
bw=200; gap=45; x=64; y=230
for i,(b,s) in enumerate(zip(boxes,sub)):
    d.rounded_rectangle([x,y,x+bw,y+110],radius=16,fill=(28,34,46),outline=ACC,width=3)
    for j,ln in enumerate(b.split('\n')): d.text((x+bw/2,y+55+(j-(len(b.split('\n'))-1)/2)*38),ln,font=F(32,True),fill=FG,anchor='mm')
    for j,ln in enumerate(s.split('\n')): d.text((x+bw/2,y+150+j*30),ln,font=F(22),fill=DIM,anchor='mm')
    if i<len(boxes)-1:
        cx=x+bw+gap/2; d.polygon([(cx-10,y+40),(cx+10,y+55),(cx-10,y+70)],fill=ACC2)
    x+=bw+gap
d.text((64,470),'Todo esto vive en una librería Swift sin dependencias.',font=F(30),fill=FG)
d.text((64,520),'El motor le añade módulos propios: Input, Scene, Audio, Physics, Camera…',font=F(30),fill=FG)
d.text((64,570),'Límites de seguridad evitan que un bucle infinito congele el juego.',font=F(30),fill=FG)
slides.append(im)
# 6 código
im,d=base('Un script es una clase',6,TOTAL)
code(d,'''class Player extends Character2D {
    var speed: Float = 190.0
    var jumpForce: Float = 420.0

    func onUpdate(delta: Float) {
        velocity.x = Input.axis("left", "right") * speed
        if Input.pressed("jump") && isGrounded {
            velocity.y = -jumpForce
        }
        moveAndSlide(delta)
    }
}''',84,150,size=27,box=(1060,))
d.text((64,615),'El motor llama a onReady, onUpdate, onTriggerEnter y onCollisionEnter.',font=F(26),fill=ACC)
slides.append(im)
# 7 captura del editor
im,d=base('Dentro del editor',7,TOTAL)
try:
    s=Image.open(SCREEN).convert('RGB'); s.thumbnail((W-128,H-200)); im.paste(s,((W-s.width)//2,140))
except Exception as e: print('no screen',e)
slides.append(im)
# 8 herramientas
im,d=base('Herramientas',8,TOTAL)
bullets(d,['cyn: ejecuta, comprueba y formatea scripts; valida y prueba proyectos.','Editor de Cynaxia Engine: botón Ejecutar para probar el juego.','Extensión de VS Code: errores en vivo, autocompletado y ayuda.','Implementación de referencia en Swift; otras implementaciones son posibles.'],y=170)
d.text((64,600),'cyn run hola.cyn      cyn check juego.cyn      cyn test MiJuego',font=M(26),fill=ACC2)
slides.append(im)
# 9 open source
im,d=base('Código abierto',9,TOTAL)
bullets(d,['Licencia MIT: puedes usarlo, modificarlo y distribuirlo, incluso en proyectos comerciales, conservando el aviso de copyright.','Autoría: Copyright © 2026 mismelpoulout.','Lenguaje y extensión de VS Code: github.com/mismelpoulout/cynaxia-language','Motor y editor: github.com/mismelpoulout/cynaxia-engine','Se aceptan issues y contribuciones; cualquiera puede crear su propia implementación.'],y=150,size=28,gap=16)
slides.append(im)
# 10 siguientes pasos
im,d=base('Siguientes pasos',10,TOTAL)
bullets(d,['Sigue el tutorial: tu primer juego en CYN.','Lee la guía del lenguaje y la biblioteca estándar.','Consulta la API del motor y los códigos de error.','¿Otra plataforma? Lee la especificación y usa la suite de conformidad.','Todo está en la carpeta docs del repositorio.'],y=170)
d.text((64,600),'github.com/mismelpoulout/cynaxia-language/tree/main/docs',font=M(26),fill=ACC2)
slides.append(im)
for i,s in enumerate(slides,1): s.save(f'slide{i:02d}.png')
print(len(slides))
