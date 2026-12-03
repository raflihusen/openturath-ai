import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/routes.dart';
import '../models/community_and_course_models.dart';
import '../models/maktabah_book.dart';
import '../services/community_course_service.dart';
import '../services/maktabah_api_service.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/quote_card_dialog.dart';
import 'admin_studio_screen.dart';
import 'book_detail_screen.dart';
import 'course_workspace_screen.dart';

enum _CommunityFilter { all, article, note, saved }

final RegExp _arabicCharsRe = RegExp(r'[\u0600-\u06FF]');

bool _isMostlyArabic(String text) {
  final matches = _arabicCharsRe.allMatches(text).length;
  return matches > 4 && matches >= text.trim().length * 0.28;
}

String _relativeDate(DateTime dt) {
  final diff = DateTime.now().difference(dt.toLocal());
  if (diff.inMinutes < 1) return 'Baru saja';
  if (diff.inHours < 1) return '${diff.inMinutes} mnt lalu';
  if (diff.inDays < 1) return '${diff.inHours} jam lalu';
  if (diff.inDays < 7) return '${diff.inDays} hari lalu';
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];
  final local = dt.toLocal();
  return '${local.day} ${months[local.month - 1]} ${local.year}';
}

/// Pilar 2: Komunitas & Artikel Penulis bergaya Option B (Quiet Architectural Grid).
/// Terinspirasi Substack × Are.na × Read.cv: garis rambut 1px, ruang lega,
/// dukungan artikel panjang + catatan singkat, Like, Komentar berutas, Share,
/// Simpan, dan Composer `+ Tulis` khusus akun Penulis (Admin/VIP).
class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  final CommunityCourseService _service = CommunityCourseService.instance;

  MaktabahSessionUser? _user;
  List<CommunityPost> _posts = const [];
  List<String> _topics = const [];
  _CommunityFilter _filter = _CommunityFilter.all;
  String _selectedTopic = '';
  bool _loading = true;
  String? _error;

  bool get _isAuthor => _user?.isAdmin == true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _posts.isEmpty;
      _error = null;
    });
    try {
      final user = await MaktabahApiService.instance.restoreCachedUser();
      final postType = switch (_filter) {
        _CommunityFilter.article => 'article',
        _CommunityFilter.note => 'note',
        _ => '',
      };
      final result = await _service.fetchPosts(
        postType: postType,
        topic: _selectedTopic,
        bookmarkedOnly: _filter == _CommunityFilter.saved,
      );
      if (!mounted) return;
      setState(() {
        _user = user;
        _posts = result.posts;
        _topics = result.topics;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final user = await MaktabahApiService.instance.restoreCachedUser();
      if (!mounted) return;
      setState(() {
        _user = user;
        _loading = false;
        _error = e is MaktabahApiException
            ? e.message
            : 'Belum dapat terhubung ke layanan komunitas.';
      });
    }
  }

  Future<void> _toggleLike(CommunityPost post) async {
    if (_user == null) {
      AppSnackBar.show(context, message: 'Masuk terlebih dahulu untuk menyukai tulisan.');
      Navigator.of(context).pushNamed(AppRoutes.login);
      return;
    }
    final prev = post;
    final optimistic = post.copyWith(
      likedByMe: !post.likedByMe,
      likesCount: (post.likesCount + (post.likedByMe ? -1 : 1)).clamp(0, 999999),
    );
    setState(() {
      _posts = _posts.map((p) => p.id == post.id ? optimistic : p).toList();
    });
    try {
      final res = await _service.toggleLike(post.id);
      if (!mounted) return;
      setState(() {
        _posts = _posts
            .map((p) => p.id == post.id
                ? p.copyWith(likedByMe: res.liked, likesCount: res.likesCount)
                : p)
            .toList();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _posts = _posts.map((p) => p.id == post.id ? prev : p).toList();
      });
    }
  }

  Future<void> _toggleBookmark(CommunityPost post) async {
    if (_user == null) {
      AppSnackBar.show(context, message: 'Masuk untuk menyimpan tulisan.');
      Navigator.of(context).pushNamed(AppRoutes.login);
      return;
    }
    final prev = post;
    setState(() {
      _posts = _posts
          .map((p) => p.id == post.id
              ? p.copyWith(bookmarkedByMe: !post.bookmarkedByMe)
              : p)
          .toList();
    });
    try {
      final saved = await _service.toggleBookmark(post.id);
      if (!mounted) return;
      setState(() {
        _posts = _posts
            .map((p) => p.id == post.id ? p.copyWith(bookmarkedByMe: saved) : p)
            .toList();
      });
      AppSnackBar.show(
        context,
        message: saved ? 'Tulisan disimpan.' : 'Dihapus dari simpanan.',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _posts = _posts.map((p) => p.id == post.id ? prev : p).toList();
      });
    }
  }

  void _sharePost(CommunityPost post) {
    final header = post.title.isNotEmpty ? '${post.title}\n' : '';
    final shareText =
        '$header${post.excerpt}\n\nBaca selengkapnya di Ngaji Tahawwulat:\n${post.shareUrl}';
    Clipboard.setData(ClipboardData(text: shareText));
    AppSnackBar.show(
      context,
      message: 'Tautan & ringkasan tulisan disalin untuk dibagikan.',
    );
  }

  Future<void> _openComposer({CommunityPost? existingPost}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AuthorArticleEditorScreen(existingPost: existingPost),
      ),
    );
    if (changed == true) {
      await _load();
    }
  }

  Future<void> _togglePin(CommunityPost post) async {
    try {
      await _service.updatePost(postId: post.id, isPinned: !post.isPinned);
      if (mounted) {
        AppSnackBar.show(
          context,
          message: post.isPinned ? 'Sematan dilepas.' : 'Tulisan disematkan.',
        );
      }
      await _load();
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(context, message: 'Gagal memperbarui sematan.');
      }
    }
  }

  Future<void> _deletePost(CommunityPost post) async {
    final label = post.title.isEmpty ? 'Catatan singkat' : post.title;
    final confirmed = await showDestructiveConfirmDialog(
      context,
      title: 'Hapus Tulisan?',
      message: 'Hapus "$label" dari Komunitas secara permanen?',
      confirmLabel: 'Hapus Tulisan',
    );
    if (!confirmed) return;
    try {
      await _service.deletePost(post.id);
      if (mounted) {
        AppSnackBar.show(context, message: 'Tulisan dihapus.');
      }
      await _load();
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(context, message: 'Gagal menghapus tulisan.');
      }
    }
  }

  void _openQuoteCard(CommunityPost post) {
    QuoteCardDialog.show(
      context,
      quoteText: post.excerpt.isNotEmpty ? post.excerpt : post.title,
      sourceTitle: post.title.isNotEmpty ? post.title : post.topic,
      authorName: post.authorName,
      subtitle: post.topic,
    );
  }

  void _openPostDetail(CommunityPost post) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => CommunityPostDetailScreen(
              initialPost: post,
              currentUser: _user,
            ),
          ),
        )
        .then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 920;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: ListView(
                padding: EdgeInsets.symmetric(
                  horizontal: isWide ? OTSpacing.huge : OTSpacing.lg,
                  vertical: OTSpacing.xl,
                ),
                children: [
                  // ── Header Arsitektural Swiss ──
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        Loc.pick('Komunitas', 'Community', 'المجتمع'),
                        style: OTTypography.displayLarge(color: primary),
                      ),
                      const SizedBox(width: OTSpacing.md),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.sm,
                          vertical: OTSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: OTColors.borderSubtle(dark),
                          ),
                          borderRadius: OTRadius.xsBorder,
                        ),
                        child: Text(
                          _posts.length.toString().padLeft(2, '0'),
                          style: OTTypography.captionMedium(color: secondary),
                        ),
                      ),
                      const Spacer(),
                      if (_isAuthor)
                        FilledButton.icon(
                          onPressed: _openComposer,
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: const Text('Tulis'),
                        ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.md),

                  // ── Tab Filter Garis Bawah 1px ──
                  Container(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: OTColors.borderSubtle(dark)),
                      ),
                    ),
                    child: EditorialUnderlineTabs<_CommunityFilter>(
                      selected: _filter,
                      onSelected: (f) {
                        setState(() => _filter = f);
                        unawaited(_load());
                      },
                      items: const [
                        (value: _CommunityFilter.all, label: 'Semua'),
                        (value: _CommunityFilter.article, label: 'Artikel'),
                        (value: _CommunityFilter.note, label: 'Catatan'),
                        (value: _CommunityFilter.saved, label: 'Tersimpan'),
                      ],
                    ),
                  ),

                  if (_topics.isNotEmpty) ...[
                    const SizedBox(height: OTSpacing.md),
                    Wrap(
                      spacing: OTSpacing.sm,
                      runSpacing: OTSpacing.sm,
                      children: [
                        _TopicFilterChip(
                          label: 'Semua Topik',
                          selected: _selectedTopic.isEmpty,
                          dark: dark,
                          onTap: () {
                            setState(() => _selectedTopic = '');
                            unawaited(_load());
                          },
                        ),
                        for (final t in _topics)
                          _TopicFilterChip(
                            label: t,
                            selected: _selectedTopic == t,
                            dark: dark,
                            onTap: () {
                              setState(() => _selectedTopic = t);
                              unawaited(_load());
                            },
                          ),
                      ],
                    ),
                  ],

                  const SizedBox(height: OTSpacing.xl),

                  if (_service.lastPostsFromCache && _posts.isNotEmpty) ...[
                    OfflineCacheBanner(onRetry: _load),
                    const SizedBox(height: OTSpacing.lg),
                  ],

                  // ── Konten Feed (Kolom 680px Terpusat + Rail Info di Desktop) ──
                  if (_loading)
                    const ArchitecturalSkeletonList(itemCount: 4)
                  else if (_error != null && _posts.isEmpty)
                    QuietStateView.error(
                      title: 'Komunitas belum termuat',
                      message: _error,
                      onAction: _load,
                    )
                  else if (_posts.isEmpty)
                    QuietStateView.empty(
                      icon: Icons.article_outlined,
                      title: _filter == _CommunityFilter.saved
                          ? 'Belum ada tulisan tersimpan'
                          : 'Belum ada tulisan di ruang komunitas',
                      message: _isAuthor
                          ? 'Mulai menulis artikel atau catatan kajian pertama Anda untuk komunitas.'
                          : 'Artikel dan catatan kajian terbaru akan tampil di sini.',
                      actionLabel: _isAuthor ? 'Tulis Artikel Pertama' : 'Muat Ulang',
                      onAction: _isAuthor ? _openComposer : _load,
                    )
                  else if (isWide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 13,
                          child: _buildFeedColumn(dark, primary, secondary),
                        ),
                        const SizedBox(width: OTSpacing.huge),
                        Expanded(
                          flex: 6,
                          child: _buildDesktopSideIndex(dark, primary, secondary),
                        ),
                      ],
                    )
                  else
                    _buildFeedColumn(dark, primary, secondary),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFeedColumn(bool dark, Color primary, Color secondary) {
    final showLead = _filter == _CommunityFilter.all &&
        _selectedTopic.isEmpty &&
        _posts.isNotEmpty &&
        !_posts.first.isNote;
    final startIdx = showLead ? 1 : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showLead) ...[
          _EditorialLeadStory(
            post: _posts.first,
            dark: dark,
            onOpen: () => _openPostDetail(_posts.first),
            onLike: () => _toggleLike(_posts.first),
            onQuoteCard: () => _openQuoteCard(_posts.first),
          ),
          if (_posts.length > 1) const SizedBox(height: OTSpacing.lg),
        ],
        for (var i = startIdx; i < _posts.length; i++) ...[
          if (i > startIdx) Divider(height: 1, color: OTColors.borderSubtle(dark)),
          _CommunityFeedItem(
            post: _posts[i],
            indexLabel: (i + 1).toString().padLeft(2, '0'),
            dark: dark,
            isAdmin: _isAuthor,
            onOpen: () => _openPostDetail(_posts[i]),
            onLike: () => _toggleLike(_posts[i]),
            onBookmark: () => _toggleBookmark(_posts[i]),
            onShare: () => _sharePost(_posts[i]),
            onQuoteCard: () => _openQuoteCard(_posts[i]),
            onEdit: () => _openComposer(existingPost: _posts[i]),
            onTogglePin: () => _togglePin(_posts[i]),
            onDelete: () => _deletePost(_posts[i]),
          ),
        ],
      ],
    );
  }

  Widget _buildDesktopSideIndex(bool dark, Color primary, Color secondary) {
    final pinned = _posts.where((p) => p.isPinned).toList();
    return Container(
      padding: const EdgeInsetsDirectional.only(start: OTSpacing.xl),
      decoration: BoxDecoration(
        border: BorderDirectional(
          start: BorderSide(color: OTColors.borderSubtle(dark)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'INDEKS RUANG',
            style: OTTypography.metadataTag(color: secondary),
          ),
          const SizedBox(height: OTSpacing.md),
          EditorialLedgerRow(
            label: 'Total Tulisan',
            value: '${_posts.length}',
          ),
          Divider(height: 1, color: OTColors.borderSubtle(dark)),
          EditorialLedgerRow(
            label: 'Topik Aktif',
            value: '${_topics.length}',
          ),
          Divider(height: 1, color: OTColors.borderSubtle(dark)),
          if (pinned.isNotEmpty) ...[
            const SizedBox(height: OTSpacing.xl),
            Text(
              'DISEMATKAN',
              style: OTTypography.metadataTag(color: secondary),
            ),
            const SizedBox(height: OTSpacing.sm),
            for (final p in pinned.take(3))
              InkWell(
                onTap: () => _openPostDetail(p),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: OTSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.title.isNotEmpty ? p.title : p.excerpt,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: OTTypography.bodyMedium(color: primary),
                      ),
                      const SizedBox(height: OTSpacing.xs),
                      Text(
                        '${p.topic} · ${_relativeDate(p.createdAt)}',
                        style: OTTypography.caption(color: secondary),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _TopicFilterChip extends StatefulWidget {
  const _TopicFilterChip({
    required this.label,
    required this.selected,
    required this.dark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool dark;
  final VoidCallback onTap;

  @override
  State<_TopicFilterChip> createState() => _TopicFilterChipState();
}

class _TopicFilterChipState extends State<_TopicFilterChip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final selected = widget.selected;
    return Semantics(
      button: true,
      selected: selected,
      label: widget.label,
      child: Focus(
        onFocusChange: (f) => setState(() => _focused = f),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: OTRadius.chipBorder,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: OTSpacing.md,
              vertical: OTSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: selected ? OTColors.accent(dark) : Colors.transparent,
              borderRadius: OTRadius.chipBorder,
              border: Border.all(
                color: _focused || selected
                    ? OTColors.accent(dark)
                    : OTColors.border(dark),
                width: _focused ? 2 : 1,
              ),
            ),
            child: Text(
              widget.label,
              style: OTTypography.captionMedium(
                color: selected
                    ? OTColors.onAccent(dark)
                    : OTColors.textSecondary(dark),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EditorialLeadStory extends StatelessWidget {
  const _EditorialLeadStory({
    required this.post,
    required this.dark,
    required this.onOpen,
    required this.onLike,
    required this.onQuoteCard,
  });

  final CommunityPost post;
  final bool dark;
  final VoidCallback onOpen;
  final VoidCallback onLike;
  final VoidCallback onQuoteCard;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final isArTitle = _isMostlyArabic(post.title);
    final isArExcerpt = _isMostlyArabic(post.excerpt);

    return InkWell(
      onTap: onOpen,
      borderRadius: OTRadius.cardBorder,
      child: QuietSurfaceCard(
        subtle: true,
        padding: const EdgeInsets.all(OTSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  post.isPinned ? 'UTAMA · DISEMATKAN' : 'KAJIAN TERBARU',
                  style: OTTypography.metadataTag(color: OTColors.accent(dark)),
                ),
                const SizedBox(width: OTSpacing.sm),
                Text(
                  '· ${post.topic}',
                  style: OTTypography.caption(color: secondary),
                ),
                const Spacer(),
                Text(
                  '${post.readingMinutes} mnt baca',
                  style: OTTypography.numeric(
                    OTTypography.caption(color: secondary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: OTSpacing.md),
            if (post.title.isNotEmpty) ...[
              Directionality(
                textDirection: isArTitle ? TextDirection.rtl : TextDirection.ltr,
                child: Text(
                  post.title,
                  style: isArTitle
                      ? OTTypography.arabicDisplay(color: primary)
                      : OTTypography.displayLarge(color: primary),
                ),
              ),
              const SizedBox(height: OTSpacing.sm),
            ],
            Directionality(
              textDirection:
                  isArExcerpt ? TextDirection.rtl : TextDirection.ltr,
              child: Text(
                post.excerpt,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: isArExcerpt
                    ? OTTypography.arabicReading(color: primary)
                    : OTTypography.body(color: secondary),
              ),
            ),
            const SizedBox(height: OTSpacing.lg),
            Row(
              children: [
                Text(
                  '${post.authorName} · ${_relativeDate(post.createdAt)}',
                  style: OTTypography.captionMedium(color: primary),
                ),
                const Spacer(),
                _ActionIconCounter(
                  icon: post.likedByMe
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: '${post.likesCount}',
                  active: post.likedByMe,
                  dark: dark,
                  onTap: onLike,
                ),
                const SizedBox(width: OTSpacing.md),
                _ActionIconCounter(
                  icon: Icons.format_quote_rounded,
                  label: 'Kutipan',
                  active: false,
                  dark: dark,
                  onTap: onQuoteCard,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CommunityFeedItem extends StatelessWidget {
  const _CommunityFeedItem({
    required this.post,
    required this.indexLabel,
    required this.dark,
    required this.isAdmin,
    required this.onOpen,
    required this.onLike,
    required this.onBookmark,
    required this.onShare,
    required this.onQuoteCard,
    required this.onEdit,
    required this.onTogglePin,
    required this.onDelete,
  });

  final CommunityPost post;
  final String indexLabel;
  final bool dark;
  final bool isAdmin;
  final VoidCallback onOpen;
  final VoidCallback onLike;
  final VoidCallback onBookmark;
  final VoidCallback onShare;
  final VoidCallback onQuoteCard;
  final VoidCallback onEdit;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final isArTitle = _isMostlyArabic(post.title);
    final isArExcerpt = _isMostlyArabic(post.excerpt);

    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: OTSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Baris metadata Swiss: nomor indeks · penulis · topik · tanggal
            Row(
              children: [
                Text(
                  indexLabel,
                  style: OTTypography.numeric(
                    OTTypography.captionMedium(
                      color: OTColors.textTertiary(dark),
                    ),
                  ),
                ),
                const SizedBox(width: OTSpacing.md),
                Text(
                  post.authorName,
                  style: OTTypography.captionMedium(color: primary),
                ),
                const SizedBox(width: OTSpacing.sm),
                Text(
                  '· ${post.topic} · ${_relativeDate(post.createdAt)}',
                  style: OTTypography.caption(color: secondary),
                ),
                if (post.isPinned) ...[
                  const SizedBox(width: OTSpacing.sm),
                  Icon(
                    Icons.push_pin_outlined,
                    size: 14,
                    color: OTColors.accent(dark),
                  ),
                ],
                const Spacer(),
                if (!post.isNote)
                  Text(
                    '${post.readingMinutes} mnt baca',
                    style: OTTypography.caption(
                      color: OTColors.textTertiary(dark),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: OTSpacing.md),

            if (post.title.isNotEmpty) ...[
              Directionality(
                textDirection: isArTitle ? TextDirection.rtl : TextDirection.ltr,
                child: Text(
                  post.title,
                  style: isArTitle
                      ? OTTypography.arabicDisplay(color: primary)
                      : OTTypography.editorialHero(color: primary),
                ),
              ),
              const SizedBox(height: OTSpacing.sm),
            ],

            Directionality(
              textDirection:
                  isArExcerpt ? TextDirection.rtl : TextDirection.ltr,
              child: Text(
                post.excerpt,
                maxLines: post.isNote ? 6 : 3,
                overflow: TextOverflow.ellipsis,
                style: isArExcerpt
                    ? OTTypography.arabicReading(color: primary)
                    : OTTypography.body(color: secondary),
              ),
            ),

            if (post.coverImageUrl.trim().isNotEmpty) ...[
              const SizedBox(height: OTSpacing.base),
              ClipRRect(
                borderRadius: OTRadius.xsBorder,
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image.network(
                    post.coverImageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ],

            const SizedBox(height: OTSpacing.base),

            // Bar aksi tenang: Like · Komentar · Share · Simpan
            Row(
              children: [
                _ActionIconCounter(
                  icon: post.likedByMe
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: '${post.likesCount}',
                  active: post.likedByMe,
                  dark: dark,
                  onTap: onLike,
                ),
                const SizedBox(width: OTSpacing.lg),
                _ActionIconCounter(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: '${post.commentsCount}',
                  active: false,
                  dark: dark,
                  onTap: onOpen,
                ),
                const SizedBox(width: OTSpacing.lg),
                _ActionIconCounter(
                  icon: Icons.ios_share_rounded,
                  label: 'Bagikan',
                  active: false,
                  dark: dark,
                  onTap: onShare,
                ),
                const SizedBox(width: OTSpacing.lg),
                _ActionIconCounter(
                  icon: Icons.format_quote_rounded,
                  label: 'Kutipan',
                  active: false,
                  dark: dark,
                  onTap: onQuoteCard,
                ),
                const Spacer(),
                IconButton(
                  tooltip: post.bookmarkedByMe ? 'Tersimpan' : 'Simpan',
                  visualDensity: VisualDensity.compact,
                  onPressed: onBookmark,
                  icon: Icon(
                    post.bookmarkedByMe
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    size: 18,
                    color: post.bookmarkedByMe
                        ? OTColors.accent(dark)
                        : secondary,
                  ),
                ),
                if (isAdmin)
                  PopupMenuButton<String>(
                    tooltip: 'Kelola tulisan',
                    icon: Icon(
                      Icons.more_horiz_rounded,
                      size: 18,
                      color: secondary,
                    ),
                    onSelected: (v) {
                      if (v == 'edit') onEdit();
                      if (v == 'pin') onTogglePin();
                      if (v == 'delete') onDelete();
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'edit', child: Text('Sunting')),
                      PopupMenuItem(
                        value: 'pin',
                        child: Text(
                          post.isPinned ? 'Lepas Sematan' : 'Sematkan',
                        ),
                      ),
                      const PopupMenuItem(value: 'delete', child: Text('Hapus')),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionIconCounter extends StatelessWidget {
  const _ActionIconCounter({
    required this.icon,
    required this.label,
    required this.active,
    required this.dark,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active
        ? OTColors.destructive(dark)
        : OTColors.textSecondary(dark);
    return InkWell(
      onTap: onTap,
      borderRadius: OTRadius.xsBorder,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OTSpacing.xs,
          vertical: OTSpacing.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: OTSpacing.xs),
            Text(
              label,
              style: active
                  ? OTTypography.captionMedium(color: color)
                  : OTTypography.caption(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// Halaman baca artikel penuh + diskusi komentar berutas 2 tingkat.
class CommunityPostDetailScreen extends StatefulWidget {
  const CommunityPostDetailScreen({
    super.key,
    required this.initialPost,
    this.currentUser,
  });

  final CommunityPost initialPost;
  final MaktabahSessionUser? currentUser;

  @override
  State<CommunityPostDetailScreen> createState() =>
      _CommunityPostDetailScreenState();
}

class _CommunityPostDetailScreenState extends State<CommunityPostDetailScreen> {
  final CommunityCourseService _service = CommunityCourseService.instance;
  final TextEditingController _commentCtrl = TextEditingController();
  final FocusNode _commentFocus = FocusNode();

  late CommunityPost _post = widget.initialPost;
  List<CommunityComment> _comments = const [];
  CommunityComment? _replyingTo;
  bool _loading = true;
  bool _submitting = false;

  bool get _isAdmin => widget.currentUser?.isAdmin == true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    _commentFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await _service.fetchPostDetail(_post.id);
      if (!mounted) return;
      setState(() {
        _post = res.post;
        _comments = res.comments;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleLike() async {
    if (widget.currentUser == null) {
      Navigator.of(context).pushNamed(AppRoutes.login);
      return;
    }
    try {
      final res = await _service.toggleLike(_post.id);
      if (!mounted) return;
      setState(() {
        _post = _post.copyWith(likedByMe: res.liked, likesCount: res.likesCount);
      });
    } catch (_) {}
  }

  Future<void> _toggleBookmark() async {
    if (widget.currentUser == null) {
      Navigator.of(context).pushNamed(AppRoutes.login);
      return;
    }
    try {
      final saved = await _service.toggleBookmark(_post.id);
      if (!mounted) return;
      setState(() => _post = _post.copyWith(bookmarkedByMe: saved));
    } catch (_) {}
  }

  void _share() {
    final header = _post.title.isNotEmpty ? '${_post.title}\n' : '';
    Clipboard.setData(
      ClipboardData(text: '$header${_post.excerpt}\n\n${_post.shareUrl}'),
    );
    AppSnackBar.show(context, message: 'Tautan tulisan disalin.');
  }

  void _openQuoteCard() {
    QuoteCardDialog.show(
      context,
      quoteText: _post.excerpt.isNotEmpty ? _post.excerpt : _post.bodyMd,
      sourceTitle: _post.title.isNotEmpty ? _post.title : _post.topic,
      authorName: _post.authorName,
      subtitle: _post.topic,
    );
  }

  Future<void> _openEditArticle() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AuthorArticleEditorScreen(existingPost: _post),
      ),
    );
    if (changed == true) {
      await _load();
    }
  }

  Future<void> _openLinkedBook(String bookId) async {
    final catalog = await MaktabahApiService.instance.loadCachedCatalog();
    final books = catalog?.books ?? [MaktabahBook.syarhAlUsusFallback];
    final target = books.firstWhere(
      (b) => b.bookId == bookId,
      orElse: () => MaktabahBook.syarhAlUsusFallback,
    );
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => BookDetailScreen(book: target)),
    );
  }

  Future<void> _openLinkedCourse(String courseId) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CourseWorkspaceScreen(
          initialCourse: CourseModule(courseId: courseId, title: courseId),
          currentUser: widget.currentUser,
        ),
      ),
    );
  }

  Future<void> _submitComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    if (widget.currentUser == null) {
      Navigator.of(context).pushNamed(AppRoutes.login);
      return;
    }
    setState(() => _submitting = true);
    try {
      final res = await _service.addComment(
        postId: _post.id,
        body: text,
        parentCommentId: _replyingTo?.id,
      );
      if (!mounted) return;
      _commentCtrl.clear();
      setState(() {
        _comments = [..._comments, res.comment];
        _post = _post.copyWith(commentsCount: res.commentsCount);
        _replyingTo = null;
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      AppSnackBar.show(
        context,
        message: e is MaktabahApiException
            ? e.message
            : 'Gagal mengirim komentar.',
      );
    }
  }

  Future<void> _deleteComment(CommunityComment c) async {
    try {
      final count = await _service.deleteComment(c.id);
      if (!mounted) return;
      setState(() {
        _comments = _comments.where((x) => x.id != c.id).toList();
        _post = _post.copyWith(commentsCount: count);
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    final topLevel = _comments.where((c) => c.parentCommentId == null).toList();
    final repliesByParent = <int, List<CommunityComment>>{};
    for (final c in _comments) {
      if (c.parentCommentId != null) {
        repliesByParent.putIfAbsent(c.parentCommentId!, () => []).add(c);
      }
    }

    return Scaffold(
      backgroundColor: OTColors.canvas(dark),
      appBar: AppBar(
        backgroundColor: OTColors.canvas(dark),
        title: Text(
          _post.topic,
          style: OTTypography.captionMedium(color: secondary),
        ),
        actions: [
          if (_isAdmin)
            IconButton(
              tooltip: 'Sunting Artikel',
              onPressed: _openEditArticle,
              icon: const Icon(Icons.edit_outlined, size: 20),
            ),
          IconButton(
            tooltip: 'Kartu Kutipan',
            onPressed: _openQuoteCard,
            icon: const Icon(Icons.format_quote_rounded, size: 20),
          ),
          IconButton(
            tooltip: 'Bagikan',
            onPressed: _share,
            icon: const Icon(Icons.ios_share_rounded, size: 20),
          ),
          IconButton(
            tooltip: _post.bookmarkedByMe ? 'Tersimpan' : 'Simpan',
            onPressed: _toggleBookmark,
            icon: Icon(
              _post.bookmarkedByMe
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              size: 20,
              color: _post.bookmarkedByMe ? OTColors.accent(dark) : null,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  padding: const EdgeInsets.all(OTSpacing.xl),
                  children: [
                    if (_post.title.isNotEmpty) ...[
                      Directionality(
                        textDirection: _isMostlyArabic(_post.title)
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        child: Text(
                          _post.title,
                          style: _isMostlyArabic(_post.title)
                              ? OTTypography.arabicDisplay(color: primary)
                              : OTTypography.displayLarge(color: primary),
                        ),
                      ),
                      const SizedBox(height: OTSpacing.md),
                    ],
                    Row(
                      children: [
                        Text(
                          _post.authorName,
                          style: OTTypography.captionMedium(color: primary),
                        ),
                        const SizedBox(width: OTSpacing.sm),
                        Text(
                          '· ${_relativeDate(_post.createdAt)} · ${_post.readingMinutes} mnt baca',
                          style: OTTypography.caption(color: secondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: OTSpacing.lg),
                    Divider(height: 1, color: OTColors.borderSubtle(dark)),
                    const SizedBox(height: OTSpacing.xl),
                    if (_service.lastPostDetailFromCache) ...[
                      OfflineCacheBanner(onRetry: _load),
                      const SizedBox(height: OTSpacing.lg),
                    ],
                    if (_loading && _post.bodyMd.isEmpty)
                      const ArchitecturalSkeletonList(itemCount: 3)
                    else
                      _ArticleBodyRenderer(
                        markdown: _post.bodyMd.isNotEmpty
                            ? _post.bodyMd
                            : _post.excerpt,
                        dark: dark,
                      ),
                    if (_post.linkedBookId.trim().isNotEmpty ||
                        _post.linkedLessonId.trim().isNotEmpty) ...[
                      const SizedBox(height: OTSpacing.lg),
                      QuietSurfaceCard(
                        subtle: true,
                        padding: const EdgeInsets.all(OTSpacing.base),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'RUJUKAN TERKAIT',
                              style: OTTypography.metadataTag(color: secondary),
                            ),
                            if (_post.linkedBookId.trim().isNotEmpty) ...[
                              const SizedBox(height: OTSpacing.xs),
                              EditorialLedgerRow(
                                label: 'Kitab Rujukan',
                                value: _post.linkedBookId.trim(),
                                trailingIcon: Icons.chevron_right_rounded,
                                onTap: () =>
                                    _openLinkedBook(_post.linkedBookId.trim()),
                              ),
                            ],
                            if (_post.linkedLessonId.trim().isNotEmpty) ...[
                              if (_post.linkedBookId.trim().isNotEmpty)
                                Divider(
                                  height: 1,
                                  color: OTColors.borderSubtle(dark),
                                ),
                              EditorialLedgerRow(
                                label: 'Modul Belajar Terkait',
                                value: _post.linkedLessonId.trim(),
                                trailingIcon: Icons.chevron_right_rounded,
                                onTap: () => _openLinkedCourse(
                                  _post.linkedLessonId.trim(),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: OTSpacing.xl),
                    Divider(height: 1, color: OTColors.borderSubtle(dark)),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: OTSpacing.md,
                      ),
                      child: Row(
                        children: [
                          _ActionIconCounter(
                            icon: _post.likedByMe
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            label: '${_post.likesCount} Suka',
                            active: _post.likedByMe,
                            dark: dark,
                            onTap: _toggleLike,
                          ),
                          const SizedBox(width: OTSpacing.xl),
                          _ActionIconCounter(
                            icon: Icons.chat_bubble_outline_rounded,
                            label: '${_post.commentsCount} Komentar',
                            active: false,
                            dark: dark,
                            onTap: () => _commentFocus.requestFocus(),
                          ),
                          const Spacer(),
                          _ActionIconCounter(
                            icon: Icons.format_quote_rounded,
                            label: 'Kutipan',
                            active: false,
                            dark: dark,
                            onTap: _openQuoteCard,
                          ),
                          const SizedBox(width: OTSpacing.lg),
                          _ActionIconCounter(
                            icon: Icons.ios_share_rounded,
                            label: 'Bagikan',
                            active: false,
                            dark: dark,
                            onTap: _share,
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: OTColors.borderSubtle(dark)),
                    const SizedBox(height: OTSpacing.lg),
                    Text(
                      'Diskusi (${_comments.length})',
                      style: OTTypography.sectionTitle(color: primary),
                    ),
                    const SizedBox(height: OTSpacing.md),
                    if (topLevel.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: OTSpacing.lg,
                        ),
                        child: Text(
                          'Belum ada komentar. Mulai tanggapan pertama dengan adab yang baik.',
                          style: OTTypography.body(color: secondary),
                        ),
                      )
                    else
                      for (final c in topLevel) ...[
                        _CommentTile(
                          comment: c,
                          dark: dark,
                          canDelete: _isAdmin ||
                              widget.currentUser?.email == c.userEmail,
                          onReply: () {
                            setState(() => _replyingTo = c);
                            _commentFocus.requestFocus();
                          },
                          onDelete: () => _deleteComment(c),
                        ),
                        for (final reply in repliesByParent[c.id] ?? const [])
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: OTSpacing.xl,
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                border: BorderDirectional(
                                  start: BorderSide(
                                    color: OTColors.borderSubtle(dark),
                                  ),
                                ),
                              ),
                              padding: const EdgeInsetsDirectional.only(
                                start: OTSpacing.md,
                              ),
                              child: _CommentTile(
                                comment: reply,
                                dark: dark,
                                canDelete: _isAdmin ||
                                    widget.currentUser?.email ==
                                        reply.userEmail,
                                onDelete: () => _deleteComment(reply),
                              ),
                            ),
                          ),
                        Divider(height: 1, color: OTColors.borderSubtle(dark)),
                      ],
                    const SizedBox(height: OTSpacing.xxl),
                  ],
                ),
              ),
            ),
          ),

          // Sticky Comment Composer
          Container(
            decoration: BoxDecoration(
              color: OTColors.surface(dark),
              border: Border(
                top: BorderSide(color: OTColors.borderSubtle(dark)),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Padding(
                    padding: const EdgeInsets.all(OTSpacing.md),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_replyingTo != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: OTSpacing.xs),
                            child: Row(
                              children: [
                                Text(
                                  'Membalas ${_replyingTo!.userName}',
                                  style: OTTypography.captionMedium(
                                    color: OTColors.accent(dark),
                                  ),
                                ),
                                const Spacer(),
                                InkWell(
                                  onTap: () =>
                                      setState(() => _replyingTo = null),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                    color: secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _commentCtrl,
                                focusNode: _commentFocus,
                                minLines: 1,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                  hintText: 'Tulis tanggapan atau pertanyaan…',
                                ),
                              ),
                            ),
                            const SizedBox(width: OTSpacing.sm),
                            FilledButton(
                              onPressed: _submitting ? null : _submitComment,
                              child: const Text('Kirim'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ArticleBodyRenderer extends StatelessWidget {
  const _ArticleBodyRenderer({required this.markdown, required this.dark});
  final String markdown;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final blocks = markdown
        .split(RegExp(r'\n\s*\n'))
        .map((b) => b.trim())
        .where((b) => b.isNotEmpty)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final block in blocks)
          Padding(
            padding: const EdgeInsets.only(bottom: OTSpacing.base),
            child: _buildBlock(block, primary, secondary),
          ),
      ],
    );
  }

  Widget _buildBlock(String block, Color primary, Color secondary) {
    if (block.startsWith('## ')) {
      final text = block.substring(3).trim();
      return Text(text, style: OTTypography.sectionTitle(color: primary));
    }
    if (block.startsWith('# ')) {
      final text = block.substring(2).trim();
      return Text(text, style: OTTypography.editorialHero(color: primary));
    }
    if (block.startsWith('> ')) {
      final text = block.replaceAll(RegExp(r'^>\s?', multiLine: true), '').trim();
      final ar = _isMostlyArabic(text);
      return Container(
        padding: const EdgeInsets.all(OTSpacing.base),
        decoration: BoxDecoration(
          color: OTColors.surfaceSubtle(dark),
          border: Border(
            right: ar
                ? BorderSide(color: OTColors.accent(dark), width: 3)
                : BorderSide.none,
            left: !ar
                ? BorderSide(color: OTColors.accent(dark), width: 3)
                : BorderSide.none,
          ),
        ),
        child: Directionality(
          textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
          child: SelectableText(
            text,
            style: ar
                ? OTTypography.arabicReading(color: primary)
                : OTTypography.body(color: secondary),
          ),
        ),
      );
    }
    final ar = _isMostlyArabic(block);
    return Directionality(
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      child: SelectableText(
        block,
        style: ar
            ? OTTypography.arabicReading(color: primary)
            : OTTypography.body(color: primary),
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    required this.dark,
    required this.canDelete,
    this.onReply,
    this.onDelete,
  });

  final CommunityComment comment;
  final bool dark;
  final bool canDelete;
  final VoidCallback? onReply;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: OTSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                comment.userName,
                style: OTTypography.captionMedium(color: primary),
              ),
              if (comment.isAuthor) ...[
                const SizedBox(width: OTSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OTSpacing.xs,
                    vertical: OTSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: OTColors.primaryContainer(dark),
                    borderRadius: OTRadius.xsBorder,
                  ),
                  child: Text(
                    'Penulis',
                    style: OTTypography.captionMedium(
                      color: OTColors.onPrimaryContainer(dark),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: OTSpacing.sm),
              Text(
                _relativeDate(comment.createdAt),
                style: OTTypography.caption(color: secondary),
              ),
              const Spacer(),
              if (onReply != null)
                TextButton(
                  onPressed: onReply,
                  child: const Text('Balas'),
                ),
              if (canDelete && onDelete != null)
                IconButton(
                  tooltip: 'Hapus',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 16,
                    color: OTColors.destructive(dark),
                  ),
                ),
            ],
          ),
          const SizedBox(height: OTSpacing.xs),
          Directionality(
            textDirection: _isMostlyArabic(comment.body)
                ? TextDirection.rtl
                : TextDirection.ltr,
            child: Text(
              comment.body,
              style: _isMostlyArabic(comment.body)
                  ? OTTypography.arabicQuote(color: primary)
                  : OTTypography.body(color: primary),
            ),
          ),
        ],
      ),
    );
  }
}
