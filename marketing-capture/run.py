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
import signal
doc=Path(run('xcrun','simctl','get_app_container',uid,pl['CFBundleIdentifier'],'data'))/'Documents'
log=(out/'automation.log').open('w')
job=subprocess.Popen(['xcodebuild','test','-project','marketing-capture/Campaign.xcodeproj','-scheme','Campaign','-destination','id='+uid,'-parallel-testing-enabled','NO','-derivedDataPath',os.environ['RUNNER_TEMP']+'/HarnessDerived','CODE_SIGNING_ALLOWED=NO'],stdout=log,stderr=subprocess.STDOUT)
device=Path.home()/'Library/Developer/CoreSimulator/Devices'/uid/'data/Containers/Data/Application'
rec=None;deadline=time.time()+660
def finish():
 global rec
 if rec:
  rec.send_signal(signal.SIGINT)
  try:rec.wait(timeout=12)
  except subprocess.TimeoutExpired:rec.kill()
  rec=None
while job.poll() is None and time.time()<deadline:
 for req in device.glob('*/Documents/PlukiFilm/waiting.txt'):
  msg=req.read_text().strip()
  if msg.startswith('start-'):
   finish()
   rec=subprocess.Popen(['xcrun','simctl','io',uid,'recordVideo','--codec=h264',str(out/(msg[6:]+'.mp4'))],stdout=log,stderr=log)
   time.sleep(1.5)
  elif msg=='stop':finish()
  req.unlink(missing_ok=True)
 time.sleep(.10)
finish()
if job.poll() is None:job.terminate()
log.close()
for name,args in [('home',[]),('saved',['--thumbnail-check'])]:
 if (out/(name+'.mp4')).exists() and (out/(name+'.mp4')).stat().st_size>8192:continue
 run('xcrun','simctl','launch','--terminate-running-process',uid,pl['CFBundleIdentifier'],*args);time.sleep(4)
 dest=out/(name+'.mp4');dest.unlink(missing_ok=True)
 rec=subprocess.Popen(['xcrun','simctl','io',uid,'recordVideo','--codec=h264',str(dest)])
 time.sleep(8);finish()
print(sorted(p.name for p in out.iterdir()))
