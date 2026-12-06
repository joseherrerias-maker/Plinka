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
from concurrent.futures import ThreadPoolExecutor
pose='open' if key.endswith('inner') else 'closed'
ax=Path(os.environ['RUNNER_TEMP'])/'devicehub-ax/.build/release/ax'
hub=Path(os.environ['DEVELOPER_DIR'])/'Applications/DeviceHub.app'
log=(out/'device-hub.log').open('w',buffering=1)
def attempt(cmd,timeout=15):
 try:
  v=subprocess.run([str(c) for c in cmd],capture_output=True,text=True,timeout=timeout)
  log.write(' '.join(str(c) for c in cmd)+'\n'+v.stdout+' '+v.stderr+'\n');return v.stdout.strip()
 except (OSError,subprocess.TimeoutExpired) as e:log.write(str(e)+'\n');return ''
attempt(['open','-a',str(hub) if hub.exists() else 'DeviceHub','--args','-CurrentDeviceUDID',uid])
time.sleep(4)
for action in [['doctor'],['select',uid],['pose',pose],['state']]:attempt([ax,'--device',uid,*action],22)
def state():
 try:return json.loads(run('xcrun','devicectl','device','info','displays','--device',uid,'--quiet','--json-output','-',stderr=subprocess.DEVNULL))['result']['displays']
 except Exception:return []
displays=state();(out/'displays.json').write_text(json.dumps(displays,indent=2))
def snap(name):
 for d in displays or [{'primary':True,'displayId':1},{'primary':False,'displayId':3}]:
  if d.get('active')==False:continue
  panel='outer' if d['primary'] else 'inner';folder=out/panel;folder.mkdir(exist_ok=True)
  attempt(['xcrun','simctl','io',uid,'screenshot','--display='+str(d['displayId']),folder/(name+'.png')],7)
def launch(*args):
 attempt(['xcrun','simctl','launch','--terminate-running-process',uid,pl['CFBundleIdentifier'],*args],18)
 time.sleep(3.8)
# Native fallbacks before XCTest, including a clean empty local library for QA-created songs.
for name,args in [('08',[]),('03',['--editor-check']),('05',['--orchestra-check']),('07',['--thumbnail-check'])]:
 launch(*args);snap(name)
launch('--visual-tour')
doc=Path(run('xcrun','simctl','get_app_container',uid,pl['CFBundleIdentifier'],'data'))/'Documents'
req=doc/'visual-ready.txt';ack=doc/'visual-ack.txt';done=set();end=time.time()+55
while time.time()<end:
 if req.exists():
  nm=req.read_text()
  if nm not in done:
   done.add(nm)
   if nm=='portrait-06-samples':snap('06')
   ack.write_text(nm)
   if nm=='portrait-06-samples':break
 time.sleep(.15)
attempt(['xcrun','simctl','terminate',uid,pl['CFBundleIdentifier']])
lg=(out/'automation.log').open('w')
result=os.environ['RUNNER_TEMP']+'/fold.xcresult'
job=subprocess.Popen(['xcodebuild','test','-project','marketing-capture/Campaign.xcodeproj','-scheme','Campaign','-destination','id='+uid,'-parallel-testing-enabled','NO','-derivedDataPath',os.environ['RUNNER_TEMP']+'/HarnessDerived','-resultBundlePath',result,'CODE_SIGNING_ALLOWED=NO'],stdout=lg,stderr=subprocess.STDOUT)
rdir=None;end=time.time()+640;last=0
while job.poll() is None and time.time()<end:
 if rdir is None and time.time()-last>4:
  last=time.time()
  try:rdir=Path(run('xcrun','simctl','get_app_container',uid,'com.pebblesoftapps.pluki.marketingdriver.xctrunner','data',stderr=subprocess.DEVNULL))/'Documents/PlukiCapture'
  except:pass
 if rdir:
  f=rdir/'waiting.txt'
  if f.exists():
   name=f.read_text().strip()
   if name in {'01','01b','02','03','04','05','05b','06','07','08'}:snap(name)
   f.unlink(missing_ok=True)
 time.sleep(.1)
if job.poll() is None:job.terminate()
lg.close()
if rdir and rdir.exists():
 d=out/'xct-screen';d.mkdir(exist_ok=True)
 for p in rdir.glob('*.png'):shutil.copyfile(p,d/p.name)
# Apple test attachments survive even when the newest simulator stores its runner container separately.
r=Path(os.environ['RUNNER_TEMP'])/'attachments'
attempt(['xcrun','xcresulttool','export','attachments','--path',result,'--output-path',r],30)
if r.exists():
 d=out/'xct-attachments';d.mkdir(exist_ok=True)
 for info in r.glob('*json'):
  try:
   for test in json.loads(info.read_text()):
    for a in test.get('attachments',[]):
     import re
     m=re.search(r'Pluki-(0[1-8]b?)',a.get('suggestedHumanReadableName',''))
     if m and (r/a['exportedFileName']).is_file():shutil.copyfile(r/a['exportedFileName'],d/(m[1]+'.png'))
  except Exception as e:log.write(str(e))
(out/'displays-after.json').write_text(json.dumps(state(),indent=2));log.close()
print(sorted(p.relative_to(out).as_posix() for p in out.rglob('*.png')))
