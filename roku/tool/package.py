#!/usr/bin/env python3
"""Verify the finished sideload ZIP and write a ready/checksum marker."""
import hashlib,pathlib,zipfile,struct
root=pathlib.Path(__file__).resolve().parents[1]
package=root/'dist/Dremio-roku.zip'
with zipfile.ZipFile(package) as archive:
    assert archive.testzip() is None
    for name in archive.namelist():
        if name.endswith('.png'):
            data=archive.read(name)
            assert data.startswith(b'\x89PNG\r\n\x1a\n') and len(data)>32, f'Invalid PNG: {name}'
    for name,size in [('menu-icon-hd.png',(290,218)),('menu-icon-fhd.png',(540,405))]:
        assert struct.unpack('>II',archive.read('images/'+name)[16:24])==size, 'Roku menu artwork must use its native 4:3 canvas'
    names=set(archive.namelist())
    assert {'manifest','source/main.brs','components/DremioScene.xml'}<=names
    assert not any('node_modules' in x or x.startswith('/') or '..' in x.split('/') for x in names)
marker=package.with_suffix('.zip.sha256')
marker.write_text(hashlib.sha256(package.read_bytes()).hexdigest()+'  '+package.name+'\n')
print(f'Verified {package.name}: {package.stat().st_size:,} bytes')
