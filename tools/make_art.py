"""Generate the original meshes and seamless facade atlas used by NEXUS CITY."""
import json
import math
import struct
from pathlib import Path
from PIL import Image, ImageDraw

DEST = Path(__file__).resolve().parents[1] / "game/assets"


def color(hexcode):
    channels = bytes.fromhex(hexcode.strip("#"))
    return tuple((c / 255 / 12.92 if c / 255 <= .04045 else ((c / 255 + .055) / 1.055) ** 2.4) for c in channels)


class Part:
    def __init__(self, name, pivot=(0, 0, 0)):
        self.name, self.pivot = name, pivot
        self.vertices, self.normals, self.colors = [], [], []

    def face(self, a, b, c, tint, center):
        u, v = ([q-p for p, q in zip(a, endpoint)] for endpoint in (b, c))
        n = [u[1]*v[2]-u[2]*v[1], u[2]*v[0]-u[0]*v[2], u[0]*v[1]-u[1]*v[0]]
        length = math.sqrt(sum(x*x for x in n))
        if length < 1e-7:
            return
        if sum(n[i]*(a[i]-center[i]) for i in range(3)) < 0:
            b, c, n = c, b, [-q for q in n]
        self.vertices.extend((a, b, c))
        self.normals.extend([tuple(x/length for x in n)]*3)
        self.colors.extend([color(tint)]*3)

    def shell(self, rings, tint):
        points = sum(rings, [])
        center = tuple(sum(p[i] for p in points)/len(points) for i in range(3))
        for bottom, top in zip(rings, rings[1:]):
            for i in range(len(top)):
                j = (i+1) % len(top)
                self.face(bottom[i], bottom[j], top[i], tint, center)
                self.face(bottom[j], top[j], top[i], tint, center)
        for cap in (rings[0], rings[-1]):
            for i in range(1, len(cap)-1):
                self.face(cap[0], cap[i], cap[i+1], tint, center)

    def loft(self, levels, tint, sides=10):
        self.shell([[(x+rx*math.cos(i*math.tau/sides), y, z+rz*math.sin(i*math.tau/sides))
                     for i in range(sides)] for y, rx, rz, x, z in levels], tint)

    def box(self, x, y, z, w, h, d, tint):
        self.shell([[(x+dx*w/2, y+dy*h/2, z+dz*d/2) for dx,dz in [(-1,-1),(1,-1),(1,1),(-1,1)]] for dy in (-1,1)], tint)


def write_glb(name, parts):
    doc = dict(asset=dict(version="2.0", generator="Nexus City mesh workshop"), scene=0,
               scenes=[dict(nodes=list(range(len(parts))))], nodes=[], meshes=[], buffers=[],
               bufferViews=[], accessors=[], materials=[dict(pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=.83))])
    binary = bytearray()
    for part in parts:
        attributes = {}
        for key, arr in zip(("POSITION","NORMAL","COLOR_0"), (part.vertices,part.normals,part.colors)):
            offset = len(binary)
            for point in arr:
                binary.extend(struct.pack("<3f", *point))
            index = len(doc["accessors"])
            doc["bufferViews"].append(dict(buffer=0, byteOffset=offset, byteLength=len(binary)-offset, target=34962))
            accessor = dict(bufferView=index,componentType=5126,count=len(arr),type="VEC3")
            if key == "POSITION":
                accessor.update(min=list(map(min,zip(*arr))), max=list(map(max,zip(*arr))))
            doc["accessors"].append(accessor)
            attributes[key] = index
        doc["nodes"].append(dict(name=part.name,mesh=len(doc["meshes"]),translation=list(part.pivot)))
        doc["meshes"].append(dict(name=part.name,primitives=[dict(attributes=attributes,material=0)]))
    doc["buffers"] = [dict(byteLength=len(binary))]
    header = json.dumps(doc,separators=(",",":")).encode()
    header += b" " * (-len(header)%4)
    (DEST/(name+".glb")).write_bytes(struct.pack("<4sII",b"glTF",2,28+len(header)+len(binary))+
        struct.pack("<I4s",len(header),b"JSON")+header+struct.pack("<I4s",len(binary),b"BIN\0")+binary)


def human(name, jacket, skin, hair, role):
    body = Part("Torso")
    parts = [body]
    def loft(p, rows, tint, n=10):
        p.loft([(y,a,b,0,z) for y,a,b,z in rows], tint,n)
    loft(body,[(.80,.17,.12,0),(.90,.21,.15,0),(1.27,.25,.145,0),(1.39,.18,.11,0)],jacket)
    loft(body,[(.81,.185,.13,0),(.86,.202,.15,0)],"273e4b")
    loft(body,[(1.32,.084,.08,0),(1.48,.092,.08,-.01)],skin)
    head = Part("Head",(0,1.43,0))
    parts.append(head)
    loft(head,[(1.42,.09,.085,-.02),(1.47,.133,.12,-.015),(1.61,.143,.13,0),(1.72,.115,.105,0)],skin)
    loft(head,[(1.61,.144,.131,.012),(1.70,.15,.14,.012),(1.76,.102,.10,.018)],hair)
    for x in (-.055,.055):
        head.box(x,1.565,-.119,.032,.016,.013,"28282d")
    if role in ("cop","rider"):
        loft(head,[(1.65,.16,.15,0),(1.73,.15,.14,0),(1.76,.10,.09,0)],"233f59" if role=="cop" else jacket)
        head.box(0,1.66,-.125,.23,.024,.13,"233f59")
    if role == "reader":
        loft(head,[(1.54,.151,.135,.035),(1.68,.157,.141,.028),(1.75,.119,.10,.03)],hair)
        head.box(0,1.58,.112,.20,.22,.10,hair)
        loft(body,[(.65,.235,.17,0),(.91,.20,.16,0),(1.28,.258,.158,0)],jacket)
        body.box(.07,1.27,-.143,.095,.27,.035,"edbb64")
    if role == "rail":
        loft(head,[(1.62,.15,.143,0),(1.68,.155,.15,.01),(1.79,.073,.08,.02)],"485366")
        loft(body,[(.88,.215,.157,0),(1.22,.252,.155,0),(1.30,.24,.144,0)],"a36945")
        body.box(0,1.15,-.158,.43,.037,.018,"f3d188")
    head.vertices = [(x,y-head.pivot[1],z) for x,y,z in head.vertices]
    body.box(-.105,1.25,-.132,.083,.052,.018,"ffdb93")
    if role=="rider":
        body.box(0,1.1,.155,.32,.36,.14,"d48c42")
        body.box(0,1.20,.23,.32,.045,.02,"ffe1a2")
    for sign, label in ((-1,"L"),(1,"R")):
        arm = Part("Arm"+label,(sign*.22,1.31,0))
        loft(arm,[(.03,.08,.087,0),(-.07,.09,.085,.01),(-.27,.065,.067,-.012)],jacket)
        loft(arm,[(-.23,.061,.065,-.01),(-.41,.055,.055,-.033),(-.47,.04,.05,-.04)],skin)
        leg = Part("Leg"+label,(sign*.103,.84,0))
        loft(leg,[(0,.10,.104,0),(-.34,.085,.089,-.01),(-.71,.06,.076,.015)],"334455")
        loft(leg,[(-.69,.067,.08,0),(-.75,.08,.13,-.037),(-.81,.077,.144,-.052)],"222d37",8)
        parts.extend((arm,leg))
    write_glb(name,parts)


def car(name,paint,style):
    body=Part("Coachwork")
    parts=[body]
    def profile(rows,tint):
        body.shell([[(-w*.91,lo,z),(-w,lo+.105,z),(-w*.94,hi,z),(w*.94,hi,z),(w,lo+.105,z),(w*.91,lo,z)]
                    for z,w,lo,hi in rows],tint)
    profile([(-2.27,.78,.34,.63),(-1.94,.98,.28,.82),(-.9,1,.27,.92),(1.30,1,.28,.90),(2.14,.91,.36,.8)],paint)
    rear_roof = 1.26 if style=="wagon" else .69
    profile([(-1.13,.83,.85,.93),(-.56,.76,.86,1.48),(rear_roof,.77,.86,1.49),(rear_roof+.76,.84,.84,.94)],"345568")
    profile([(-.57,.755,1.44,1.50),(-.40,.75,1.45,1.55),(rear_roof-.05,.75,1.45,1.54),(rear_roof+.08,.75,1.43,1.48)],paint)
    for sign in (-1,1):
        body.box(sign*.766,1.18,.10,.062,.58,.11,paint)
        body.box(sign*.92,.66,.1,.055,.043,2.1,"ffdb9f" if style=="taxi" else "c0cec6")
        body.box(sign*.98,1.05,-.73,.20,.11,.19,paint)
        body.box(sign*.53,.62,-2.24,.35,.12,.09,"ffebba")
        body.box(sign*.62,.65,2.12,.31,.13,.07,"ff5d50")
        for end in (-1,1):
            wheel=Part(("Front" if end<0 else "Rear")+("L" if sign<0 else "R"),(sign*.92,.40,end*1.46))
            def tire(width,radius,tint,x):
                wheel.shell([[(dx+x,radius*math.cos(i*math.tau/14),radius*math.sin(i*math.tau/14)) for i in range(14)] for dx in (-width/2,width/2)],tint)
            tire(.23,.39,"202b35",0)
            tire(.025,.235,"bdc6c2",sign*.122)
            tire(.028,.115,"566a72",sign*.14)
            parts.append(wheel)
    body.box(0,.43,-2.26,1.55,.10,.09,"33434a")
    body.box(0,.58,-2.275,.56,.095,.03,"253439")
    if style=="wagon":
        for x in (-.58,.58):
            body.box(x,1.57,.30,.048,.08,1.63,"435866")
    body.box(0,.52,2.146,.48,.17,.036,"dcc897")
    body.box(0,.44,2.14,1.59,.09,.08,"394c55")
    if style=="patrol":
        body.box(0,1.59,.05,.94,.07,.21,"273543")
        for x,tint in [(-.27,"52a9ff"),(.27,"ff5749")]:
            body.box(x,1.66,.05,.37,.09,.20,tint)
    if style=="taxi":
        body.box(0,1.63,.04,.52,.16,.25,"ffe199")
    write_glb(name,parts)


human("courier","e78750","bb795d","392f36","rider")
human("resident","528d88","825646","312c38","local")
human("worker","bd735c","dfb094","62505a","local")
human("officer","3d6279","b98165","303e47","cop")
human("reader","765879","825646","342b33","reader")
human("railworker","475e72","dfb094","69605d","rail")
car("caldera","cb614a","coupe")
car("taxi","e7ae4b","taxi")
car("patrol","638ca4","patrol")
car("estate","65a59e","wagon")
# A repeating two-bay, one-storey facade. The vertex tint identifies each district.
img=Image.new("RGB",(64,32),"#dddad0")
draw=ImageDraw.Draw(img)
draw.rectangle((0,0,63,3),fill="#b9b5ab")
for x in (4,35):
    draw.rectangle((x,7,x+23,24), fill="#71909a")
    draw.rectangle((x+2,8,x+10,21), fill="#7898a4")
    draw.polygon([(x+2,8),(x+9,8),(x+2,17)],fill="#a1bbc0")
    draw.rectangle((x,23,x+24,25),fill="#a6aba5")
    draw.line((x+12,7,x+12,23),fill="#d2cec1",width=2)
img.save(DEST/"facade.png")
