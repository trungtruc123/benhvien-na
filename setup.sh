#!/usr/bin/env bash
# Tạo thư mục android/ ios/, thêm quyền, tải thư viện. Chạy một lần.
set -e
cd "$(dirname "$0")"
flutter create --platforms=android,ios --org vn.benhvien --project-name benhvien_nav .
rm -f test/widget_test.dart   # test mẫu do flutter create sinh ra, không dùng
python3 tools/setup_platforms.py
flutter pub get
echo "Xong. Cắm điện thoại và chạy: flutter run"
