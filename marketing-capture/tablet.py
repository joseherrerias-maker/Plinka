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
rec=None
with (out/'guitar-test.log').open('w') as log:
 job=subprocess.Popen(['xcodebuild','test','-only-testing:Campaign/Campaign/testAGuitar','-project','marketing-capture/Campaign.xcodeproj','-scheme','Campaign','-destination','id='+uid,'-parallel-testing-enabled','NO','-derivedDataPath',os.environ['RUNNER_TEMP']+'/HarnessDerived','CODE_SIGNING_ALLOWED=NO'],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,bufsize=1)
 marks={};start=0
 for ln in job.stdout:
  log.write(ln)
  if rec is None and ('Test Case' in ln and 'started' in ln or 'Set Up' in ln):
   start=time.monotonic();rec=subprocess.Popen(['xcrun','simctl','io',uid,'recordVideo','--codec=h264',str(out/'guitar-continuous.mp4')])
  if rec and ('Tap "expand-guitar"' in ln or 'Tap "variant-violin"' in ln):
   marks[ln.strip()]=round(time.monotonic()-start,3)
  if rec and any('Tap "variant-violin"' in k for k in marks) and time.monotonic()-start-max(marks.values())>2:break
 if rec:
  time.sleep(1);rec.send_signal(signal.SIGINT);rec.wait(timeout=35)
 if job.poll() is None:job.terminate()
(out/'timing.json').write_text(json.dumps(marks,indent=2))
