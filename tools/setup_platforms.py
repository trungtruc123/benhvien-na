#!/usr/bin/env python3
"""Thêm quyền cần thiết vào android/ và ios/ sau khi chạy `flutter create`."""
import os, re, sys
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')

def patch_android():
    p = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'AndroidManifest.xml')
    if not os.path.exists(p): return print('Bỏ qua Android (chưa có thư mục android/)')
    s = open(p, encoding='utf-8').read()
    perms = ['ACCESS_FINE_LOCATION', 'ACCESS_COARSE_LOCATION', 'ACCESS_WIFI_STATE',
             'CHANGE_WIFI_STATE', 'NEARBY_WIFI_DEVICES', 'CAMERA']
    add = ''.join(f'    <uses-permission android:name="android.permission.{x}"/>\n'
                  for x in perms if f'permission.{x}"' not in s)
    s = re.sub(r'(<manifest[^>]*>\n)', r'\1' + add.replace('\\', '\\\\'), s, count=1)
    if 'TTS_SERVICE' not in s:
        q = ('    <queries>\n        <intent>\n            <action android:name="android.intent.action.TTS_SERVICE"/>\n'
             '        </intent>\n    </queries>\n')
        s = s.replace('</manifest>', q + '</manifest>')
    open(p, 'w', encoding='utf-8').write(s)
    g = os.path.join(ROOT, 'android', 'app', 'build.gradle.kts')
    if not os.path.exists(g): g = g[:-4]
    if os.path.exists(g):
        t = open(g, encoding='utf-8').read()
        t = re.sub(r'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 23', t)
        t = re.sub(r'minSdkVersion\s+flutter\.minSdkVersion', 'minSdkVersion 23', t)
        open(g, 'w', encoding='utf-8').write(t)
    print('Đã cập nhật quyền Android')

def patch_ios():
    p = os.path.join(ROOT, 'ios', 'Runner', 'Info.plist')
    if not os.path.exists(p): return print('Bỏ qua iOS (chưa có thư mục ios/)')
    s = open(p, encoding='utf-8').read()
    keys = {
        'NSCameraUsageDescription': 'Dùng camera để quét mã QR vị trí dán trong bệnh viện.',
        'NSMotionUsageDescription': 'Dùng cảm biến chuyển động và áp kế để theo dõi bước đi và tầng bạn đang đứng.',
        'NSLocationWhenInUseUsageDescription': 'Dùng để xác định vị trí của bạn trong bệnh viện.',
    }
    add = ''.join(f'\t<key>{k}</key>\n\t<string>{v}</string>\n' for k, v in keys.items() if k not in s)
    s = s.replace('<dict>\n', '<dict>\n' + add, 1)
    open(p, 'w', encoding='utf-8').write(s)
    pod = os.path.join(ROOT, 'ios', 'Podfile')
    if os.path.exists(pod):
        t = open(pod, encoding='utf-8').read()
        t = re.sub(r"^#?\s*platform :ios, '[\d.]+'", "platform :ios, '15.5'", t, flags=re.M)
        open(pod, 'w', encoding='utf-8').write(t)
    pbx = os.path.join(ROOT, 'ios', 'Runner.xcodeproj', 'project.pbxproj')
    if os.path.exists(pbx):
        t = open(pbx, encoding='utf-8').read()
        t = re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [\d.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 15.5;', t)
        open(pbx, 'w', encoding='utf-8').write(t)
    print('Đã cập nhật quyền iOS')

patch_android(); patch_ios()
