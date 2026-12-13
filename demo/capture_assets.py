"""Capture recruiter assets with headless Chrome (no account, no password).

Outputs (all derived from fictional demo data):
  docs/architecture.png          architecture diagram (docs/architecture.html)
  demo/3d-scene.png              three.js floor plan screenshot
  demo/dashboard-fallback.png    dashboard in fallback mode (no DB needed)
  demo/flythrough.webm           looping webm assembled from stills + Blender frames if present
  demo/flythrough.gif            gif version for GitHub README

Usage (repo root):  python demo/capture_assets.py
Requires: Google Chrome installed. three.js needs internet once (CDN).
Blender frames (if rendered to demo/flythrough/frame_*.png) are woven in automatically.
"""
import os, shutil, subprocess, sys, time, urllib.request

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHROME_CANDIDATES = [
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
    os.path.expandvars(r"%LOCALAPPDATA%\Google\Chrome\Application\chrome.exe"),
]
CHROME = next((c for c in CHROME_CANDIDATES if os.path.exists(c)), None)
if not CHROME:
    sys.exit("Chrome not found; install Google Chrome or set CHROME path in capture_assets.py")

def shot(url, out, w=1600, h=1000, wait=6):
    os.makedirs(os.path.dirname(out), exist_ok=True)
    cmd = [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
           f"--window-size={w},{h}", f"--virtual-time-budget={wait*1000}",
           f"--screenshot={out}", url]
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=180)
    ok = os.path.exists(out) and os.path.getsize(out) > 5000
    print(("OK  " if ok else "FAIL"), out, os.path.getsize(out) if os.path.exists(out) else 0)
    if not ok:
        print(r.stderr[-800:])
    return ok

def file_url(p):
    return "file:///" + p.replace("\\", "/")

def main():
    # 1) architecture diagram
    shot(file_url(os.path.join(REPO, "docs/architecture.html")),
         os.path.join(REPO, "docs/architecture.png"), 1568, 900, wait=2)
    # 2) 3D floor plan (serve folder so orders.json fetches; file:// fetch of json is blocked)
    import http.server, threading
    os.chdir(REPO)
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", 8765), http.server.SimpleHTTPRequestHandler)
    t = threading.Thread(target=srv.serve_forever, daemon=True); t.start()
    try:
        shot("http://127.0.0.1:8765/demo/3d/index.html",
             os.path.join(REPO, "demo/3d-scene.png"), 1600, 1000, wait=10)
    finally:
        srv.shutdown()
    # 3) dashboard fallback preview (no DB env -> clearly labelled fallback)
    env = dict(os.environ)
    for k in ("DB_HOST", "DB_PORT", "DB_USER", "DB_PASS", "DB_NAME"):
        env.pop(k, None)
    env["STREAMLIT_BROWSER_GATHER_USAGE_STATS"] = "false"
    proc = subprocess.Popen(
        [sys.executable, "-m", "streamlit", "run", "dashboard/app.py",
         "--server.port", "8799", "--server.headless", "true"],
        cwd=REPO, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(40):
            try:
                urllib.request.urlopen("http://127.0.0.1:8799/_stcore/health", timeout=2)
                break
            except Exception:
                time.sleep(1)
        time.sleep(30)  # real time: headless Chrome --virtual-time-budget alone does not boot Streamlit's websocket app
        shot("http://127.0.0.1:8799/?pg=1",
             os.path.join(REPO, "demo/dashboard-fallback.png"), 1600, 1100, wait=20)
    finally:
        proc.terminate()
    # 4) video: Blender frames if present, else stills slideshow with zoompan
    frames_dir = os.path.join(REPO, "demo/flythrough")
    frames = sorted(f for f in os.listdir(frames_dir) if f.startswith("frame_")) if os.path.isdir(frames_dir) else []
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        print("ffmpeg not found; skipped video"); return
    webm = os.path.join(REPO, "demo/flythrough.webm"); gif = os.path.join(REPO, "demo/flythrough.gif")
    if frames:
        pat = os.path.join(frames_dir, "frame_%04d.png")
        # VP9 needs yuv420p here; without format conversion ffmpeg exits -22 (verified on this PC).
        subprocess.run([ffmpeg, "-y", "-framerate", "30", "-i", pat,
                        "-vf", "scale=640:360:flags=lanczos,format=yuv420p",
                        "-c:v", "libvpx-vp9", "-crf", "32", "-b:v", "0", "-an", webm], check=False)
        subprocess.run([ffmpeg, "-y", "-framerate", "30", "-i", pat,
                        "-vf", "fps=10,scale=640:-1:flags=lanczos,palettegen=max_colors=128",
                        os.path.join(REPO, "demo/_pal.png")], check=False)
        subprocess.run([ffmpeg, "-y", "-framerate", "30", "-i", pat,
                        "-i", os.path.join(REPO, "demo/_pal.png"),
                        "-lavfi", "fps=10,scale=640:-1:flags=lanczos[x];[x][1:v]paletteuse", gif], check=False)
    else:
        stills = [os.path.join(REPO, "docs/architecture.png"),
                  os.path.join(REPO, "demo/dashboard-fallback.png"),
                  os.path.join(REPO, "demo/3d-scene.png")]
        segs = []
        for idx, s in enumerate(stills):
            if not os.path.exists(s):
                continue
            seg = os.path.join(REPO, f"demo/_seg{idx}.webm"); segs.append(seg)
            subprocess.run([ffmpeg, "-y", "-loop", "1", "-t", "3", "-i", s,
                            "-vf", "scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:(ow-iw)/2:(oh-ih)/2,fps=30,fade=t=in:st=0:d=0.4,fade=t=out:st=2.6:d=0.4",
                            "-c:v", "libvpx-vp9", "-crf", "32", "-b:v", "0", "-an", seg], check=False)
        if segs:
            manifest = os.path.join(REPO, "demo/_concat.txt")
            with open(manifest, "w") as f:
                for sg in segs:
                    f.write(f"file '{sg.replace(chr(39), chr(39)+chr(92)+chr(39)+chr(39))}'\n")
            subprocess.run([ffmpeg, "-y", "-f", "concat", "-safe", "0", "-i", manifest,
                            "-c:v", "libvpx-vp9", "-crf", "32", "-b:v", "0", "-an", webm], check=False)
            for tmp in segs + [manifest]:
                if os.path.exists(tmp):
                    os.remove(tmp)
        subprocess.run([ffmpeg, "-y", "-i", webm, "-vf", "fps=10,scale=640:-1:flags=lanczos,palettegen=max_colors=128",
                        os.path.join(REPO, "demo/_pal.png")], check=False)
        subprocess.run([ffmpeg, "-y", "-i", webm, "-i", os.path.join(REPO, "demo/_pal.png"),
                        "-lavfi", "[0:v][1:v]paletteuse", gif], check=False)
    pal = os.path.join(REPO, "demo/_pal.png")
    if os.path.exists(pal):
        os.remove(pal)
    for f in (webm, gif):
        print(("OK  " if os.path.exists(f) else "FAIL"), f, os.path.getsize(f) if os.path.exists(f) else 0)

if __name__ == "__main__":
    main()
