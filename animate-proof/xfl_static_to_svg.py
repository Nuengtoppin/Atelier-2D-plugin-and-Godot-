"""Strict diagnostic converter for a bounded, static XFL artwork subset.

This is NOT general native FLA support, a general XFL reader, or an animation importer.
Input is uncompressed DOMDocument.xml or an ordinary XML ZIP FLA. Each layer needs an
explicit mapping NAME=STABLE_ID chosen by the author. Layer names/indexes
are not silently used as identity. The output is a new SVG copy only.
"""
import argparse
from decimal import Decimal, InvalidOperation
from pathlib import Path
import re
import zipfile
import xml.etree.ElementTree as ET
from xfl_audit import tag, children, LIMIT

NUMBER = r"[-+]?(?:\d+(?:\.\d*)?|\.\d+)"
TOKEN = re.compile(r"[!|\[]|"+NUMBER)
ID = re.compile(r"[A-Za-z_][A-Za-z0-9_.-]*\Z")
HEX = re.compile(r"#[0-9a-fA-F]{6}\Z")

def refuse(reason):
    raise ValueError(reason)

def only(node, attrs):
    unknown=set(node.attrib)-set(attrs)
    if unknown:
        refuse(f"{tag(node)}: unsupported attributes {sorted(unknown)}")

def one(node, name, optional=False):
    found=children(node,name)
    if optional and len(found)==0:return None
    if len(found)!=1:refuse(f"{tag(node)}: expected one {name}")
    return found[0]

def realize_number(x, divide=1):
    try:v=Decimal(x)/Decimal(divide)
    except (InvalidOperation,ValueError):refuse(f"Invalid coordinate {x!r}")
    if not v.is_finite() or abs(v)>10000000:refuse("Coordinate outside bounded range")
    return format(v.normalize(),"f")

def edges_to_path(source, filled):
    if not source or len(source)>1000000:refuse("Empty/oversize edge stream")
    # Token coverage is mandatory. Unknown hexadecimal/cubic/selection
    # flags are rejected, not silently removed.
    tokens=TOKEN.findall(source)
    if re.sub(r"\s+","",source)!="".join(tokens):
        refuse("Unsupported XFL edge syntax; only decimal !, |, [ records are supported.")
    cursor=0
    start=last=None
    path=[]
    while cursor<len(tokens):
        op=tokens[cursor]; cursor+=1
        n={"!":2,"|":2,"[":4}.get(op)
        if n is None or cursor+n>len(tokens):refuse("Malformed edge record")
        vals=tokens[cursor:cursor+n]; cursor+=n
        if any(not re.fullmatch(NUMBER,v) for v in vals):refuse("Malformed coordinate tuple")
        p=tuple(realize_number(v,20) for v in vals)
        if op=="!":
            if last is None:
                start=last=p
                path.extend(["M",*p])
            elif p!=last:
                refuse("Non-contiguous edge/subpath; cannot infer fill/outline association.")
        elif last is None:refuse("Edge does not begin with move")
        else:
            path.extend(["L" if op=="|" else "Q",*p]);last=p[-2:]
    if len(path)<6:refuse("Empty path")
    if last==start:path.append("Z")
    elif filled:refuse("Filled shape has an open edge boundary.")
    return " ".join(path)

def paint(color):
    if tag(color)!="SolidColor" or len(color):refuse("Only flat SolidColor paint supported")
    only(color,["color","alpha"])
    col=color.get("color","#000000")
    if not HEX.fullmatch(col):refuse("Invalid solid color")
    alpha=Decimal(realize_number(color.get("alpha","1")))
    if not 0<=alpha<=1:refuse("Invalid alpha")
    return col,str(alpha)

def shape_attrs(s):
    only(s,[])
    if {tag(c) for c in s}-{"fills","strokes","edges"}:
        refuse("Shape transform or nested metadata not supported yet.")
    fd=one(s,"fills",True)
    sd=one(s,"strokes",True)
    edge_container=one(s,"edges")
    if len(edge_container)!=1 or tag(edge_container[0])!="Edge":
        refuse("Multiple edge records: explicit contour reconstruction is not supported.")
    e=edge_container[0]
    only(e,["fillStyle0","fillStyle1","strokeStyle","edges"])
    left=e.get("fillStyle0","0"); right=e.get("fillStyle1","0")
    if left!="0":refuse("Left-side or dual-side fill needs explicit orientation/region reconstruction.")
    attrs={"fill":"none","stroke":"none"}
    if right!="0":
        if fd is None or len(fd)!=1 or tag(fd[0])!="FillStyle" or fd[0].get("index")!=right or len(fd[0])!=1:
            refuse("Fill index does not identify one flat paint.")
        only(fd[0],["index"])
        attrs["fill"],attrs["fill-opacity"]=paint(fd[0][0])
    elif fd is not None and len(fd):refuse("Unused/multiple fills not supported")
    st=e.get("strokeStyle","0")
    if st!="0":
        if sd is None or len(sd)!=1 or tag(sd[0])!="StrokeStyle" or sd[0].get("index")!=st or len(sd[0])!=1:
            refuse("Stroke index does not identify one solid stroke.")
        only(sd[0],["index"])
        solid=sd[0][0]
        if tag(solid)!="SolidStroke":refuse("Only SolidStroke supported")
        only(solid,["weight","scaleMode","caps","joints","miterLimit","pixelHinting"])
        if solid.get("scaleMode","normal")!="normal" or solid.get("pixelHinting","false")!="false":
            refuse("Nonstandard stroke scaling or pixel hinting cannot be mapped.")
        width=realize_number(solid.get("weight","1"))
        if Decimal(width)<=0:refuse("Hairline/zero width stroke not supported")
        fc=one(solid,"fill")
        if len(fc)!=1:refuse("Only solid line color supported")
        attrs["stroke"],attrs["stroke-opacity"]=paint(fc[0])
        cap=solid.get("caps","round")
        join=solid.get("joints","round")
        if cap not in ("round","square","none") or join not in ("round","bevel","miter"):
            refuse("Unsupported stroke cap/join")
        attrs.update({"stroke-width":width,"stroke-linecap":"butt" if cap=="none" else cap,"stroke-linejoin":join})
        if "miterLimit" in solid.attrib:attrs["stroke-miterlimit"]=realize_number(solid.attrib["miterLimit"])
    elif sd is not None and len(sd):refuse("Unused/multiple strokes not supported")
    if attrs["fill"]=="none" and attrs["stroke"]=="none":refuse("No paint")
    attrs["d"]=edges_to_path(e.get("edges",""),attrs["fill"]!="none")
    return attrs

def convert(path, mapping):
    path=Path(path)
    if path.is_file() and path.suffix.lower()==".fla":
        # Ordinary XML ZIP only: no unpacking, password, external files,
        # or fallback for legacy/proprietary containers.
        try:
            with zipfile.ZipFile(path) as z:
                entries=[x for x in z.infolist() if x.filename=="DOMDocument.xml"]
                if len(entries)!=1:refuse("Expected exactly one top-level DOMDocument.xml in ordinary FLA archive")
                info=entries[0]
                if info.flag_bits&1 or info.file_size>LIMIT:refuse("Encrypted/oversize main XML")
                b=z.read(info)
        except (zipfile.BadZipFile,RuntimeError,NotImplementedError):
            refuse("Not an ordinary XML ZIP FLA; Save As uncompressed XFL first")
    else:
        if path.is_file():
            if path.name!="DOMDocument.xml" and path.suffix.lower()!=".xfl":refuse("Select DOMDocument.xml or an XFL marker")
            path=path.parent
        doc=path/"DOMDocument.xml"
        if not doc.is_file():refuse("DOMDocument.xml missing")
        if doc.stat().st_size>LIMIT:refuse("Main XML exceeds size limit")
        b=doc.read_bytes()
    if re.search(br"<!\s*(DOCTYPE|ENTITY)",b,re.I) or b"\x00" in b:refuse("Only ordinary UTF-8 XML without custom entities accepted")
    tree=ET.fromstring(b)
    if tag(tree)!="DOMDocument":refuse("Expected DOMDocument")
    tc=one(tree,"timelines")
    if len(tc)!=1 or tag(tc[0])!="DOMTimeline":refuse("Multiple scenes unsupported")
    # Do not silently flatten assets/actions.
    for name in ("media","symbols","scripts"):
        node=one(tree,name,True)
        if node is not None and len(node):refuse(f"{name} contents not supported")
    width=realize_number(tree.get("width","550"));height=realize_number(tree.get("height","400"))
    if Decimal(width)<=0 or Decimal(height)<=0:refuse("Invalid stage dimensions")
    svg=ET.Element("svg",{"xmlns":"http://www.w3.org/2000/svg","xmlns:inkscape":"http://www.inkscape.org/namespaces/inkscape","width":width,"height":height,"viewBox":f"0 0 {width} {height}"})
    if len(set(mapping.values()))!=len(mapping) or any(not ID.fullmatch(x) for x in mapping.values()):
        refuse("Stable IDs must be unique valid XML names")
    if set(mapping.values()) & {x+"__shape" for x in mapping.values()}:refuse("ID namespace collision")
    lc=one(tc[0],"layers")
    seen=set()
    # XFL topmost layer first, SVG topmost last.
    for layer in reversed(list(lc)):
        if tag(layer)!="DOMLayer":refuse("Unsupported layer node")
        name=layer.get("name","")
        if not name or name in seen:refuse("Unnamed/duplicate layer; cannot map identities reliably.")
        if layer.get("layerType","normal")!="normal" or layer.get("parentLayerIndex") is not None:
            refuse(f"{name}: masks, guides, nested groups not supported")
        for key in ("blendMode","layerDepth","animationFrameOffset"):
            if key in layer.attrib and layer.attrib[key] not in ("0","normal"):refuse(f"{name}: unsupported {key}")
        if name not in mapping:refuse(f"{name}: explicit stable ID required (--layer {name}=YOUR_ID)")
        seen.add(name)
        fc=one(layer,"frames")
        if len(fc)!=1 or tag(fc[0])!="DOMFrame" or fc[0].get("index","0")!="0" or fc[0].get("duration","1")!="1" or fc[0].get("tweenType","none")!="none":
            refuse(f"{name}: only a single static frame is supported")
        ec=one(fc[0],"elements")
        if len(ec)!=1 or tag(ec[0])!="DOMShape":refuse(f"{name}: exactly one plain drawing per layer required")
        g=ET.SubElement(svg,"g",{"id":mapping[name],"inkscape:label":name})
        if layer.get("visible","true")=="false":g.set("display","none")
        a=shape_attrs(ec[0])
        a.update({"id":mapping[name]+"__shape","inkscape:label":name})
        ET.SubElement(g,"path",a)
    if seen!=set(mapping):refuse("Mapping contains names absent from the source")
    if not seen:refuse("No artwork")
    ET.indent(svg)
    return ET.tostring(svg,encoding="utf-8",xml_declaration=True)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path")
    parser.add_argument("output",nargs="?")
    parser.add_argument("--dry-run",action="store_true",help="Validate and print mapping without writing")
    parser.add_argument("--layer",action="append",default=[],metavar="NAME=STABLE_ID")
    args=parser.parse_args()
    try:
        pairs=[x.rsplit("=",1) for x in args.layer]
        if any(len(x)!=2 or not x[0] for x in pairs):refuse("Invalid --layer NAME=STABLE_ID")
        mapping=dict(pairs)
        if len(mapping)!=len(pairs):refuse("Duplicate --layer name")
        data=convert(args.path,mapping)
        if args.dry_run:
            print("Validated explicit mapping:",mapping)
            print(f"Would emit {len(data)} bytes; wrote nothing.")
            return
        if not args.output:refuse("Output filename is required unless --dry-run is set")
        output=Path(args.output)
        if output.suffix.lower()!=".svg":refuse("Output filename must end in .svg")
        with output.open("xb") as f:f.write(data)
        print(f"Converted {len(mapping)} explicitly mapped static XFL layers to {output}")
    except (ValueError,OSError,ET.ParseError,InvalidOperation) as ex:parser.exit(2,f"XFL conversion refused: {ex}\n")
if __name__=="__main__":main()
