import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/constants.dart';
import '../models/community_and_course_models.dart';
import 'maktabah_api_service.dart';

/// Klien REST untuk Pilar 2 (Komunitas Artikel) & Pilar 3 (Modul Fikih Tahawwulat).
class CommunityCourseService {
  CommunityCourseService._();
  static final CommunityCourseService instance = CommunityCourseService._();

  final http.Client _client = http.Client();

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

    final res = await _client
        .get(_uri('/community/posts', q), headers: await _headers())
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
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
    final res = await _client
        .get(_uri('/community/posts/$postId'), headers: await _headers())
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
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
    String topic = 'Fikih Tahawwulat',
    bool isPinned = false,
  }) async {
    final res = await _client
        .post(
          _uri('/community/posts'),
          headers: await _headers(),
          body: jsonEncode({
            'post_type': postType,
            'title': title,
            'body_md': bodyMd,
            'topic': topic,
            'is_pinned': isPinned,
            'is_published': true,
          }),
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
    final res = await _client
        .get(_uri('/courses'), headers: await _headers())
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
    return (data['courses'] as List? ?? [])
        .whereType<Map>()
        .map((e) => CourseModule.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<({CourseModule course, List<CourseSection> sections})> fetchCourseDetail(
    String courseId,
  ) async {
    final res = await _client
        .get(_uri('/courses/$courseId'), headers: await _headers())
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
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
    final res = await _client
        .post(
          _uri('/courses/$courseId/lessons/$lessonId/progress'),
          headers: await _headers(),
          body: jsonEncode({
            if (isCompleted != null) 'is_completed': isCompleted,
            if (lastPdfPage != null) 'last_pdf_page': lastPdfPage,
          }),
        )
        .timeout(const Duration(seconds: 10));
    _decodeOrThrow(res);
  }

  /// Mengunduh & menyimpan PDF pelajaran ke cache lokal agar cepat & bisa dibuka offline.
  Future<File> ensureLessonPdfCached(CourseLesson lesson) async {
    final dir = await getApplicationSupportDirectory();
    final cacheDir = Directory(p.join(dir.path, 'lesson_pdfs'));
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    final safeId =
        '${lesson.courseId}_${lesson.lessonId}'.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final file = File(p.join(cacheDir.path, '$safeId.pdf'));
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

  /// Pembuatan Modul, Bab, & Pelajaran langsung dari aplikasi (khusus Admin/VIP).
  Future<String> createCourse({
    required String title,
    String titleAr = '',
    String subtitle = '',
    bool isFree = true,
    int priceIdr = 0,
    int orderIndex = 1,
  }) async {
    final res = await _client
        .post(
          _uri('/admin/courses'),
          headers: await _headers(),
          body: jsonEncode({
            'title': title,
            'title_ar': titleAr,
            'subtitle': subtitle,
            'is_free': isFree,
            'price_idr': priceIdr,
            'order_index': orderIndex,
            'is_published': true,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
    return (data['course_id'] ?? '').toString();
  }

  Future<String> createSection({
    required String courseId,
    required String title,
    int orderIndex = 1,
  }) async {
    final res = await _client
        .post(
          _uri('/admin/courses/$courseId/sections'),
          headers: await _headers(),
          body: jsonEncode({
            'title': title,
            'order_index': orderIndex,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = _decodeOrThrow(res);
    return (data['section_id'] ?? '').toString();
  }

  Future<String> createLesson({
    required String courseId,
    required String sectionId,
    required String title,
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
}
