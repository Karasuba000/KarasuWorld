# -*- coding: utf-8 -*-
"""乌羽世界 启动器：定位引擎 exe 并启动工程，输出留痕到 game.log"""
import os
import subprocess

here = os.path.dirname(os.path.abspath(__file__))  # <工程>/tools
proj = os.path.dirname(here)                       # <工程> 根
godot = os.path.join(proj, "..", "godot", "Godot_v4.7.2-stable_win64_console.exe")
log_path = os.path.join(proj, "game.log")

logf = open(log_path, "wb")
flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
proc = subprocess.Popen(
    [godot, "--path", proj],
    cwd=proj,
    stdout=logf,
    stderr=subprocess.STDOUT,
    creationflags=flags,
)
