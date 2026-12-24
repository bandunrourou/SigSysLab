@echo off
chcp 936 >nul
cd /d "%~dp0"
echo Starting Cangjie Signals and Systems Lab ...
start "CangjieLab" /min "%~dp0信号与系统虚拟仿真实验平台.exe" serve 8770
ping -n 3 127.0.0.1 >nul
start "" "http://127.0.0.1:8770/"
