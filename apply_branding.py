import os
import subprocess
import shutil

print("=== Starting Grafana Branding Customization ===")

PATCH_DIR = "/tmp/grafana_branding_patch"
HOST_CUSTOM_DIR = "/home/ubuntu/monitoring/custom"
COMPOSE_FILE = "/home/ubuntu/monitoring/docker-compose.yml"

os.makedirs(PATCH_DIR, exist_ok=True)
os.makedirs(f"{HOST_CUSTOM_DIR}/build", exist_ok=True)
os.makedirs(f"{HOST_CUSTOM_DIR}/views", exist_ok=True)
os.makedirs(f"{HOST_CUSTOM_DIR}/img", exist_ok=True)

# 1. Copy files from running container
files_to_patch = [
    ("public/build/6540.a30454ce5fbe65a84f5f.js", "build/6540.a30454ce5fbe65a84f5f.js"),
    ("public/build/9521.dc7c5b67367c82d3d149.js", "build/9521.dc7c5b67367c82d3d149.js"),
    ("public/build/welcomeBanner.1a9b950f3cb6aa68115f.js", "build/welcomeBanner.1a9b950f3cb6aa68115f.js"),
    ("public/build/gettingStartedPanel.b7a0941d5a550eaa5ae4.js", "build/gettingStartedPanel.b7a0941d5a550eaa5ae4.js"),
    ("public/views/index.html", "views/index.html"),
    ("public/img/grafana_icon.svg", "img/grafana_icon.svg")
]

for cont_path, rel_path in files_to_patch:
    dest = f"{PATCH_DIR}/{rel_path}"
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    cmd = f"sudo docker cp grafana:/usr/share/grafana/{cont_path} {dest}"
    res = subprocess.run(cmd, shell=True, capture_output=True, text=True)
    print(f"Extracted {cont_path} -> returncode {res.returncode}")

# 2. Patch JS bundles
js_files = [
    f"{PATCH_DIR}/build/6540.a30454ce5fbe65a84f5f.js",
    f"{PATCH_DIR}/build/9521.dc7c5b67367c82d3d149.js",
    f"{PATCH_DIR}/build/welcomeBanner.1a9b950f3cb6aa68115f.js",
    f"{PATCH_DIR}/build/gettingStartedPanel.b7a0941d5a550eaa5ae4.js"
]

for jf in js_files:
    if os.path.exists(jf):
        with open(jf, "rb") as f:
            content = f.read()
        before_len = len(content)
        content = content.replace(b"Welcome to Grafana", b"Welcome to HealthAssistant")
        content = content.replace(b"\"welcome-to-grafana\":\"Welcome to Grafana\"", b"\"welcome-to-grafana\":\"Welcome to HealthAssistant\"")
        with open(jf, "wb") as f:
            f.write(content)
        print(f"Patched {os.path.basename(jf)} (len changed from {before_len} to {len(content)})")

# 3. Patch index.html
index_html_path = f"{PATCH_DIR}/views/index.html"
if os.path.exists(index_html_path):
    with open(index_html_path, "r", encoding="utf-8") as f:
        html = f.read()
    html = html.replace("<title>[[.AppTitle]]</title>", "<title>HealthAssistant 인프라 관제 센터</title>")
    with open(index_html_path, "w", encoding="utf-8") as f:
        f.write(html)
    print("Patched index.html title")

# 4. Create custom HealthAssistant Logo SVG
ha_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" fill="none">
  <defs>
    <linearGradient id="ha_grad" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#38bdf8"/>
      <stop offset="50%" stop-color="#3b82f6"/>
      <stop offset="100%" stop-color="#10b981"/>
    </linearGradient>
    <filter id="ha_glow" x="-20%" y="-20%" width="140%" height="140%">
      <feGaussianBlur stdDeviation="2.5" result="blur" />
      <feComposite in="SourceGraphic" in2="blur" operator="over"/>
    </filter>
  </defs>
  <!-- Background Shield Badge -->
  <rect width="100" height="100" rx="22" fill="#0b0f17" stroke="#1e293b" stroke-width="2"/>
  <path d="M50 14 C72 14 86 24 86 46 C86 72 50 88 50 88 C50 88 14 72 14 46 C14 24 28 14 50 14 Z" fill="url(#ha_grad)" fill-opacity="0.12" stroke="url(#ha_grad)" stroke-width="2.5"/>
  <!-- Heartbeat ECG Waveform -->
  <path d="M20 52 L34 52 L40 38 L46 64 L52 32 L58 58 L62 52 L80 52" stroke="url(#ha_grad)" stroke-width="4.5" stroke-linecap="round" stroke-linejoin="round" filter="url(#ha_glow)"/>
  <!-- Healthcare Cross Indicator -->
  <path d="M50 23 L50 29 M47 26 L53 26" stroke="#38bdf8" stroke-width="2" stroke-linecap="round"/>
</svg>"""

svg_path = f"{PATCH_DIR}/img/grafana_icon.svg"
with open(svg_path, "w", encoding="utf-8") as f:
    f.write(ha_svg)
print("Generated custom HealthAssistant SVG logo")

# 5. Copy patched files back into running container
for cont_path, rel_path in files_to_patch:
    src = f"{PATCH_DIR}/{rel_path}"
    cmd = f"sudo docker cp {src} grafana:/usr/share/grafana/{cont_path}"
    res = subprocess.run(cmd, shell=True, capture_output=True, text=True)
    print(f"Copied {src} -> container /usr/share/grafana/{cont_path}: code {res.returncode}")

    # Also persist to host custom dir
    host_target = f"{HOST_CUSTOM_DIR}/{rel_path}"
    shutil.copy2(src, host_target)

print(f"Persisted all customized assets to {HOST_CUSTOM_DIR}")

# 6. Update docker-compose.yml to mount these custom assets permanently
with open(COMPOSE_FILE, "r", encoding="utf-8") as f:
    compose_txt = f.read()

# Add volumes if not already present
volume_mounts = """    volumes:
      - grafana_data:/var/lib/grafana
      - ./custom/build/6540.a30454ce5fbe65a84f5f.js:/usr/share/grafana/public/build/6540.a30454ce5fbe65a84f5f.js
      - ./custom/build/9521.dc7c5b67367c82d3d149.js:/usr/share/grafana/public/build/9521.dc7c5b67367c82d3d149.js
      - ./custom/build/welcomeBanner.1a9b950f3cb6aa68115f.js:/usr/share/grafana/public/build/welcomeBanner.1a9b950f3cb6aa68115f.js
      - ./custom/build/gettingStartedPanel.b7a0941d5a550eaa5ae4.js:/usr/share/grafana/public/build/gettingStartedPanel.b7a0941d5a550eaa5ae4.js
      - ./custom/views/index.html:/usr/share/grafana/public/views/index.html
      - ./custom/img/grafana_icon.svg:/usr/share/grafana/public/img/grafana_icon.svg"""

if "./custom/img/grafana_icon.svg" not in compose_txt:
    compose_txt = compose_txt.replace("    volumes:\n      - grafana_data:/var/lib/grafana", volume_mounts)
    with open(COMPOSE_FILE, "w", encoding="utf-8") as f:
        f.write(compose_txt)
    print("Updated docker-compose.yml with permanent volume mounts")

print("=== Grafana Branding Customization Complete! ===")
