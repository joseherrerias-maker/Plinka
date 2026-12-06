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
# Manipulate the actual hinge on the disposable simulated device. The program under test is unchanged.
ctl=str(Path(os.environ['RUNNER_TEMP'])/'duoctl/bin/duoctl');os.environ['DUOCTL_UDID']=uid
log=(out/'panel.log').open('w',buffering=1)
def tool(*args,timeout=22):
 try:
  proc=subprocess.run([str(a) for a in args],capture_output=True,text=True,timeout=timeout)
  if proc.returncode:log.write(str(args[:4])+' '+proc.stderr[-700:]+'\n')
  return proc.stdout.strip()
 except (OSError,subprocess.TimeoutExpired) as exc:log.write(str(exc)+'\n');return ''
panel='inner' if key.endswith('inner') else 'outer'
ax=Path(os.environ['RUNNER_TEMP'])/'devicehub-ax/.build/release/ax'
hub=Path(os.environ['DEVELOPER_DIR'])/'Applications/DeviceHub.app'
tool('open','-a',str(hub) if hub.exists() else 'DeviceHub','--args','-CurrentDeviceUDID',uid);time.sleep(5)
def axcmd(*args,timeout=20):return tool(ax,'--device',uid,*args,timeout=timeout)
axcmd('select',uid,timeout=35);axcmd('pose','open',timeout=45)
time.sleep(2)
(out/'state.json').write_text(axcmd('state'))
info=json.loads(run('xcrun','devicectl','device','info','displays','--device',uid,'--quiet','--json-output','-'))['result']
(out/'displays.json').write_text(json.dumps(info,indent=2))
display=next((d for d in info['displays'] if d.get('primary',False)==(panel=='outer') and d.get('active',True) and d.get('backlightState')!='off'),None)
if display is None:raise ValueError('Requested panel not lit; camera withheld')
folder=out/panel;folder.mkdir(exist_ok=True)
def launch(*args):
 tool('xcrun','simctl','launch','--terminate-running-process',uid,pl['CFBundleIdentifier'],*args)
 time.sleep(4.0)
def snap(n):
 tool('xcrun','simctl','io',uid,'screenshot','--display='+str(display['displayId']),folder/(n+'.png'),timeout=35)
def tree():
 outp=tool(ctl,'elements')
 try:return json.loads(outp)
 except:return []
bounds=display['bounds'][1];scale=display.get('pointScale',3);w,h=[s/scale for s in bounds]
def element(label,field='label',prefix=False):
 for e in tree():
  t=e.get(field) or ''
  if (prefix and t.startswith(label) or t==label):
   f=e['frame'];x=f['x']+f['width']*.45;y=f['y']+f['height']*.5
   if 0<x<w and 0<y<h:return x,y
def act(label,field='label',prefix=False,hold=False):
 p=element(label,field,prefix)
 if not p:return False
 tool(ctl,'long-press' if hold else 'tap',*map(lambda x:str(round(x,2)),p));time.sleep(.6);return True
def accessible(q,field='label'):
 key=q
 if act(q,field):return True
 return bool(axcmd('tap',key))
launch();snap('08')
launch('--thumbnail-check');snap('07')
launch('--editor-check');snap('03')
axcmd('tap','Play',timeout=12);time.sleep(.9)
if element('Stop') or element('Pause') or 'Pause' in axcmd('screen'):
 snap('01');time.sleep(.7);snap('01b')
else:
 if accessible('Play'):time.sleep(1);snap('01');time.sleep(.6);snap('01b')
launch('--note-sound-check')
r=axcmd('action','staff-note-0-4','Make your sound',timeout=14)
if not element('Sound length, Long'):act('staff-note-0-4','identifier',hold=True)
if element('Sound length, Long') or 'Sound length' in axcmd('screen'):
 accessible('Big pitch change, Low');accessible('Sound length, Long');snap('04')
launch('--editor-check')
axcmd('scroll','right','--to','More Guitar sounds','--pages','4',timeout=20)
for i in range(4):
 if accessible('More Guitar sounds') or act('expand-guitar','identifier'):
  if element('variant-violin','identifier') or 'Violin' in axcmd('screen'):snap('02');break
 tool(ctl,'swipe',str(round(w*.73)),str(round(h*.85)),str(round(w*.30)),str(round(h*.85)),timeout=10)
launch('--orchestra-check')
accessible('Animals');snap('05')
if accessible('Fun'):snap('05b')
launch();doc=Path(run('xcrun','simctl','get_app_container',uid,pl['CFBundleIdentifier'],'data'))/'Documents'
if accessible('Sample Songs'):snap('06')
# Fallbacks use actual app-owned fixture launch paths when UI accessibility is unavailable.
if not (folder/'05.png').exists():
 launch('--orchestra-check');snap('05')
if not (folder/'06.png').exists():
 launch('--visual-tour');req=doc/'visual-ready.txt';ack=doc/'visual-ack.txt';done=set();end=time.time()+65
 while time.time()<end:
  if req.exists():
   nm=req.read_text()
   if nm not in done:
    done.add(nm)
    if nm=='portrait-06-samples':snap('06')
    ack.write_text(nm)
    if nm=='portrait-06-samples':break
  time.sleep(.15)
log.close()
print(sorted(p.name for p in folder.glob('*.png')))
