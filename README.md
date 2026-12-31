# GPSSpeedHUD (iOS 15 - 16+ Rootless)

Tweak hiển thị tốc độ di chuyển bằng GPS (`km/h` / `mph`) trực tiếp trên màn hình iPhone (SpringBoard) dành cho máy đã jailbreak **Rootless** (như Dopamine trên iPhone XR iOS 16.3).

## Tính năng
- Hiển thị tốc độ GPS theo thời gian thực (`km/h` hoặc `mph`) dạng pill nổi trong suốt (Blur).
- **Kéo thả tự do**: Chạm giữ và kéo để di chuyển vị trí HUD đến bất kỳ đâu trên màn hình (tự động lưu vị trí).
- **Chạm 1 lần (Tap)**: Tạm dừng / tiếp tục đo GPS (`PAUSED`) để tiết kiệm pin khi không di chuyển.
- **Nhấn giữ (Long Press)**: Chuyển đổi qua lại giữa `km/h` và `mph`.
- **Tự động tiết kiệm pin**: Tự ngắt GPS khi khóa màn hình và tự bật lại khi mở khóa.

## Lưu ý trước khi dùng
- Đảm bảo **Dịch vụ định vị (Location Services)** đang bật trong *Cài đặt > Quyền riêng tư & Bảo mật > Dịch vụ định vị* và ứng dụng **Bản đồ (Apple Maps)** được cấp quyền truy cập vị trí (tweak mượn quyền `com.apple.Maps` thông qua `SpringBoard`).
- Nếu màn hình hiện `NO GPS`, hãy kiểm tra lại quyền vị trí của Apple Maps hoặc bật GPS.

## Cách build ra file `.deb`

### Cách 1: Dùng GitHub Actions (Không cần máy Mac)
1. Tạo một repo trên GitHub và push toàn bộ thư mục `GPSSpeedHUD` lên nhánh `main`.
2. Vào tab **Actions** trên GitHub, chờ workflow **Build Rootless Tweak (.deb)** chạy xong.
3. Tải file `.deb` trong mục **Artifacts** (`GPSSpeedHUD-rootless-deb`).

### Cách 2: Build trực tiếp trên macOS hoặc WSL (Ubuntu) có cài Theos
```bash
export THEOS=~/theos
make package FINALPACKAGE=1
```
File `.deb` sẽ nằm trong thư mục `packages/`.

## Cài đặt lên iPhone XR (iOS 16.3 - Dopamine)
1. Gửi file `.deb` sang iPhone (qua AirDrop, Telegram, Files...).
2. Mở bằng **Sileo** hoặc **Zebra** (hoặc **Filza**) để cài đặt.
3. Chọn **Respring** khi cài xong.
