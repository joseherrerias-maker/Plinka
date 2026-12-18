"""Debug-only screen capture. No distribution target, account or provisioning profile."""
import subprocess as sp, json, os, sys, time, shutil, pathlib
P=pathlib.Path
mode=sys.argv[1]
folder=P(__file__).parent
tmp=P(os.environ['RUNNER_TEMP'])
out=P('rushes')
out.mkdir(exist_ok=True)
def cmd(*args):
 return sp.check_output(args,text=True).strip()
def sim(*args):
 return cmd('xcrun','simctl',*args)
profiles={'phone':['iPhone 17 Pro Max','iPhone 16 Pro Max'], 'wide':['iPhone Duo','iPhone 17 Pro Max','iPhone 16 Pro Max'], 'tablet':['iPad Pro 13-inch (M4)','iPad Pro 13-inch (M5)','iPad Pro 11-inch (M4)']}
types=json.loads(sim('list','devicetypes','-j'))['devicetypes']
runtimes=json.loads(sim('list','runtimes','-j'))['runtimes']
choices=[(d,r) for name in profiles[mode] for d in types if d['name']==name for r in reversed(runtimes) if r['isAvailable'] and r['name'].startswith('iOS') and any(t['identifier']==d['identifier'] for t in r['supportedDeviceTypes'])]
kind,osver=choices[0]
print(kind['name'],osver['name'])
(out/'source.txt').write_text(kind['name']+' / '+osver['name']+' / '+mode)
device=sim('create','Discover '+mode,kind['identifier'],osver['identifier'])
try:
 sim('boot',device)
 # Apply the fixture only to this simulator checkout, keeping release sources unchanged.
 src=P('ios/Plinka')
 def extend(filename,needle,insert,extra):
  f=src/filename
  text=f.read_text()
  assert text.count(needle)==1
  f.write_text(text.replace(needle,needle+'\n'+insert)+'\n#if DEBUG && targetEnvironment(simulator)\n'+(folder/extra).read_text()+'\n#endif\n')
 extend('AudioPlayer.swift','private var elapsedAudioTime: TimeInterval? {','        if let position = PreviewClock.position { return position }','Clock.swift')
 extend('ComposerView.swift','await runVisualTourIfRequested()','            if let mode = ProcessInfo.processInfo.environment["DISCOVER"] { await recordDiscover(mode) }','Capture.swift')
 sp.run(['bash','ios/scripts/prepare-app-icon.sh'],check=True)
 sp.run(['xcodebuild','-quiet','-project','ios/Plinka.xcodeproj','-scheme','Plinka','-configuration','Debug','-sdk','iphonesimulator','-destination','generic/platform=iOS Simulator','-derivedDataPath',str(tmp/'Discover'),'ARCHS=arm64','CODE_SIGNING_ALLOWED=NO','build'],check=True)
 print('Built. Waiting for simulator.')
 sim('bootstatus',device,'-b')
 bundle='com.joseherrerias.plinka'
 app=tmp/'Discover/Build/Products/Debug-iphonesimulator/Plinka.app'
 sim('install',device,str(app))
 docs=P(sim('get_app_container',device,bundle,'data'))/'Documents'
 os.environ['SIMCTL_CHILD_DISCOVER']=mode
 if mode=='tablet':
  with (tmp/'driver.log').open('w') as log:
   driver=sp.Popen(['xcodebuild','test','-project','ios/VisualDriver/VisualDriver.xcodeproj','-scheme','VisualDriver','-destination','id='+device,'-parallel-testing-enabled','NO','-only-testing:VisualDriver/VisualDriver','CODE_SIGNING_ALLOWED=NO'],stdout=log,stderr=sp.STDOUT)
 else:
  print(sim('launch',device,bundle))
 clips=docs/'Film'
 t=time.monotonic()
 last=-1
 while time.monotonic()-t<1100:
  if (docs/'finished.txt').exists():break
  j=len(list(clips.glob('*.jpg')))
  if j//40!=last:
   print(j,'frames',int(time.monotonic()-t),'seconds')
   last=j//40
  if mode=='tablet' and not j and driver.poll() is not None:
   print((tmp/'driver.log').read_text()[-1800:])
   break
  if time.monotonic()-t>340 and not j:
   print('No frames yet.');break
  time.sleep(3)
 if clips.exists():shutil.copytree(clips,out,dirs_exist_ok=True)
 if not (docs/'finished.txt').exists():
  sim('io',device,'screenshot',str(out/'troubleshoot.png'))
  raise RuntimeError('Capture did not finish')
 result=(docs/'finished.txt').read_text()
 print(result)
 assert result.startswith('PASS')
finally:
 if 'driver' in locals() and driver.poll() is None:driver.terminate()
 sp.call(['xcrun','simctl','shutdown',device])
 sp.call(['xcrun','simctl','delete',device])
