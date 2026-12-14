#!/usr/bin/env python3
"""In bảng mã QR "Bạn đang ở đây" cho từng khoa / sảnh / cổng.

    pip install qrcode pillow
    python3 tools/make_qr_codes.py            # -> qr_posters/*.png + qr_posters/tat_ca.pdf

Mỗi tấm khổ A6 (dán cạnh cửa, ngang tầm mắt). Nội dung mã: BVNAV:<room-id>.
"""
import argparse, json, os, sys

try:
    import qrcode
    from PIL import Image, ImageDraw, ImageFont
except ImportError:
    sys.exit('Cần cài: pip install qrcode pillow')

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
FONT_CANDIDATES = [
    '/System/Library/Fonts/Supplemental/Arial Unicode.ttf',
    '/System/Library/Fonts/Supplemental/Arial.ttf',
    '/Library/Fonts/Arial Unicode.ttf',
    'C:/Windows/Fonts/arial.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
]
BOLD_CANDIDATES = [
    '/System/Library/Fonts/Supplemental/Arial Bold.ttf',
    'C:/Windows/Fonts/arialbd.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
]


def font(cands, size, override=None):
    for p in ([override] if override else []) + cands:
        if p and os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default(size)


def wrap(draw, text, f, width):
    words, lines, cur = text.split(), [], ''
    for w in words:
        t = (cur + ' ' + w).strip()
        if draw.textlength(t, font=f) <= width:
            cur = t
        else:
            lines.append(cur); cur = w
    lines.append(cur)
    return lines


def poster(room, hospital, fonts):
    W, H = 1240, 1748  # A6 ở 300 dpi
    teal, red = (11, 79, 108), (229, 56, 59)
    img = Image.new('RGB', (W, H), 'white')
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, 300], fill=teal)
    d.text((70, 70), 'BẠN ĐANG Ở ĐÂY', font=fonts['big'], fill='white')
    d.text((70, 190), 'Quét mã bằng ứng dụng chỉ đường', font=fonts['small'], fill=(207, 230, 239))
    y = 360
    for line in wrap(d, room['name'], fonts['title'], W - 140):
        d.text((70, y), line, font=fonts['title'], fill=(13, 35, 48)); y += 98
    d.text((70, y + 6), f"Tầng {room['floor']}  ·  {hospital}", font=fonts['small'], fill=(83, 112, 126))
    qr = qrcode.QRCode(error_correction=qrcode.constants.ERROR_CORRECT_M, box_size=24, border=2)
    qr.add_data(f"BVNAV:{room['id']}")
    q = qr.make_image(fill_color=teal, back_color='white').convert('RGB')
    s = min(W - 260, H - y - 340)
    q = q.resize((s, s), Image.NEAREST)
    img.paste(q, ((W - s) // 2, y + 110))
    d.rectangle([0, H - 150, W, H], fill=red)
    d.text((70, H - 112), f"Mã vị trí: {room['id']}", font=fonts['small'], fill='white')
    return img


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--map', default=os.path.join(ROOT, 'assets', 'hospital_map.json'))
    ap.add_argument('--out', default=os.path.join(ROOT, 'qr_posters'))
    ap.add_argument('--font', help='đường dẫn phông .ttf hỗ trợ tiếng Việt')
    a = ap.parse_args()
    m = json.load(open(a.map, encoding='utf-8'))
    os.makedirs(a.out, exist_ok=True)
    fonts = {
        'big': font(BOLD_CANDIDATES, 96, a.font), 'title': font(BOLD_CANDIDATES, 84, a.font),
        'small': font(FONT_CANDIDATES, 46, a.font),
    }
    pages = []
    for r in m['rooms']:
        img = poster(r, m.get('name', ''), fonts)
        img.save(os.path.join(a.out, f"{r['id']}.png"))
        pages.append(img)
    pages[0].save(os.path.join(a.out, 'tat_ca.pdf'), save_all=True, append_images=pages[1:], resolution=300)
    print(f'Đã tạo {len(pages)} tấm mã QR trong {a.out}')


if __name__ == '__main__':
    main()
