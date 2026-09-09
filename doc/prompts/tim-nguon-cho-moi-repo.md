# Prompt — Tìm & bảo đảm mỗi repo có ≥ 10 nguồn thật

> Chạy ở thư mục gốc workspace `GroupMe/`.
> - Một lần: dán block dưới.
> - Chạy nền: `/loop 6h <dán block dưới>` — prompt **có state** (registry.json mỗi repo) nên chạy lại không trùng.
> - Chạy cho 1 repo thôi: thêm dòng `REPO=me-phim` ở đầu.

---

# Goal
Mỗi repo trong workspace phải có **ít nhất 10 nguồn dữ liệu khác nhau, đã test gọi được thật**. Không tính nguồn chết, nguồn mirror của nhau, nguồn demo/giả.

# Tham số
- `MODE=research` (mặc định) — chỉ nghiên cứu + verify + ghi registry, **không đụng code app**.
- `MODE=implement` — sau khi registry đủ 10, viết luôn backend cho các nguồn còn thiếu.
- `REPO=<tên repo>` (tuỳ chọn) — chỉ làm 1 repo. Không có thì làm cả 4.

# Hiện trạng (tự đếm lại, đừng tin số này)
| Repo | Nguồn có backend thật | Thiếu |
|---|---|---|
| `me-truyen-chu` | ~37 (`lib/services/sources/*`) | đủ — chỉ health-check |
| `me-truyen-tranh` | ~13 (`hasBackend: true` trong `source_catalog*.dart`) | đủ — chỉ health-check |
| `me-phim` | **1** (`mamphim`) | **cần thêm ≥ 9** |
| `me-podcast` | catalog RSS phần lớn là **demo/feed giả** (`example.invalid`) | **cần ≥ 10 feed/directory thật** |

`me-truyen-chu` là repo tham chiếu: kiến trúc nguồn ở đó (`source_registry.dart` + `sources/<id>/<id>_backend|mapper|parser|site.dart`) là chuẩn, các repo khác port theo.

# State — đọc trước khi làm bất cứ gì
Mỗi repo giữ state riêng, tạo nếu chưa có:
- `<repo>/doc/sources/registry.json` — danh sách nguồn đã biết (`me-phim` đã có, dùng đúng schema đó).
- `<repo>/doc/sources/CHANGELOG.md` — append-only, mỗi entry `## YYYY-MM-DD`.

Schema mỗi nguồn:
```json
{
  "id": "kebab-case-unique",
  "name": "Tên nguồn",
  "baseUrl": "https://...",
  "docsUrl": "https://... | null",
  "type": "api | scrape | rss | catalog",
  "auth": "none | api-key | oauth",
  "pricing": "free | freemium | paid",
  "coverage": { "vietnamese": true, "items": 0, "note": "" },
  "endpointsTested": ["GET /search?q=...", "GET /detail/..."],
  "legalNote": "ToS/license, hoặc 'unknown'",
  "status": "healthy | degraded | dead | untested",
  "lastCheckedAt": "YYYY-MM-DD",
  "latencyMs": 0,
  "inApp": false,
  "notes": ""
}
```

# Thế nào là "1 nguồn" hợp lệ — phải qua **hết** các cửa
1. **Đã gọi thật được**, không phải chỉ đọc doc. Tối thiểu 2 endpoint chạy được: danh sách/tìm kiếm **và** chi tiết + nội dung (chương/tập/episode/stream).
2. **Khác biệt thật**, không phải mirror. `truyenqq.com` vs `truyenqqvn.com` cùng một kho dữ liệu → tính **1 nguồn**. Dedupe theo *chủ sở hữu / kho dữ liệu*, không theo domain. Trước khi thêm, so 3–5 tên item đầu với các nguồn đã có: trùng gần hết → mirror, ghi vào `notes` của nguồn gốc thay vì tạo entry mới.
3. **Có ToS rõ ràng và không cấm**. Không tìm thấy ToS hoặc ToS cấm → vẫn ghi vào registry với `legalNote` + `status: "untested"`, **không** khuyến nghị tích hợp, **không** implement.
4. **Bổ sung được thứ đang thiếu** — đừng thêm nguồn thứ 5 làm y hệt 4 nguồn cũ. Ưu tiên: có dữ liệu tiếng Việt, kho lớn hơn, cập nhật nhanh hơn, có API JSON (đỡ phải parse HTML), không chặn hotlink/CORS.
5. **Không cần login/paywall** để đọc nội dung cơ bản.

# Mỗi lần chạy — làm đúng 4 bước

## Bước 1 — Kiểm kê thật
Với mỗi repo: đếm nguồn **thực sự có backend** trong code (không đếm entry metadata `hasBackend: false`), đối chiếu với `registry.json`. Registry lệch code thì sửa registry cho khớp trước.

## Bước 2 — Health-check nguồn đã biết
Với mỗi nguồn `status != "dead"`: gọi 1 endpoint đại diện, đo latency, xem schema có đổi không → cập nhật `status` / `latencyMs` / `lastCheckedAt`. Fail 3 lần chạy liên tiếp → `dead` + lý do vào `notes`.
Nguồn `dead` **đang được dùng trong app** → báo ngay, chỉ rõ file backend.

## Bước 3 — Tìm cho đủ 10
Chỉ làm với repo đang có < 10 nguồn `healthy`. Hướng tìm (xoay vòng, đừng lặp đúng một hướng mỗi lần chạy):

- **me-phim** — API metadata & catalog (TMDB, OMDb, Trakt, Watchmode, Simkl), nguồn phim/CDN Việt kiểu `ophim`/`kkphim`/`nguonc`/`phimapi`, phụ đề Việt (OpenSubtitles & tương đương). Nhiều site phim VN xài chung API `ophim`-style → nhớ cửa số 2, dễ dính mirror.
- **me-podcast** — thay hết feed demo bằng feed thật: RSS của đài/kênh VN (VOV, VnExpress, Spiderum, Vietcetera, Have A Sip…), directory có API công khai (Podcast Index, iTunes Search API, Listen Notes, Fyyd), OPML công khai. Với repo này "1 nguồn" = **1 provider/directory hoặc 1 kênh có feed riêng ổn định**, không tính 10 tập của cùng 1 kênh.
- **me-truyen-chu** / **me-truyen-tranh** — đã đủ, mặc định chỉ health-check. Chỉ tìm mới khi số `healthy` tụt dưới 10; khi đó ưu tiên nguồn có API JSON và nguồn dùng engine phổ biến (Madara, WordPress-manga) vì đã có parser dùng lại được.

Tra thêm ở: awesome-list trên GitHub, `public-apis`, repo client cùng loại (Tachiyomi/Mihon extensions, Kotatsu, Stremio addons, Aniyomi) — đọc **cấu hình endpoint** của họ, đừng chép code.

## Bước 4 — Verify → ghi → báo
Với mỗi ứng viên: `curl` thật (hoặc `dart run` script tạm), lưu lại request đã chạy vào `endpointsTested`, chỉ khi chạy được mới cho `healthy`.
- Update `registry.json` (dedupe theo kho dữ liệu, xem cửa 2).
- Append `CHANGELOG.md`.
- Báo **ngắn**: nguồn mới đáng dùng + lý do 1 dòng / nguồn vừa chết / repo nào còn thiếu bao nhiêu nguồn nữa. Không có gì đổi → nói đúng 1 dòng "không có thay đổi", đừng viết report dài.

# MODE=implement — chỉ chạy khi tao bật
Áp dụng cho nguồn `status: "healthy"` + `legalNote` không cấm. Mỗi nguồn làm **một lượt riêng**, xong lượt này mới sang lượt sau:
1. Copy kiến trúc `me-truyen-chu`: tạo `lib/services/sources/<id>/` gồm `<id>_backend.dart` (+ `_mapper.dart`, `_parser.dart` khi cần), khai hằng `MovieSource`/`NovelSource`/`MangaSource` ngay trong file backend.
2. Thêm **đúng một dòng** vào registry của repo (`SourceRegistry.all` hoặc `sourceCatalogEntries`). Không sửa nguồn mặc định/fallback.
3. Khai đúng `SourceCapabilities` — nguồn không làm được gì thì để `false`, đừng để UI hiện điều khiển chết.
4. Tôn trọng contract sẵn có: cờ `healthy`, chương sắp `cũ → mới` (`oldestFirst`), `imageHeaders`/referer cho CDN chặn hotlink.
5. File < 200 dòng, tách parser/mapper riêng, không `dynamic` lung tung, không code chết.
6. Chạy `flutter analyze` trong repo đó — **0 error** mới coi là xong. Có test thì chạy test.
7. Set `inApp: true` trong registry.

# Ràng buộc
- **Không commit**, không push. Làm xong báo, tao tự review.
- Không đổi nguồn mặc định/fallback của bất kỳ app nào.
- Không xoá nguồn cũ khỏi code — chết thì đánh dấu trong registry và báo.
- Rate limit: mỗi lần chạy ≤ ~30 request tổng, có delay giữa các call, đừng spam server người ta.
- **Không bịa**: chưa test được để `untested`, đừng ghi `healthy`. Không có nguồn nào đạt thì nói thẳng "không tìm được nguồn mới đạt chuẩn", đừng nhét nguồn rác cho đủ 10.
