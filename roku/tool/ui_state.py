#!/usr/bin/env python3
"""Read only non-sensitive focus fields; never dump add-on links or task state."""
import argparse,json,urllib.request,xml.etree.ElementTree as E

def snapshot(host):
    with urllib.request.urlopen(f'http://{host}:8060/query/app-ui',timeout=5) as response: root=E.fromstring(response.read())
    out={}
    for node in root.iter():
        name=node.get('name')
        if name in ('nav','rows','settings','actions','heroActions','title','status','playerStatus') and name not in out:
            out[name]={k:node.get(k) for k in ('focused','focusItem','count','text','visible') if node.get(k) is not None}
            if name=='rows':
                out[name]['items']=[{k:n.get(k) for k in ('index','text','focused') if n.get(k) is not None} for n in node.iter() if n.tag=='Label' and n.get('name')=='name']
    return out

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('host');args=parser.parse_args();print(json.dumps(snapshot(args.host),ensure_ascii=False,indent=2))
