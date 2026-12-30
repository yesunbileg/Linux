import os, sys, time, json, subprocess, signal, shlex, configparser
from functools import lru_cache
from pathlib import Path

def row(name, detail, value):
    return dict(name=str(name), detail=str(detail), value=str(value))

def snapshot():
    result={}
    for p in Path('/proc').iterdir():
        if not p.name.isdecimal(): continue
        try:
            s=(p/'stat').read_text()
            end=s.rindex(')')
            a=s[end+2:].split()
            result[p.name]=(s[s.index('(')+1:end],int(a[11])+int(a[12]),int(a[19]),int(a[17]),max(0,int(a[21]))*os.sysconf('SC_PAGE_SIZE'))
        except (OSError,ValueError,IndexError): pass
    return result

def stop(pid,start,force):
    if pid<=1 or pid==os.getpid(): raise ValueError("Protected PID")
    fd=os.pidfd_open(pid)
    try:
        p=Path(f"/proc/{pid}")
        a=(p/"stat").read_text().rsplit(")",1)[1].split()
        if int(a[19])!=start or p.stat().st_uid!=os.getuid(): raise ValueError("Process changed or not owned")
        signal.pidfd_send_signal(fd,signal.SIGKILL if force else signal.SIGTERM)
    finally: os.close(fd)

def icons():
    result={}
    for base in [Path("/usr/share/applications"),Path.home()/".local/share/applications"]:
        for f in base.glob("*.desktop"):
            try:
                c=configparser.ConfigParser(interpolation=None,strict=False); c.read(f)
                d=c["Desktop Entry"]; exe=Path(shlex.split(d.get("Exec",""))[0]).name
                if d.get("Icon") and "--app-id" not in d.get("Exec","") and "--app=" not in d.get("Exec","") and exe not in ("env","sh","xdg-open"):
                    result.setdefault(exe,d["Icon"])
            except (OSError,ValueError,KeyError,IndexError,configparser.Error): pass
    return result

@lru_cache(maxsize=2048)
def resolve_icon(icon):
    if not icon: return ""
    if icon.startswith("/"): return icon if Path(icon).is_file() else ""
    if "/" in icon: return ""
    for base in (Path("/usr/share/icons/Papirus/64x64/apps"), Path("/usr/share/icons/hicolor/scalable/apps"), Path("/usr/share/icons/hicolor/48x48/apps"), Path("/usr/share/pixmaps")):
        for ext in (".svg", ".png", ".xpm"):
            p=base/(icon+ext)
            if p.is_file(): return str(p)
    return ""

def decorate(r,pid,start,n,iconmap):
    name=r["name"]
    try: exe_path=os.readlink(f"/proc/{pid}/exe"); exe=Path(exe_path).name
    except OSError: exe=name; exe_path="kernel:"+name
    aliases={"brave":"brave-browser","qs":"org.quickshell","python3":"python","Hyprland":"hyprland"}
    icon=iconmap.get(exe) or iconmap.get(name) or aliases.get(name,name)
    icon=resolve_icon(icon)
    r.update(pid=int(pid),start=str(start),amount=n,icon=icon,groupKey=exe_path)
    return r

def processes(mode):
    a=snapshot()
    if mode=='cpu':
        start=time.monotonic()
        time.sleep(.35)
        b=snapshot()
        elapsed=time.monotonic()-start
        items=[((v[1]-a[k][1])/os.sysconf('SC_CLK_TCK')/elapsed*100,k,v) for k,v in b.items() if k in a and a[k][2]==v[2]]
    else:
        items=[(v[4]/1048576,k,v) for k,v in a.items()]
    iconmap=icons()
    return [decorate(row(v[0],f'PID {k}  ·  {v[3]} threads',f'{n:.1f} '+('%' if mode=='cpu' else 'MiB')),k,v[2],n,iconmap) for n,k,v in sorted(items,reverse=True) if n>=0]

def gpu():
    out=subprocess.check_output(['nvidia-smi','pmon','-s','um','-c','1'],text=True,timeout=5)
    rows=[]
    snap=snapshot(); iconmap=icons()
    for line in out.splitlines():
        a=line.split()
        if len(a)<12 or not a[1].isdigit(): continue
        r=row(' '.join(a[11:]),f'PID {a[1]}  ·  GPU {a[3]}%',a[9]+' MiB' if a[9]!='-' else 'N/A')
        if a[1] in snap: decorate(r,a[1],snap[a[1]][2],float(a[9]) if a[9].isdigit() else 0,iconmap)
        rows.append(r)
    return rows

def storage():
    data=json.loads(subprocess.check_output(['lsblk','-J','-b','-o','NAME,SIZE,TYPE,MOUNTPOINT'],text=True,timeout=4))
    def stats():
        return {a[2]:(int(a[5]),int(a[9])) for l in Path('/proc/diskstats').read_text().splitlines() if len(a:=l.split())>=10}
    a=stats(); start=time.monotonic(); time.sleep(.35); b=stats(); dt=time.monotonic()-start
    rows=[]
    def walk(dev):
        name=dev['name']; mount=dev.get('mountpoint'); size=int(dev['size'] or 0)
        detail=f"{dev['type']} · {mount or 'unmounted'}"
        if name in a and name in b:
            r,w=[max(0,y-x)*512/1048576/dt for x,y in zip(a[name],b[name])]
            detail+=f' · R {r:.1f} / W {w:.1f} MiB/s'
        value=f'{size/1073741824:.1f} GiB'
        if mount:
            try:
                st=os.statvfs(mount); value=f'{(st.f_blocks-st.f_bfree)*st.f_frsize/1073741824:.1f} / {st.f_blocks*st.f_frsize/1073741824:.1f} GiB'
            except OSError: pass
        rows.append(row(name,detail,value))
        for child in dev.get('children',[]): walk(child)
    for dev in data['blockdevices']: walk(dev)
    return rows

def network():
    out=subprocess.check_output(["nethogs","-t","-C","-d","1","-c","2"],text=True,timeout=6,stderr=subprocess.DEVNULL)
    snap=snapshot(); iconmap=icons(); rows=[]
    for line in out.rsplit("Refreshing:",1)[-1].splitlines():
        try:
            label,up,down=line.rsplit("\t",2)
            _,pid,uid=label.rsplit("/",2)
            up,down=float(up),float(down)
            if up+down<=0: continue
            if pid in snap:
                v=snap[pid]
                r=decorate(row(v[0],f"PID {pid} · Network",f"↓ {down:.2f} / ↑ {up:.2f} kB/s"),pid,v[2],up+down,iconmap)
            else:
                r=row("Unattributed traffic","No verified process",f"↓ {down:.2f} / ↑ {up:.2f} kB/s")
                r["amount"]=up+down
            r.update(down=down,up=up)
            rows.append(r)
        except (ValueError,IndexError): continue
    return sorted(rows,key=lambda r:r["amount"],reverse=True)

if __name__=='__main__':
    mode=sys.argv[1]
    if mode=="stop":
        stop(int(sys.argv[2]),int(sys.argv[3]),sys.argv[4]=="force")
        sys.exit(0)
    try:
        print(json.dumps(processes(mode) if mode in ('cpu','memory') else gpu() if mode=='gpu' else network() if mode=='network' else storage()))
    except (OSError,subprocess.SubprocessError,ValueError) as e:
        print(json.dumps([row('Unavailable',str(e),'—')]))
