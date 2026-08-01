#!/usr/bin/env python3
"""Generate honest source-driven layout contract diagrams.

These PNGs are NOT live QML screenshots and are watermarked accordingly. They verify
responsive geometry, required zones, labels, and state allocation without claiming
Qt/Quickshell rendering, font metrics, animation, blur, or backend integration.
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
from typing import Callable

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUT = ROOT / "docs/yesko-ui/evidence/task16-layout-contracts"
PAGES = ["Home", "Input", "Media", "Power", "Network & Security", "Maintenance", "Tools"]
VIEWPORTS = [(1024, 680, "compact"), (1360, 840, "preferred"), (1680, 980, "wide")]
THEMES = ["dark", "light"]
STATES = ["normal", "loading", "warning", "error"]

try:
    FONT_REGULAR = "/usr/share/fonts/TTF/DejaVuSans.ttf"
    FONT_BOLD = "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf"
except Exception:
    FONT_REGULAR = FONT_BOLD = None


def font(size: int, bold: bool = False) -> ImageFont.ImageFont:
    path = FONT_BOLD if bold else FONT_REGULAR
    try:
        return ImageFont.truetype(path, size=size)
    except Exception:
        return ImageFont.load_default()


def palette(theme: str) -> dict[str, tuple[int, int, int, int]]:
    if theme == "dark":
        return {
            "bg": (15, 18, 25, 255), "panel": (28, 33, 45, 245), "panel2": (38, 45, 60, 245),
            "text": (238, 242, 250, 255), "muted": (160, 169, 188, 255), "line": (83, 96, 122, 255),
            "accent": (121, 151, 255, 255), "success": (95, 211, 154, 255), "warning": (255, 200, 87, 255),
            "error": (255, 115, 125, 255), "watermark": (255, 255, 255, 55),
        }
    return {
        "bg": (238, 242, 249, 255), "panel": (255, 255, 255, 245), "panel2": (231, 237, 248, 245),
        "text": (24, 30, 42, 255), "muted": (91, 101, 122, 255), "line": (174, 185, 207, 255),
        "accent": (63, 92, 205, 255), "success": (22, 122, 75, 255), "warning": (138, 90, 0, 255),
        "error": (184, 44, 57, 255), "watermark": (0, 0, 0, 50),
    }


def state_colour(p: dict, state: str):
    return p["accent"] if state in ("normal", "loading") else p[state]


def rounded(draw: ImageDraw.ImageDraw, box, radius, fill, outline=None, width=1):
    draw.rounded_rectangle(box, radius=radius, fill=fill, outline=outline, width=width)


def text(draw, xy, value, p, size=14, bold=False, anchor=None, fill=None):
    draw.text(xy, value, font=font(size, bold), fill=fill or p["text"], anchor=anchor)


def fit_layout(w: int, h: int):
    compact = w < 1180
    sidebar = 80 if compact else min(280, max(220, round(w * 0.182)))
    header = 56 if compact else 64
    pad = 20 if compact else 32 if w < 1536 else 40
    max_content = 1240
    content_w = min(w - sidebar - pad * 2, max_content)
    content_x = sidebar + max(pad, (w - sidebar - content_w) // 2)
    content_y = header + (16 if compact else 24)
    content_h = h - content_y - (28 if compact else 40)
    return compact, sidebar, header, pad, (content_x, content_y, content_w, content_h)


def draw_shell(draw, w, h, page, theme, state):
    p = palette(theme)
    compact, sidebar, header, pad, content = fit_layout(w, h)
    draw.rectangle((0, 0, w, h), fill=p["bg"])
    draw.rectangle((0, 0, sidebar, h), fill=p["panel"])
    draw.line((sidebar, 0, sidebar, h), fill=p["line"], width=1)
    nav = ["Home", "Input", "Media", "Power", "Security", "Maintain", "Tools"]
    y = 82
    for label in nav:
        selected = page.startswith(label) or (label == "Security" and page.startswith("Network")) or (label == "Maintain" and page == "Maintenance")
        bx = 12 if compact else 16
        bw = sidebar - bx * 2
        rounded(draw, (bx, y, bx + bw, y + 52), 18, p["panel2"] if selected else p["panel"], p["accent"] if selected else None, 2 if selected else 1)
        cx = bx + bw // 2 if compact else bx + 24
        draw.ellipse((cx - 9, y + 17, cx + 9, y + 35), fill=p["accent"] if selected else p["muted"])
        if not compact:
            text(draw, (bx + 48, y + 26), label, p, 13, selected, anchor="lm")
        y += 60
    text(draw, (content[0], 20), page, p, 27 if not compact else 22, True)
    text(draw, (content[0], 52), {"normal":"Ready", "loading":"Checking…", "warning":"Needs attention", "error":"Action needed"}[state], p, 13, fill=state_colour(p, state))
    # Task pill and controls
    rounded(draw, (w - 250, 14, w - 86, 52), 19, p["panel2"], state_colour(p, state), 1)
    text(draw, (w - 168, 33), "↻ 4/6" if state == "loading" else "✓ Ready" if state == "normal" else "! Review", p, 13, True, anchor="mm")
    rounded(draw, (w - 74, 14, w - 34, 54), 14, p["panel2"], p["line"], 1)
    text(draw, (w - 54, 34), "×", p, 19, anchor="mm")
    return p, compact, content


def panel(draw, box, p, title=None, accent=None):
    rounded(draw, box, 22, p["panel"], accent or p["line"], 1)
    if title:
        text(draw, (box[0] + 18, box[1] + 17), title, p, 15, True)


def draw_core(draw, box, p, state):
    x, y, ww, hh = box
    cx, cy = x + ww * .48, y + hh * .52
    radius = min(110, ww * .18, hh * .24)
    c = state_colour(p, state)
    draw.ellipse((cx-radius*1.45, cy-radius*1.45, cx+radius*1.45, cy+radius*1.45), outline=tuple((*c[:3],100)), width=3)
    draw.ellipse((cx-radius, cy-radius, cx+radius, cy+radius), fill=p["panel2"], outline=c, width=4)
    draw.ellipse((cx-radius*.62, cy-radius*.62, cx+radius*.62, cy+radius*.62), fill=tuple((*c[:3],90)), outline=c, width=2)
    label = "All good" if state == "normal" else "Checking" if state == "loading" else "2 need attention" if state == "warning" else "Action needed"
    text(draw, (cx, cy), label, p, 15, True, anchor="mm")
    nodes = [(-150,"Input"),(-90,"Media"),(-30,"Power"),(30,"Network"),(90,"Maintain"),(150,"Tools")]
    rr = radius*1.55
    for i,(ang,label) in enumerate(nodes):
        a=math.radians(ang)
        nx=cx+math.cos(a)*rr; ny=cy+math.sin(a)*rr
        nc = p["warning"] if state=="warning" and label=="Power" else p["error"] if state=="error" and label=="Network" else p["accent"]
        draw.line((cx,cy,nx,ny), fill=p["line"], width=2)
        draw.ellipse((nx-25,ny-25,nx+25,ny+25), fill=p["panel2"], outline=nc, width=3)
        text(draw,(nx,ny),label[0],p,13,True,anchor="mm")


def draw_home(draw, box, p, state, compact):
    x,y,w,h=box; gap=20
    if compact:
        hero=(x,y,w,min(h*.52,360)); right=(x,y+hero[3]+gap,w,h-hero[3]-gap)
    else:
        left=w*7/12-gap/2; hero=(x,y,left,h); right=(x+left+gap,y,w-left-gap,h)
    panel(draw,(hero[0],hero[1],hero[0]+hero[2],hero[1]+hero[3]),p,"YESKO Core",state_colour(p,state)); draw_core(draw,hero,p,state)
    rx,ry,rw,rh=right
    if compact:
        ph=max(72,(rh-gap*2)/3)
    else: ph=(rh-gap*2)/3
    titles=["Needs attention","Quick actions","Maintenance"]
    for i,t in enumerate(titles):
        b=(rx,ry+i*(ph+gap),rx+rw,ry+i*(ph+gap)+ph); panel(draw,b,p,t)
        if i==0: text(draw,(b[0]+18,b[1]+48),"Nothing needs attention" if state=="normal" else "Power / Network",p,12,fill=state_colour(p,state))
        elif i==1: text(draw,(b[0]+18,b[1]+48),"80%   Lock   Lyrics   Download",p,12)
        else: text(draw,(b[0]+18,b[1]+48),"Backup: Today  ·  Integration: Ready",p,12)


def draw_keyboard(draw, b, p, state):
    x1,y1,x2,y2=b; rounded(draw,b,22,p["panel2"],state_colour(p,state),2)
    keys=["Alt","A","B","1","F1"]
    kw=min(58,(x2-x1-70)/len(keys)); yy=(y1+y2)/2-28
    xx=x1+28
    for i,k in enumerate(keys):
        ww=kw*1.35 if k=="Alt" else kw
        rounded(draw,(xx,yy,xx+ww,yy+56),10,p["panel"],p["accent"] if i in (1,3) else p["line"],2 if i in (1,3) else 1)
        text(draw,(xx+ww/2,yy+28),k,p,12,True,anchor="mm"); xx+=ww+8


def draw_input(draw, box, p, state, compact):
    x,y,w,h=box; gap=20
    if compact:
        heights=[h*.34,h*.24,h*.27]
        boxes=[]; yy=y
        for hh in heights: boxes.append((x,yy,x+w,yy+hh)); yy+=hh+gap
        kb,touch,snips=boxes; cal=None
    else:
        top=h*.48; kb=(x,y,x+w*8/12-gap/2,y+top); touch=(kb[2]+gap,y,x+w,y+top)
        snips=(x,y+top+gap,x+w*8/12-gap/2,y+h); cal=(snips[2]+gap,y+top+gap,x+w,y+h)
    panel(draw,kb,p,"Shortcut keyboard",state_colour(p,state)); draw_keyboard(draw,(kb[0]+18,kb[1]+48,kb[2]-18,kb[3]-18),p,state)
    panel(draw,touch,p,"Touchpad")
    tx=(touch[0]+touch[2])/2; ty=(touch[1]+touch[3])/2+10
    rounded(draw,(tx-90,ty-45,tx+90,ty+45),20,p["panel2"],p["accent"],2)
    text(draw,(tx,ty),"Precise  Balanced  Fast",p,11,anchor="mm")
    panel(draw,snips,p,"Snippets")
    for i,label in enumerate(["Alt+A  Hello…","Alt+1  Thanks…","+ Add snippet"]): text(draw,(snips[0]+20,snips[1]+52+i*34),label,p,12,fill=p["muted"] if i==2 else p["text"])
    if cal: panel(draw,cal,p,"Calibration"); text(draw,(cal[0]+20,cal[1]+54),"Test  ·  Rebuild  ·  Calibrate",p,12)


def draw_media(draw, box, p, state, compact):
    x,y,w,h=box; gap=20
    if compact: left=(x,y,x+w,y+h*.43); right=(x,y+h*.43+gap,x+w,y+h)
    else: left=(x,y,x+w*5/12-gap/2,y+h); right=(left[2]+gap,y,x+w,y+h)
    panel(draw,left,p,"Floating lyrics",state_colour(p,state))
    lx=(left[0]+left[2])/2; ly=(left[1]+left[3])/2
    rounded(draw,(lx-130,ly-70,lx+130,ly+70),18,p["panel2"],p["line"],2)
    rounded(draw,(lx-100,ly-28,lx+100,ly+28),14,tuple((*p["accent"][:3],80)),p["accent"],2)
    text(draw,(lx,ly),"Lyrics preview",p,15,True,anchor="mm")
    text(draw,(left[0]+20,left[3]-42),"Transparent     Solid",p,12)
    panel(draw,right,p,"Download")
    rx1,ry1,rx2,ry2=right
    rounded(draw,(rx1+18,ry1+48,rx2-18,ry1+116),14,p["panel2"],p["error"] if state=="error" else p["line"],2)
    text(draw,(rx1+34,ry1+82),"Video link",p,12,True,anchor="lm")
    cx=(rx1+rx2)/2; cy=ry1+205
    rounded(draw,(cx-110,cy-62,cx+110,cy+62),18,p["panel2"],state_colour(p,state),3)
    text(draw,(cx,cy),"64%" if state=="loading" else "Media",p,20,True,anchor="mm")
    text(draw,(rx1+24,ry2-125),"Video  Audio  Playlist",p,12)
    text(draw,(rx1+24,ry2-92),"Best  1080  720  480",p,12)
    text(draw,(rx1+24,ry2-59),"CC  Thumbnail  Cover",p,12)
    rounded(draw,(rx2-190,ry2-58,rx2-24,ry2-16),14,p["accent"],None); text(draw,(rx2-107,ry2-37),"Start download",p,12,True,anchor="mm",fill=(255,255,255,255))


def draw_power(draw, box, p, state, compact):
    x,y,w,h=box; gap=20
    if compact: hero=(x,y,x+w,y+h*.63); side=(x,y+h*.63+gap,x+w,y+h)
    else: hero=(x,y,x+w*7/12-gap/2,y+h); side=(hero[2]+gap,y,x+w,y+h)
    panel(draw,hero,p,"Battery",state_colour(p,state))
    cx=(hero[0]+hero[2])/2; cy=(hero[1]+hero[3])/2+10
    bh=min(310,(hero[3]-hero[1])*.65); bw=bh*.63
    ring=bh*.7
    draw.ellipse((cx-ring,cy-ring,cx+ring,cy+ring),outline=p["line"],width=14)
    fill=state_colour(p,state)
    rounded(draw,(cx-bw/2,cy-bh/2,cx+bw/2,cy+bh/2),24,p["panel2"],p["accent"],4)
    inner=(cx-bw/2+18,cy-bh/2+24,cx+bw/2-18,cy+bh/2-20)
    ih=inner[3]-inner[1]; fy=inner[3]-ih*.74
    rounded(draw,(inner[0],fy,inner[2],inner[3]),12,tuple((*fill[:3],180)),None)
    text(draw,(cx,cy),"74%",p,32,True,anchor="mm")
    for ang,label in [(210,"80"),(270,"Auto"),(330,"100")]:
        a=math.radians(ang); nx=cx+math.cos(a)*ring; ny=cy-math.sin(a)*ring
        draw.ellipse((nx-23,ny-23,nx+23,ny+23),fill=p["panel"],outline=p["accent"] if label=="80" else p["line"],width=3)
        text(draw,(nx,ny),label,p,11,True,anchor="mm")
    panel(draw,side,p,"Current state")
    text(draw,(side[0]+20,side[1]+58),"74% · Charging · Safe 80%",p,14,True)
    text(draw,(side[0]+20,side[1]+94),"Protection active",p,12,fill=p["success"])
    text(draw,(side[0]+20,side[1]+142),"80%     Auto     100%",p,13)
    text(draw,(side[0]+20,side[3]-48),"Advanced timer",p,12,fill=p["muted"])


def draw_network(draw, box, p, state, compact):
    x,y,w,h=box; gap=20
    if compact: net=(x,y,x+w,y+h*.55); sudo=(x,y+h*.55+gap,x+w,y+h)
    else: net=(x,y,x+w*7/12-gap/2,y+h*.72); sudo=(net[2]+gap,y,x+w,y+h*.72)
    panel(draw,net,p,"DNS flow",state_colour(p,state))
    cy=(net[1]+net[3])/2+10; xs=[net[0]+(net[2]-net[0])*.17,net[0]+(net[2]-net[0])*.5,net[0]+(net[2]-net[0])*.83]
    draw.line((xs[0],cy,xs[2],cy),fill=p["error"] if state=="error" else p["accent"],width=4)
    sizes=[42,60,44]
    labels=["Internet","DNS","System"]
    for xx,rr,ll in zip(xs,sizes,labels):
        draw.ellipse((xx-rr,cy-rr,xx+rr,cy+rr),fill=p["panel2"],outline=state_colour(p,state) if ll=="DNS" else p["line"],width=3)
        text(draw,(xx,cy),ll,p,11,True,anchor="mm")
    panel(draw,sudo,p,"Sudo clock")
    scx=(sudo[0]+sudo[2])/2; scy=(sudo[1]+sudo[3])/2+8; r=min(110,(sudo[2]-sudo[0])*.32)
    draw.ellipse((scx-r,scy-r,scx+r,scy+r),outline=p["accent"],width=12)
    text(draw,(scx,scy),"🔒\n15 min",p,14,True,anchor="mm")
    if not compact:
        bottom=(x,net[3]+gap,x+w,y+h); panel(draw,bottom,p,"DNS & security actions"); text(draw,(bottom[0]+20,bottom[1]+48),"Test DNS   ·   DNS actions   ·   Lock now",p,12)


def draw_maintenance(draw, box, p, state, compact):
    x,y,w,h=box; gap=20
    if compact: stack=(x,y,x+w,y+h*.58); side=(x,y+h*.58+gap,x+w,y+h)
    else: stack=(x,y,x+w*7/12-gap/2,y+h); side=(stack[2]+gap,y,x+w,y+h)
    panel(draw,stack,p,"Safe update",state_colour(p,state))
    sx=(stack[0]+stack[2])/2; sy=stack[1]+75; lw=min(380,(stack[2]-stack[0])*.72); lh=48
    stages=["Authorization","Backup","Compatibility","Caelestia","YESKO","Verification"]
    for i,label in enumerate(stages):
        yy=sy+i*46; ox=i*4
        colour=p["success"] if state=="normal" or (state=="loading" and i<3) else p["accent"] if state=="loading" and i==3 else state_colour(p,state) if i==3 else p["line"]
        rounded(draw,(sx-lw/2+ox,yy,sx+lw/2+ox,yy+lh),14,p["panel2"],colour,2)
        text(draw,(sx,yy+lh/2),f"{i+1}. {label}",p,12,True,anchor="mm")
    panel(draw,side,p,"Backups & diagnostics")
    for i,label in enumerate(["Today 20:42","Jul 31 18:05","Jul 30 09:14"]):
        yy=side[1]+48+i*62; rounded(draw,(side[0]+16,yy,side[2]-16,yy+50),12,p["panel2"],p["line"],1); text(draw,(side[0]+30,yy+25),label,p,12,anchor="lm")
    text(draw,(side[0]+20,side[3]-74),"● ● ● ● ● ● ●",p,18,fill=state_colour(p,state))
    text(draw,(side[0]+20,side[3]-42),"Diagnostics",p,12)


def draw_tools(draw, box, p, state, compact):
    x,y,w,h=box; gap=20
    dock=(x,y,x+w,y+140)
    panel(draw,dock,p,"Tool dock",state_colour(p,state))
    names=["Syncthing","Codex","Claude","Gemini"]; tw=(w-20*5)/4
    for i,n in enumerate(names):
        xx=x+20+i*(tw+20); rounded(draw,(xx,y+45,xx+tw,y+118),16,p["panel2"],p["accent"] if i<2 else p["line"],2 if i<2 else 1); text(draw,(xx+tw/2,y+81),n,p,11,True,anchor="mm")
    lower=(x,y+160,x+w,y+h)
    if compact: canvas=(lower[0],lower[1],lower[2],lower[1]+(lower[3]-lower[1])*.62); controls=(lower[0],canvas[3]+gap,lower[2],lower[3])
    else: canvas=(lower[0],lower[1],lower[0]+w*8/12-gap/2,lower[3]); controls=(canvas[2]+gap,lower[1],lower[2],lower[3])
    panel(draw,canvas,p,"Zugeer Align")
    cx=(canvas[0]+canvas[2])/2; cy=(canvas[1]+canvas[3])/2
    rounded(draw,(cx-150,cy-105,cx+150,cy+105),16,p["panel2"],p["line"],2)
    draw.line((cx,cy-105,cx,cy+105),fill=p["accent"],width=2); draw.line((cx-150,cy+70,cx+150,cy+70),fill=p["warning"],width=2)
    text(draw,(cx,cy),"Frame preview",p,14,True,anchor="mm")
    panel(draw,controls,p,"Align controls"); text(draw,(controls[0]+20,controls[1]+58),"Anchor  ·  Foot line",p,12); text(draw,(controls[0]+20,controls[1]+98),"Range  1 — 24",p,12); text(draw,(controls[0]+20,controls[1]+138),"FPS  8  12  24  30  60",p,12)


DRAWERS: dict[str, Callable] = {
    "Home": draw_home, "Input": draw_input, "Media": draw_media, "Power": draw_power,
    "Network & Security": draw_network, "Maintenance": draw_maintenance, "Tools": draw_tools,
}


def render(page: str, width: int, height: int, theme: str, state: str, scale_factor: int = 1) -> Image.Image:
    logical_w, logical_h = width, height
    im = Image.new("RGBA", (width*scale_factor,height*scale_factor), (0,0,0,0))
    if scale_factor != 1:
        # Draw logical then scale with nearest-neutral high-quality resampling; evidence is geometry, not live DPI rendering.
        base = render(page,width,height,theme,state,1)
        return base.resize(im.size,Image.Resampling.LANCZOS)
    draw=ImageDraw.Draw(im)
    p,compact,content=draw_shell(draw,width,height,page,theme,state)
    DRAWERS[page](draw,content,p,state,compact)
    wm="STATIC LAYOUT CONTRACT — NOT LIVE QML"
    text(draw,(width-12,height-10),wm,p,10,False,anchor="rs",fill=p["watermark"])
    return im


def main() -> int:
    parser=argparse.ArgumentParser()
    parser.add_argument("--output",default=str(DEFAULT_OUT))
    args=parser.parse_args()
    out=Path(args.output); out.mkdir(parents=True,exist_ok=True)
    entries=[]
    # Responsive/theme normal matrix.
    for page in PAGES:
        safe=page.lower().replace(" & ","-").replace(" ","-")
        for width,height,vp in VIEWPORTS:
            for theme in THEMES:
                name=f"{safe}__{vp}__{theme}__normal.png"
                path=out/name; render(page,width,height,theme,"normal").convert("RGB").save(path,optimize=True)
                entries.append({"file":name,"page":page,"width":width,"height":height,"viewport":vp,"theme":theme,"state":"normal","kind":"static-layout-contract","liveQml":False})
        # State matrix at preferred dark.
        for state in ("loading","warning","error"):
            name=f"{safe}__preferred__dark__{state}.png"; path=out/name
            render(page,1360,840,"dark",state).convert("RGB").save(path,optimize=True)
            entries.append({"file":name,"page":page,"width":1360,"height":840,"viewport":"preferred","theme":"dark","state":state,"kind":"static-layout-contract","liveQml":False})
        # 2x geometry sample.
        name=f"{safe}__preferred__dark__normal@2x.png"; path=out/name
        render(page,1360,840,"dark","normal",2).convert("RGB").save(path,optimize=True)
        entries.append({"file":name,"page":page,"width":2720,"height":1680,"viewport":"preferred@2x","theme":"dark","state":"normal","kind":"static-layout-contract","liveQml":False})
    manifest={
        "notice":"These are source-driven layout contract diagrams, NOT live Qt/QML screenshots.",
        "limitations":["No Quickshell runtime", "No live Caelestia palette/font metrics", "No animation or backend render proof", "Live clipping/contrast still requires real-computer validation"],
        "count":len(entries),"entries":entries,
    }
    (out/"manifest.json").write_text(json.dumps(manifest,indent=2)+"\n",encoding="utf-8")
    (out/"README.md").write_text("# Task 16 static layout-contract evidence\n\nThese images are deliberately watermarked **NOT LIVE QML**. They verify specified responsive zones and state allocation only. They are not visual-regression screenshots and cannot prove exact Qt/Quickshell rendering, fonts, blur, clipping, animation, or backend behavior.\n",encoding="utf-8")
    print(f"generated {len(entries)} static layout-contract PNGs in {out}")
    return 0


if __name__=="__main__":
    raise SystemExit(main())
