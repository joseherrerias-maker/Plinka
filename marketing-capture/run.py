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
  ok=[r for r in ok if r['version'].startswith('27.1')]
  if dt and ok:break
 except (OSError,subprocess.CalledProcessError):continue
else:
 (out/'availability.txt').write_text(f'No installed runtime supports {model}. '+run('xcodebuild','-version'));sys.exit(2)
uid=run('xcrun','simctl','create','Pluki Marketing Capture',dt,ok[0]['identifier'])
(out/'identity.json').write_text(json.dumps(dict(model=model,device=uid,runtime=ok[0]['name'],xcode=run('xcodebuild','-version'),bundle=pl['CFBundleIdentifier'],version='2.0',build=48,source='e8557c1478bd0c372c9b345796dba291c8b39b5b',sourceRun=47704943161,appExecutableSHA256=hashlib.sha256((binary/pl['CFBundleExecutable']).read_bytes()).hexdigest()),indent=2))
run('xcrun','simctl','boot',uid);run('xcrun','simctl','bootstatus',uid,'-b')
run('xcrun','simctl','status_bar',uid,'override','--time','9:41','--batteryState','charged','--batteryLevel','100')
run('xcrun','simctl','install',uid,str(binary))
import urllib.request,urllib.error,base64
from urllib.parse import quote
wdalog=(out/'driver.log').open('w');log=(out/'actions.txt').open('w',buffering=1)
subprocess.run(['open','-a','DeviceHub','--args','-CurrentDeviceUDID',uid]);time.sleep(4)
wda=subprocess.Popen(['xcodebuild','test-without-building','-project',os.environ['RUNNER_TEMP']+'/WDA/WebDriverAgent.xcodeproj','-scheme','WebDriverAgentRunner','-destination','id='+uid,'-parallel-testing-enabled','NO','-derivedDataPath',os.environ['RUNNER_TEMP']+'/FoldDriver','CODE_SIGNING_ALLOWED=NO'],stdout=wdalog,stderr=subprocess.STDOUT)
def http(path,data=None,timeout=14):
 req=urllib.request.Request('http://127.0.0.1:8100'+path,data=json.dumps(data).encode() if data is not None else None,headers={'Content-Type':'application/json'})
 try:return json.load(urllib.request.urlopen(req,timeout=timeout)).get('value')
 except Exception as e:
  log.write(path+' '+str(e)+'\n')
  return None
for j in range(150):
 if wda.poll() is not None:raise RuntimeError('Driver exited; see driver.log')
 if http('/status',timeout=2):break
 time.sleep(2)
try:
 log.write('hinge response '+str(http('/wda/device/hingeAngle',{'angle':180},35))+'\n')
 read=run('xcrun','devicectl','device','info','displays','--device',uid,'--quiet','--json-output','-')
 for _ in range(15):
  ds=json.loads(read)['result']['displays'];panel=next(d for d in ds if not d.get('primary',False))
  if panel.get('backlightState')=='activeOn':break
  time.sleep(1.2);read=run('xcrun','devicectl','device','info','displays','--device',uid,'--quiet','--json-output','-')
 (out/'displays.json').write_text(read)
 if panel.get('backlightState')!='activeOn':raise RuntimeError('Hinge command completed without an active inner panel')
 session=http('/session',{'capabilities':{'alwaysMatch':{'bundleId':pl['CFBundleIdentifier'],'shouldWaitForQuiescence':False}}},50) or {}
 sid=session.get('sessionId');assert sid,session
 prefix='/session/'+sid
 http(prefix+'/appium/settings',{'settings':{'currentDisplayId':int(panel['displayId']),'waitForIdleTimeout':0,'animationCoolOffTimeout':.1}})
 dest=out/'inner';dest.mkdir()
 def screenshot(n):
  time.sleep(.7);subprocess.run(['xcrun','simctl','io',uid,'screenshot','--display='+str(panel['displayId']),str(dest/(n+'.png'))],timeout=12,check=True)
 def el(q,style='accessibility id'):
  obj=http(prefix+'/element',{'using':style,'value':q})
  return next(iter(obj.values())) if isinstance(obj,dict) and obj else None
 def act(q,style='accessibility id',hold=False):
  e=el(q,style)
  if not e:return False
  ref={'element-6066-11e4-a52e-4f735466cecf':e}
  actions=[{'type':'pointerMove','duration':0,'origin':ref,'x':0,'y':0},{'type':'pointerDown','button':0},{'type':'pause','duration':850 if hold else 80},{'type':'pointerUp','button':0}]
  http(prefix+'/actions',{'actions':[{'type':'pointer','id':'finger','parameters':{'pointerType':'touch'},'actions':actions}]},18);time.sleep(.5);return True
 def launch(*args):
  bid=pl['CFBundleIdentifier'];http(prefix+'/wda/apps/terminate',{'bundleId':bid});http(prefix+'/wda/apps/launch',{'bundleId':bid,'arguments':list(args),'shouldWaitForQuiescence':False},24);time.sleep(2.8)
 def swipe(axis):
  w,h=panel['bounds'][1];scale=panel.get('pointScale',3);w/=scale;h/=scale
  x0,y0,x1,y1=(.73,.84,.26,.84) if axis=='h' else (.52,.74,.52,.36)
  http(prefix+'/wda/dragfromtoforduration',dict(fromX=w*x0,fromY=h*y0,toX=w*x1,toY=h*y1,duration=.28));time.sleep(.4)
 def song(name):
  for _ in range(8):
   if act('type == "XCUIElementTypeButton" AND label BEGINSWITH "'+name+'" AND visible == 1','predicate string'):return True
   swipe('v')
  return False
 def waitfor(label,seconds=10):
  end=time.time()+seconds
  while time.time()<end:
   if el(label):return True
   time.sleep(.35)
  return False
 launch('--editor-check')
 if waitfor('Play') and act('Play'):
  time.sleep(1.25);screenshot('01');time.sleep(.5);screenshot('01b')
 launch('--note-sound-check')
 if waitfor('staff-note-0-4') and act('staff-note-0-4',hold=True) and waitfor('Sound length, Long'):
  act('Big pitch change, Low');act('Sound length, Long');screenshot('04')
 launch('--editor-check')
 for _ in range(6):
  if act('expand-guitar') and waitfor('variant-violin',3):
   screenshot('02');break
  # Name the scroll view as the gesture origin so the touch is assigned to the real inner display.
  tr=el('sound-tray')
  if tr:
   ref={'element-6066-11e4-a52e-4f735466cecf':tr}
   ac=[{'type':'pointerMove','duration':0,'origin':ref,'x':85,'y':0},{'type':'pointerDown','button':0},{'type':'pointerMove','duration':350,'origin':ref,'x':-78,'y':0},{'type':'pointerUp','button':0}]
   http(prefix+'/actions',{'actions':[{'type':'pointer','id':'finger','parameters':{'pointerType':'touch'},'actions':ac}]},15);time.sleep(.5)
 finally_marker=True
finally:
 wda.terminate();wdalog.close();log.close()
