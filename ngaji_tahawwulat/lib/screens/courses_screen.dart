import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/product_pricing.dart';
import '../models/community_and_course_models.dart';
import '../services/community_course_service.dart';
import '../services/maktabah_api_service.dart';
import '../widgets/bookstore_surfaces.dart';
import 'course_workspace_screen.dart';

/// Pilar 3: Daftar Modul Fikih Tahawwulat bergaya Option B (Quiet Architectural Grid).
/// Menampilkan kurikulum terstruktur ala Udemy × Maven dengan nomor indeks Swiss,
/// progres penyelesaian nyata, dan ruang belajar PDF + TOC di dalam aplikasi.
class CoursesScreen extends StatefulWidget {
  const CoursesScreen({super.key});

  @override
  State<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends State<CoursesScreen> {
  final CommunityCourseService _service = CommunityCourseService.instance;

  MaktabahSessionUser? _user;
  List<CourseModule> _courses = const [];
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
      _loading = _courses.isEmpty;
      _error = null;
    });
    try {
      final user = await MaktabahApiService.instance.restoreCachedUser();
      final list = await _service.fetchCourses();
      if (!mounted) return;
      setState(() {
        _user = user;
        _courses = list;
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
            : 'Belum dapat memuat daftar modul.';
      });
    }
  }

  void _openCourse(CourseModule course) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => CourseWorkspaceScreen(
              initialCourse: course,
              currentUser: _user,
            ),
          ),
        )
        .then((_) => _load());
  }

  Future<void> _openCreateCourseDialog() async {
    final titleCtrl = TextEditingController();
    final titleArCtrl = TextEditingController();
    final subCtrl = TextEditingController();
    bool isFree = true;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Buat Modul Baru'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Judul Modul',
                    hintText: 'Mis. Pengantar Fikih Tahawwulat',
                  ),
                ),
                const SizedBox(height: OTSpacing.md),
                TextField(
                  controller: titleArCtrl,
                  textDirection: TextDirection.rtl,
                  decoration: const InputDecoration(
                    labelText: 'Judul Arab (opsional)',
                    hintText: 'مبادئ فقه التحولات',
                  ),
                ),
                const SizedBox(height: OTSpacing.md),
                TextField(
                  controller: subCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Ringkasan Singkat',
                  ),
                ),
                const SizedBox(height: OTSpacing.sm),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Akses Gratis untuk Semua'),
                  value: isFree,
                  onChanged: (v) => setDialogState(() => isFree = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                await _service.createCourse(
                  title: titleCtrl.text.trim(),
                  titleAr: titleArCtrl.text.trim(),
                  subtitle: subCtrl.text.trim(),
                  isFree: isFree,
                  orderIndex: _courses.length + 1,
                );
                if (ctx.mounted) Navigator.of(ctx).pop(true);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    titleArCtrl.dispose();
    subCtrl.dispose();
    if (created == true) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    final activeCourses =
        _courses.where((c) => c.completedLessons > 0 && c.completedLessons < c.lessonsCount).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 860;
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
                        'Modul',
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
                          _courses.length.toString().padLeft(2, '0'),
                          style: OTTypography.captionMedium(color: secondary),
                        ),
                      ),
                      const Spacer(),
                      if (_isAuthor)
                        FilledButton.icon(
                          onPressed: _openCreateCourseDialog,
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Modul'),
                        ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.md),
                  Divider(height: 1, color: OTColors.borderSubtle(dark)),
                  const SizedBox(height: OTSpacing.xl),

                  ValueListenableBuilder<int>(
                    valueListenable: _service.pendingSyncCountNotifier,
                    builder: (_, pending, __) {
                      if (pending <= 0) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: OTSpacing.lg),
                        child: OfflineCacheBanner(
                          message:
                              '$pending progres modul menunggu sinkronisasi ke server.',
                          onRetry: () async {
                            await _service.flushPendingSync();
                            await _load();
                          },
                        ),
                      );
                    },
                  ),

                  if (_service.lastCoursesFromCache && _courses.isNotEmpty) ...[
                    OfflineCacheBanner(onRetry: _load),
                    const SizedBox(height: OTSpacing.lg),
                  ],

                  if (activeCourses.isNotEmpty) ...[
                    _ContinueCourseBanner(
                      course: activeCourses.first,
                      dark: dark,
                      onOpen: () => _openCourse(activeCourses.first),
                    ),
                    const SizedBox(height: OTSpacing.xl),
                  ],

                  if (_loading)
                    const ArchitecturalSkeletonList(itemCount: 3)
                  else if (_error != null && _courses.isEmpty)
                    QuietStateView.error(
                      title: 'Modul belum termuat',
                      message: _error,
                      onAction: _load,
                    )
                  else if (_courses.isEmpty)
                    QuietStateView.empty(
                      icon: Icons.school_outlined,
                      title: 'Belum ada modul Fikih Tahawwulat',
                      message: _isAuthor
                          ? 'Buat modul pertama Anda beserta bab, materi PDF, dan daftar isinya.'
                          : 'Kurikulum modul Fikih Tahawwulat akan segera tersedia di sini.',
                      actionLabel: _isAuthor ? 'Buat Modul Pertama' : 'Muat Ulang',
                      onAction: _isAuthor ? _openCreateCourseDialog : _load,
                    )
                  else if (isWide && _courses.length >= 2)
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: OTSpacing.lg,
                        mainAxisSpacing: OTSpacing.lg,
                        childAspectRatio: 1.48,
                      ),
                      itemCount: _courses.length,
                      itemBuilder: (_, i) => _CourseGridCell(
                        course: _courses[i],
                        dark: dark,
                        onTap: () => _openCourse(_courses[i]),
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (var i = 0; i < _courses.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              color: OTColors.borderSubtle(dark),
                            ),
                          _CourseListRow(
                            course: _courses[i],
                            dark: dark,
                            onTap: () => _openCourse(_courses[i]),
                          ),
                        ],
                      ],
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ContinueCourseBanner extends StatelessWidget {
  const _ContinueCourseBanner({
    required this.course,
    required this.dark,
    required this.onOpen,
  });

  final CourseModule course;
  final bool dark;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final pct = (course.progressFraction * 100).round();

    return Container(
      padding: const EdgeInsets.all(OTSpacing.lg),
      decoration: BoxDecoration(
        color: OTColors.surfaceSubtle(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LANJUTKAN BELAJAR · $pct%',
                  style: OTTypography.metadataTag(
                    color: OTColors.accent(dark),
                  ),
                ),
                const SizedBox(height: OTSpacing.xs),
                Text(
                  course.title,
                  style: OTTypography.sectionTitle(color: primary),
                ),
                const SizedBox(height: OTSpacing.xs),
                Text(
                  '${course.completedLessons} dari ${course.lessonsCount} materi selesai',
                  style: OTTypography.caption(color: secondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: OTSpacing.md),
          FilledButton(
            onPressed: onOpen,
            child: const Text('Lanjut'),
          ),
        ],
      ),
    );
  }
}

class _CourseGridCell extends StatelessWidget {
  const _CourseGridCell({
    required this.course,
    required this.dark,
    required this.onTap,
  });

  final CourseModule course;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final numLabel = 'MODUL ${course.orderIndex.toString().padLeft(2, '0')}';
    final pct = (course.progressFraction * 100).round();

    return InkWell(
      onTap: onTap,
      borderRadius: OTRadius.cardBorder,
      child: Container(
        padding: const EdgeInsets.all(OTSpacing.lg),
        decoration: BoxDecoration(
          color: OTColors.surface(dark),
          borderRadius: OTRadius.cardBorder,
          border: Border.all(color: OTColors.borderSubtle(dark)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  numLabel,
                  style: OTTypography.metadataTag(
                    color: OTColors.accent(dark),
                  ),
                ),
                const Spacer(),
                Text(
                  course.isFree
                      ? 'Gratis'
                      : course.hasAccess
                          ? 'Terbuka'
                          : ProductPricing.formatLocalPrice(course.priceIdr),
                  style: OTTypography.captionMedium(color: secondary),
                ),
              ],
            ),
            const SizedBox(height: OTSpacing.md),
            if (course.titleAr.isNotEmpty) ...[
              Directionality(
                textDirection: TextDirection.rtl,
                child: Text(
                  course.titleAr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OTTypography.arabicQuote(color: primary)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: OTSpacing.xs),
            ],
            Text(
              course.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: OTTypography.sectionTitle(color: primary),
            ),
            if (course.subtitle.isNotEmpty) ...[
              const SizedBox(height: OTSpacing.xs),
              Text(
                course.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: OTTypography.caption(color: secondary),
              ),
            ],
            const Spacer(),
            Divider(height: 1, color: OTColors.borderSubtle(dark)),
            const SizedBox(height: OTSpacing.sm),
            Row(
              children: [
                Text(
                  '${course.sectionsCount} bab · ${course.lessonsCount} materi',
                  style: OTTypography.caption(color: secondary),
                ),
                const Spacer(),
                if (course.lessonsCount > 0)
                  Text(
                    '$pct%',
                    style: OTTypography.captionMedium(
                      color: pct == 100
                          ? OTColors.marja(dark)
                          : OTColors.accent(dark),
                    ),
                  ),
              ],
            ),
            if (course.lessonsCount > 0) ...[
              const SizedBox(height: OTSpacing.xs),
              ClipRRect(
                borderRadius: OTRadius.xsBorder,
                child: LinearProgressIndicator(
                  value: course.progressFraction,
                  minHeight: 3,
                  backgroundColor: OTColors.borderSubtle(dark),
                  color: pct == 100
                      ? OTColors.marja(dark)
                      : OTColors.accent(dark),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CourseListRow extends StatelessWidget {
  const _CourseListRow({
    required this.course,
    required this.dark,
    required this.onTap,
  });

  final CourseModule course;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final numLabel = course.orderIndex.toString().padLeft(2, '0');
    final pct = (course.progressFraction * 100).round();

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: OTSpacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 40,
              child: Text(
                numLabel,
                style: OTTypography.screenTitle(
                  color: OTColors.textTertiary(dark),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (course.titleAr.isNotEmpty) ...[
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: Text(
                        course.titleAr,
                        style: OTTypography.arabicQuote(color: primary)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: OTSpacing.xs),
                  ],
                  Text(
                    course.title,
                    style: OTTypography.sectionTitle(color: primary),
                  ),
                  if (course.subtitle.isNotEmpty) ...[
                    const SizedBox(height: OTSpacing.xs),
                    Text(
                      course.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.body(color: secondary),
                    ),
                  ],
                  const SizedBox(height: OTSpacing.md),
                  Row(
                    children: [
                      Text(
                        '${course.sectionsCount} bab · ${course.lessonsCount} materi',
                        style: OTTypography.caption(color: secondary),
                      ),
                      const SizedBox(width: OTSpacing.md),
                      Text(
                        course.isFree
                            ? 'Gratis'
                            : course.hasAccess
                                ? 'Terbuka'
                                : ProductPricing.formatLocalPrice(
                                    course.priceIdr,
                                  ),
                        style: OTTypography.captionMedium(
                          color: OTColors.accent(dark),
                        ),
                      ),
                      const Spacer(),
                      if (course.lessonsCount > 0)
                        Text(
                          '$pct% selesai',
                          style: OTTypography.captionMedium(color: primary),
                        ),
                    ],
                  ),
                  if (course.lessonsCount > 0) ...[
                    const SizedBox(height: OTSpacing.xs),
                    ClipRRect(
                      borderRadius: OTRadius.xsBorder,
                      child: LinearProgressIndicator(
                        value: course.progressFraction,
                        minHeight: 3,
                        backgroundColor: OTColors.borderSubtle(dark),
                        color: OTColors.accent(dark),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: OTSpacing.sm),
            Icon(Icons.chevron_right_rounded, color: secondary),
          ],
        ),
      ),
    );
  }
}
