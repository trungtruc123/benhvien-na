# Chỉ đường bệnh viện — định vị trong nhà chỉ bằng điện thoại

Ứng dụng Flutter (Android + iOS) giúp người bệnh tìm đường tới khoa phòng. Không cần lắp beacon:
vị trí được tính liên tục từ cảm biến có sẵn trong điện thoại.

## Cách định vị

| Nguồn | Vai trò | Ghi chú |
|---|---|---|
| **Mã QR “Bạn đang ở đây”** | Mốc tuyệt đối, chính xác ~1 m | Dán cạnh cửa mỗi khoa, sảnh thang máy, cổng |
| **Đếm bước (PDR)** | Theo dõi liên tục khi đi | Gia tốc kế, độ dài bước theo công thức Weinberg |
| **La bàn + con quay** | Hướng đi | Bộ lọc bù; tự bỏ qua la bàn khi từ trường bị nhiễu (máy MRI, thép) |
| **Áp kế** | Phát hiện đổi tầng | ~0,48 hPa mỗi tầng 4 m |
| **Vân tay Wi‑Fi** | Tự định vị khi chưa quét QR, kéo về khi trôi | Chỉ Android (iOS chặn quét Wi‑Fi); cần khảo sát trước |
| **Bản đồ hành lang** | Bộ lọc hạt “bám đường” | Vị trí không xuyên tường; tự học sai lệch la bàn và độ dài bước |

Mô phỏng (`test/core_test.dart`): đi ~55 m qua một ngã rẽ, la bàn lệch 15°, độ dài bước sai ±15%
→ sai số trung vị dưới 2 m.

## Chạy thử

Cần [Flutter](https://docs.flutter.dev/get-started/install) 3.27 trở lên.

```bash
./setup.sh        # tạo android/ ios/, thêm quyền (camera, vị trí, cảm biến), tải thư viện
flutter test      # kiểm tra tìm đường + bộ lọc hạt
flutter run       # cắm điện thoại thật (máy ảo không có cảm biến)
```

Không ở bệnh viện vẫn trình diễn được: chọn một khoa, rồi bấm nút ▶ trên thẻ điểm đến để xem mô phỏng đi bộ
có giọng đọc chỉ dẫn.

Không muốn cài Flutter? Đưa thư mục này lên GitHub: workflow `.github/workflows/build-apk.yml` tự build file APK.

## Đưa vào bệnh viện thật

1. **Vẽ bản đồ** `assets/hospital_map.json` (đơn vị mét, trục y hướng xuống):
   - `nodes`: điểm trên hành lang (`corridor`), cửa phòng (`door`), thang máy (`lift`), cầu thang (`stairs`), cổng (`entrance`).
   - `edges`: nối các điểm đi được; nối thang máy/cầu thang giữa hai tầng bằng `"type": "lift"` / `"stairs"`.
   - `rooms`: tên, tên ngắn, tầng, nhóm (`category`), hình chữ nhật `rect`, nút cửa `door`, từ khoá tìm kiếm.
   - `northOffsetDeg`: hướng la bàn của chiều “lên trên” của bản đồ (đứng ở hành lang, cầm máy hướng lên
     theo bản đồ, đọc độ trên app La bàn).
   - Xem `tools/build_sample_map.py` để biết cách sinh file mẫu.
2. **In mã QR**: `pip install qrcode pillow && python3 tools/make_qr_codes.py` → `qr_posters/` (PNG + PDF A6).
3. **Khảo sát Wi‑Fi** (Android, tuỳ chọn nhưng nên làm): Cài đặt → Khảo sát Wi‑Fi. Cứ 3–5 m dọc hành lang,
   chạm đúng chỗ đứng rồi bấm “Ghi mẫu”. Xong bấm sao chép, dán vào `assets/wifi_fingerprints.json`, build lại.
4. **Kiểm tra** từng tuyến chính, xem phần “Trạng thái cảm biến” trong Cài đặt nếu có chỗ lệch.

## Cấu trúc mã

```
lib/models/hospital_map.dart          dữ liệu bản đồ, bám điểm vào hành lang
lib/core/router.dart                  Dijkstra, sinh chỉ dẫn rẽ trái/phải/thang máy
lib/positioning/step_detector.dart    đếm bước, độ dài bước
lib/positioning/heading_estimator.dart la bàn + con quay
lib/positioning/floor_estimator.dart  áp kế → tầng
lib/positioning/wifi_locator.dart     vân tay Wi‑Fi (WKNN)
lib/positioning/particle_filter.dart  bộ lọc hạt trên mạng hành lang
lib/positioning/positioning_engine.dart kết hợp tất cả
lib/navigation/nav_controller.dart    dẫn đường, tìm lại đường khi lạc, giọng nói
lib/ui/                               giao diện
```

## Giới hạn cần biết

- Đi thang máy: áp kế nhận ra đổi tầng sau ~2 giây ổn định; nếu máy không có áp kế, cần quét QR ở sảnh.
- Cầm điện thoại trong túi khi đang đi: đếm bước vẫn chạy nhưng hướng kém chính xác hơn.
- Sai số tích luỹ nếu đi lâu không gặp mốc: đặt mã QR ở mọi ngã rẽ lớn và sảnh thang máy.
