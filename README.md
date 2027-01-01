# GPSSpeedHUD (iOS 15 - 16+ Rootless)

Tweak hiển thị tốc độ di chuyển bằng GPS (`km/h` / `mph`) trực tiếp trên màn hình iPhone (SpringBoard) dành cho máy đã jailbreak **Rootless** (như Dopamine trên iPhone XR iOS 16.3).

## Tính năng
- Hiển thị tốc độ GPS theo thời gian thực (`km/h` hoặc `mph`) và **quãng đường đã đi trong ngày (`km` / `mi`)** dạng pill nổi trong suốt (Blur), tự động reset về 0 khi sang ngày mới.
- **Trang Cài đặt (Settings > GPSSpeedHUD)**:
  - Bật / tắt hiển thị tốc độ (áp dụng ngay không cần Respring).
  - Chọn đơn vị `km/h` hoặc `mph`.
  - Chế độ **Cố định phủ lên tai thỏ**: hiển thị cố định tại vị trí tai thỏ dưới dạng lớp phủ độc lập (`UIWindowLevelAlert + 500`), không hook status bar nên không xung đột với các tweak tai thỏ / Dynamic Island khác, kèm thanh trượt chỉnh độ cao (`0 – 45`).
  - Bật / tắt **báo tốc độ theo màu** (`< 30 km/h`: Xanh lá, `30 – 60 km/h`: Vàng, `> 60 km/h`: Đỏ).
  - Thanh trượt tùy chỉnh **kích thước HUD** (`0.75x – 1.80x`).
  - Bật / tắt **tự ẩn HUD khi dừng xe** (vẫn chạy ngầm GPS để tự hiện lại khi di chuyển).
  - Bật / tắt **tự ngắt GPS khi khóa màn hình** (tắt mục này để chạy ngầm liên tục cả khi khóa máy).
  - Cấu hình **Chạm góc tai thỏ** (Góc trái / Góc phải / Cả hai / Tắt).
  - Nút đặt lại vị trí HUD mặc định và nút Respring.
- **Chạm góc tai thỏ**: Chạm vào vùng góc trên bên trái (hoặc phải) tai thỏ để ẩn/hiện nhanh HUD và bật/tắt GPS.
- **Thao tác trực tiếp trên HUD**:
  - **Kéo thả**: Di chuyển vị trí HUD đến bất kỳ đâu trên màn hình (tự động lưu vị trí).
  - **Chạm 1 lần (Tap)**: Tạm dừng / tiếp tục đo GPS (`PAUSED`) để tiết kiệm pin.
  - **Nhấn giữ (Long Press)**: Đổi nhanh giữa `km/h` và `mph`.

## Lưu ý trước khi dùng
- Cần cài sẵn **PreferenceLoader** (thường có sẵn trên repo mặc định của Sileo/Dopamine) để hiện mục cài đặt trong Settings.
- Đảm bảo **Dịch vụ định vị (Location Services)** đang bật trong *Cài đặt > Quyền riêng tư & Bảo mật > Dịch vụ định vị* (tweak tự cấp quyền Always cho `SpringBoard`, không cần mở Apple Maps hay Google Maps).

## Cách build ra file `.deb`

### Cách 1: Dùng GitHub Actions (Không cần máy Mac)
1. Push code lên nhánh `main`.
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
