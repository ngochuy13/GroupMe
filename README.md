# GroupMe

Workspace gom **4 app Flutter** giải trí cùng một hệ thiết kế (Liquid Glass) và vài
công cụ AI chạy trên máy, mỗi app là một git submodule riêng. Repo này chỉ giữ con trỏ submodule, script chạy /
build cả bộ và tài liệu dùng chung.

| App | Nội dung | Repo |
|-----|----------|------|
| [`me-truyen-chu`](https://github.com/ngochuy13/me-truyen-chu) | Đọc truyện chữ đa nguồn, tải EPUB, đồng bộ | **Bản tham chiếu** — app khác lệch thì port theo nó |
| [`me-truyen-tranh`](https://github.com/ngochuy13/me-truyen-tranh) | Đọc & tải truyện tranh đa nguồn | |
| [`me-phim`](https://github.com/ngochuy13/me-phim) | Xem phim streaming | |
| [`me-podcast`](https://github.com/ngochuy13/me-podcast) | Nghe podcast (RSS), nghe offline | Fork từ `me-truyen-chu` |
| [`me-youtube`](https://github.com/ngochuy13/me-youtube) | Agent AI tự vận hành kênh YouTube Shorts 30 ngày | Không phải app Flutter — repo Claude Code agent |
| [`me-translate`](https://github.com/ngochuy13/me-translate) | Phiên dịch cuộc gọi hai chiều theo thời gian thực, chạy hoàn toàn trên máy | Không phải app Flutter — Python + web UI, Windows |

Chi tiết từng app xem README trong thư mục của nó.

## Cài đặt

Cần Flutter (Dart SDK `^3.12.2`); build iOS/macOS cần thêm Xcode.

```bash
git clone --recurse-submodules https://github.com/ngochuy13/GroupMe.git
cd GroupMe
```

Lỡ clone thiếu cờ thì kéo submodule sau: `git submodule update --init`.

### me-translate (Windows)

Không dùng Flutter. Cần Python 3.10+, [Ollama](https://ollama.com) và nên có GPU NVIDIA:

```powershell
cd me-translate
ollama pull qwen3:4b-instruct-2507-q4_K_M
.\install.ps1      # tạo .venv, cài thư viện
.\start.ps1        # mở http://127.0.0.1:8790
```

Lần đầu bấm **Bắt đầu**, app tự tải model nhận giọng (~2.5 GB) vào `me-translate/models/`.
Chi tiết: [`me-translate/README.md`](https://github.com/ngochuy13/me-translate#readme).

## GroupMe Hub — bật/tắt app bằng nút bấm

Một trang web trên máy, mỗi app một thẻ với nút **Start / Stop / Mở / Log**. App Flutter
chọn chạy trên Windows, Chrome hoặc Edge, kèm nút **Reload** (hot reload) và **Restart**.
Chỉ dùng thư viện chuẩn của Python, không phải cài gì thêm.

```powershell
.\hub.cmd                 # hoặc: python hub/hub.py — mở http://127.0.0.1:8700
```

- Bật me-translate mà Ollama đang tắt thì hub tự bật Ollama.
- App bật ngoài hub (cổng đã có chương trình nghe) hiện màu vàng, vẫn bấm **Mở** được.
- Tắt hub (Ctrl+C) là các app hub đã bật cũng tắt theo.
- me-chi-duong chỉ build trên Mac nên không có nút chạy.

## Chạy cả bộ — `run_all.sh`

`flutter run` nhiều app cùng lúc, bấm **một phím là hot reload tất cả**.

```bash
./run_all.sh                      # cả 4 app trên macOS desktop (mặc định)
./run_all.sh me-phim me-podcast   # chỉ vài app
./run_all.sh --chrome             # chạy trên Chrome
./run_all.sh --iphone             # iPhone đang cắm (tự dò máy)
./run_all.sh --clean              # flutter clean trước — khi build hỏng vô cớ
./run_all.sh -h                   # đủ các cờ
```

Khi đang chạy: `r` hot reload · `R` hot restart · `s` xem app nào còn sống · `q` thoát.

> iOS chỉ cho một app chạy foreground — muốn thấy cả 4 cùng lúc thì chạy trên macOS.

## Build + cài lên iPhone — `build_all_to_iphone.sh`

Gọi `scripts/build_to_iphone.sh` của từng repo, build release rồi cài lần lượt.
Một repo hỏng không chặn các repo còn lại; cuối có bảng tổng kết.

```bash
./build_all_to_iphone.sh          # cả 4 app
./build_all_to_iphone.sh -j       # build song song trước, cài tuần tự sau (nhanh hơn)
./build_all_to_iphone.sh --launch # mở app sau khi cài
DEVICE=<udid> ./build_all_to_iphone.sh
```

## Cập nhật con trỏ submodule

Commit + push trong repo app **trước**, rồi mới ghi con trỏ ở đây — con trỏ trỏ
tới commit chưa push thì người khác clone về không kéo được.

```bash
git -C me-truyen-chu push origin main
git add me-truyen-chu
git commit -m "Update me-truyen-chu submodule pointer: <tóm tắt thay đổi>"
git push
```

## Lưu ý khi sửa đồng loạt 4 app

- **Không giả định 4 repo giống nhau.** Scaffold từng bị copy-paste giữa các repo
  (id, host test…) — sửa hàng loạt thì grep từng repo.
- **`PRODUCT_NAME` của macOS phải là ASCII.** Tên có dấu làm codesign chết, build
  macOS fail.
- **Ký iOS**: đổi team phải đổi kèm bundle id (dạng `ai.autonomous.*`).

## Thư mục

```
.
├── me-truyen-chu/ me-truyen-tranh/ me-phim/ me-podcast/   # submodule (Flutter)
├── me-youtube/ me-translate/                              # submodule (agent / công cụ AI)
├── hub/ + hub.cmd             # GroupMe Hub: nút bật/tắt từng app (Windows)
├── run_all.sh                 # chạy + hot reload cả bộ
├── build_all_to_iphone.sh     # build + cài cả bộ lên iPhone
└── doc/
    ├── perf/                  # báo cáo tối ưu animation / UX / hiệu năng
    └── prompts/               # prompt giao việc dùng chung cho cả 4 app
```
