#!/usr/bin/env python3
"""Sideload Dremio via the Roku developer installer; credentials stay in memory."""
import argparse, getpass, hashlib, html, ipaddress, pathlib, re, socket, subprocess, sys, time, urllib.error, urllib.request, xml.etree.ElementTree as ET
from console import redact
ROOT = pathlib.Path(__file__).resolve().parents[1]

def auth_config(password):
    escaped=password.replace('\\','\\\\').replace('"','\\"').replace('\r','\\r').replace('\n','\\n')
    return 'user = "rokudev:'+escaped+'"\n'

def capture(host,password):
    # Capture only our sideloaded app. Never capture another app or playback video.
    with urllib.request.urlopen(device_url(host,8060)+'/query/active-app',timeout=5) as response:
        active=ET.fromstring(response.read()).find('app')
    if active is None or active.get('id')!='dev': raise RuntimeError('Open the Dremio developer app before requesting a screenshot.')
    common=['curl','--config','-','--digest','--silent','--show-error','--header','Expect:','--connect-timeout','10','--max-time','30']
    result=subprocess.run(common+['--form-string','mysubmit=Screenshot',device_url(host)+'/plugin_inspect'],input=auth_config(password),text=True,capture_output=True)
    if result.returncode: raise RuntimeError('Screenshot request failed.')
    body=html.unescape(re.sub('<[^>]+>',' ',result.stdout)).lower()
    if 'screenshot not ok' in body or 'screenshot failed' in body: raise RuntimeError('Roku could not capture this screen. Stop playback and open a Dremio page.')
    result=subprocess.run(common+['--fail','--max-filesize','8388608',device_url(host)+'/pkgs/dev.jpg'],input=auth_config(password).encode(),capture_output=True)
    if result.returncode: raise RuntimeError('Could not download the Roku screenshot.')
    extension='jpg' if result.stdout.startswith(b'\xff\xd8') else 'png' if result.stdout.startswith(b'\x89PNG\r\n\x1a\n') else ''
    if not extension: raise RuntimeError('Roku did not return a valid screenshot image.')
    output=ROOT/'dist'/('roku-screen.'+extension);output.parent.mkdir(exist_ok=True)
    temporary=output.with_suffix('.part');temporary.write_bytes(result.stdout);temporary.replace(output)
    print('Screenshot saved: '+str(output),flush=True)
    return output

def device_url(host, port=80):
    ipaddress.ip_address(host)
    return f'http://{host}:{port}'

def install(host, package, password):
    base=device_url(host)
    package=pathlib.Path(package)
    if not package.is_file(): raise ValueError('Build the Roku ZIP first: cd roku && npm ci && npm run build')
    # curl negotiates Digest authentication before streaming the multipart body.
    # Pass the password over stdin, never argv, environment, a file, or logs.
    config=auth_config(password)
    # Roku's embedded HTTP server can discard larger multipart uploads when curl
    # adds Expect: 100-continue. Send the archive directly after Digest negotiation.
    command=['curl','--config','-','--digest','--silent','--show-error','--header','Expect:','--connect-timeout','10','--max-time','120',
             '--form-string','mysubmit=Install','--form',f'archive=@{package.resolve()};type=application/zip',
             '--write-out','\nDREMIO_HTTP:%{http_code}',base+'/plugin_install']
    result=subprocess.run(command,input=config,text=True,capture_output=True)
    if result.returncode: raise RuntimeError('Upload connection failed. Check that the TV is on the same network and Developer Mode is enabled. '+result.stderr.strip())
    body,_,code=result.stdout.rpartition('\nDREMIO_HTTP:')
    if code=='401': raise RuntimeError('The Roku developer password was not accepted. This is the password set in Developer Mode, not your Roku account password.')
    if code!='200': raise RuntimeError(f'Installer returned HTTP {code or "unknown"}.')
    text=html.unescape(re.sub('<[^>]+>',' ',body));text=re.sub(r'\s+',' ',text)
    if 'install failure' in text.lower() or 'compilation failed' in text.lower():
        # The debug socket does not always receive installer/ZIP errors.
        failure=re.search(r'(?is)(?:install failure|compilation failed).{0,900}',text)
        detail=redact(failure.group(0)) if failure else 'No error detail returned.'
        raise RuntimeError('The TV rejected the package. '+detail)
    if not any(word in text.lower() for word in ['install success','application received','identical to previous']): raise RuntimeError('The installer did not confirm success; inspect its status at '+base)
    print('Dremio installed. Open it from your Roku Home screen.')

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('host',help='Roku local IP address')
    parser.add_argument('--zip',type=pathlib.Path,default=ROOT/'dist/Dremio-roku.zip')
    parser.add_argument('--check',action='store_true',help='Read device info without installing')
    parser.add_argument('--watch',action='store_true',help='Keep the password in memory and install new verified builds until Ctrl+C')
    parser.add_argument('--logs',action='store_true',help='Read the BrightScript console (Ctrl+C to stop)')
    parser.add_argument('--capture',action='store_true',help='Capture the current Dremio screen instead of installing')
    args=parser.parse_args();device_url(args.host)
    if args.check:
        with urllib.request.urlopen(device_url(args.host,8060)+'/query/device-info',timeout=5) as response: root=ET.fromstring(response.read())
        print('Model:',root.findtext('model-name'),'OS:',root.findtext('software-version'),'Developer mode:',root.findtext('developer-enabled'));return
    if args.logs:
        with socket.create_connection((args.host,8085),timeout=5) as console:
            console.settimeout(None)
            # Read complete lines so a URL split across TCP packets cannot escape redaction.
            with console.makefile('r', encoding='utf-8', errors='replace') as lines:
                for line in lines:
                    sys.stdout.write(redact(line));sys.stdout.flush()
        return
    if not args.zip.is_file(): parser.error('Roku ZIP not found. Run npm run build from the roku folder.')
    print('Roku supports one sideloaded development app. Installing Dremio replaces that app, if present.')
    password=getpass.getpass('Roku developer password (hidden): ')
    if args.capture: capture(args.host,password);return
    install(args.host,args.zip,password)
    if args.watch:
        previous=hashlib.sha256(args.zip.read_bytes()).hexdigest()
        marker=args.zip.with_suffix(args.zip.suffix+'.sha256')
        print('Watching for completed Roku builds. Password stays only in memory. Ctrl+C stops.')
        capture_request=ROOT/'dist'/'capture.request'
        capture_result=ROOT/'dist'/'capture-result.json'
        print('Screenshot requests are enabled for this watch session.',flush=True)
        while True:
            time.sleep(2)
            if capture_request.is_file():
                nonce=capture_request.read_text().strip()
                try:
                    output=capture(args.host,password)
                    result={'request':nonce,'ok':True,'file':str(output)}
                except Exception as error:
                    result={'request':nonce,'ok':False,'error':redact(str(error))}
                    print('Screenshot not finished: '+result['error'],flush=True)
                import json
                capture_result.write_text(json.dumps(result))
                if capture_request.is_file() and capture_request.read_text().strip()==nonce: capture_request.unlink()
            if not marker.is_file() or not args.zip.is_file(): continue
            expected=marker.read_text().split()[0]
            actual=hashlib.sha256(args.zip.read_bytes()).hexdigest()
            if actual!=previous and actual==expected:
                try:
                    install(args.host,args.zip,password)
                    previous=actual
                except RuntimeError as error:
                    print('Upload not finished; retrying in 10 seconds. '+redact(str(error)),flush=True)
                    time.sleep(10)

if __name__=='__main__':
    try: main()
    except KeyboardInterrupt: pass
    except Exception as error:
        print(f'Could not finish: {error}',file=sys.stderr);sys.exit(1)
