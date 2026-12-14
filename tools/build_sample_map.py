#!/usr/bin/env python3
"""Sinh assets/hospital_map.json mẫu (toạ độ tính bằng mét, trục y hướng xuống).
Dùng làm ví dụ định dạng; với bệnh viện thật, hãy vẽ lại nút/cạnh theo mặt bằng."""
import json, os

FLOORS = [1, 2, 3]
C = [(4, 28), (23, 28), (42, 28), (61, 28), (80, 28), (42, 8), (42, 48)]
SEG = [(0, 1), (1, 2), (2, 3), (3, 4), (5, 2), (2, 6)]
SLOT = {  # x, y, w, h, cạnh có cửa (b=dưới, t=trên, l=trái)
    'TL1': (4, 12, 16.8, 13.6, 'b'), 'TL2': (22.4, 12, 17.6, 13.6, 'b'),
    'TR1': (44.4, 14.4, 16, 11.2, 'b'), 'TR2': (62, 12, 18, 13.6, 'b'),
    'BL1': (4, 30.4, 16.8, 13.6, 't'), 'BL2': (22.4, 30.4, 17.6, 13.6, 't'),
    'BR1': (44.4, 30.4, 16, 13.6, 't'), 'BR2': (62, 30.4, 18, 13.6, 't'),
    'LIFT': (44.4, 4, 10, 8, 'l'), 'GATE': (35, 49.6, 14, 5.6, 't'),
}
ROOMS = [
    # floor, slot, id, name, short, category, keywords
    (1, 'TL1', 'tiep-don', 'Tiếp đón & Đăng ký khám', 'Tiếp đón', 'reception', 'dang ky lay so kham benh bhyt'),
    (1, 'TL2', 'cap-cuu', 'Khoa Cấp cứu', 'Cấp cứu', 'emergency', 'cap cuu khan cap 115'),
    (1, 'TR1', 'nha-thuoc', 'Nhà thuốc', 'Nhà thuốc', 'pharmacy', 'mua thuoc don thuoc'),
    (1, 'TR2', 'thu-ngan', 'Thu ngân – Viện phí', 'Thu ngân', 'payment', 'dong tien vien phi thanh toan'),
    (1, 'BL1', 'xet-nghiem', 'Khoa Xét nghiệm', 'Xét nghiệm', 'lab', 'lay mau mau nuoc tieu'),
    (1, 'BL2', 'cdha', 'Chẩn đoán hình ảnh (X-quang, CT, siêu âm)', 'X-quang · CT', 'imaging', 'x quang ct mri sieu am chup'),
    (1, 'BR1', 'wc-1', 'Nhà vệ sinh tầng 1', 'WC', 'wc', 'toilet ve sinh'),
    (2, 'TL1', 'noi', 'Khoa Nội tổng hợp', 'Khoa Nội', 'clinic', 'noi kham noi'),
    (2, 'TL2', 'nhi', 'Khoa Nhi', 'Khoa Nhi', 'clinic', 'tre em nhi'),
    (2, 'TR1', 'rhm', 'Khoa Răng Hàm Mặt', 'Răng Hàm Mặt', 'clinic', 'rang ham mat nha khoa'),
    (2, 'TR2', 'tmh', 'Khoa Tai Mũi Họng', 'Tai Mũi Họng', 'clinic', 'tai mui hong'),
    (2, 'BL1', 'mat', 'Khoa Mắt', 'Khoa Mắt', 'clinic', 'mat nhan khoa'),
    (2, 'BL2', 'da-lieu', 'Khoa Da liễu', 'Da liễu', 'clinic', 'da lieu'),
    (2, 'BR1', 'wc-2', 'Nhà vệ sinh tầng 2', 'WC', 'wc', 'toilet ve sinh'),
    (3, 'TL1', 'ngoai', 'Khoa Ngoại', 'Khoa Ngoại', 'clinic', 'ngoai khoa'),
    (3, 'TL2', 'phong-mo', 'Khu Phòng mổ', 'Phòng mổ', 'surgery', 'mo phau thuat'),
    (3, 'TR1', 'san', 'Khoa Sản phụ khoa', 'Sản phụ khoa', 'clinic', 'san phu khoa thai'),
    (3, 'TR2', 'icu', 'Hồi sức tích cực (ICU)', 'ICU', 'surgery', 'hoi suc icu'),
    (3, 'BL1', 'tim-mach', 'Khoa Tim mạch', 'Tim mạch', 'clinic', 'tim mach huyet ap'),
    (3, 'BL2', 'cang-tin', 'Căng tin', 'Căng tin', 'food', 'an uong ca phe'),
    (3, 'BR1', 'hanh-chinh', 'Phòng Hành chính', 'Hành chính', 'admin', 'hanh chinh giay to'),
    (1, 'GATE', 'cong-chinh', 'Cổng chính', 'Cổng chính', 'entrance', 'cong vao'),
]
for f in FLOORS:
    ROOMS.append((f, 'LIFT', f'thang-may-{f}', f'Sảnh thang máy tầng {f}', 'Thang máy', 'lift', 'thang may'))
    ROOMS.append((f, 'BR2', f'cau-thang-{f}', f'Cầu thang bộ tầng {f}', 'Cầu thang', 'stairs', 'cau thang bo'))

nodes, edges, rooms = {}, [], []

def nid(f, x, y):
    k = f'n{f}_{round(x*10)}_{round(y*10)}'
    nodes.setdefault(k, {'id': k, 'floor': f, 'x': round(x, 2), 'y': round(y, 2), 'kind': 'corridor'})
    return k

for f in FLOORS:
    proj = []
    for (fl, slot, rid, name, short, cat, kw) in ROOMS:
        if fl != f: continue
        x, y, w, h, side = SLOT[slot]
        if side == 'b': door, p = (x + w/2, y + h), (x + w/2, 28)
        elif side == 't': door, p = (x + w/2, y), (x + w/2, 48 if slot == 'GATE' else 28)
        else: door, p = (x, y + h/2), (42, y + h/2)
        proj.append(p)
        dk = nid(f, *door)
        nodes[dk]['kind'] = {'lift': 'lift', 'stairs': 'stairs', 'entrance': 'entrance'}.get(cat, 'door')
        pk = nid(f, *p)
        if dk != pk: edges.append({'a': pk, 'b': dk})
        rooms.append({'id': rid, 'name': name, 'short': short, 'floor': f, 'category': cat,
                      'keywords': kw, 'rect': [x, y, w, h], 'door': dk})
    for i, j in SEG:
        a, b = C[i], C[j]; hz = a[1] == b[1]
        pts = {a, b}
        for p in proj:
            if hz and p[1] == a[1] and min(a[0], b[0]) <= p[0] <= max(a[0], b[0]): pts.add(p)
            if not hz and p[0] == a[0] and min(a[1], b[1]) <= p[1] <= max(a[1], b[1]): pts.add(p)
        pts = sorted(pts, key=lambda q: q[0] if hz else q[1])
        for k in range(1, len(pts)):
            edges.append({'a': nid(f, *pts[k-1]), 'b': nid(f, *pts[k])})

door = {r['id']: r['door'] for r in rooms}
for f in FLOORS[:-1]:
    edges.append({'a': door[f'thang-may-{f}'], 'b': door[f'thang-may-{f+1}'], 'type': 'lift'})
    edges.append({'a': door[f'cau-thang-{f}'], 'b': door[f'cau-thang-{f+1}'], 'type': 'stairs'})

out = {
    'name': 'Bệnh viện mẫu',
    'northOffsetDeg': 0,
    'floorHeightM': 4.0,
    'floors': [{'level': f, 'name': f'Tầng {f}', 'outline': [2, 2, 80, 50] if f > 1 else [2, 2, 80, 54]} for f in FLOORS],
    'nodes': list(nodes.values()),
    'edges': edges,
    'rooms': rooms,
}
path = os.path.join(os.path.dirname(__file__), '..', 'assets', 'hospital_map.json')
with open(path, 'w', encoding='utf-8') as fh:
    json.dump(out, fh, ensure_ascii=False, indent=1)
print(len(nodes), 'nodes,', len(edges), 'edges,', len(rooms), 'rooms')
