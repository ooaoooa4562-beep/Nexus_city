"""Configure the Godot editor's host paths after its first headless import."""
import os
import re
from pathlib import Path

config = Path(os.environ.get("XDG_CONFIG_HOME",Path.home()/".config"))/"godot/editor_settings-4.7.tres"
text = config.read_text()
for key, var in [("android_sdk_path","ANDROID_HOME"),("java_sdk_path","JAVA_HOME")]:
    path = Path(os.environ[var]).resolve()
    if not path.is_dir():
        raise SystemExit(f"{var} directory missing")
    value = f'export/android/{key} = "{path.as_posix()}"'
    pattern = rf'^export/android/{key} = .*'
    if re.search(pattern,text,re.MULTILINE):
        text = re.sub(pattern,lambda _: value,text,flags=re.MULTILINE)
    else:
        text=text.replace("[resource]","[resource]\n"+value,1)
config.write_text(text)
