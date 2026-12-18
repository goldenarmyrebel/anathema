import argparse, ctypes, hashlib, json, os, pathlib, socket, subprocess, tempfile, time
q=pathlib.Path(os.environ["ProgramFiles"])/"qemu"
cli=argparse.ArgumentParser(description="Run the pinned Anathema Windows QEMU Finder smoke test")
cli.add_argument("--pin", required=True, type=pathlib.Path)
cli.add_argument("--asset-root", required=True, type=pathlib.Path)
cli.add_argument("--ovmf-root", required=True, type=pathlib.Path)
cli.add_argument("--full-hash", action="store_true", help="re-read every byte before launch")
cli.add_argument("--storage", choices=("usb","nvme"), default="usb",
                 help="nvme is an opt-in profile candidate, not the pinned control")
cli.add_argument("--finder-view", choices=("recents","applications"), default="recents",
                 help="open the local Applications folder instead of the default Recents window")
cli.add_argument("--check-list-view", action="store_true",
                 help="at 240s ask Finder to switch the loaded Applications window to List view")
cli.add_argument("--video",choices=("VGA","virtio-vga","virtio-vga-gl","VGA+virtio-gpu-gl"),default="VGA")
cli.add_argument("--cpus",type=int,choices=(4,20),default=4)
cli.add_argument("--zenbook-io",action="store_true",
                 help="Use PS/2 input, silent HDA and the later 250s/270s Finder checks")
a=cli.parse_args()
if a.check_list_view and a.finder_view!="applications":
 cli.error("--check-list-view requires --finder-view applications")
pin=json.loads(a.pin.read_text(encoding="utf-8"))
if pin["format"] != 1 or pin["args"] != {
    "accelerator":"whpx","cpu":"host","machine":"pc-q35-6.2","cpus":a.cpus,
    "ram_mib":6144,"video":a.video,"storage":"usb-storage behind qemu-xhci","network":"none"
}:
 raise SystemExit("Unsupported pin schema or machine model")
base=a.asset_root
firmware_prefix="/usr/share/OVMF/"
seen=set()
parents=[]
for rec in pin["assets"]:
 name=rec["path"]
 if name in seen:raise SystemExit("Duplicate pinned asset")
 seen.add(name)
 if name.startswith(firmware_prefix):
  leaf=name.removeprefix(firmware_prefix)
  if leaf not in {"OVMF_CODE.fd","OVMF_VARS.fd"}:raise SystemExit("Unexpected firmware path")
  path=a.ovmf_root/leaf
 else:
  rel=pathlib.PurePosixPath(name)
  if rel.is_absolute() or ".." in rel.parts or "\\" in name or ":" in name:
   raise SystemExit("Pinned asset path must be relative")
  path=base/name
  if path.suffix in {".qcow2",".vmdk"}:parents.append(name)
 if not path.is_file() or path.stat().st_size!=rec["bytes"]:
  raise SystemExit(f"Pinned asset missing or size changed: {name}")
 if a.full_hash:
  with path.open("rb") as f:
   h=hashlib.sha256()
   for chunk in iter(lambda:f.read(4*1024*1024),b""):h.update(chunk)
  if h.hexdigest()!=rec["sha256"]:raise SystemExit(f"SHA-256 mismatch: {name}")
if not parents or not parents[0].endswith(".vmdk") or any(not x.endswith(".qcow2") for x in parents[1:]):
 raise SystemExit("Unexpected backing graph")
v=subprocess.check_output([str(q/"qemu-system-x86_64.exe"),"--version"],text=True,timeout=12).splitlines()[0]
if v!="QEMU emulator version "+pin["windows_qemu"]:raise SystemExit("QEMU version changed: "+v)
home=pathlib.Path.home()
out=pathlib.Path(tempfile.mkdtemp(prefix="anathema-win-finder-",dir=home))
print("artifacts",out,flush=True)
(out/"baseline-pin.json").write_bytes(a.pin.read_bytes())
print("Preflight:", "all SHA-256 hashes checked" if a.full_hash else "exact QEMU version and asset sizes checked; use --full-hash to recheck content",flush=True)
qimg=q/"qemu-img.exe"
exe=q/"qemu-system-x86_64.exe"
subprocess.run([str(qimg),"create","-f","qcow2",str(out/"guest.qcow2"),str(pin["virtual_bytes"])],check=True,capture_output=True,timeout=12)
fw=a.ovmf_root
for name in ("OVMF_CODE.fd","OVMF_VARS.fd"):
 (out/name).write_bytes((fw/name).read_bytes())
import re
vmdk=(base/parents[0]).read_text()
prefix="/home/rebel/anathema-output/zenbook-apfs-26C5056a/"
def extent(match):
 rel=match.group(1)
 if ".." in pathlib.PurePosixPath(rel).parts or not (base/rel).is_file():
  raise ValueError("unexpected extent")
 return '"'+str(base/rel).replace("\\","/")+'"'
text,count=re.subn('"'+re.escape(prefix)+'([^"\\r\\n]+)"',extent,vmdk)
if count!=3:raise ValueError("unexpected extent count")
descriptor=out/"boot-descriptor.vmdk"
descriptor.write_text(text,encoding="ascii")
graph=[]
for i,rel in enumerate(parents):
 path=descriptor if i==0 else base/rel
 if not path.is_file(): raise RuntimeError(f"backing image unavailable: {rel}")
 file={"driver":"file","filename":str(path),"node-name":f"file{i}","read-only":True}
 disk={"driver":"vmdk" if i==0 else "qcow2","file":f"file{i}","node-name":f"disk{i}","read-only":True}
 if i: disk["backing"]=f"disk{i-1}"
 for node in (file,disk): graph.extend(["-blockdev",json.dumps(node,separators=(",",":"))])
graph.extend(["-blockdev",json.dumps({"driver":"file","filename":str(out/"guest.qcow2"),"node-name":"guestfile"},separators=(",",":"))])
graph.extend(["-blockdev",json.dumps({"driver":"qcow2","file":"guestfile","node-name":"guest","backing":f"disk{len(parents)-1}"},separators=(",",":"))])
def qmp(s, file, name, args=None):
 request={"execute":name,"id":name}
 if args is not None: request["arguments"]=args
 s.sendall(json.dumps(request).encode()+b"\n")
 for _ in range(50):
  resp=json.loads(file.readline())
  if resp.get("id")==name:return resp
 raise RuntimeError("no reply to "+name)
class HostCounters:
 def __init__(self, pid):
  self.kernel=ctypes.WinDLL("kernel32",use_last_error=True)
  self.kernel.OpenProcess.argtypes=[ctypes.c_uint32,ctypes.c_int,ctypes.c_uint32]
  self.kernel.OpenProcess.restype=ctypes.c_void_p
  self.kernel.CloseHandle.argtypes=[ctypes.c_void_p]
  self.kernel.GetProcessTimes.argtypes=[ctypes.c_void_p]+[ctypes.POINTER(ctypes.c_uint64)]*4
  self.kernel.GetProcessIoCounters.argtypes=[ctypes.c_void_p,ctypes.POINTER(ctypes.c_uint64)]
  self.handle=self.kernel.OpenProcess(0x1000,False,pid)
 def collect(self):
  result={}
  if self.handle:
   values=[ctypes.c_uint64() for _ in range(4)]
   if self.kernel.GetProcessTimes(self.handle,*(ctypes.byref(v) for v in values)):
    result["host_cpu_s"]=(values[2].value+values[3].value)/1e7
   io=(ctypes.c_uint64*6)()
   if self.kernel.GetProcessIoCounters(self.handle,io):
    result.update(host_read_ops=io[0],host_write_ops=io[1],
                  host_read_bytes=io[3],host_write_bytes=io[4])
  return result
 def close(self):
  if self.handle:
   self.kernel.CloseHandle(self.handle)
   self.handle=None

class Profile:
 milestones={"root":b"BSD root:", "launchd":b"Darwin Bootstrapper Version",
             "loginwindow":b"(loginwindow/", "panic":b"panic(cpu "}
 def __init__(self, output, serial, boot, pid):
  self.output=output
  self.serial=serial
  self.boot=boot
  self.host=HostCounters(pid)
  self.position=0
  self.pending=b""
  self.seen=set()
  self.next_host=0
 def event(self, kind, **data):
  row={"elapsed_s":round(time.monotonic()-self.boot,3),"event":kind,**data}
  with self.output.open("a",encoding="utf-8") as f:f.write(json.dumps(row)+"\n")
  if kind in self.milestones:print("milestone",kind,row["elapsed_s"],flush=True)
 def poll(self):
  if self.serial.exists():
   with self.serial.open("rb") as f:
    f.seek(self.position)
    new=f.read(2**20)
    self.position=f.tell()
   if new:
    data=self.pending+new
    for kind,marker in self.milestones.items():
     if kind not in self.seen and marker in data:
      self.seen.add(kind)
      self.event(kind)
    self.pending=data[-128:]
  now=time.monotonic()
  if now>=self.next_host:
   self.next_host=now+5
   self.event("host_sample",serial_bytes=self.position,**self.host.collect())

start=time.monotonic()
for attempt, (accel,cpu) in enumerate((("whpx","host"),)):
 if time.monotonic()-start>25:break
 with socket.socket() as temp:
  temp.bind(("127.0.0.1",0));port=temp.getsockname()[1]
 serial=out/("serial-"+str(attempt)+".log")
 err=out/("qemu-"+str(attempt)+".log")
 cmd=[str(exe),"-name","Anathema Windows QEMU control","-machine","pc-q35-6.2","-accel",accel,"-cpu",cpu,"-smp","4","-m","6144","-nodefaults","-no-reboot","-nic","none","-display","none","-device","VGA",
 "-drive",f"if=pflash,format=raw,unit=0,readonly=on,file={out/'OVMF_CODE.fd'}","-drive",f"if=pflash,format=raw,unit=1,file={out/'OVMF_VARS.fd'}",
 "-device","qemu-xhci,id=xhci","-device","usb-storage,bus=xhci.0,drive=guest,bootindex=1","-device","usb-kbd,bus=xhci.0","-device","usb-tablet,bus=xhci.0","-serial","file:"+str(serial),"-qmp",f"tcp:127.0.0.1:{port},server=on,wait=off"]+graph
 if a.cpus==20:
  cmd[cmd.index("-smp")+1]="20,sockets=1,cores=10,threads=2"
 if a.zenbook_io:
  for usb in ("usb-kbd,bus=xhci.0","usb-tablet,bus=xhci.0"):
   index=cmd.index(usb)
   del cmd[index-1:index+1]
  index=cmd.index("-drive")
  cmd[index:index]=["-audiodev","none,id=silent","-device","ich9-intel-hda","-device","hda-duplex,audiodev=silent"]
 if a.video!="VGA":
  if a.video=="VGA+virtio-gpu-gl":
   cmd.extend(["-device","virtio-gpu-gl-pci,id=render"])
  else:
   cmd[cmd.index("VGA")]=a.video
  cmd.extend(["-trace","enable=virtio_gpu_*"])
  if a.video in ("virtio-vga-gl","VGA+virtio-gpu-gl"):
   cmd[cmd.index("-display")+1]="egl-headless,gl=on"
 if a.storage=="nvme":
  index=cmd.index("usb-storage,bus=xhci.0,drive=guest,bootindex=1")
  cmd[index]="nvme,drive=guest,serial=ANATHEMAPROFILE,bootindex=1"
 (out/"launch.json").write_text(json.dumps({"storage":a.storage,"finder_view":a.finder_view,"check_list_view":a.check_list_view,"argv":cmd},indent=2),encoding="utf-8")
 print("start",accel,cpu,a.storage,flush=True)
 boot=time.monotonic()
 with err.open("wb") as f:
  p=subprocess.Popen(cmd,stdin=subprocess.DEVNULL,stdout=f,stderr=f,creationflags=subprocess.CREATE_NO_WINDOW)
  s=None
  profile=Profile(out/"profile.jsonl",serial,boot,p.pid)
  profile.event("launch",storage=a.storage)
  try:
   for _ in range(25):
    if p.poll() is not None:break
    try:s=socket.create_connection(("127.0.0.1",port),0.6);break
    except OSError:time.sleep(0.2)
   if s is None:
    print("early error",err.read_text(errors="replace")[-1600:],flush=True)
    continue
   with s:
    s.settimeout(4)
    sf=s.makefile("rb")
    print("qmp",sf.readline().decode().strip(),flush=True)
    print(qmp(s,sf,"qmp_capabilities"),flush=True)
    if a.video!="VGA":
     (out/"pci.json").write_text(json.dumps(qmp(s,sf,"query-pci")),encoding="utf-8")
    status=qmp(s,sf,"query-status")
    print(status,flush=True)
    profile.event("qmp_status",reply=status)
    # QMP startup can precede accelerator realization.
    if p.poll() is not None: continue
    marks=(30,60,90,120,150,180,195,200,210,240,250)
    for mark in marks+((270,280) if a.zenbook_io else (280,)):
     while p.poll() is None and time.monotonic()-boot<mark and time.monotonic()-start<288:
      profile.poll()
      time.sleep(.7)
     profile.poll()
     if p.poll() is not None:break
     frame=out/f"frame-{mark}.ppm"
     reply=qmp(s,sf,"screendump",{"filename":str(frame),"format":"ppm"})
     print(mark,reply,flush=True)
     profile.event("frame",mark=mark,reply=reply)
     try:
      stats=qmp(s,sf,"query-blockstats",{"query-nodes":True})
      profile.event("block_sample",mark=mark,nodes=stats.get("return",[]))
     except (OSError,ValueError,RuntimeError) as e:
      profile.event("block_sample_error",mark=mark,error=str(e))
      raise
     if mark==(250 if a.zenbook_io else 195):
      keys=("meta_l","shift","a") if a.finder_view=="applications" else ("meta_l","n")
      key=qmp(s,sf,"send-key",{"keys":[{"type":"qcode","data":k} for k in keys],"hold-time":120})
      print("Finder input",a.finder_view,key,flush=True)
      profile.event("finder_input",view=a.finder_view,reply=key)
     if mark==(270 if a.zenbook_io else 240) and a.check_list_view:
      key=qmp(s,sf,"send-key",{"keys":[{"type":"qcode","data":k} for k in ("meta_l","2")],"hold-time":120})
      print("Finder view change",key,flush=True)
      profile.event("finder_list_view_input",reply=key)
     if serial.exists():
      lines=serial.read_text(errors="replace").splitlines()
      print("serial",len(lines)," | ".join(lines[-4:])[-900:],flush=True)
     if time.monotonic()-start>=288:break
    if p.poll() is None:
     try:qmp(s,sf,"quit")
     except (OSError,ValueError):pass
    break
  except (OSError,ValueError,RuntimeError) as x:
   print(type(x).__name__,str(x),flush=True)
   if serial.exists() and serial.stat().st_size:break
  finally:
   if p.poll() is None:
    try:p.wait(timeout=2)
    except subprocess.TimeoutExpired:p.terminate();p.wait(timeout=4)
   try:
    profile.poll()
    profile.event("exit",code=p.returncode)
   finally:profile.host.close()
   print("exit",p.returncode,err.read_text(errors="replace")[-1700:],flush=True)
print("finished",out,flush=True)
