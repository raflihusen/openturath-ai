import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_buttons.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../models/community_and_course_models.dart';
import '../models/maktabah_book.dart';
import '../services/community_course_service.dart';
import '../widgets/bookstore_surfaces.dart';

enum _AdminStudioTab { overview, posts, courses }

/// Studio Admin in-app khusus peran `admin` untuk mengelola
/// analitik, artikel komunitas (termasuk draf), modul belajar,
/// unggah PDF materi, serta penyuntingan Daftar Isi (TOC).
class AdminStudioScreen extends StatefulWidget {
  const AdminStudioScreen({super.key});

  @override
  State<AdminStudioScreen> createState() => _AdminStudioScreenState();
}

class _AdminStudioScreenState extends State<AdminStudioScreen> {
  final _service = CommunityCourseService.instance;

  _AdminStudioTab _tab = _AdminStudioTab.overview;
  bool _loading = true;
  String? _error;

  AdminOverviewStats _stats = const AdminOverviewStats();
  List<CommunityPost> _posts = const [];
  List<CourseModule> _courses = const [];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.fetchAdminOverview(),
        _service.fetchAdminPosts(),
        _service.fetchCourses(),
      ]);
      if (!mounted) return;
      setState(() {
        _stats = results[0] as AdminOverviewStats;
        _posts = results[1] as List<CommunityPost>;
        _courses = results[2] as List<CourseModule>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat Studio Admin. Pastikan akun memiliki peran admin.';
        _loading = false;
      });
    }
  }

  Future<void> _openArticleEditor({CommunityPost? post}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AuthorArticleEditorScreen(existingPost: post),
      ),
    );
    if (changed == true) {
      await _loadAll();
    }
  }

  Future<void> _togglePin(CommunityPost post) async {
    try {
      await _service.updatePost(postId: post.id, isPinned: !post.isPinned);
      if (mounted) {
        AppSnackBar.show(
          context,
          message: post.isPinned ? 'Sematan dilepas.' : 'Artikel disematkan.',
        );
      }
      await _loadAll();
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(context, message: 'Gagal mengubah status sematan.');
      }
    }
  }

  Future<void> _togglePublish(CommunityPost post) async {
    try {
      await _service.updatePost(
        postId: post.id,
        isPublished: !post.isPublished,
      );
      if (mounted) {
        AppSnackBar.show(
          context,
          message: post.isPublished
              ? 'Artikel dipindahkan ke draf.'
              : 'Artikel diterbitkan ke Komunitas.',
        );
      }
      await _loadAll();
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(context, message: 'Gagal memperbarui status terbit.');
      }
    }
  }

  Future<void> _confirmDeletePost(CommunityPost post) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final dark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          title: const Text('Hapus Tulisan'),
          content: Text(
            'Hapus "${post.title.isEmpty ? "Catatan singkat" : post.title}" secara permanen?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: OTButtons.destructive(dark),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );
    if (ok != true) return;
    try {
      await _service.deletePost(post.id);
      if (mounted) {
        AppSnackBar.show(context, message: 'Tulisan dihapus.');
      }
      await _loadAll();
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(context, message: 'Gagal menghapus tulisan.');
      }
    }
  }

  Future<void> _openCreateCourseDialog() async {
    final titleCtrl = TextEditingController();
    final titleArCtrl = TextEditingController();
    final subCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '0');
    bool isFree = true;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('Modul Belajar Baru'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Judul Modul (Indonesia)',
                    ),
                  ),
                  const SizedBox(height: OTSpacing.md),
                  TextField(
                    controller: titleArCtrl,
                    textDirection: TextDirection.rtl,
                    decoration: const InputDecoration(
                      labelText: 'Judul Arab (opsional)',
                    ),
                  ),
                  const SizedBox(height: OTSpacing.md),
                  TextField(
                    controller: subCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Ringkasan Singkat Modul',
                    ),
                  ),
                  const SizedBox(height: OTSpacing.md),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: isFree,
                    onChanged: (v) => setModal(() => isFree = v),
                    title: const Text('Gratis untuk semua anggota'),
                  ),
                  if (!isFree) ...[
                    const SizedBox(height: OTSpacing.sm),
                    TextField(
                      controller: priceCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Harga Modul (IDR)',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                try {
                  await _service.createCourse(
                    title: titleCtrl.text.trim(),
                    titleAr: titleArCtrl.text.trim(),
                    subtitle: subCtrl.text.trim(),
                    isFree: isFree,
                    priceIdr: isFree ? 0 : (int.tryParse(priceCtrl.text) ?? 0),
                    orderIndex: _courses.length + 1,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (_) {
                  if (ctx.mounted) {
                    AppSnackBar.show(ctx, message: 'Gagal membuat modul.');
                  }
                }
              },
              child: const Text('Simpan Modul'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    titleArCtrl.dispose();
    subCtrl.dispose();
    priceCtrl.dispose();
    if (created == true) {
      await _loadAll();
    }
  }

  Future<void> _confirmDeleteCourse(CourseModule course) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final dark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          title: const Text('Hapus Modul'),
          content: Text(
            'Hapus modul "${course.title}" beserta seluruh bab dan materinya?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: OTButtons.destructive(dark),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );
    if (ok != true) return;
    try {
      await _service.deleteCourse(course.courseId);
      if (mounted) {
        AppSnackBar.show(context, message: 'Modul dihapus.');
      }
      await _loadAll();
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(context, message: 'Gagal menghapus modul.');
      }
    }
  }

  Future<void> _openCourseBuilder(CourseModule course) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _CourseBuilderScreen(courseId: course.courseId),
      ),
    );
    await _loadAll();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Studio Admin'),
        actions: [
          IconButton(
            tooltip: 'Muat Ulang',
            onPressed: _loadAll,
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
          const SizedBox(width: OTSpacing.sm),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: RefreshIndicator(
            onRefresh: _loadAll,
            child: ListView(
              padding: const EdgeInsets.all(OTSpacing.xl),
              children: [
                Text(
                  'Studio Penulis & Kurikulum',
                  style: OTTypography.displayLarge(color: primary),
                ),
                const SizedBox(height: OTSpacing.xs),
                Text(
                  'Kelola artikel komunitas, draf, modul belajar, PDF materi, dan daftar isi.',
                  style: OTTypography.body(color: secondary),
                ),
                const SizedBox(height: OTSpacing.lg),
                EditorialUnderlineTabs<_AdminStudioTab>(
                  selected: _tab,
                  onSelected: (t) => setState(() => _tab = t),
                  items: [
                    (value: _AdminStudioTab.overview, label: 'Analitik'),
                    (
                      value: _AdminStudioTab.posts,
                      label: 'Artikel & Draf (${_posts.length})'
                    ),
                    (
                      value: _AdminStudioTab.courses,
                      label: 'Modul & PDF (${_courses.length})'
                    ),
                  ],
                ),
                Divider(height: 1, color: OTColors.borderSubtle(dark)),
                const SizedBox(height: OTSpacing.xl),
                if (_loading)
                  const ArchitecturalSkeletonList(itemCount: 4)
                else if (_error != null)
                  QuietStateView.error(
                    title: 'Studio Admin belum dapat dibuka',
                    message: _error,
                    onAction: _loadAll,
                  )
                else
                  switch (_tab) {
                    _AdminStudioTab.overview => _buildOverviewTab(dark),
                    _AdminStudioTab.posts => _buildPostsTab(dark),
                    _AdminStudioTab.courses => _buildCoursesTab(dark),
                  },
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewTab(bool dark) {
    final metrics = [
      (label: 'Anggota Terdaftar', value: '${_stats.usersCount}'),
      (label: 'Artikel Terbit', value: '${_stats.publishedPosts}'),
      (label: 'Draf Tersimpan', value: '${_stats.draftPosts}'),
      (label: 'Total Apresiasi', value: '${_stats.totalLikes}'),
      (label: 'Komentar Diskusi', value: '${_stats.totalComments}'),
      (label: 'Modul Kurikulum', value: '${_stats.coursesCount}'),
      (label: 'Total Materi', value: '${_stats.lessonsCount}'),
      (label: 'Materi Selesai', value: '${_stats.completedLessons}'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (ctx, c) {
            final cols = c.maxWidth >= 720 ? 4 : 2;
            const spacing = OTSpacing.md;
            final cardW = (c.maxWidth - spacing * (cols - 1)) / cols;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final m in metrics)
                  SizedBox(
                    width: cardW,
                    child: QuietSurfaceCard(
                      padding: const EdgeInsets.all(OTSpacing.base),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.label,
                            style: OTTypography.caption(
                              color: OTColors.textSecondary(dark),
                            ),
                          ),
                          const SizedBox(height: OTSpacing.sm),
                          Text(
                            m.value,
                            style: OTTypography.displayLarge(
                              color: OTColors.textPrimary(dark),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: OTSpacing.xl),
        const BookstoreSectionHeader(
          title: 'Aksi Cepat Studio',
          subtitle: 'Tulis kajian baru atau susun kurikulum modul.',
        ),
        const SizedBox(height: OTSpacing.md),
        Wrap(
          spacing: OTSpacing.md,
          runSpacing: OTSpacing.sm,
          children: [
            FilledButton.icon(
              onPressed: () => _openArticleEditor(),
              icon: const Icon(Icons.edit_note_rounded, size: 18),
              label: const Text('Tulis Artikel Baru'),
            ),
            OutlinedButton.icon(
              onPressed: _openCreateCourseDialog,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Buat Modul Baru'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPostsTab(bool dark) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BookstoreSectionHeader(
          title: 'Semua Tulisan',
          subtitle: 'Draf tidak terlihat oleh anggota hingga Anda terbitkan.',
          trailing: FilledButton.icon(
            onPressed: () => _openArticleEditor(),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Tulis Artikel'),
          ),
        ),
        const SizedBox(height: OTSpacing.lg),
        if (_posts.isEmpty)
          QuietStateView.empty(
            icon: Icons.article_outlined,
            title: 'Belum ada artikel atau draf',
            message: 'Mulai menulis artikel kajian pertama Anda.',
            actionLabel: 'Tulis Artikel',
            onAction: () => _openArticleEditor(),
          )
        else
          for (final post in _posts) ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: OTSpacing.base),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: OTColors.borderSubtle(dark)),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: OTSpacing.sm,
                          runSpacing: OTSpacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _StatusChip(
                              label: post.isPublished ? 'Terbit' : 'Draf',
                              highlighted: !post.isPublished,
                            ),
                            if (post.isPinned)
                              const _StatusChip(
                                label: 'Disematkan',
                                highlighted: true,
                              ),
                            Text(
                              '${post.topic} · ${post.isNote ? "Catatan" : "Artikel"} · ${post.likesCount} suka · ${post.commentsCount} komentar',
                              style: OTTypography.caption(color: secondary),
                            ),
                          ],
                        ),
                        const SizedBox(height: OTSpacing.sm),
                        Text(
                          post.title.isEmpty ? post.excerpt : post.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: OTTypography.cardTitle(color: primary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: OTSpacing.md),
                  Wrap(
                    spacing: OTSpacing.xs,
                    children: [
                      OutlinedButton(
                        onPressed: () => _openArticleEditor(post: post),
                        child: const Text('Edit'),
                      ),
                      TextButton(
                        onPressed: () => _togglePublish(post),
                        child: Text(post.isPublished ? 'Arsipkan' : 'Terbitkan'),
                      ),
                      IconButton(
                        tooltip: post.isPinned ? 'Lepas Sematan' : 'Sematkan',
                        onPressed: () => _togglePin(post),
                        icon: Icon(
                          post.isPinned
                              ? Icons.push_pin_rounded
                              : Icons.push_pin_outlined,
                          size: 18,
                          color: post.isPinned
                              ? OTColors.accent(dark)
                              : secondary,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Hapus',
                        onPressed: () => _confirmDeletePost(post),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: OTColors.error(dark),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
      ],
    );
  }

  Widget _buildCoursesTab(bool dark) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BookstoreSectionHeader(
          title: 'Kurikulum Modul Belajar',
          subtitle: 'Kelola bab, materi, unggah berkas PDF, dan sunting Daftar Isi.',
          trailing: FilledButton.icon(
            onPressed: _openCreateCourseDialog,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Modul Baru'),
          ),
        ),
        const SizedBox(height: OTSpacing.lg),
        if (_courses.isEmpty)
          QuietStateView.empty(
            icon: Icons.school_outlined,
            title: 'Belum ada modul belajar',
            message: 'Buat modul pertama untuk mulai menyusun bab dan materi PDF.',
            actionLabel: 'Buat Modul',
            onAction: _openCreateCourseDialog,
          )
        else
          for (final c in _courses) ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: OTSpacing.base),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: OTColors.borderSubtle(dark)),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: OTSpacing.sm,
                          children: [
                            _StatusChip(
                              label: c.isFree
                                  ? 'Gratis'
                                  : 'Rp ${c.priceIdr}',
                              highlighted: !c.isFree,
                            ),
                            Text(
                              '${c.sectionsCount} bab · ${c.lessonsCount} materi',
                              style: OTTypography.caption(color: secondary),
                            ),
                          ],
                        ),
                        const SizedBox(height: OTSpacing.sm),
                        Text(
                          c.title,
                          style: OTTypography.cardTitle(color: primary),
                        ),
                        if (c.subtitle.isNotEmpty) ...[
                          const SizedBox(height: OTSpacing.xs),
                          Text(
                            c.subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: OTTypography.body(color: secondary),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: OTSpacing.md),
                  Wrap(
                    spacing: OTSpacing.xs,
                    children: [
                      FilledButton.tonal(
                        onPressed: () => _openCourseBuilder(c),
                        child: const Text('Kelola Bab & PDF'),
                      ),
                      IconButton(
                        tooltip: 'Hapus Modul',
                        onPressed: () => _confirmDeleteCourse(c),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: OTColors.error(dark),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, this.highlighted = false});

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OTSpacing.sm,
        vertical: OTSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: highlighted
            ? OTColors.primaryContainer(dark)
            : OTColors.surfaceSubtle(dark),
        borderRadius: OTRadius.chipBorder,
        border: Border.all(
          color: highlighted
              ? OTColors.accent(dark)
              : OTColors.borderSubtle(dark),
        ),
      ),
      child: Text(
        label,
        style: OTTypography.metadataTag(
          color: highlighted
              ? OTColors.onPrimaryContainer(dark)
              : OTColors.textSecondary(dark),
        ),
      ),
    );
  }
}

/// Editor artikel & catatan komunitas berpanel ganda (Split-Preview)
/// dengan pratinjau Arab RTL otomatis, dukungan draf, dan tautan lintas pilar.
class AuthorArticleEditorScreen extends StatefulWidget {
  const AuthorArticleEditorScreen({super.key, this.existingPost});

  final CommunityPost? existingPost;

  @override
  State<AuthorArticleEditorScreen> createState() =>
      _AuthorArticleEditorScreenState();
}

class _AuthorArticleEditorScreenState extends State<AuthorArticleEditorScreen> {
  final _service = CommunityCourseService.instance;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _topicCtrl;
  late final TextEditingController _coverCtrl;
  late final TextEditingController _linkedBookCtrl;
  late final TextEditingController _linkedLessonCtrl;
  late final TextEditingController _bodyCtrl;

  String _postType = 'article';
  bool _isPinned = false;
  bool _saving = false;
  bool _mobilePreview = false;

  @override
  void initState() {
    super.initState();
    final p = widget.existingPost;
    _titleCtrl = TextEditingController(text: p?.title ?? '');
    _topicCtrl = TextEditingController(text: p?.topic ?? 'Fikih Tahawwulat');
    _coverCtrl = TextEditingController(text: p?.coverImageUrl ?? '');
    _linkedBookCtrl = TextEditingController(text: p?.linkedBookId ?? '');
    _linkedLessonCtrl = TextEditingController(text: p?.linkedLessonId ?? '');
    _bodyCtrl = TextEditingController(text: p?.bodyMd ?? '');
    _postType = p?.postType ?? 'article';
    _isPinned = p?.isPinned ?? false;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _topicCtrl.dispose();
    _coverCtrl.dispose();
    _linkedBookCtrl.dispose();
    _linkedLessonCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  void _insertSnippet(String snippet) {
    final text = _bodyCtrl.text;
    final sel = _bodyCtrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final updated = text.replaceRange(start, end, snippet);
    _bodyCtrl.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + snippet.length),
    );
    setState(() {});
  }

  Future<void> _save({required bool publish}) async {
    final body = _bodyCtrl.text.trim();
    final title = _titleCtrl.text.trim();
    if (body.isEmpty) {
      AppSnackBar.show(context, message: 'Isi tulisan tidak boleh kosong.');
      return;
    }
    if (_postType == 'article' && title.isEmpty) {
      AppSnackBar.show(context, message: 'Judul artikel wajib diisi.');
      return;
    }
    setState(() => _saving = true);
    try {
      final existing = widget.existingPost;
      if (existing == null) {
        await _service.createPost(
          postType: _postType,
          title: title,
          bodyMd: body,
          coverImageUrl: _coverCtrl.text.trim(),
          topic: _topicCtrl.text.trim().isEmpty
              ? 'Fikih Tahawwulat'
              : _topicCtrl.text.trim(),
          linkedBookId: _linkedBookCtrl.text.trim(),
          linkedLessonId: _linkedLessonCtrl.text.trim(),
          isPinned: _isPinned,
          isPublished: publish,
        );
      } else {
        await _service.updatePost(
          postId: existing.id,
          title: title,
          bodyMd: body,
          coverImageUrl: _coverCtrl.text.trim(),
          topic: _topicCtrl.text.trim(),
          linkedBookId: _linkedBookCtrl.text.trim(),
          linkedLessonId: _linkedLessonCtrl.text.trim(),
          isPinned: _isPinned,
          isPublished: publish,
        );
      }
      if (!mounted) return;
      AppSnackBar.show(
        context,
        message: publish
            ? 'Tulisan diterbitkan ke Komunitas.'
            : 'Draf tersimpan di Studio Admin.',
      );
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnackBar.show(context, message: 'Gagal menyimpan tulisan.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final wide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existingPost == null ? 'Tulis Artikel Baru' : 'Sunting Artikel',
        ),
        actions: [
          if (!wide)
            TextButton(
              onPressed: () =>
                  setState(() => _mobilePreview = !_mobilePreview),
              child: Text(_mobilePreview ? 'Editor' : 'Pratinjau'),
            ),
          OutlinedButton(
            onPressed: _saving ? null : () => _save(publish: false),
            child: const Text('Simpan Draf'),
          ),
          const SizedBox(width: OTSpacing.sm),
          FilledButton(
            onPressed: _saving ? null : () => _save(publish: true),
            child: Text(_saving ? 'Menyimpan…' : 'Terbitkan'),
          ),
          const SizedBox(width: OTSpacing.base),
        ],
      ),
      body: wide
          ? Row(
              children: [
                Expanded(child: _buildEditorPane(dark)),
                VerticalDivider(width: 1, color: OTColors.borderSubtle(dark)),
                Expanded(child: _buildPreviewPane(dark)),
              ],
            )
          : (_mobilePreview
              ? _buildPreviewPane(dark)
              : _buildEditorPane(dark)),
    );
  }

  Widget _buildEditorPane(bool dark) {
    final secondary = OTColors.textSecondary(dark);
    return ListView(
      padding: const EdgeInsets.all(OTSpacing.xl),
      children: [
        BookstoreSegmentedTabs<String>(
          selected: _postType,
          onSelected: (v) => setState(() => _postType = v),
          items: const [
            (value: 'article', label: 'Artikel Panjang'),
            (value: 'note', label: 'Catatan Singkat'),
          ],
        ),
        const SizedBox(height: OTSpacing.base),
        TextField(
          controller: _titleCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Judul Tulisan',
            hintText: 'Contoh: Kaidah Membaca Tanda Zaman',
          ),
        ),
        const SizedBox(height: OTSpacing.md),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _topicCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Topik'),
              ),
            ),
            const SizedBox(width: OTSpacing.md),
            Expanded(
              child: TextField(
                controller: _coverCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'URL Gambar Sampul (opsional)',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: OTSpacing.md),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _linkedBookCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tautan Kitab (book_id, opsional)',
                  hintText: 'syarh_al_usus',
                ),
              ),
            ),
            const SizedBox(width: OTSpacing.md),
            Expanded(
              child: TextField(
                controller: _linkedLessonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tautan Modul (course_id, opsional)',
                  hintText: 'modul_dasar_tahawwulat',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: OTSpacing.sm),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _isPinned,
          onChanged: (v) => setState(() => _isPinned = v),
          title: const Text('Sematkan di bagian atas Komunitas'),
        ),
        const SizedBox(height: OTSpacing.sm),
        Text('Format Cepat', style: OTTypography.captionMedium(color: secondary)),
        const SizedBox(height: OTSpacing.xs),
        Wrap(
          spacing: OTSpacing.xs,
          runSpacing: OTSpacing.xs,
          children: [
            OutlinedButton(
              onPressed: () => _insertSnippet('\n## Subjudul Baru\n'),
              child: const Text('Subjudul'),
            ),
            OutlinedButton(
              onPressed: () => _insertSnippet('\n> Kutipan penting di sini.\n'),
              child: const Text('Kutipan'),
            ),
            OutlinedButton(
              onPressed: () => _insertSnippet(
                '\nقال الإمام: «العلم نورٌ يقذفه الله في قلب من يشاء».\n',
              ),
              child: const Text('Blok Arab RTL'),
            ),
          ],
        ),
        const SizedBox(height: OTSpacing.md),
        TextField(
          controller: _bodyCtrl,
          onChanged: (_) => setState(() {}),
          maxLines: 16,
          decoration: const InputDecoration(
            labelText: 'Isi Tulisan (Markdown & Arab RTL)',
            alignLabelWithHint: true,
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewPane(bool dark) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final blocks = _bodyCtrl.text
        .split('\n\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    return Container(
      color: OTColors.surfaceSubtle(dark),
      child: ListView(
        padding: const EdgeInsets.all(OTSpacing.xl),
        children: [
          Text(
            'PRATINJAU LANGSUNG',
            style: OTTypography.metadataTag(color: secondary),
          ),
          const SizedBox(height: OTSpacing.md),
          QuietSurfaceCard(
            padding: const EdgeInsets.all(OTSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _topicCtrl.text.trim().isEmpty
                      ? 'Fikih Tahawwulat'
                      : _topicCtrl.text.trim(),
                  style: OTTypography.captionMedium(
                    color: OTColors.accent(dark),
                  ),
                ),
                const SizedBox(height: OTSpacing.sm),
                Text(
                  _titleCtrl.text.trim().isEmpty
                      ? 'Judul tulisan akan tampil di sini'
                      : _titleCtrl.text.trim(),
                  style: OTTypography.displayLarge(color: primary),
                ),
                const SizedBox(height: OTSpacing.lg),
                Divider(height: 1, color: OTColors.borderSubtle(dark)),
                const SizedBox(height: OTSpacing.lg),
                if (blocks.isEmpty)
                  Text(
                    'Mulai mengetik di sisi editor untuk melihat tampilan baca Arab & Indonesia secara langsung.',
                    style: OTTypography.body(color: secondary),
                  )
                else
                  for (final block in blocks) _PreviewMarkdownBlock(text: block),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewMarkdownBlock extends StatelessWidget {
  const _PreviewMarkdownBlock({required this.text});

  final String text;

  static final _arabicRx = RegExp(r'[\u0600-\u06FF]');

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    if (text.startsWith('## ')) {
      return Padding(
        padding: const EdgeInsets.only(top: OTSpacing.md, bottom: OTSpacing.sm),
        child: Text(
          text.substring(3).trim(),
          style: OTTypography.sectionTitle(color: primary),
        ),
      );
    }
    if (text.startsWith('> ')) {
      final clean = text.replaceFirst(RegExp(r'^>\s*'), '');
      final isAr = _arabicRx.hasMatch(clean);
      return Container(
        margin: const EdgeInsets.only(bottom: OTSpacing.base),
        padding: const EdgeInsets.all(OTSpacing.md),
        decoration: BoxDecoration(
          color: OTColors.surfaceSubtle(dark),
          border: BorderDirectional(
            start: BorderSide(color: OTColors.accent(dark), width: 3),
          ),
        ),
        child: Text(
          clean,
          textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
          style: isAr
              ? OTTypography.arabicReading(color: primary)
              : OTTypography.body(color: secondary),
        ),
      );
    }
    final isAr = _arabicRx.hasMatch(text);
    return Padding(
      padding: const EdgeInsets.only(bottom: OTSpacing.base),
      child: Text(
        text,
        textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
        textAlign: isAr ? TextAlign.right : TextAlign.left,
        style: isAr
            ? OTTypography.arabicReading(color: primary)
            : OTTypography.body(color: primary),
      ),
    );
  }
}

/// Layar pengelola Bab, Materi, Upload PDF native macOS, & Editor TOC interaktif.
class _CourseBuilderScreen extends StatefulWidget {
  const _CourseBuilderScreen({required this.courseId});

  final String courseId;

  @override
  State<_CourseBuilderScreen> createState() => _CourseBuilderScreenState();
}

class _CourseBuilderScreenState extends State<_CourseBuilderScreen> {
  final _service = CommunityCourseService.instance;

  bool _loading = true;
  CourseModule? _course;
  List<CourseSection> _sections = const [];
  String? _uploadingLessonId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await _service.fetchCourseDetail(widget.courseId);
      if (!mounted) return;
      setState(() {
        _course = res.course;
        _sections = res.sections;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _addSection() async {
    final titleCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Bab Baru'),
        content: TextField(
          controller: titleCtrl,
          decoration: const InputDecoration(labelText: 'Judul Bab'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              if (titleCtrl.text.trim().isEmpty) return;
              await _service.createSection(
                courseId: widget.courseId,
                title: titleCtrl.text.trim(),
                orderIndex: _sections.length + 1,
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    if (ok == true) await _load();
  }

  Future<void> _addLesson(CourseSection section) async {
    final titleCtrl = TextEditingController();
    final sumCtrl = TextEditingController();
    final durCtrl = TextEditingController(text: '15');
    String lessonType = 'pdf';
    bool isPreview = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text('Tambah Materi di ${section.title}'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Judul Materi'),
                  ),
                  const SizedBox(height: OTSpacing.md),
                  BookstoreSegmentedTabs<String>(
                    selected: lessonType,
                    onSelected: (v) => setModal(() => lessonType = v),
                    items: const [
                      (value: 'pdf', label: 'PDF + TOC'),
                      (value: 'article', label: 'Artikel'),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.md),
                  TextField(
                    controller: sumCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Ringkasan / Teks Materi',
                    ),
                  ),
                  const SizedBox(height: OTSpacing.md),
                  TextField(
                    controller: durCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Estimasi Durasi (menit)',
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: isPreview,
                    onChanged: (v) => setModal(() => isPreview = v),
                    title: const Text('Buka sebagai pratinjau gratis'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                await _service.createLesson(
                  courseId: widget.courseId,
                  sectionId: section.sectionId,
                  title: titleCtrl.text.trim(),
                  lessonType: lessonType,
                  summaryMd: sumCtrl.text.trim(),
                  durationMinutes: int.tryParse(durCtrl.text) ?? 10,
                  orderIndex: section.lessons.length + 1,
                  isPreview: isPreview,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Simpan Materi'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    sumCtrl.dispose();
    durCtrl.dispose();
    if (ok == true) await _load();
  }

  Future<String?> _pickPdfPath() async {
    if (Platform.isMacOS) {
      try {
        final result = await Process.run('osascript', [
          '-e',
          'POSIX path of (choose file of type {"pdf"} with prompt "Pilih berkas PDF materi")',
        ]);
        if (result.exitCode == 0) {
          final path = result.stdout.toString().trim();
          if (path.isNotEmpty) return path;
        }
        return null;
      } catch (_) {}
    }
    if (!mounted) return null;
    final ctrl = TextEditingController();
    final path = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Jalur Berkas PDF'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Path absolut berkas .pdf',
            hintText: '/Users/nama/Documents/materi.pdf',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Unggah'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return path;
  }

  Future<void> _uploadPdfForLesson(CourseLesson lesson) async {
    final path = await _pickPdfPath();
    if (path == null || path.isEmpty) return;
    final file = File(path);
    if (!await file.exists()) {
      if (mounted) {
        AppSnackBar.show(context, message: 'Berkas PDF tidak ditemukan.');
      }
      return;
    }
    setState(() => _uploadingLessonId = lesson.lessonId);
    try {
      final res = await _service.uploadLessonPdfFile(
        courseId: widget.courseId,
        lessonId: lesson.lessonId,
        pdfFile: file,
      );
      if (!mounted) return;
      AppSnackBar.show(
        context,
        message:
            'PDF terunggah (${res.pageCount} halaman, ${res.toc.length} entri TOC otomatis).',
      );
      await _load();
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(context, message: 'Gagal mengunggah PDF materi.');
      }
    } finally {
      if (mounted) setState(() => _uploadingLessonId = null);
    }
  }

  Future<void> _openTocEditor(CourseLesson lesson) async {
    final items = List<TocEntry>.from(lesson.toc);
    final titleCtrl = TextEditingController();
    final pageCtrl = TextEditingController(text: '1');
    int level = 1;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final dark = Theme.of(ctx).brightness == Brightness.dark;
          return AlertDialog(
            title: Text('Daftar Isi (TOC): ${lesson.title}'),
            content: SizedBox(
              width: 520,
              height: 420,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: titleCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Judul Bab / Subbab',
                          ),
                        ),
                      ),
                      const SizedBox(width: OTSpacing.sm),
                      Expanded(
                        child: TextField(
                          controller: pageCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Hal.'),
                        ),
                      ),
                      const SizedBox(width: OTSpacing.sm),
                      DropdownButton<int>(
                        value: level,
                        items: const [
                          DropdownMenuItem(value: 1, child: Text('Bab')),
                          DropdownMenuItem(value: 2, child: Text('Sub')),
                        ],
                        onChanged: (v) => setModal(() => level = v ?? 1),
                      ),
                      const SizedBox(width: OTSpacing.xs),
                      FilledButton(
                        onPressed: () {
                          final t = titleCtrl.text.trim();
                          final pg = int.tryParse(pageCtrl.text) ?? 1;
                          if (t.isEmpty) return;
                          setModal(() {
                            items.add(
                              TocEntry(
                                id: items.length + 1,
                                level: level,
                                title: t,
                                pdfPage: pg < 1 ? 1 : pg,
                                printedPage: pg < 1 ? 1 : pg,
                              ),
                            );
                            titleCtrl.clear();
                          });
                        },
                        child: const Text('Tambah'),
                      ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.md),
                  Divider(height: 1, color: OTColors.borderSubtle(dark)),
                  Expanded(
                    child: items.isEmpty
                        ? Center(
                            child: Text(
                              'Belum ada entri daftar isi.',
                              style: OTTypography.body(
                                color: OTColors.textSecondary(dark),
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: items.length,
                            separatorBuilder: (_, __) => Divider(
                              height: 1,
                              color: OTColors.borderSubtle(dark),
                            ),
                            itemBuilder: (_, idx) {
                              final entry = items[idx];
                              final leftPad =
                                  entry.level > 1 ? OTSpacing.lg : 0.0;
                              return ListTile(
                                dense: true,
                                contentPadding:
                                    EdgeInsetsDirectional.only(start: leftPad),
                                title: Text(entry.title),
                                subtitle: Text('Halaman ${entry.pdfPage}'),
                                trailing: IconButton(
                                  tooltip: 'Hapus entri daftar isi',
                                  onPressed: () =>
                                      setModal(() => items.removeAt(idx)),
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: OTColors.error(dark),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () async {
                  await _service.updateLessonToc(
                    courseId: widget.courseId,
                    lessonId: lesson.lessonId,
                    toc: items,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                },
                child: const Text('Simpan TOC'),
              ),
            ],
          );
        },
      ),
    );
    titleCtrl.dispose();
    pageCtrl.dispose();
    if (saved == true) {
      if (mounted) {
        AppSnackBar.show(context, message: 'Daftar isi materi diperbarui.');
      }
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Scaffold(
      appBar: AppBar(
        title: Text(_course?.title ?? 'Kelola Kurikulum'),
        actions: [
          FilledButton.icon(
            onPressed: _addSection,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Tambah Bab'),
          ),
          const SizedBox(width: OTSpacing.base),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(OTSpacing.xl),
                  child: ArchitecturalSkeletonList(itemCount: 3),
                )
              : ListView(
                  padding: const EdgeInsets.all(OTSpacing.xl),
                  children: [
                    if (_sections.isEmpty)
                      QuietStateView.empty(
                        icon: Icons.view_list_outlined,
                        title: 'Belum ada bab di modul ini',
                        message:
                            'Tambahkan bab pertama lalu unggah PDF atau tulis ringkasan materinya.',
                        actionLabel: 'Tambah Bab',
                        onAction: _addSection,
                      )
                    else
                      for (final sec in _sections) ...[
                        QuietSurfaceCard(
                          padding: const EdgeInsets.all(OTSpacing.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      sec.title,
                                      style: OTTypography.sectionTitle(
                                        color: primary,
                                      ),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () => _addLesson(sec),
                                    icon: const Icon(Icons.add_rounded, size: 16),
                                    label: const Text('Materi'),
                                  ),
                                  const SizedBox(width: OTSpacing.xs),
                                  IconButton(
                                    tooltip: 'Hapus Bab',
                                    onPressed: () async {
                                      final confirmed =
                                          await showDestructiveConfirmDialog(
                                        context,
                                        title: 'Hapus Bab?',
                                        message:
                                            'Hapus bab "${sec.title}" beserta seluruh ${sec.lessons.length} materi di dalamnya secara permanen?',
                                        confirmLabel: 'Hapus Bab',
                                      );
                                      if (!confirmed) return;
                                      await _service.deleteSection(sec.sectionId);
                                      await _load();
                                    },
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: OTColors.error(dark),
                                    ),
                                  ),
                                ],
                              ),
                              if (sec.lessons.isNotEmpty) ...[
                                const SizedBox(height: OTSpacing.md),
                                Divider(
                                  height: 1,
                                  color: OTColors.borderSubtle(dark),
                                ),
                                for (final les in sec.lessons) ...[
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: OTSpacing.md,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                les.title,
                                                style: OTTypography.bodyMedium(
                                                  color: primary,
                                                ),
                                              ),
                                              const SizedBox(
                                                height: OTSpacing.xs,
                                              ),
                                              Text(
                                                '${les.lessonType.toUpperCase()} · ${les.pdfPageCount} hal · ${les.toc.length} TOC',
                                                style: OTTypography.caption(
                                                  color: secondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Wrap(
                                          spacing: OTSpacing.xs,
                                          children: [
                                            OutlinedButton.icon(
                                              onPressed:
                                                  _uploadingLessonId ==
                                                          les.lessonId
                                                      ? null
                                                      : () =>
                                                          _uploadPdfForLesson(
                                                            les,
                                                          ),
                                              icon: const Icon(
                                                Icons.upload_file_outlined,
                                                size: 16,
                                              ),
                                              label: Text(
                                                _uploadingLessonId ==
                                                        les.lessonId
                                                    ? 'Mengunggah…'
                                                    : 'Unggah PDF',
                                              ),
                                            ),
                                            OutlinedButton(
                                              onPressed: () =>
                                                  _openTocEditor(les),
                                              child: Text(
                                                'TOC (${les.toc.length})',
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: 'Hapus Materi',
                                              onPressed: () async {
                                                final confirmed =
                                                    await showDestructiveConfirmDialog(
                                                  context,
                                                  title: 'Hapus Materi?',
                                                  message:
                                                      'Hapus materi "${les.title}" beserta berkas PDF & TOC-nya secara permanen?',
                                                  confirmLabel: 'Hapus Materi',
                                                );
                                                if (!confirmed) return;
                                                await _service.deleteLesson(
                                                  les.lessonId,
                                                );
                                                await _load();
                                              },
                                              icon: Icon(
                                                Icons.delete_outline_rounded,
                                                size: 18,
                                                color: OTColors.error(dark),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Divider(
                                    height: 1,
                                    color: OTColors.borderSubtle(dark),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: OTSpacing.base),
                      ],
                  ],
                ),
        ),
      ),
    );
  }
}
