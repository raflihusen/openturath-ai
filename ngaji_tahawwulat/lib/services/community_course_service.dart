import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../models/community_and_course_models.dart';
import '../models/maktabah_book.dart';
import 'maktabah_api_service.dart';

/// Klien REST + cache offline-first + antrean sinkronisasi untuk
/// Pilar 1 (Komunitas Artikel), Pilar 2 (Modul Fikih Tahawwulat), & Studio Admin.
class CommunityCourseService {
  CommunityCourseService._();
  static final CommunityCourseService instance = CommunityCourseService._();

  static const _postsCachePrefix = 'ntw_cache_posts_v1_';
  static const _postDetailCachePrefix = 'ntw_cache_post_detail_v1_';
  static const _coursesCacheKey = 'ntw_cache_courses_v1';
  static const _courseDetailCachePrefix = 'ntw_cache_course_detail_v1_';
  static const _outboxKey = 'ntw_course_progress_outbox_v1';
  static const _lessonNotePrefix = 'ntw_lesson_note_v1_';

  final http.Client _client = http.Client();

  bool lastPostsFromCache = false;
  bool lastPostDetailFromCache = false;
  bool lastCoursesFromCache = false;
  bool lastCourseDetailFromCache = false;
  final ValueNotifier<int> pendingSyncCountNotifier = ValueNotifier<int>(0);

  String get _base => '${AppConstants.maktabahBaseUrl}/api/v1/maktabah';

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = Uri.parse('$_base$path');
    if (query == null || query.isEmpty) return base;
    return base.replace(queryParameters: query);
  }

  Future<Map<String, String>> _headers() async {
    final token = await MaktabahApiService.instance.getToken();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'User-Agent': 'NgajiTahawwulat/1.0',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Map<String, dynamic> _decodeOrThrow(http.Response res) {
    Map<String, dynamic> decoded = {};
    try {
      final raw = jsonDecode(res.body);
      if (raw is Map<String, dynamic>) decoded = raw;
    } catch (_) {}
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return decoded;
    }
    final detail = decoded['detail'];
    final msg = detail is Map
        ? (detail['message'] ?? 'Permintaan gagal diproses.').toString()
        : (detail?.toString() ?? 'Gagal memuat layanan (${res.statusCode}).');
    throw MaktabahApiException(
      statusCode: res.statusCode,
      reason: 'http_${res.statusCode}',
      message: msg,
    );
  }

  Future<void> _writeCache(String key, Map<String, dynamic> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(data));
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> _readCache(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // KOMUNITAS & ARTIKEL
  // ══════════════════════════════════════════════════════════════════════════

  Future<({List<CommunityPost> posts, List<String> topics})> fetchPosts({
    String postType = '',
    String topic = '',
    bool bookmarkedOnly = false,
  }) async {
    final q = <String, String>{};
    if (postType.isNotEmpty) q['post_type'] = postType;
    if (topic.isNotEmpty) q['topic'] = topic;
    if (bookmarkedOnly) q['bookmarked_only'] = 'true';
    final cacheKey =
        '$_postsCachePrefix${postType}_${topic}_${bookmarkedOnly ? 1 : 0}';

    try {
      final res = await _client
          .get(_uri('/community/posts', q), headers: await _headers())
          .timeout(const Duration(seconds: 12));
      final data = _decodeOrThrow(res);
      lastPostsFromCache = false;
      unawaited(_writeCache(cacheKey, data));
      unawaited(flushPendingSync());
      return _parsePostsResponse(data);
    } catch (e) {
      final cached = await _readCache(cacheKey);
      if (cached != null) {
        lastPostsFromCache = true;
        return _parsePostsResponse(cached);
      }
      rethrow;
    }
  }

  ({List<CommunityPost> posts, List<String> topics}) _parsePostsResponse(
    Map<String, dynamic> data,
  ) {
    final posts = (data['posts'] as List? ?? [])
        .whereType<Map>()
        .map((e) => CommunityPost.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final topics = (data['topics'] as List? ?? [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    return (posts: posts, topics: topics);
  }

  Future<({CommunityPost post, List<CommunityComment> comments})> fetchPostDetail(
    int postId,
  ) async {
    final cacheKey = '$_postDetailCachePrefix$postId';
    try {
      final res = await _client
          .get(_uri('/community/posts/$postId'), headers: await _headers())
          .timeout(const Duration(seconds: 12));
      final data = _decodeOrThrow(res);
      lastPostDetailFromCache = false;
      unawaited(_writeCache(cacheKey, data));
      return _parsePostDetailResponse(data);
    } catch (e) {
      final cached = await _readCache(cacheKey);
      if (cached != null) {
        lastPostDetailFromCache = true;
        return _parsePostDetailResponse(cached);
      }
      rethrow;
    }
  }

  ({CommunityPost post, List<CommunityComment> comments})
      _parsePostDetailResponse(Map<String, dynamic> data) {
    final post = CommunityPost.fromJson(
      Map<String, dynamic>.from(data['post'] as Map),
    );
    final comments = (data['comments'] as List? ?? [])
        .whereType<Map>()
        .map((e) => CommunityComment.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return (post: post, comments: comments);
  }

  Future<CommunityPost> createPost({
    required String postType,
    required String title,
    required String bodyMd,
    String excerpt = '',
    String coverImageUrl = '',
    String topic = 'Fikih Tahawwulat',
    String linkedBookId = '',
    String linkedLessonId = '',
    bool isPinned = false,
    bool isPublished = true,
  }) async {
    final res = await _client
        .post(
          _uri('/community/posts'),
          headers: await _headers(),
          body: jsonEncode({
            'post_type': postType,
            'title': title,
            'excerpt': excerpt,
            'body_md': bodyMd,
            'cover_image_url': coverImageUrl,
            'topic': topic,
            'linked_book_id': linkedBookId,
            'linked_lesson_id': linkedLessonId,
            'is_pinned': isPinned,
            'is_published': isPublished,
          }),
        )
        .timeout(const Duration(seconds: 15));
    final data = _decodeOrThrow(res);
    return CommunityPost.fromJson(
      Map<String, dynamic>.from(data['post'] as Map),
    );
  }

  Future<CommunityPost> updatePost({
    required int postId,
    String? title,
    String? excerpt,
    String? bodyMd,
    String? coverImageUrl,
    String? topic,
    String? linkedBookId,
    String? linkedLessonId,
    bool? isPinned,
    bool? isPublished,
  }) async {
    final payload = <String, dynamic>{};
    if (title != null) payload['title'] = title;
    if (excerpt != null) payload['excerpt'] = excerpt;
    if (bodyMd != null) payload['body_md'] = bodyMd;
    if (coverImageUrl != null) payload['cover_image_url'] = coverImageUrl;
    if (topic != null) payload['topic'] = topic;
    if (linkedBookId != null) payload['linked_book_id'] = linkedBookId;
    if (linkedLessonId != null) payload['linked_lesson_id'] = linkedLessonId;
    if (isPinned != null) payload['is_pinned'] = isPinned;
    if (isPublished != null) payload['is_published'] = isPublished;

    final res = await _client
        .patch(
          _uri('/community/posts/$postId'),
          headers: await _headers(),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 15));
    final data = _decodeOrThrow(res);
    return CommunityPost.fromJson(
      Map<String, dynamic>.from(data['post'] as Map),
    );
  }

  Future<void> deletePost(int postId) async {
    final res = await _client
        .delete(_uri('/community/posts/$postId'), headers: await _headers())
        .timeout(const Duration(seconds: 12));
    _decodeOrThrow(res);
  }

  Future<({bool liked, int likesCount})> toggleLike(int postId) async {
    final res = await _client
        .post(_uri('/community/posts/$postId/like'), headers: await _headers())
        .timeout(const Duration(seconds: 10));
    final data = _decodeOrThrow(res);
    return (
      liked: data['liked'] == true,
      likesCount: (data['likes_count'] as num?)?.toInt() ?? 0,
    );
  }

  Future<bool> toggleBookmark(int postId) async {
    final res = await _client
        .post(
          _uri('/community/posts/$postId/bookmark'),
          headers: await _headers(),
        )
        .timeout(const Duration(seconds: 10));
    final data = _decodeOrThrow(res);
    return data['bookmarked'] == true;
  }

  Future<({CommunityComment comment, int commentsCount})> addComment({
    required int postId,
    required String body,
    int? parentCommentId,
  }) async {
    final res = await _client
        .post(
          _uri('/community/posts/$postId/comments'),
          headers: await _headers(),
          body: jsonEncode({
            'body': body,
            if (parentCommentId != null) 'parent_comment_id': parentCommentId,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
    return (
      comment: CommunityComment.fromJson(
        Map<String, dynamic>.from(data['comment'] as Map),
      ),
      commentsCount: (data['comments_count'] as num?)?.toInt() ?? 0,
    );
  }

  Future<int> deleteComment(int commentId) async {
    final res = await _client
        .delete(
          _uri('/community/comments/$commentId'),
          headers: await _headers(),
        )
        .timeout(const Duration(seconds: 10));
    final data = _decodeOrThrow(res);
    return (data['comments_count'] as num?)?.toInt() ?? 0;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // MODUL BELAJAR FIKIH TAHAWWULAT (UDEMY-STYLE)
  // ══════════════════════════════════════════════════════════════════════════

  Future<List<CourseModule>> fetchCourses() async {
    try {
      final res = await _client
          .get(_uri('/courses'), headers: await _headers())
          .timeout(const Duration(seconds: 12));
      final data = _decodeOrThrow(res);
      lastCoursesFromCache = false;
      unawaited(_writeCache(_coursesCacheKey, data));
      unawaited(flushPendingSync());
      return (data['courses'] as List? ?? [])
          .whereType<Map>()
          .map((e) => CourseModule.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      final cached = await _readCache(_coursesCacheKey);
      if (cached != null) {
        lastCoursesFromCache = true;
        return (cached['courses'] as List? ?? [])
            .whereType<Map>()
            .map((e) => CourseModule.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      rethrow;
    }
  }

  Future<({CourseModule course, List<CourseSection> sections})>
      fetchCourseDetail(String courseId) async {
    final cacheKey = '$_courseDetailCachePrefix$courseId';
    try {
      final res = await _client
          .get(_uri('/courses/$courseId'), headers: await _headers())
          .timeout(const Duration(seconds: 12));
      final data = _decodeOrThrow(res);
      lastCourseDetailFromCache = false;
      unawaited(_writeCache(cacheKey, data));
      unawaited(flushPendingSync());
      return _parseCourseDetailResponse(data);
    } catch (e) {
      final cached = await _readCache(cacheKey);
      if (cached != null) {
        lastCourseDetailFromCache = true;
        return _parseCourseDetailResponse(cached);
      }
      rethrow;
    }
  }

  ({CourseModule course, List<CourseSection> sections})
      _parseCourseDetailResponse(Map<String, dynamic> data) {
    final course = CourseModule.fromJson(
      Map<String, dynamic>.from(data['course'] as Map),
    );
    final sections = (data['sections'] as List? ?? [])
        .whereType<Map>()
        .map((e) => CourseSection.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return (course: course, sections: sections);
  }

  Future<void> updateLessonProgress({
    required String courseId,
    required String lessonId,
    bool? isCompleted,
    int? lastPdfPage,
  }) async {
    final body = <String, dynamic>{
      if (isCompleted != null) 'is_completed': isCompleted,
      if (lastPdfPage != null) 'last_pdf_page': lastPdfPage,
    };
    try {
      final res = await _client
          .post(
            _uri('/courses/$courseId/lessons/$lessonId/progress'),
            headers: await _headers(),
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 10));
      _decodeOrThrow(res);
    } catch (_) {
      // Simpan ke outbox agar tetap tersinkronisasi begitu koneksi pulih
      await _enqueueOutboxProgress(
        courseId: courseId,
        lessonId: lessonId,
        isCompleted: isCompleted,
        lastPdfPage: lastPdfPage,
      );
    }
  }

  Future<void> _enqueueOutboxProgress({
    required String courseId,
    required String lessonId,
    bool? isCompleted,
    int? lastPdfPage,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_outboxKey);
      final Map<String, dynamic> queue = raw != null && raw.isNotEmpty
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
          : {};
      final key = '$courseId::$lessonId';
      final prev = queue[key] is Map
          ? Map<String, dynamic>.from(queue[key] as Map)
          : <String, dynamic>{};
      queue[key] = {
        'course_id': courseId,
        'lesson_id': lessonId,
        if (isCompleted != null)
          'is_completed': isCompleted
        else if (prev.containsKey('is_completed'))
          'is_completed': prev['is_completed'],
        if (lastPdfPage != null)
          'last_pdf_page': lastPdfPage
        else if (prev.containsKey('last_pdf_page'))
          'last_pdf_page': prev['last_pdf_page'],
      };
      await prefs.setString(_outboxKey, jsonEncode(queue));
      pendingSyncCountNotifier.value = queue.length;
    } catch (_) {}
  }

  /// Mengirim ulang antrean progres modul yang sempat tertunda saat offline.
  Future<int> flushPendingSync() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_outboxKey);
      if (raw == null || raw.isEmpty) return 0;
      final queue = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if (queue.isEmpty) return 0;

      final headers = await _headers();
      if (!headers.containsKey('Authorization')) return 0;

      final remaining = <String, dynamic>{};
      int synced = 0;
      for (final entry in queue.entries) {
        final item = Map<String, dynamic>.from(entry.value as Map);
        final cid = (item['course_id'] ?? '').toString();
        final lid = (item['lesson_id'] ?? '').toString();
        if (cid.isEmpty || lid.isEmpty) continue;
        try {
          final body = <String, dynamic>{};
          if (item.containsKey('is_completed')) {
            body['is_completed'] = item['is_completed'];
          }
          if (item.containsKey('last_pdf_page')) {
            body['last_pdf_page'] = item['last_pdf_page'];
          }
          final res = await _client
              .post(
                _uri('/courses/$cid/lessons/$lid/progress'),
                headers: headers,
                body: jsonEncode(body),
              )
              .timeout(const Duration(seconds: 8));
          if (res.statusCode >= 200 && res.statusCode < 300) {
            synced++;
          } else {
            remaining[entry.key] = item;
          }
        } catch (_) {
          remaining[entry.key] = item;
        }
      }
      await prefs.setString(_outboxKey, jsonEncode(remaining));
      pendingSyncCountNotifier.value = remaining.length;
      return synced;
    } catch (_) {
      return 0;
    }
  }

  Future<List<CommunityComment>> fetchLessonComments({
    required String courseId,
    required String lessonId,
  }) async {
    final res = await _client
        .get(
          _uri('/courses/$courseId/lessons/$lessonId/comments'),
          headers: await _headers(),
        )
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
    return (data['comments'] as List? ?? [])
        .whereType<Map>()
        .map((e) => CommunityComment.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<CommunityComment> addLessonComment({
    required String courseId,
    required String lessonId,
    required String body,
    int? parentCommentId,
  }) async {
    final res = await _client
        .post(
          _uri('/courses/$courseId/lessons/$lessonId/comments'),
          headers: await _headers(),
          body: jsonEncode({
            'body': body,
            if (parentCommentId != null) 'parent_comment_id': parentCommentId,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
    return CommunityComment.fromJson(
      Map<String, dynamic>.from(data['comment'] as Map),
    );
  }

  /// Catatan belajar pribadi per pelajaran (tersimpan lokal & offline).
  Future<String> loadLessonNote(String lessonId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('$_lessonNotePrefix$lessonId') ?? '';
  }

  Future<void> saveLessonNote(String lessonId, String text) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_lessonNotePrefix$lessonId', text);
  }

  Future<File> _lessonPdfCacheFile(CourseLesson lesson) async {
    final dir = await getApplicationSupportDirectory();
    final cacheDir = Directory(p.join(dir.path, 'lesson_pdfs'));
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    final safeId = '${lesson.courseId}_${lesson.lessonId}'
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File(p.join(cacheDir.path, '$safeId.pdf'));
  }

  Future<bool> isLessonPdfCached(CourseLesson lesson) async {
    if (lesson.pdfUrl.isEmpty) return false;
    try {
      final file = await _lessonPdfCacheFile(lesson);
      return await file.exists() && await file.length() > 128;
    } catch (_) {
      return false;
    }
  }

  /// Mengunduh & menyimpan PDF pelajaran ke cache lokal agar cepat & bisa dibuka offline.
  Future<File> ensureLessonPdfCached(CourseLesson lesson) async {
    final file = await _lessonPdfCacheFile(lesson);
    if (await file.exists() && await file.length() > 128) {
      return file;
    }
    final headers = await _headers();
    headers.remove('Content-Type');
    final res = await _client
        .get(Uri.parse(lesson.pdfUrl), headers: headers)
        .timeout(const Duration(seconds: 30));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw MaktabahApiException(
        statusCode: res.statusCode,
        reason: 'pdf_download_failed',
        message: 'Gagal mengunduh PDF materi (${res.statusCode}).',
      );
    }
    await file.writeAsBytes(res.bodyBytes, flush: true);
    return file;
  }

  /// Mengunduh seluruh PDF pelajaran dalam satu modul secara berurutan agar siap offline.
  Future<({int downloaded, int total})> downloadAllCoursePdfs(
    List<CourseSection> sections, {
    void Function(int done, int total, String currentTitle)? onProgress,
  }) async {
    final targets = <CourseLesson>[
      for (final s in sections)
        for (final l in s.lessons)
          if (l.isUnlocked && l.pdfUrl.isNotEmpty) l,
    ];
    int done = 0;
    for (final lesson in targets) {
      onProgress?.call(done, targets.length, lesson.title);
      try {
        await ensureLessonPdfCached(lesson);
        done++;
      } catch (_) {}
      onProgress?.call(done, targets.length, lesson.title);
    }
    return (downloaded: done, total: targets.length);
  }

  // ══════════════════════════════════════════════════════════════════════════
  // STUDIO ADMIN (STRICT ROLE = ADMIN)
  // ══════════════════════════════════════════════════════════════════════════

  Future<AdminOverviewStats> fetchAdminOverview() async {
    final res = await _client
        .get(_uri('/admin/overview'), headers: await _headers())
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
    return AdminOverviewStats.fromJson(data);
  }

  Future<List<CommunityPost>> fetchAdminPosts() async {
    final res = await _client
        .get(_uri('/admin/community/posts'), headers: await _headers())
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
    return (data['posts'] as List? ?? [])
        .whereType<Map>()
        .map((e) => CommunityPost.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<String> createCourse({
    String courseId = '',
    required String title,
    String titleAr = '',
    String subtitle = '',
    String descriptionMd = '',
    bool isFree = true,
    int priceIdr = 0,
    int regularPriceIdr = 0,
    int orderIndex = 1,
  }) async {
    final res = await _client
        .post(
          _uri('/admin/courses'),
          headers: await _headers(),
          body: jsonEncode({
            if (courseId.isNotEmpty) 'course_id': courseId,
            'title': title,
            'title_ar': titleAr,
            'subtitle': subtitle,
            'description_md': descriptionMd,
            'is_free': isFree,
            'price_idr': priceIdr,
            'regular_price_idr': regularPriceIdr,
            'order_index': orderIndex,
            'is_published': true,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
    return (data['course_id'] ?? '').toString();
  }

  Future<void> deleteCourse(String courseId) async {
    final res = await _client
        .delete(_uri('/admin/courses/$courseId'), headers: await _headers())
        .timeout(const Duration(seconds: 12));
    _decodeOrThrow(res);
  }

  Future<String> createSection({
    required String courseId,
    required String title,
    String titleAr = '',
    int orderIndex = 1,
  }) async {
    final res = await _client
        .post(
          _uri('/admin/courses/$courseId/sections'),
          headers: await _headers(),
          body: jsonEncode({
            'title': title,
            'title_ar': titleAr,
            'order_index': orderIndex,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
    return (data['section_id'] ?? '').toString();
  }

  Future<void> deleteSection(String sectionId) async {
    final res = await _client
        .delete(_uri('/admin/sections/$sectionId'), headers: await _headers())
        .timeout(const Duration(seconds: 12));
    _decodeOrThrow(res);
  }

  Future<String> createLesson({
    required String courseId,
    required String sectionId,
    required String title,
    String titleAr = '',
    required String lessonType,
    String summaryMd = '',
    String pdfUrl = '',
    int durationMinutes = 10,
    int orderIndex = 1,
    bool isPreview = true,
  }) async {
    final res = await _client
        .post(
          _uri('/admin/courses/$courseId/lessons'),
          headers: await _headers(),
          body: jsonEncode({
            'section_id': sectionId,
            'title': title,
            'title_ar': titleAr,
            'lesson_type': lessonType,
            'summary_md': summaryMd,
            'pdf_url': pdfUrl,
            'duration_minutes': durationMinutes,
            'order_index': orderIndex,
            'is_preview': isPreview,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
    return (data['lesson_id'] ?? '').toString();
  }

  Future<void> deleteLesson(String lessonId) async {
    final res = await _client
        .delete(_uri('/admin/lessons/$lessonId'), headers: await _headers())
        .timeout(const Duration(seconds: 12));
    _decodeOrThrow(res);
  }

  Future<void> updateLessonToc({
    required String courseId,
    required String lessonId,
    required List<TocEntry> toc,
  }) async {
    final res = await _client
        .patch(
          _uri('/admin/courses/$courseId/lessons/$lessonId/toc'),
          headers: await _headers(),
          body: jsonEncode({
            'toc': toc.map((e) => e.toJson()).toList(),
          }),
        )
        .timeout(const Duration(seconds: 12));
    _decodeOrThrow(res);
  }

  Future<({int pageCount, List<TocEntry> toc})> uploadLessonPdfFile({
    required String courseId,
    required String lessonId,
    required File pdfFile,
  }) async {
    final token = await MaktabahApiService.instance.getToken();
    final req = http.MultipartRequest(
      'POST',
      _uri('/admin/courses/$courseId/lessons/$lessonId/upload-pdf'),
    );
    req.headers['User-Agent'] = 'NgajiTahawwulat/1.0';
    if (token != null && token.isNotEmpty) {
      req.headers['Authorization'] = 'Bearer $token';
    }
    req.files.add(
      await http.MultipartFile.fromPath(
        'file',
        pdfFile.path,
        filename: p.basename(pdfFile.path),
      ),
    );
    final streamed = await req.send().timeout(const Duration(seconds: 60));
    final res = await http.Response.fromStream(streamed);
    final data = _decodeOrThrow(res);
    final toc = (data['toc'] as List? ?? [])
        .whereType<Map>()
        .map((e) => TocEntry.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return (
      pageCount: (data['pdf_page_count'] as num?)?.toInt() ?? 0,
      toc: toc,
    );
  }
}
