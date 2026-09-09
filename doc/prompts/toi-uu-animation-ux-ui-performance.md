# Prompt — Tối ưu Animation + UX + UI + Performance

> Dán nguyên block dưới vào Claude Code, chạy **trong 1 repo** (`me-phim`, `me-podcast`, `me-truyen-chu`, `me-truyen-tranh`).
> Thêm scope phía sau nếu muốn thu hẹp, vd: `... Scope: lib/pages/reader`.
> Đây là **vòng sâu** về chuyển động & hiệu năng — không lặp lại checklist tổng ở `01-optimize-code-ui-ux.md`.

---

# Goal
App phải **mượt thật và cảm giác nhanh**: 60fps (120fps trên máy ProMotion) khi cuộn/chuyển trang, chuyển động nhất quán một ngôn ngữ, không jank, không layout shift, không chờ trắng màn.

Chuẩn đạt:
- p95 UI thread **< 8ms**, raster thread **< 8ms** khi cuộn danh sách dài và khi mở màn chi tiết.
- 0 frame > 32ms trong 10s cuộn liên tục.
- Cold start tới first meaningful paint **< 2s** trên máy thật (profile mode).
- Mọi duration/curve trong app đến từ `AppMotion` (`lib/theme/tokens.dart`), không rải rác.

# Luật số 1 — ĐO TRƯỚC, SỬA SAU
Cấm "tối ưu" theo cảm tính. Mọi thay đổi hiệu năng phải có số trước/sau. Không đo được thì nói thẳng "không đo được", đừng đoán rồi ghi là đã cải thiện.

## Vòng 0 — Baseline
1. `flutter run --profile -d <máy thật>` (KHÔNG đo bằng debug mode — số vô nghĩa).
2. Gắn tạm log frame trong `main.dart`:
   `SchedulerBinding.instance.addTimingsCallback(...)` → in frame có `totalSpan > 16ms`, kèm build/raster tách riêng. **Gỡ trước khi báo done.**
3. Chạy đúng 4 kịch bản, ghi số cho từng cái:
   - Cold start → màn hình đầu có nội dung.
   - Cuộn 10s danh sách dài nhất của app (home / thư viện).
   - Mở chi tiết từ card (gồm cả hero/ảnh bìa).
   - Màn nặng nhất: `me-truyen-chu` = trình đọc; `me-truyen-tranh` = reader ảnh; `me-phim` = player + episode sheet; `me-podcast` = player + mini player.
4. Thêm: `flutter build apk --analyze-size` (hoặc ios) — ghi size; DevTools → Performance (UI vs Raster), "Track widget rebuilds", Memory khi cuộn dài.
5. Ghi baseline vào `doc/perf/baseline-YYYY-MM-DD.md`. Đây là mốc để so cuối bài.

# Vòng 1 — ANIMATION / MOTION
Hiện trạng: cả 4 app đã có `class AppMotion { hover 130ms, swap 160ms, curve easeOut }` trong `lib/theme/tokens.dart`, nhưng vẫn còn ~11–24 file gọi `Duration(...)` trực tiếp. Lọc ra cái nào là **animation** (bỏ qua timeout mạng / TTL cache) rồi gom hết về token.

- **Thang thời lượng** — mở rộng `AppMotion` nếu thiếu, nhưng giữ đúng ~5 giá trị, đừng đẻ thang mới:
  - 120–160ms: press / hover / toggle / đổi chip.
  - 200–260ms: sheet, expand/collapse, `AnimatedSwitcher` đổi nội dung.
  - 280–320ms: chuyển trang.
  - > 400ms: cấm, trừ khi có lý do ghi rõ trong comment.
- **Easing**: vào bằng `easeOutCubic`/emphasized-decelerate, ra bằng `easeIn`. `Curves.linear` chỉ cho progress/loading tuần hoàn. Không dùng `bounce`/`elastic` cho UI chức năng.
- **Liquid glass** (`glass_card.dart`): `BackdropFilter` rất đắt ở raster thread.
  - Cấm `BackdropFilter` **bên trong item của list cuộn** — mỗi item một lớp blur là raster chết. Glass chỉ ở tầng chrome (app bar, bottom bar, sheet, mini player).
  - Mỗi vùng glass/animate bọc `RepaintBoundary`, blur sigma cố định (đổi sigma theo scroll = rebuild layer mỗi frame → dùng opacity/tint đổi thay vì sigma).
  - Bỏ blur khi widget khuất khỏi màn.
- **Liên tục về thị giác**: cover → detail dùng `Hero` (hoặc shared-axis) chứ không cắt cảnh; đổi ảnh/nội dung qua `AnimatedSwitcher` với fade, không nháy trắng. `me-phim` đã có `pageTransitionsTheme` riêng trong `app_theme.dart` — 3 app kia phải khớp cùng kiểu.
- **Hủy được**: mọi `AnimationController` có `dispose()`, animation phải đảo/hủy khi user back hoặc đổi tab — không có animation "chạy cho xong".
- **Đừng đốt CPU**: không animation lặp vô hạn khi widget ngoài màn hình (shimmer skeleton phải dừng khi hết loading); không `setState` trong `AnimationController.addListener` — dùng `AnimatedBuilder` để giới hạn rebuild.
- **Reduce motion**: tôn trọng `MediaQuery.disableAnimations` → thời lượng ~0 nhưng **không mất chức năng/trạng thái**.

# Vòng 2 — PERFORMANCE
Chỉ sửa chỗ vòng 0 chỉ ra là đắt. Mỗi fix ghi lại số trước/sau.

- **Rebuild**: `const` mọi chỗ có thể; tách widget con để thu hẹp vùng rebuild; `ValueListenableBuilder`/`ListenableBuilder` thay vì `setState` cả trang. Đối chiếu "Track widget rebuilds" — widget rebuild mỗi frame mà nội dung không đổi là bug.
- **Danh sách**: `ListView.builder`/`SliverList`; có `itemExtent` hoặc `prototypeItem` khi item cùng chiều cao (bỏ được layout pass); `cacheExtent` vừa đủ (đừng nhét 5 màn); key ổn định; tắt `addAutomaticKeepAlives` khi item không giữ state.
- **Ảnh**: mọi ảnh phải có `memCacheWidth`/`cacheWidth` — đã có util `lib/utils/image_cache.dart` (`decodeWidth`), **gọi lại nó, cấm viết lại**. Placeholder đúng kích thước ảnh thật để không nhảy layout. Ảnh trong reader (`me-truyen-tranh`) phải giải phóng khi rời xa viewport.
- **Raster**: giảm chồng lớp `Opacity` / `ClipRRect` / shadow (mỗi cái có thể tạo `saveLayer`); ưu tiên `Container(decoration:)` + `borderRadius` thay vì clip lồng nhau; `RepaintBoundary` quanh vùng animate độc lập.
- **Startup**: kéo việc nặng ra khỏi `main()`/`initState` (đọc storage, migrate, prewarm); parse JSON lớn bằng `compute`/isolate; `Future.wait` cho các call độc lập; đừng chờ dữ liệu phụ mới vẽ màn.
- **Mạng & cache**: dùng lại cache có sẵn (`ttl_cache.dart`, `feed_cache.dart`), có timeout cho mọi call. Không refetch khi back lại trang (nhớ vụ stale snapshot đã fix bằng `RouteObserver` — giữ pattern đó, đừng phá).
- **Bộ nhớ**: dispose controller/listener/stream; kiểm tra memory không leo đều khi cuộn 10s rồi thoát.

# Vòng 3 — UI / UX cảm nhận
Nhanh thật chưa đủ, phải **thấy** nhanh:
- **Skeleton đúng hình** nội dung thật (dùng `widgets/skeleton.dart`), không spinner giữa màn, không nháy skeleton < 200ms.
- **Optimistic UI** cho hành động cục bộ (yêu thích, đánh dấu đã đọc/đã nghe, theo dõi): đổi UI ngay, lỗi thì revert + báo.
- **Prefetch** trang kế khi cuộn tới ~70% (dùng `load_more_footer.dart` / `paginated_list_controller.dart` sẵn có) — người dùng không nhìn thấy spinner cuối list.
- **Không layout shift**: chừa đúng chỗ cho ảnh/nội dung trước khi có dữ liệu.
- **Phản hồi chạm < 100ms**, có ripple/haptic cho hành động chính; tap target ≥ 44dp.
- **4 trạng thái** qua `widgets/status_views.dart`: loading / empty (có CTA) / error (có retry, câu chữ người thường đọc hiểu) / success.
- **Dark + light**, text scale lớn, màn 360dp — không overflow, không chữ chìm nền.
- **Nhất quán giữa 4 app**: cùng token, cùng thời lượng, cùng kiểu chuyển trang, cùng widget dùng chung. Lệch thì port theo `me-truyen-chu` (repo tham chiếu).

# Ràng buộc
- Sửa theo **từng nhóm nhỏ**, không rewrite hàng loạt trong một phát.
- Không thêm package animation mới (Rive, Lottie, flutter_animate…) nếu chưa hỏi tao.
- Không đổi behavior lặng lẽ. Có đổi → nói rõ trong report.
- Không "tối ưu" chỗ đo xong không cải thiện — **revert** và ghi là đã thử.
- Không commit, không push.
- Risk thật thì gắn `TODO(BE)` / note rõ ràng, đừng giấu.

# Gate trước khi báo done
1. `flutter analyze` → **0 issues** (bắt buộc)
2. `dart format --set-exit-if-changed lib test` → pass
3. `flutter test` → pass (nếu có test)
4. **Đo lại đúng 4 kịch bản của vòng 0** ở profile mode, so với baseline
5. Gỡ hết log/overlay đo đạc đã gắn tạm
6. Tự review lại diff một lượt theo checklist trên

# Output
Report gọn, **bắt buộc có bảng số trước/sau**:

| Chỉ số | Trước | Sau |
|---|---|---|
| Cold start → nội dung đầu | | |
| p95 UI / raster khi cuộn | | |
| Frame > 32ms trong 10s cuộn | | |
| Peak memory khi cuộn dài | | |

Kèm:
- Đã sửa gì (nhóm theo Animation / Performance / UI-UX)
- Đã thử nhưng revert vì không cải thiện
- Behavior thay đổi (nếu có)
- Top 3 việc nên làm tiếp
