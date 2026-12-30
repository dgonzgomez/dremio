#!/usr/bin/env python3
"""Generate the Roku manifest/shared assets from the existing Dremio sources."""
from pathlib import Path
import json, math, re, shutil, struct, zlib
ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parent
SRC = ROOT / 'src'

def png(path, width, height, pixel):
    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        for x in range(width): raw.extend(pixel(x, y))
    path.write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 6, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))

def main():
    version, build = re.search(r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)', (REPO/'pubspec.yaml').read_text(), re.M).groups()
    major, minor, patch = version.split('.')
    (SRC/'manifest').write_text(f'title=Dremio\nmajor_version={major}\nminor_version={minor}\nbuild_version={build}\nsubtitle=Movies, series, and your orbit\nui_resolutions=hd\nmm_icon_focus_hd=pkg:/images/menu-icon-hd.png\nmm_icon_focus_fhd=pkg:/images/menu-icon-fhd.png\nsplash_screen_hd=pkg:/images/splash.png\nsplash_color=#070c09\nsplash_min_time=0\nsupports_input_launch=1\n')
    (SRC/'source/lib/version.brs').write_text(f'function DVersion() as string\n    return "{version}"\nend function\n')
    (SRC/'data').mkdir(exist_ok=True)
    for name in ['movies', 'series', 'mexican-cinema']:
        raw = json.loads((REPO/f'assets/{name}.json').read_text())
        raw['metas'] = [{k:v for k,v in m.items() if k in {'id','type','name','poster','background','logo','genres','description','releaseInfo','year','released','imdbRating','runtime','country'}} for m in raw['metas']]
        (SRC/f'data/{name}.json').write_text(json.dumps(raw, ensure_ascii=False, separators=(',',':')))
    shutil.copyfile(REPO/'assets/artwork-availability.json', SRC/'data/artwork-availability.json')
    source=(REPO/'lib/lookback.dart').read_text()
    section=source.split('const _partyComedies = {',1)[1].split('};',1)[0]
    names=re.findall(r"'([^']+)'",section)
    (SRC/'data/party-comedies.json').write_text(json.dumps(dict.fromkeys(names,True),separators=(',',':')))
    images=SRC/'images';images.mkdir(exist_ok=True)
    # Menu icons are composed proportionally by render_logo.mjs.
    def hero(x,y):
        t=x/1280
        if t<=.3: left=1+(238/255-1)*(t/.3)
        elif t<=.62: left=238/255+(128/255-238/255)*((t-.3)/.32)
        else: left=128/255+(16/255-128/255)*((t-.62)/.38)
        fade=max(0,min(1,(y-160)/300))
        bottom=(112/255)*(fade*2) if fade<=.5 else 112/255+(1-112/255)*((fade-.5)*2)
        return (7,12,9,round(255*(1-(1-bottom)*(1-left))))
    png(images/'hero-shade.png',1280,720,hero)
    png(images/'player-shade.png',1280,720,lambda x,y:(0,0,0,round(200*max(max(0,(y-420)/300),max(0,(190-y)/190)))))
    def focus(x,y):
        if (y==0 and 8<=x<=23) or (x==0 and 8<=y<=23): return (0,0,0,255)
        if x in (0,31) or y in (0,31): return (0,0,0,0)
        dx=max(8-x,0,x-23);dy=max(8-y,0,y-23)
        return (189,255,89,255 if dx*dx+dy*dy<=49 else 0)
    png(images/'focus.9.png',32,32,focus)
    png(images/'raised.9.png',32,32,lambda x,y: ((32,45,35,focus(x,y)[3]) if x not in (0,31) and y not in (0,31) else focus(x,y)))
    def rounded(width,height,radius,color):
        def draw(x,y):
            dx=max(radius-x,0,x-(width-1-radius));dy=max(radius-y,0,y-(height-1-radius))
            return (*color[:3],color[3] if dx*dx+dy*dy<=radius*radius else 0)
        return draw
    png(images/'wide-outline.png',252,147,rounded(252,147,11,(189,255,89,255)))
    png(images/'outline.png',156,226,rounded(156,226,11,(189,255,89,255)))
    def pill(color):
        def draw(x,y):
            if y==0 and x in (23,24): return (0,0,0,255)
            if x==0 and y in (23,24): return (0,0,0,255)
            if x in (0,47) or y in (0,47): return (0,0,0,0)
            return (*color,255 if (x-23.5)**2+(y-23.5)**2<=22.5**2 else 0)
        return draw
    png(images/'pill-green.9.png',48,48,pill((189,255,89)))
    png(images/'pill-raised.9.png',48,48,pill((32,43,35)))
    png(images/'dot.png',6,6,rounded(6,6,3,(244,248,241,255)))
    png(images/'dot-active.png',18,6,rounded(18,6,3,(189,255,89,255)))
    png(images/'avatar-mask.png',48,48,lambda x,y:(255,255,255,255 if (x-23.5)**2+(y-23.5)**2<=23.5**2 else 0))
    png(images/'nav-focus.9.png',32,32,lambda x,y: ((189,255,89,round(focus(x,y)[3]*.14)) if x not in (0,31) and y not in (0,31) else focus(x,y)))
    icons={
      'play':[('line',(16,9,16,39)),('line',(16,9,38,24)),('line',(38,24,16,39))],
      'info':[('circle',(24,24,18)),('line',(24,22,24,34)),('circle',(24,14,1))],
      'profile':[('circle',(24,16,7)),('arc',(24,39,15))],
      'search':[('circle',(20,20,12)),('line',(29,29,41,41))],
      'home':[('line',(5,23,24,7)),('line',(24,7,43,23)),('line',(11,20,11,41)),('line',(11,41,37,41)),('line',(37,41,37,20))],
      'orbit':[('circle',(24,24,16)),('circle',(24,24,6)),('line',(8,12,40,36))],
      'movies':[('line',(8,11,40,11)),('line',(8,11,8,39)),('line',(8,39,40,39)),('line',(40,39,40,11)),('line',(8,19,40,19)),('line',(16,11,20,19)),('line',(28,11,32,19))],
      'series':[('line',(7,11,41,11)),('line',(7,11,7,35)),('line',(7,35,41,35)),('line',(41,35,41,11)),('line',(15,41,33,41))],
      'lookback':[('circle',(24,24,16)),('line',(24,12,24,24)),('line',(24,24,34,29)),('line',(5,5,5,18)),('line',(5,18,17,18))],
      'list':[('line',(13,7,35,7)),('line',(13,7,13,42)),('line',(35,7,35,42)),('line',(13,42,24,33)),('line',(24,33,35,42))],
      'settings':[('circle',(24,24,7)),('circle',(24,24,17))]
    }
    def point_segment(x,y,x1,y1,x2,y2):
        dx=x2-x1;dy=y2-y1;t=max(0,min(1,((x-x1)*dx+(y-y1)*dy)/(dx*dx+dy*dy)))
        return math.hypot(x-x1-t*dx,y-y1-t*dy)
    for name,shapes in icons.items():
        def draw(x,y):
            on=False
            for kind,args in shapes:
                if kind=='line': on |= point_segment(x,y,*args)<1.7
                elif kind=='circle': on |= abs(math.hypot(x-args[0],y-args[1])-args[2])<1.7
                elif kind=='arc': on |= y<40 and abs(math.hypot(x-args[0],y-args[1])-args[2])<1.7
            if name=='settings':
                for i in range(8):
                    a=i*math.pi/4;on |= point_segment(x,y,24+17*math.cos(a),24+17*math.sin(a),24+22*math.cos(a),24+22*math.sin(a))<2.4
            return (255,255,255,255 if on else 0)
        png(images/(name+'.png'),48,48,draw)
    print(f'Prepared Dremio Roku {version} ({build}); shared catalog seeds and Lookback titles copied.')

if __name__=='__main__': main()
