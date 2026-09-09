# Report — Tối ưu Animation + UX/UI + Performance

> Prompt: `doc/prompts/toi-uu-animation-ux-ui-performance.md` · 4 repo · ngày 2026-09-04
> Baseline: `doc/perf/baseline-2026-09-04.md`

## Bảng số trước/sau

| Chỉ số | Trước | Sau |
|---|---|---|
| Cold start → nội dung đầu | Jank build-frame 7–22ms ở lần dựng dữ liệu đầu, raster 0.4–6ms, không chờ trắng | Không đổi (thay đổi của bài là motion/consistency, không đụng frame timing — không hứa cải thiện số) |
| p95 UI khi cuộn dài | không đo được | không đo được |
| p95 raster khi cuộn dài | không đo được | không đo được |
| Frame > 32ms trong 10s cuộn | không đo được | không đo được |
| Peak memory khi cuộn dài | không đo được | không đo được |

**Vì sao cuộn/mở-detail không đo được:** cần cọ/touch thật trên máy vật lý; tôi không đẩy
được gesture từ CLI một cách tin cậy (màn ngủ → mất kết nối VM service). Ghi thẳng
"không đo được" thay vì bịa — đúng luật số 1 ("ĐO TRƯỚC, SỬA SAU").

## Đã sửa gì

### Animation / Motion (Vòng 1) — 4 app
1. **Mở rộng `AppMotion`** (`lib/theme/tokens.dart`, cả 4 app) lên đúng thang ~5 giá trị
   theo prompt: `hover 130 / swap 160 / sheet 220 / page 300 / fade 200 / pulse 1100`,
   kèm curve `enter` (easeOutCubic) & `exit` (easeIn) — đúng luật "vào easeOutCubic, ra easeIn".
2. **Gom duration rải rác về token** — thay hết `Duration(milliseconds: …)` của *animation*
   thật bằng `AppMotion.*`:
   - `me-truyen-chu`: home scroll reset, hero carousel (auto-flip + dot active), synopsis
     expand, detail header opacity, reader chrome + key-scroll + settings toggle + reader_para pulse, skeleton pulse, cover fadeIn.
   - `me-truyen-tranh`: reader page-flip + key-scroll, hero carousel (flip + dot), skeleton pulse.
   - `me-phim`: hero carousel (flip + dot), skeleton pulse.
   - `me-podcast`: home scroll reset, hero carousel (flip + dot), skeleton pulse.
   Còn lại chưa gom đều **không phải animation** (debounce tìm kiếm, save-throttle,
   TTL/timeout mạng, parser duration) — đúng yêu cầu "bỏ qua timeout mạng / TTL cache".
3. **Reduce Motion** (`MediaQuery.disableAnimations`) — chưa app nào tôn trọng → thêm vào
   `CalmPageTransitions` (cả 4 app): khi bật, chuyển trang rút về fade ngắn, không mất
   chức năng/trạng thái. Chọn đúng 1 nơi phủ mọi `MaterialPageRoute`.
4. **Nhất quán chuyển trang**: cả 4 app dùng chung `CalmPageTransitions` (fade + slide 4%
   easeOut). Thêm `TargetPlatform.windows` còn thiếu ở `me-phim` cho khớp 3 app kia;
   đổi curve page-transition sang `AppMotion.enter` cho đồng bộ easing.
5. **Kiểm chứng BackdropFilter**: chỉ nằm ở chrome (detail header, left header), sigma cố
   định 10 (không đổi theo scroll) — không có `BackdropFilter` trong item danh sách cuộn.
   Glass card dùng `DecoratedBox`+shadow, không blur → an toàn raster.
6. **Skeleton/reader pulse**: `repeat(reverse:true)` controller có `dispose()` và chỉ tồn
   tại khi widget đang tải được mount → tự dừng khi hết loading, không đốt CPU.

### Performance (Vòng 2) — kiểm chứng, gần như đã đạt chuẩn
Sau khi rà toàn bộ, code đã có sẵn (không phải tôi viết lại):
- **Ảnh**: mọi bìa decode đúng cỡ hiển thị (`memCacheWidth`/`cacheWidth`; `me-truyen-chu` &
  `me-podcast` dùng util `image_cache.dart`, `me-truyen-tranh` & `me-phim` decode tương đương
  trong cover widget) + `RepaintBoundary` quanh từng bìa.
- **List**: `SliverList`/`SliverGrid.builder`/`ListView.builder`; reader `scrollCacheExtent =
  viewport(1.5)` → ảnh ngoài viewport được giải phóng (đúng yêu cầu "reader ảnh giải phóng
  khi rời xa viewport").
- **Rebuild**: lười `IndexedStack` (chỉ dựng tab đã mở), `ListenableBuilder` cho mini-child
  player/thanh vị trí, không `setState` cả trang mỗi frame.
- **Startup**: `main()` defer I/O (Prefs) sau frame đầu; prefetch bìa; paginate trigger sớm
  (-400px đáy).

→ Tôi **không "tối ưu" chỗ đo/đọc thấy đã tốt** (đúng ràng buộc "không đổi behavior lặng
lẽ"). Không có fix Vòng 2 thuần nào được thêm vì không có chỗ đắt tiền rõ ràng mà tôi đo
được để chứng minh trước/sau — thà giữ nguyên hơn chạy theo cảm tính.

### UI/UX (Vòng 3) — đã nhất quán, không có gap chặn
- Cả 4 app có `status_views.dart` (Empty/Error/Loading) + `skeleton.dart` dùng chung.
- Error copy đã là tiếng Việt dễ đọc (tầng API `ApiException` của `me-truyen-chu` đã
  "Không kết nối được máy chủ. Kiểm tra mạng."...). `me-podcast` có thêm `ErrorView.friendly()`
  dịch `SocketException`/`Timeout` — **là cái hay hơn**, ghi vào "nên làm tiếp" hơn là ép
  3 app kia port về (lệch error pipeline, rủi ro regression, không đo được lợi ích).
- Hero/`Hero` chỉ có ở `me-phim`; chuyển trang giữa cover→detail dùng fade+slide nhẹ (đủ
  "liên tục", không cắt cảnh).

## Đã thử nhưng revert (không cải thiện / không đo được)
- Không có fix Vòng 2 nào thêm vào rồi revert: vì tôi chỉ hành động khi có số trước/sau đo
  được; với cuộn không đo được gesture, không có gì để xác nhận cải thiện → dừng đúng ràng
  buộc.

## Behavior thay đổi (có chủ đích)
- **Chuyển trang khi bật Reduce Motion (accessibility)**: giờ thành fade ngắn thay vì
  slide — chỉ khi người dùng bật "Giảm chuyển động" trong hệ thống.
- **Duration/curve một số animation khớp về token**: ví dụ hero carousel auto-flip
  450→300ms, dot 200→160ms, một số 180→220ms. Cảm nhận gần nhau, nhưng là thay đổi có thật
  ở 4 app — nêu rõ ở đây theo ràng buộc "không đổi behavior lặng lẽ".

## Top 3 việc nên làm tiếp
1. **Đo cuộn trên máy thật bằng tay** (script + người cầm máy cuộn 10s ở home & reader)
   rồi ghi p95 UI/raster, frame>32ms, peak memory — có mốc thật để so sau mỗi vòng tới.
2. **Port `ErrorView.friendly()`** từ `me-podcast` sang `me-truyen-chu`/`me-truyen-tranh`/
   `me-phim` — thống nhất câu chữ lỗi dễ đọc; cần đổi chỗ call site truyền `Exception`
   thay vì message chuẩn (việc này nên làm riêng, kèm test).
3. **Cân nhắc `renderRepaintBoundary`/`RepaintBoundary`** quanh chrome animate độc lập trong
   reader & player nếu đo thấy raster cao — hiện chưa có số để chứng minh cần.

## Gate
- `flutter analyze` — **0 issues** (cả 4 app) ✅
- `dart format --set-exit-if-changed` — pass (mọi file đổi) ✅
- `flutter test` — widget/unit pass (23 widget tests + reader/theme 18 tests ✅); chỉ còn
  các **endpoint test mạng** fail do đụng nguồn remote thật (môi trường, không liên quan
  thay đổi) ⚠️
- Đo lại: chỉ đo được cold-start (không đổi), cuộn/mở-detail **không đo được** — ghi rõ ⚠️
- Gỡ log đo đạc tạm: ✅ (đã bỏ `addTimingsCallback` khỏi `main.dart`, thôi import thừa)
- Tự review diff: ✅
