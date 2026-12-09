# GroupMe

Workspace gom **4 app Flutter** giải trí cùng một hệ thiết kế (Liquid Glass), mỗi
app là một git submodule riêng. Repo này chỉ giữ con trỏ submodule, script chạy /
build cả bộ và tài liệu dùng chung.

| App | Nội dung | Repo |
|-----|----------|------|
| [`me-truyen-chu`](https://github.com/ngochuy13/me-truyen-chu) | Đọc truyện chữ đa nguồn, tải EPUB, đồng bộ | **Bản tham chiếu** — app khác lệch thì port theo nó |
| [`me-truyen-tranh`](https://github.com/ngochuy13/me-truyen-tranh) | Đọc & tải truyện tranh đa nguồn | |
| [`me-phim`](https://github.com/ngochuy13/me-phim) | Xem phim streaming | |
| [`me-podcast`](https://github.com/ngochuy13/me-podcast) | Nghe podcast (RSS), nghe offline | Fork từ `me-truyen-chu` |
| [`me-youtube`](https://github.com/ngochuy13/me-youtube) | Agent AI tự vận hành kênh YouTube Shorts 30 ngày | Không phải app Flutter — repo Claude Code agent |

Chi tiết từng app xem README trong thư mục của nó.

## Cài đặt

Cần Flutter (Dart SDK `^3.12.2`); build iOS/macOS cần thêm Xcode.

```bash
git clone --recurse-submodules https://github.com/ngochuy13/GroupMe.git
cd GroupMe
```

Lỡ clone thiếu cờ thì kéo submodule sau: `git submodule update --init`.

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
├── me-truyen-chu/ me-truyen-tranh/ me-phim/ me-podcast/   # submodule
├── run_all.sh                 # chạy + hot reload cả bộ
├── build_all_to_iphone.sh     # build + cài cả bộ lên iPhone
└── doc/
    ├── perf/                  # báo cáo tối ưu animation / UX / hiệu năng
    └── prompts/               # prompt giao việc dùng chung cho cả 4 app
```
