import os, sys, select, subprocess
KD = '/mnt/c/Users/Administrator/AppData/Local/Temp/windbg_amd64/kd.exe'
LOG = '/tmp/kd_session3.log'
CF = r'C:\Users\Administrator\AppData\Local\Temp\opencode\kd_cmds.txt'
try: os.unlink(LOG)
except FileNotFoundError: pass
logf = open(LOG, 'wb', buffering=0)
args = [KD, '-k', 'net:port=50005,key=1.2.3.4', '-b', '-cf', CF,
        '-y', r'srv*C:\Users\Administrator\AppData\Local\Temp\symbols*https://msdl.microsoft.com/download/symbols']
p = subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
logf.write(('[BRIDGE] started pid %d %r\n' % (p.pid, args)).encode())
while True:
    r, _, _ = select.select([p.stdout], [], [], 0.2)
    if p.stdout in r:
        data = os.read(p.stdout.fileno(), 65536)
        if not data: break
        logf.write(data)
    if p.poll() is not None:
        try:
            data = p.stdout.read()
            if data: logf.write(data)
        except Exception: pass
        logf.write(('[BRIDGE] kd exited rc=%s\n' % p.returncode).encode())
        break
logf.close()
