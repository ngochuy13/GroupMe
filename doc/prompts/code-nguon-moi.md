# Prompt — Code nguồn mới đã tìm được vào app

> Chạy **trong 1 repo**, sau khi `tim-nguon-cho-moi-repo.md` đã ghi nguồn vào `doc/sources/registry.json`.
> Dán block dưới, thêm nguồn muốn làm nếu có: `... Nguồn: ophim, kkphim`.
> Không chỉ định thì tự lấy các nguồn `status: "healthy"` + `inApp: false` trong registry, làm từ trên xuống.

---

# Goal
Biến nguồn đã verify trong registry thành backend chạy thật trong app, **đúng kiến trúc sẵn có**, có test, `flutter analyze` sạch.

# Luật cứng
- **Một nguồn = một lượt.** Xong hẳn (code + test + analyze + báo) rồi mới sang nguồn kế. Cấm code 5 nguồn song song rồi debug một thể.
- **Chỉ làm nguồn** `status: "healthy"` và `legalNote` không cấm. Nguồn `untested`/ToS cấm → bỏ qua, báo lý do.
- **`id` là khoá bền, không bao giờ đổi** sau khi phát hành — người dùng lưu tiến độ/phiên đăng nhập theo id. Chọn id một lần cho đúng.
- **Không đổi nguồn mặc định / `fallback`.** Không sửa, không xoá nguồn cũ.
- Không thêm dependency mới nếu chưa hỏi tao. Không commit, không push.

# Bước 1 — Probe thật trước khi viết dòng code nào
Cấm code theo trí nhớ hay theo doc. Với mỗi nguồn:
1. `curl` thật các đường cần dùng: danh sách, tìm kiếm, thể loại, chi tiết, danh sách chương/tập, nội dung chương/link phát.
2. Lưu response thật (HTML/JSON đã cắt gọn) vào scratchpad — đây là **fixture** cho test ở bước 3.
3. Ghi lại: schema thật, phân trang kiểu gì, id/slug lấy ở đâu, header bắt buộc (User-Agent, Referer), có chặn hotlink ảnh không, rate limit ra sao.
4. Có endpoint nào không probe được → **không** khai `capabilities` cho nó. Thà thiếu tính năng còn hơn UI hiện nút chết.

# Bước 2 — Code theo đúng khuôn của repo
`me-truyen-chu` là bản mẫu, đọc `lib/services/sources/etruyen/` trước khi viết.

## me-truyen-chu
- Tạo `lib/services/sources/<id>/`:
  - `<id>_site.dart` — cấu hình đường dẫn (`listPath`, `searchPath`, `bookPath`, `chapterPath`, `sortParam`) + hằng `k<X>Site`.
  - `<id>_parser.dart` — bóc HTML/JSON thô ra map/record. Thuần, không network.
  - `<id>_mapper.dart` — map sang `Story` / `Chapter` / `ChapterContent`.
  - `<id>_backend.dart` — `class <X>Backend extends NovelBackend with SourceHttp`, khai `const NovelSource k<X>Source` ngay trong file này + hàm `_build<X>()`.
- Thêm **đúng một dòng** `k<X>Source` vào `SourceRegistry.all` (`lib/services/source/source_registry.dart`).

## me-truyen-tranh
- Tạo `lib/services/<id>/` (cùng cấp với `mangadex/`, `truyenqq/`), backend `extends SourceBackend`.
- Đăng ký **hai chỗ, phải khớp nhau**:
  1. `MangaSource(id: '<id>', ..., hasBackend: true)` trong `lib/services/source/source_catalog_entries.dart`.
  2. Factory `'<id>': () => <X>Backend(),` trong `MangaApi.defaultBackends()` (`lib/services/manga_api.dart`).
  `source_registry_test.dart` gác hai bên khỏi trôi lệch — lệch là test đỏ.
- Bắt buộc: chương trả về **cũ → mới** (dùng `oldestFirst` trong `chapter_order.dart`); CDN chặn hotlink thì khai `imageHeaders`/referer.

## me-phim
- Tạo `lib/services/sources/<id>/<id>_backend.dart` + `<id>_mapper.dart`, khai `const MovieSource k<X>Source` trong file backend.
- Thêm một dòng vào `SourceRegistry.all` (`lib/services/source/source_registry.dart`). Giữ nguyên `fallback = kMamphimSource`.
- Cập nhật `doc/sources/registry.json`: `inApp: true`, và append `doc/sources/CHANGELOG.md`.

## me-podcast
- Nguồn = một `PodcastSource` (xem `rss_source_v2.dart`) + catalog kênh của nó.
- **Thay hết feed demo `example.invalid`** bằng feed thật đã probe. Feed thật rồi thì `demoFeed` chỉ còn là fallback offline, đừng để nó là đường chính.
- Provider có API riêng (Podcast Index, iTunes Search…) → backend riêng, không nhét vào `RssBackend`.

# Chuẩn code (áp cho mọi repo)
- Dùng lại hạ tầng sẵn có, **cấm viết lại**: `SourceHttp` (retry/đa host/timeout/decode isolate), `html_text.dart`, `source_mapper.dart`, `json.dart`, `image_cache.dart`, `ttl_cache.dart`.
- `SourceCapabilities` khai đúng sự thật — không làm được thì `false`, để UI không hiện điều khiển chết.
- Cờ `healthy` để hạ tầng tự quản, đừng tự nuốt lỗi mạng thành list rỗng.
- Mỗi file < 200 dòng, tách parser/mapper riêng. Không `dynamic`, không `!` bừa, field null phải an toàn.
- Early return / guard clause, không if lồng > 2 tầng.
- Không `print` — dùng logger sẵn có. Không magic string rải rác, gom vào `<id>_site.dart`.
- Comment tiếng Việt, giải thích **tại sao** (site này khác chuẩn ở chỗ nào), không mô tả lại code.

# Bước 3 — Test
- Bắt buộc: `test/<id>_endpoint_test.dart` — `MockClient` + fixture HTML/JSON **thật đã probe ở bước 1**, khẳng định: URL gọi đúng, parse ra đúng tên/id/ảnh/chương, phân trang đúng, list rỗng không ném lỗi.
- Nên có: `test/<id>_live_smoke_test.dart` — gọi mạng thật, `timeout: Timeout(Duration(seconds: 30))`, chỉ assert "có dữ liệu và không rỗng" (xem `metruyen_live_smoke_test.dart`).
- `me-truyen-tranh` còn phải qua `source_registry_test.dart`.

# Gate trước khi báo done (mỗi nguồn)
1. `flutter analyze` → **0 issues**
2. `dart format --set-exit-if-changed lib test` → pass
3. `flutter test` → pass toàn bộ, không chỉ test mới
4. Chạy app thật, chọn nguồn mới trong bộ chọn nguồn, đi hết luồng: danh sách → tìm kiếm → chi tiết → mở chương/tập/phát → quay lại. Không lỗi, không màn trắng.
5. Tự review diff theo checklist trên

# Output
Mỗi nguồn báo gọn:
- Nguồn + id + file đã tạo
- `capabilities` khai gì, **cái gì cố tình để `false` và tại sao**
- Chỗ site này khác chuẩn (quirk) — để lần sau khỏi dò lại
- Test đã chạy + kết quả `flutter analyze`
- Nguồn nào trong registry bỏ qua và lý do

Nguồn nào probe xong thấy không làm được (chặn Cloudflare, cần JS render, cần login) → **dừng, báo ngay**, đánh `status: "dead"` hoặc note vào registry. Đừng ngồi chế parser cho HTML không lấy được.
