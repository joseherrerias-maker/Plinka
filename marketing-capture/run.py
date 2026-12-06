import os,sys,json,subprocess,time,glob,shutil,hashlib
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
def run(*cmd,**opts):
 return subprocess.check_output(cmd,text=True,**opts).strip()
out=Path('evidence');out.mkdir(exist_ok=True)
key=os.environ['DEVICE_KEY'];model=os.environ['MODEL'];duo=key.startswith('Duo')
binary=next(Path(os.environ['RUNNER_TEMP']).glob('App48/Plinka.app'))
pl=json.loads(run('plutil','-convert','json','-o','-',str(binary/'Info.plist')))
assert str(pl['CFBundleVersion'])=='48' and pl['CFBundleShortVersionString']=='2.0'
def xc_version(path):
 return tuple(int(x) for x in __import__('re').findall(r'\d+',Path(path).name)[:3])
for x in sorted(glob.glob('/Applications/Xcode*.app'),key=xc_version,reverse=True):
 os.environ['DEVELOPER_DIR']=x+'/Contents/Developer'
 try:
  types=json.loads(run('xcrun','simctl','list','devicetypes','-j'))['devicetypes']
  dt=next((t['identifier'] for t in types if t['name']==model),None)
  rt=json.loads(run('xcrun','simctl','list','runtimes','-j'))['runtimes']
  ok=sorted((r for r in rt if r['isAvailable'] and r['name'].startswith('iOS') and any(d['identifier']==dt for d in r.get('supportedDeviceTypes',[]))),key=lambda r:tuple(map(int,r['version'].split('.'))),reverse=True)
  if dt and ok:break
 except (OSError,subprocess.CalledProcessError):continue
else:
 (out/'availability.txt').write_text(f'No installed runtime supports {model}. '+run('xcodebuild','-version'));sys.exit(2)
uid=run('xcrun','simctl','create','Pluki Marketing Capture',dt,ok[0]['identifier'])
(out/'identity.json').write_text(json.dumps(dict(model=model,device=uid,runtime=ok[0]['name'],xcode=run('xcodebuild','-version'),bundle=pl['CFBundleIdentifier'],version='2.0',build=48,source='e8557c1478bd0c372c9b345796dba291c8b39b5b',sourceRun=47704943161,appExecutableSHA256=hashlib.sha256((binary/pl['CFBundleExecutable']).read_bytes()).hexdigest()),indent=2))
run('xcrun','simctl','boot',uid);run('xcrun','simctl','bootstatus',uid,'-b')
run('xcrun','simctl','status_bar',uid,'override','--time','9:41','--batteryState','charged','--batteryLevel','100')
run('xcrun','simctl','install',uid,str(binary))
if duo:
 devhub=Path(os.environ['DEVELOPER_DIR'])/'Applications/DeviceHub.app'
 subprocess.run(['open','-a',str(devhub) if devhub.exists() else 'DeviceHub'])
 time.sleep(4)
 (out/'pose-log.txt').write_text(subprocess.run(['osascript','marketing-capture/pose.scpt','Open' if key.endswith('inner') else 'Closed'],capture_output=True,text=True).stdout)
device=Path.home()/'Library/Developer/CoreSimulator/Devices'/uid/'data/Containers/Data/Application'
log=(out/'automation.log').open('w')
job=subprocess.Popen(['xcodebuild','test','-project','marketing-capture/Campaign.xcodeproj','-scheme','Campaign','-destination','id='+uid,'-parallel-testing-enabled','NO','-derivedDataPath',os.environ['RUNNER_TEMP']+'/HarnessDerived','CODE_SIGNING_ALLOWED=NO'],stdout=log,stderr=subprocess.STDOUT)
def watch():
 while job.poll() is None:
  for req in device.glob('*/Documents/PlukiCapture/waiting.txt'):
   try:
    name=req.read_text().strip()
    if name not in {'01','01b','02','03','04','05','05b','06','07','08'}:continue
    cmd=['xcrun','simctl','io',uid,'screenshot']
    if duo:cmd.append('--display='+('3' if key.endswith('inner') else '1'))
    cmd.append(str(out/(name+'.png')))
    subprocess.run(cmd,stdout=log,stderr=log,timeout=7)
    req.unlink(missing_ok=True)
   except FileNotFoundError:pass
  time.sleep(.12)
with ThreadPoolExecutor(max_workers=1) as pool:
 task=pool.submit(watch);job.wait(timeout=620)
log.close()
if not duo:
 for p in device.glob('*/Documents/PlukiCapture/*.png'):
  dest=out/p.name
  if not dest.exists():shutil.copyfile(p,dest)
if not all((out/f'{i:02}.png').exists() for i in range(1,9)):
 print((out/'automation.log').read_text()[-3800:]);sys.exit(1)
