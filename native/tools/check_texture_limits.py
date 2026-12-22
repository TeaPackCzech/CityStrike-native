from pathlib import Path
import struct
import hashlib,json,sys

def read_entries(path):
    path=Path(path)
    entries={}
    with path.open('rb') as f:
        magic,version,major,minor,patch,flags,base,directory=struct.unpack('<4s5I2Q',f.read(40))
        assert magic==b'GDPC' and version==4 and not flags&1
        f.seek(directory)
        count=struct.unpack('<I',f.read(4))[0]
        for _ in range(count):
            length=struct.unpack('<I',f.read(4))[0]
            name=f.read(length).rstrip(b'\0').decode()
            offset,size,digest,entry_flags=struct.unpack('<QQ16sI',f.read(36))
            assert entry_flags==0
            assert base+offset+size<=directory,(name,offset,size)
            entries[name]=(base+offset,size,digest.hex())
    return entries

def inventory(path):
    entries=read_entries(path)
    result={}
    with Path(path).open('rb') as f:
        for name,(offset,size,md5) in entries.items():
            f.seek(offset)
            header=f.read(min(36,size))
            item={"size":size,"md5":md5}
            if name.endswith('.ctex'):
                assert header[:4]==b'GST2',name
                width,height=struct.unpack_from('<II',header,8)
                item.update(width=width,height=height)
            result[name]=item
    return result
if __name__=='__main__':
    data=inventory(sys.argv[1])
    metadata=[name for name in data if any(part.startswith("._") for part in Path(name).parts)]
    if metadata:
        raise SystemExit("Unexpected AppleDouble entries: "+", ".join(metadata))
    textures={name:item for name,item in data.items() if "width" in item}
    if not textures:
        raise SystemExit("No imported textures found in exported PCK")
    over={name:(item["width"],item["height"]) for name,item in textures.items() if item["width"]>1920 or item["height"]>1080}
    if over:
        for name,size in over.items():print("FHD LIMIT",name,size)
        raise SystemExit(1)
    print("FHD texture limits verified for",len(textures),"imported textures")
