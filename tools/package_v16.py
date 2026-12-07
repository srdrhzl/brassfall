from pathlib import Path
import hashlib,struct as s,sys,subprocess
root=Path(__file__).resolve().parents[1]
import os
src=Path(os.environ.get('BRASSFALL_BASE_EXE',Path.home()/'Downloads/Brassfall_Windows_x64/Brassfall.exe'))
for line in (root/'tools/assets.sha256').read_text().splitlines():
 digest,name=line.split('  ',1)
 asset=root/name
 if not asset.is_file() or hashlib.sha256(asset.read_bytes()).hexdigest()!=digest:
  sys.exit(f'Missing or mismatched game asset: {name}')
b=src.read_bytes();start=b.rfind(b'GDPC',0,len(b)-4);base,dc=s.unpack_from('<QQ',b,start+24);pos=start+dc;cnt,=s.unpack_from('<I',b,pos);pos+=4
entries={}
for i in range(cnt):
 l,=s.unpack_from('<I',b,pos);pos+=4;name=b[pos:pos+l].rstrip(b'\0').decode();pos+=l;off,sz=s.unpack_from('<QQ',b,pos);pos+=36
 entries[name]=b[start+base+off:start+base+off+sz]
# Keep test progress independent of the main game.
cfg=entries['project.binary']
old=b'Brassfall'
new=b'Brassfall Pump Trial'
a=s.pack('<II',4,len(old))+old+b'\0'*(-len(old)%4)
c=s.pack('<II',4,len(new))+new+b'\0'*(-len(new)%4)
assert s.pack('<I',len(a))+a in cfg
entries['project.binary']=cfg.replace(s.pack('<I',len(a))+a,s.pack('<I',len(c))+c,1)
for p in [root/'arena.gd',root/'arena.tscn',*(root/'game').rglob('*')]:
 if not p.is_file():continue
 name=p.relative_to(root).as_posix()
 if name=='project.godot':continue
 entries.pop(name+'.remap',None)
 entries[name]=p.read_bytes()
if len(sys.argv)>1:
 entries['game/main.tscn']=b'[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://check.gd" id="1"]\n[node name="Check" type="Node"]\nscript = ExtResource("1")\n'
 entries['check.gd']=(root/'tests/v16_verify.gd').read_bytes()
header=bytearray(b[start:start+base]);data=bytearray();directory=bytearray(s.pack('<I',len(entries)))
for name,body in sorted(entries.items()):
 key=name.encode();key+=b'\0'*(-len(key)%4)
 directory+=s.pack('<I',len(key))+key+s.pack('<QQ',len(data),len(body))+hashlib.md5(body).digest()+s.pack('<I',0)
 data+=body;data+=b'\0'*(-len(data)%16)
s.pack_into('<Q',header,32,len(header)+len(data))
pack=header+data+directory;pack+=b'\0'*(-(len(pack)+12)%8);pack+=s.pack('<Q',len(pack))+b'GDPC'
prefix=bytearray(b[:start]);pe=s.unpack_from('<I',prefix,60)[0];n=s.unpack_from('<H',prefix,pe+6)[0];sec=pe+24+s.unpack_from('<H',prefix,pe+20)[0]
for i in range(n):
 q=sec+40*i
 if prefix[q:q+4]==b'pck\0':s.pack_into('<I',prefix,q+16,len(pack))
out=Path('V16Verify.exe' if len(sys.argv)>1 else 'Brassfall_v16.exe')
if len(sys.argv)>2:
 Path(sys.argv[2]).write_bytes(pack)
else: out.write_bytes(prefix+pack)

