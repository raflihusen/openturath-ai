import 'maktabah_book.dart';

/// Postingan komunitas (Artikel Panjang atau Catatan Singkat / Notes).
class CommunityPost {
  final int id;
  final String slug;
  final String authorEmail;
  final String authorName;
  final String postType; // 'article' | 'note'
  final String title;
  final String excerpt;
  final String bodyMd;
  final String coverImageUrl;
  final String topic;
  final String linkedBookId;
  final String linkedLessonId;
  final bool isPinned;
  final bool isPublished;
  final int likesCount;
  final int commentsCount;
  final int readingMinutes;
  final bool likedByMe;
  final bool bookmarkedByMe;
  final String shareUrl;
  final DateTime createdAt;

  const CommunityPost({
    required this.id,
    required this.slug,
    required this.authorEmail,
    required this.authorName,
    required this.postType,
    required this.title,
    required this.excerpt,
    this.bodyMd = '',
    this.coverImageUrl = '',
    this.topic = 'Fikih Tahawwulat',
    this.linkedBookId = '',
    this.linkedLessonId = '',
    this.isPinned = false,
    this.isPublished = true,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.readingMinutes = 1,
    this.likedByMe = false,
    this.bookmarkedByMe = false,
    this.shareUrl = '',
    required this.createdAt,
  });

  bool get isNote => postType == 'note';

  CommunityPost copyWith({
    String? title,
    String? excerpt,
    String? bodyMd,
    String? coverImageUrl,
    String? topic,
    String? linkedBookId,
    String? linkedLessonId,
    int? likesCount,
    int? commentsCount,
    bool? likedByMe,
    bool? bookmarkedByMe,
    bool? isPinned,
    bool? isPublished,
  }) =>
      CommunityPost(
        id: id,
        slug: slug,
        authorEmail: authorEmail,
        authorName: authorName,
        postType: postType,
        title: title ?? this.title,
        excerpt: excerpt ?? this.excerpt,
        bodyMd: bodyMd ?? this.bodyMd,
        coverImageUrl: coverImageUrl ?? this.coverImageUrl,
        topic: topic ?? this.topic,
        linkedBookId: linkedBookId ?? this.linkedBookId,
        linkedLessonId: linkedLessonId ?? this.linkedLessonId,
        isPinned: isPinned ?? this.isPinned,
        isPublished: isPublished ?? this.isPublished,
        likesCount: likesCount ?? this.likesCount,
        commentsCount: commentsCount ?? this.commentsCount,
        readingMinutes: readingMinutes,
        likedByMe: likedByMe ?? this.likedByMe,
        bookmarkedByMe: bookmarkedByMe ?? this.bookmarkedByMe,
        shareUrl: shareUrl,
        createdAt: createdAt,
      );

  factory CommunityPost.fromJson(Map<String, dynamic> j) => CommunityPost(
        id: (j['id'] as num?)?.toInt() ?? 0,
        slug: (j['slug'] ?? '').toString(),
        authorEmail: (j['author_email'] ?? '').toString(),
        authorName: (j['author_name'] ?? 'Penulis').toString(),
        postType: (j['post_type'] ?? 'article').toString(),
        title: (j['title'] ?? '').toString(),
        excerpt: (j['excerpt'] ?? '').toString(),
        bodyMd: (j['body_md'] ?? '').toString(),
        coverImageUrl: (j['cover_image_url'] ?? '').toString(),
        topic: (j['topic'] ?? 'Fikih Tahawwulat').toString(),
        linkedBookId: (j['linked_book_id'] ?? '').toString(),
        linkedLessonId: (j['linked_lesson_id'] ?? '').toString(),
        isPinned: j['is_pinned'] == true,
        isPublished: j['is_published'] != false,
        likesCount: (j['likes_count'] as num?)?.toInt() ?? 0,
        commentsCount: (j['comments_count'] as num?)?.toInt() ?? 0,
        readingMinutes: (j['reading_minutes'] as num?)?.toInt() ?? 1,
        likedByMe: j['liked_by_me'] == true,
        bookmarkedByMe: j['bookmarked_by_me'] == true,
        shareUrl: (j['share_url'] ?? '').toString(),
        createdAt: DateTime.tryParse((j['created_at'] ?? '').toString()) ??
            DateTime.now(),
      );
}

/// Komentar berutas (2 tingkat: komentar utama + balasan).
class CommunityComment {
  final int id;
  final int postId;
  final int? parentCommentId;
  final String userEmail;
  final String userName;
  final bool isAuthor;
  final String body;
  final DateTime createdAt;

  const CommunityComment({
    required this.id,
    required this.postId,
    this.parentCommentId,
    required this.userEmail,
    required this.userName,
    this.isAuthor = false,
    required this.body,
    required this.createdAt,
  });

  factory CommunityComment.fromJson(Map<String, dynamic> j) => CommunityComment(
        id: (j['id'] as num?)?.toInt() ?? 0,
        postId: (j['post_id'] as num?)?.toInt() ?? 0,
        parentCommentId: (j['parent_comment_id'] as num?)?.toInt(),
        userEmail: (j['user_email'] ?? '').toString(),
        userName: (j['user_name'] ?? 'Anggota').toString(),
        isAuthor: j['is_author'] == true,
        body: (j['body'] ?? '').toString(),
        createdAt: DateTime.tryParse((j['created_at'] ?? '').toString()) ??
            DateTime.now(),
      );
}

/// Modul Belajar Fikih Tahawwulat (Udemy-style Course).
class CourseModule {
  final String courseId;
  final int orderIndex;
  final String title;
  final String titleAr;
  final String subtitle;
  final String descriptionMd;
  final String coverUrl;
  final bool isFree;
  final int priceIdr;
  final int regularPriceIdr;
  final bool hasAccess;
  final int sectionsCount;
  final int lessonsCount;
  final int completedLessons;

  const CourseModule({
    required this.courseId,
    this.orderIndex = 1,
    required this.title,
    this.titleAr = '',
    this.subtitle = '',
    this.descriptionMd = '',
    this.coverUrl = '',
    this.isFree = true,
    this.priceIdr = 0,
    this.regularPriceIdr = 0,
    this.hasAccess = true,
    this.sectionsCount = 0,
    this.lessonsCount = 0,
    this.completedLessons = 0,
  });

  double get progressFraction => lessonsCount <= 0
      ? 0.0
      : (completedLessons / lessonsCount).clamp(0.0, 1.0);

  factory CourseModule.fromJson(Map<String, dynamic> j) => CourseModule(
        courseId: (j['course_id'] ?? '').toString(),
        orderIndex: (j['order_index'] as num?)?.toInt() ?? 1,
        title: (j['title'] ?? '').toString(),
        titleAr: (j['title_ar'] ?? '').toString(),
        subtitle: (j['subtitle'] ?? '').toString(),
        descriptionMd: (j['description_md'] ?? '').toString(),
        coverUrl: (j['cover_url'] ?? '').toString(),
        isFree: j['is_free'] != false,
        priceIdr: (j['price_idr'] as num?)?.toInt() ?? 0,
        regularPriceIdr: (j['regular_price_idr'] as num?)?.toInt() ?? 0,
        hasAccess: j['has_access'] != false,
        sectionsCount: (j['sections_count'] as num?)?.toInt() ?? 0,
        lessonsCount: (j['lessons_count'] as num?)?.toInt() ?? 0,
        completedLessons: (j['completed_lessons'] as num?)?.toInt() ?? 0,
      );
}

/// Bab / Bagian di dalam Modul (Accordion Section).
class CourseSection {
  final String sectionId;
  final int orderIndex;
  final String title;
  final String titleAr;
  final List<CourseLesson> lessons;

  const CourseSection({
    required this.sectionId,
    this.orderIndex = 1,
    required this.title,
    this.titleAr = '',
    this.lessons = const [],
  });

  factory CourseSection.fromJson(Map<String, dynamic> j) => CourseSection(
        sectionId: (j['section_id'] ?? '').toString(),
        orderIndex: (j['order_index'] as num?)?.toInt() ?? 1,
        title: (j['title'] ?? '').toString(),
        titleAr: (j['title_ar'] ?? '').toString(),
        lessons: (j['lessons'] as List? ?? [])
            .whereType<Map>()
            .map((e) => CourseLesson.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

/// Materi / Pelajaran di dalam Bab (mendukung PDF + TOC, Artikel Markdown, Audio).
class CourseLesson {
  final String lessonId;
  final String sectionId;
  final String courseId;
  final int orderIndex;
  final String title;
  final String titleAr;
  final String lessonType; // 'pdf' | 'article' | 'audio'
  final String summaryMd;
  final String pdfUrl;
  final int pdfPageCount;
  final List<TocEntry> toc;
  final String audioUrl;
  final int durationMinutes;
  final bool isPreview;
  final bool isUnlocked;
  final bool isCompleted;
  final int lastPdfPage;

  const CourseLesson({
    required this.lessonId,
    required this.sectionId,
    required this.courseId,
    this.orderIndex = 1,
    required this.title,
    this.titleAr = '',
    this.lessonType = 'pdf',
    this.summaryMd = '',
    this.pdfUrl = '',
    this.pdfPageCount = 0,
    this.toc = const [],
    this.audioUrl = '',
    this.durationMinutes = 0,
    this.isPreview = false,
    this.isUnlocked = true,
    this.isCompleted = false,
    this.lastPdfPage = 1,
  });

  CourseLesson copyWith({
    bool? isCompleted,
    int? lastPdfPage,
  }) =>
      CourseLesson(
        lessonId: lessonId,
        sectionId: sectionId,
        courseId: courseId,
        orderIndex: orderIndex,
        title: title,
        titleAr: titleAr,
        lessonType: lessonType,
        summaryMd: summaryMd,
        pdfUrl: pdfUrl,
        pdfPageCount: pdfPageCount,
        toc: toc,
        audioUrl: audioUrl,
        durationMinutes: durationMinutes,
        isPreview: isPreview,
        isUnlocked: isUnlocked,
        isCompleted: isCompleted ?? this.isCompleted,
        lastPdfPage: lastPdfPage ?? this.lastPdfPage,
      );

  factory CourseLesson.fromJson(Map<String, dynamic> j) => CourseLesson(
        lessonId: (j['lesson_id'] ?? '').toString(),
        sectionId: (j['section_id'] ?? '').toString(),
        courseId: (j['course_id'] ?? '').toString(),
        orderIndex: (j['order_index'] as num?)?.toInt() ?? 1,
        title: (j['title'] ?? '').toString(),
        titleAr: (j['title_ar'] ?? '').toString(),
        lessonType: (j['lesson_type'] ?? 'pdf').toString(),
        summaryMd: (j['summary_md'] ?? '').toString(),
        pdfUrl: (j['pdf_url'] ?? '').toString(),
        pdfPageCount: (j['pdf_page_count'] as num?)?.toInt() ?? 0,
        toc: (j['toc'] as List? ?? [])
            .whereType<Map>()
            .map((e) => TocEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        audioUrl: (j['audio_url'] ?? '').toString(),
        durationMinutes: (j['duration_minutes'] as num?)?.toInt() ?? 0,
        isPreview: j['is_preview'] == true,
        isUnlocked: j['is_unlocked'] != false,
        isCompleted: j['is_completed'] == true,
        lastPdfPage: (j['last_pdf_page'] as num?)?.toInt() ?? 1,
      );
}

/// Ringkasan statistik untuk Studio Admin.
class AdminOverviewStats {
  final int usersCount;
  final int publishedPosts;
  final int draftPosts;
  final int totalLikes;
  final int totalComments;
  final int coursesCount;
  final int lessonsCount;
  final int completedLessons;

  const AdminOverviewStats({
    this.usersCount = 0,
    this.publishedPosts = 0,
    this.draftPosts = 0,
    this.totalLikes = 0,
    this.totalComments = 0,
    this.coursesCount = 0,
    this.lessonsCount = 0,
    this.completedLessons = 0,
  });

  factory AdminOverviewStats.fromJson(Map<String, dynamic> j) =>
      AdminOverviewStats(
        usersCount: (j['users_count'] as num?)?.toInt() ?? 0,
        publishedPosts: (j['published_posts'] as num?)?.toInt() ?? 0,
        draftPosts: (j['draft_posts'] as num?)?.toInt() ?? 0,
        totalLikes: (j['total_likes'] as num?)?.toInt() ?? 0,
        totalComments: (j['total_comments'] as num?)?.toInt() ?? 0,
        coursesCount: (j['courses_count'] as num?)?.toInt() ?? 0,
        lessonsCount: (j['lessons_count'] as num?)?.toInt() ?? 0,
        completedLessons: (j['completed_lessons'] as num?)?.toInt() ?? 0,
      );
}
